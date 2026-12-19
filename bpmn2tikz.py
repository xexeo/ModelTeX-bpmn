#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""bpmn2tikz -- converts BPMN models into TikZ code for the modeltexbpmn package.

Input formats:
  * BPMN 2.0 XML with BPMNDI (.bpmn): bpmn.io, Camunda Modeler, Signavio etc.
  * Bizagi Modeler (.bpm): zip holding .diag files (zip) with Diagram.xml in XPDL 2.2
  * XPDL 2.2 (.xpdl or Diagram.xml)

Usage:
  python bpmn2tikz.py input.bpmn [-o output.tex] [--standalone] [--scale 0.025]
                      [--font footnotesize] [--colors]

Uses only the Python 3 standard library. Does the same as modeltex-bpmn.lua, the
reader used by the \\includebpmn command; both produce the same code.
License: LPPL 1.3c. Author: Geraldo Xexeo (LUDES, PESC/COPPE/UFRJ).
"""
import argparse, collections, io, os, re, sys, zipfile
import xml.etree.ElementTree as ET

VERSION = "1.0.2"

# Intermediate model, the same for all input formats.
# Coordinates in pixels of the source file, with the y axis pointing down.
class Shape:
    """Element with a box: activity, event, gateway, data or artifact."""
    def __init__(self, sid, kind, name="", x=0.0, y=0.0, w=0.0, h=0.0):
        self.id, self.kind, self.name = sid, kind, name or ""
        self.x, self.y, self.w, self.h = x, y, w, h
        self.style = ""        # modeltexbpmn style, e.g. "bpmn user task"
        self.trigger = None    # event trigger: "message", "timer" ...
        self.markers = []      # bottom markers: "loop", "adhoc" ...
        self.label = None      # label box (x, y, w, h), if any
        self.expanded = False  # subprocess drawn expanded
        self.attached = None   # boundary event: id of the activity

class Edge:
    """Connector: sequence flow, message flow or association."""
    def __init__(self, eid, kind, src, tgt, name="", points=None):
        self.id, self.kind, self.src, self.tgt = eid, kind, src, tgt
        self.name = name or ""
        self.points = points or []   # points (x, y) of the path
        self.label = None
        self.default = False
        self.conditional = False

class Container:
    """Pool or lane; band is the width of the name band."""
    def __init__(self, cid, kind, name, x, y, w, h, band=30.0, blackbox=False):
        self.id, self.kind, self.name = cid, kind, name or ""
        self.x, self.y, self.w, self.h = x, y, w, h
        self.band, self.blackbox = band, blackbox

class Diagram:
    """A diagram (one page of the model)."""
    def __init__(self):
        self.shapes, self.edges, self.pools, self.lanes = [], [], [], []
        self.warnings = []

# BPMN 2.0 namespaces used in ElementTree searches.
NS = {"bpmn": "http://www.omg.org/spec/BPMN/20100524/MODEL",
      "bpmndi": "http://www.omg.org/spec/BPMN/20100524/DI",
      "dc": "http://www.omg.org/spec/DD/20100524/DC",
      "di": "http://www.omg.org/spec/DD/20100524/DI"}
B = "{%s}" % NS["bpmn"]

# Translation of BPMN 2.0 element names into modeltexbpmn styles.
TASKS = {"task": "bpmn task", "userTask": "bpmn user task",
         "manualTask": "bpmn manual task", "serviceTask": "bpmn service task",
         "scriptTask": "bpmn script task", "sendTask": "bpmn send task",
         "receiveTask": "bpmn receive task",
         "businessRuleTask": "bpmn business rule task",
         "callActivity": "bpmn call activity", "subProcess": "bpmn subprocess",
         "transaction": "bpmn transaction", "adHocSubProcess": "bpmn subprocess"}
GATEWAYS = {"exclusiveGateway": "bpmn exclusive gateway",
            "inclusiveGateway": "bpmn inclusive gateway",
            "parallelGateway": "bpmn parallel gateway",
            "complexGateway": "bpmn complex gateway",
            "eventBasedGateway": "bpmn event-based gateway"}
# event definition (child of the event element) -> trigger
EVENTDEFS = {"messageEventDefinition": "message", "timerEventDefinition": "timer",
             "conditionalEventDefinition": "conditional",
             "signalEventDefinition": "signal", "errorEventDefinition": "error",
             "escalationEventDefinition": "escalation",
             "compensateEventDefinition": "compensation",
             "cancelEventDefinition": "cancel", "linkEventDefinition": "link",
             "terminateEventDefinition": "terminate"}

def local(tag):
    """'{namespace}task' -> 'task': the reader only compares local names."""
    return tag.split("}", 1)[-1]

def bounds(el):
    """<dc:Bounds> box of a shape or label: (x, y, width, height)."""
    b = el.find("dc:Bounds", NS)
    if b is None:
        return None
    return tuple(float(b.get(k)) for k in ("x", "y", "width", "height"))

def read_bpmn(root):
    """Converts the <definitions> root into a Diagram.

    The graphical part (BPMNDI) says where each thing is; the semantic part
    says what it is. They are linked by the bpmnElement attribute.
    """
    d = Diagram()
    semantic = {}                         # index id -> semantic element
    for el in root.iter():
        if el.get("id"):
            semantic[el.get("id")] = el
    # participants without processRef are collapsed ("black box") pools
    blackboxes = set()
    for part in root.iter(B + "participant"):
        if not part.get("processRef"):
            blackboxes.add(part.get("id"))
    for shp in root.iter("{%s}BPMNShape" % NS["bpmndi"]):
        ref = shp.get("bpmnElement")
        el = semantic.get(ref)
        bb = bounds(shp)
        if el is None or bb is None:
            continue
        kind = local(el.tag)
        name = el.get("name", "")
        lab = shp.find("bpmndi:BPMNLabel", NS)
        lb = bounds(lab) if lab is not None else None
        if kind == "participant":
            d.pools.append(Container(ref, "pool", name, *bb,
                                     blackbox=ref in blackboxes))
            continue
        if kind == "lane":
            d.lanes.append(Container(ref, "lane", name, *bb))
            continue
        s = Shape(ref, kind, name, *bb)
        s.label = lb
        if kind in TASKS:
            s.style = TASKS[kind]
            if kind in ("subProcess", "transaction", "adHocSubProcess"):
                s.expanded = shp.get("isExpanded") == "true"
                if el.get("triggeredByEvent") == "true":
                    s.style = "bpmn event subprocess"
                if kind == "adHocSubProcess":
                    s.markers.append("adhoc")
            # markers: loop, multi-instance and compensation
            loop = el.find(B + "standardLoopCharacteristics")
            mi = el.find(B + "multiInstanceLoopCharacteristics")
            if loop is not None:
                s.markers.append("loop")
            if mi is not None:
                seq = mi.get("isSequential") == "true"
                s.markers.append("misequential" if seq else "miparallel")
            if el.get("isForCompensation") == "true":
                s.markers.append("compensationmarker")
        elif kind in GATEWAYS:
            s.style = GATEWAYS[kind]
            # the X of the exclusive gateway is optional in the notation
            if kind == "exclusiveGateway" and shp.get("isMarkerVisible") != "true":
                s.style = "bpmn exclusive gateway unmarked"
            # event-based gateway that starts the process
            if kind == "eventBasedGateway" and el.get("instantiate") == "true":
                if el.get("eventGatewayType") == "Parallel":
                    s.style = "bpmn parallel event-based gateway"
                else:
                    s.style = "bpmn exclusive event-based gateway"
        elif kind.endswith("Event"):
            # trigger: no definition = none; several = multiple
            defs = [EVENTDEFS[local(c.tag)] for c in el if local(c.tag) in EVENTDEFS]
            if not defs:
                s.trigger = "none"
            elif len(defs) == 1:
                s.trigger = defs[0]
            elif el.get("parallelMultiple") == "true":
                s.trigger = "parallel multiple"
            else:
                s.trigger = "multiple"
            # position: start, end, throw, boundary or catch
            if kind == "startEvent":
                interrupting = el.get("isInterrupting", "true") == "true"
                s.style = ("bpmn start event" if interrupting
                           else "bpmn start event non-interrupting")
            elif kind == "endEvent":
                s.style = "bpmn end event"
            elif kind == "intermediateThrowEvent":
                s.style = "bpmn intermediate throw event"
            elif kind == "boundaryEvent":
                s.attached = el.get("attachedToRef")
                cancel = el.get("cancelActivity", "true") == "true"
                s.style = ("bpmn boundary event" if cancel
                           else "bpmn boundary event non-interrupting")
            else:
                s.style = "bpmn intermediate catch event"
        elif kind in ("dataObjectReference", "dataObject"):
            s.style = "bpmn data object"
            # the collection is marked on the data object, not on the reference
            obj = semantic.get(el.get("dataObjectRef"))
            if obj is not None and obj.get("isCollection") == "true":
                s.markers.append("collection")
        elif kind == "dataInput":
            s.style = "bpmn data input"
        elif kind == "dataOutput":
            s.style = "bpmn data output"
        elif kind == "dataStoreReference":
            s.style = "bpmn data store"
        elif kind == "textAnnotation":
            t = el.find(B + "text")       # the text is a child element
            s.name = (t.text or "") if t is not None else ""
            s.style = "bpmn text annotation"
        elif kind == "group":
            s.style = "bpmn group"
            # the group name is in a categoryValue, linked by id
            cat = semantic.get(el.get("categoryValueRef"))
            if cat is not None:
                s.name = cat.get("value", "")
        else:
            d.warnings.append("unsupported element: %s (%s)" % (kind, ref))
            continue
        d.shapes.append(s)
    # Connectors: <BPMNEdge> with the <di:waypoint> points.
    for edg in root.iter("{%s}BPMNEdge" % NS["bpmndi"]):
        ref = edg.get("bpmnElement")
        el = semantic.get(ref)
        if el is None:
            continue
        kind = local(el.tag)
        pts = [(float(w.get("x")), float(w.get("y")))
               for w in edg.findall("di:waypoint", NS)]
        src, tgt = el.get("sourceRef"), el.get("targetRef")
        # in data associations, source and target are child elements
        if kind in ("dataInputAssociation", "dataOutputAssociation"):
            sr, tr = el.find(B + "sourceRef"), el.find(B + "targetRef")
            src = sr.text if sr is not None else None
            tgt = tr.text if tr is not None else None
        e = Edge(ref, kind, src, tgt, el.get("name", ""), pts)
        lab = edg.find("bpmndi:BPMNLabel", NS)
        e.label = bounds(lab) if lab is not None else None
        if kind == "sequenceFlow":
            # default: the source points to this flow in its 'default' attribute;
            # conditional (diamond): has a condition and leaves an activity
            srcel = semantic.get(src)
            e.default = srcel is not None and srcel.get("default") == ref
            e.conditional = (el.find(B + "conditionExpression") is not None
                             and srcel is not None and local(srcel.tag) in TASKS)
        direction = el.get("associationDirection")
        if kind == "association" and direction in ("One", "Both"):
            e.kind = "directedAssociation" if direction == "One" else "bidiAssociation"
        d.edges.append(e)
    return d

# Translation of XPDL 2.2 (Bizagi) names into modeltexbpmn styles.
XPDL_TASKS = {"TaskUser": "bpmn user task", "TaskManual": "bpmn manual task",
              "TaskService": "bpmn service task", "TaskScript": "bpmn script task",
              "TaskSend": "bpmn send task", "TaskReceive": "bpmn receive task",
              "TaskBusinessRule": "bpmn business rule task"}
XPDL_TRIG = {"None": "none", "Message": "message", "Timer": "timer",
             "Conditional": "conditional", "Signal": "signal", "Error": "error",
             "Escalation": "escalation", "Compensation": "compensation",
             "Cancel": "cancel", "Link": "link", "Terminate": "terminate",
             "Multiple": "multiple", "ParallelMultiple": "parallel multiple"}
XPDL_GW = {"Exclusive": "bpmn exclusive gateway", "XOR": "bpmn exclusive gateway",
           "Inclusive": "bpmn inclusive gateway", "OR": "bpmn inclusive gateway",
           "Parallel": "bpmn parallel gateway", "AND": "bpmn parallel gateway",
           "Complex": "bpmn complex gateway", "EventBased": "bpmn event-based gateway"}

def xchild(el, name):
    """First direct child with the given local name."""
    for c in el:
        if local(c.tag) == name:
            return c
    return None

def xfind_all(el, name):
    """All descendants (and el itself) with the given local name."""
    return [c for c in el.iter() if local(c.tag) == name]

def ngi(el):
    """Geometry of a node: (x, y, w, h, text box).

    Reads only the direct child NodeGraphicsInfos; searching the whole
    subtree would pick up, in a pool, the geometry of its lanes.
    """
    infos = xchild(el, "NodeGraphicsInfos")
    for g in (list(infos) if infos is not None else []):
        c = xchild(g, "Coordinates")
        if c is None:
            continue
        x, y = float(c.get("XCoordinate", 0)), float(c.get("YCoordinate", 0))
        w, h = float(g.get("Width", 0)), float(g.get("Height", 0))
        lab = None
        if g.get("TextX") is not None and g.get("TextWidth") is not None:
            lab = (float(g.get("TextX")), float(g.get("TextY", y)),
                   float(g.get("TextWidth")), float(g.get("TextHeight", 20)))
        return x, y, w, h, lab
    return None

def cgi(el):
    """Geometry of a connector: list of points and text box."""
    infos = xchild(el, "ConnectorGraphicsInfos")
    for g in (list(infos) if infos is not None else []):
        pts = [(float(c.get("XCoordinate")), float(c.get("YCoordinate")))
               for c in g if local(c.tag) == "Coordinates"]
        lab = None
        if g.get("TextX") is not None:
            lab = (float(g.get("TextX")), float(g.get("TextY")),
                   float(g.get("TextWidth", 90)), float(g.get("TextHeight", 20)))
        return pts, lab
    return [], None

def read_xpdl(root):
    """Converts an XPDL <Package> (one Bizagi page) into a Diagram."""
    d = Diagram()
    # Pools and lanes. In Bizagi, lane coordinates are relative to the pool;
    # the pool name band is half the indentation of the lanes.
    for pool in xfind_all(root, "Pool"):
        g = ngi(pool)
        # the invisible "pool" of the main process has width 0
        if g is None or pool.get("BoundaryVisible") == "false" or g[2] == 0:
            continue
        px, py, pw, ph, _ = g
        lanebox = []
        for l in xfind_all(pool, "Lane"):
            lg = ngi(l)
            if lg:
                lanebox.append((l, lg))
        band = 30.0
        if lanebox:
            off = min(lg[0] for _, lg in lanebox)    # smallest lane indentation
            band = off / 2.0 if off > 0 else 25.0
        d.pools.append(Container(pool.get("Id"), "pool", pool.get("Name"),
                                 px, py, pw, ph, band=band))
        # a single unnamed lane is just the pool body: not drawn
        if len(lanebox) > 1 or (lanebox and lanebox[0][0].get("Name")):
            for l, (lx, ly, lw, lh, _) in lanebox:
                d.lanes.append(Container(l.get("Id"), "lane", l.get("Name"),
                                         px + lx - band, py + ly,
                                         lw + band, lh, band=band))
    # Activities. In XPDL, events and gateways are also <Activity>: the kind
    # is given by the child <Event>, <Route> or <Implementation>.
    for act in xfind_all(root, "Activity"):
        g = ngi(act)
        if g is None:
            continue
        x, y, w, h, lab = g
        s = Shape(act.get("Id"), "activity", act.get("Name", ""), x, y, w, h)
        ev = xchild(act, "Event")
        route = xchild(act, "Route")
        impl = xchild(act, "Implementation")
        # Bizagi stores a text box equal to the element box when the label was
        # not moved; then the label goes under the symbol
        own_label = lab if lab and (lab[0], lab[1]) != (x, y) else None
        if ev is not None:
            e = ev[0]                             # StartEvent, EndEvent ...
            k = local(e.tag)
            trig = e.get("Trigger") or e.get("Result") or "None"
            s.trigger = XPDL_TRIG.get(trig, "none")
            if k == "StartEvent":
                s.style = "bpmn start event"
            elif k == "EndEvent":
                s.style = "bpmn end event"
            elif e.get("IsAttached") == "true":
                s.attached = e.get("Target")
                s.style = "bpmn boundary event"
                if e.get("Interrupting") == "false" or e.get("CancelActivity") == "false":
                    s.style = "bpmn boundary event non-interrupting"
            else:
                # intermediate: it is a throw event if some descendant says THROW
                throw = any(c.get("CatchThrow") == "THROW" for c in e.iter())
                s.style = ("bpmn intermediate throw event" if throw
                           else "bpmn intermediate catch event")
            s.label = own_label
        elif route is not None:
            s.style = XPDL_GW.get(route.get("GatewayType", "Exclusive"),
                                  "bpmn exclusive gateway")
            if route.get("GatewayType") is None and route.get("MarkerVisible") == "false":
                s.style = "bpmn exclusive gateway unmarked"
            s.label = own_label
        else:
            s.style = "bpmn task"
            if impl is not None:
                task = xchild(impl, "Task")       # <Task><TaskUser/></Task>
                if task is not None and len(task):
                    s.style = XPDL_TASKS.get(local(task[0].tag), "bpmn task")
                if xchild(impl, "SubFlow") is not None or xchild(impl, "Reference") is not None:
                    s.style = "bpmn subprocess"
            if xchild(act, "BlockActivity") is not None:
                s.style = "bpmn subprocess"
            loop = xchild(act, "Loop")
            if loop is not None and loop.get("LoopType") == "Standard":
                s.markers.append("loop")
            if loop is not None and loop.get("LoopType") == "MultiInstance":
                mi = xchild(loop, "LoopMultiInstance")
                seq = mi is not None and mi.get("MI_Ordering") == "Sequential"
                s.markers.append("misequential" if seq else "miparallel")
        d.shapes.append(s)
    # Data objects and data stores (those at (0,0) were not drawn in the
    # diagram) and artifacts (annotations and groups).
    for tag, style in (("DataObject", "bpmn data object"),
                       ("DataStoreReference", "bpmn data store")):
        for o in xfind_all(root, tag):
            g = ngi(o)
            if g is None or (g[0], g[1]) == (0, 0):
                continue
            x, y, w, h, lab = g
            s = Shape(o.get("Id"), tag, o.get("Name", ""), x, y, w, h)
            s.style = style
            d.shapes.append(s)
    art_styles = {"Annotation": "bpmn text annotation", "Group": "bpmn group",
                  "DataObject": "bpmn data object"}
    for a in xfind_all(root, "Artifact"):
        g = ngi(a)
        if g is None:
            continue
        x, y, w, h, lab = g
        t = a.get("ArtifactType", "")
        text = a.get("TextAnnotation", "") or a.get("Name", "")
        s = Shape(a.get("Id"), t, text, x, y, w, h)
        s.style = art_styles.get(t, "bpmn text annotation")
        d.shapes.append(s)
    # Transitions (sequence flows), message flows and associations.
    for t in xfind_all(root, "Transition"):
        pts, lab = cgi(t)
        e = Edge(t.get("Id"), "sequenceFlow", t.get("From"), t.get("To"),
                 t.get("Name", ""), pts)
        e.label = lab
        # default flow: condition of type OTHERWISE (or DEFAULTEXCEPTION)
        cond = xchild(t, "Condition")
        e.default = cond is not None and cond.get("Type") in ("OTHERWISE", "DEFAULTEXCEPTION")
        d.edges.append(e)
    for m in xfind_all(root, "MessageFlow"):
        pts, lab = cgi(m)
        e = Edge(m.get("Id"), "messageFlow", m.get("Source"), m.get("Target"),
                 m.get("Name", ""), pts)
        e.label = lab
        d.edges.append(e)
    for a in xfind_all(root, "Association"):
        pts, lab = cgi(a)
        direction = a.get("AssociationDirection")
        kind = "directedAssociation" if direction in ("To", "From") else "association"
        d.edges.append(Edge(a.get("Id"), kind, a.get("Source"), a.get("Target"), "", pts))
    return d

def load(path):
    """Detects the format from the content and returns the list of diagrams.

    Starts with "PK": Bizagi zip, where each .diag is another zip holding the
    Diagram.xml of one page. Root <definitions>: BPMN 2.0. Root <Package>:
    plain XPDL.
    """
    with open(path, "rb") as f:
        data = f.read()
    if data[:2] == b"PK":
        z = zipfile.ZipFile(io.BytesIO(data))
        results = []
        for n in z.namelist():
            if n.endswith(".diag"):
                inner = zipfile.ZipFile(io.BytesIO(z.read(n)))
                results.append(read_xpdl(ET.fromstring(inner.read("Diagram.xml"))))
        return results
    root = ET.fromstring(data)
    if local(root.tag) == "definitions":
        return [read_bpmn(root)]
    if local(root.tag) == "Package":
        return [read_xpdl(root)]
    raise SystemExit("unrecognised format: %s" % local(root.tag))

# LaTeX special characters and their replacements.
SPECIAL = {"\\": r"\textbackslash{}", "&": r"\&", "%": r"\%", "$": r"\$",
           "#": r"\#", "_": r"\_", "{": r"\{", "}": r"\}",
           "~": r"\textasciitilde{}", "^": r"\textasciicircum{}"}

def tex(s):
    """Model text -> LaTeX text (specials, line breaks and spaces)."""
    s = "".join(SPECIAL.get(c, c) for c in (s or "").strip())
    s = re.sub(r"\s*\n\s*", r"\\\\ ", s)
    return re.sub(r"\s+", " ", s)

def mode(values, default):
    """Most frequent value (rounded); ties go to the value seen first."""
    values = [round(v) for v in values if v > 0]
    if not values:
        return default
    return collections.Counter(values).most_common(1)[0][0]

ACTIVITY_STYLES = ("bpmn subprocess", "bpmn call activity",
                   "bpmn transaction", "bpmn event subprocess")

def is_activity(s):
    """Is it an activity? (tasks of all types and subprocesses)"""
    return s.style.endswith("task") or s.style in ACTIVITY_STYLES

# connector kind -> style
EDGE_STYLES = {"sequenceFlow": "bpmn sequence flow",
               "messageFlow": "bpmn message flow",
               "association": "bpmn association",
               "directedAssociation": "bpmn directed association",
               "bidiAssociation": "bpmn bidirectional association",
               "dataInputAssociation": "bpmn data association",
               "dataOutputAssociation": "bpmn data association"}

class Writer:
    """Writes one diagram as a tikzpicture; k = centimetres per pixel."""
    def __init__(self, d, scale, font, colors):
        self.d, self.k, self.font, self.colors = d, scale, font, colors
        self.out = []

    # conversions: pixels -> cm, with the y axis flipped
    def X(self, x): return "%.3f" % (x * self.k)
    def Y(self, y): return "%.3f" % (-y * self.k)
    def P(self, x, y): return "(%s,%s)" % (self.X(x), self.Y(y))
    def L(self, v): return "%.2fcm" % (v * self.k)

    def node_id(self, sid):
        """TikZ node name: "n" + only the letters and digits of the id."""
        return "n" + re.sub(r"[^A-Za-z0-9]", "", sid or "x")

    def emit(self, line=""):
        self.out.append(line)

    def write(self):
        d = self.d
        # standard sizes = the most frequent ones in the model; only
        # activities that really differ get a size of their own
        tasks = [s for s in d.shapes if is_activity(s)]
        tw, th = mode([s.w for s in tasks], 100), mode([s.h for s in tasks], 80)
        ev = mode([s.w for s in d.shapes if s.trigger is not None and not s.attached], 36)
        gw = mode([s.w for s in d.shapes if "gateway" in s.style], 50)
        self.emit("%% generated by bpmn2tikz %s -- edit freely" % VERSION)
        self.emit(r"\begin{tikzpicture}[font=\%s]" % self.font)
        # the modeltexbpmn diamond diagonal is larger than the file box: 0.85
        opts = ["task width=%s" % self.L(tw), "task height=%s" % self.L(th),
                "event size=%s" % self.L(ev), "gateway size=%s" % self.L(gw * 0.85),
                "font=\\%s" % self.font, "label font=\\scriptsize",
                "pool band width=%s" % self.L(30)]
        if self.colors:
            opts.append("colors")
        self.emit(r"\bpmnset{%s}" % ", ".join(opts))
        # pools (black boxes become a node; open ones, \bpmnpoolbox) and lanes
        for p in d.pools:
            if p.blackbox:
                self.emit(r"\node[bpmn black box pool, minimum width=%s, "
                          r"minimum height=%s] at %s {%s};"
                          % (self.L(p.w), self.L(p.h),
                             self.P(p.x + p.w / 2, p.y + p.h / 2), tex(p.name)))
            else:
                self.emit(r"\begin{scope}\bpmnset{pool band width=%s}" % self.L(p.band))
                self.emit(r"\bpmnpoolbox{%s}{%s}{%s}\end{scope}"
                          % (self.P(p.x, p.y + p.h), self.P(p.x + p.w, p.y), tex(p.name)))
        for l in d.lanes:
            self.emit(r"\begin{scope}\bpmnset{pool band width=%s}" % self.L(l.band))
            self.emit(r"\bpmnlanebox{%s}{%s}{%s}\end{scope}"
                      % (self.P(l.x, l.y + l.h), self.P(l.x + l.w, l.y), tex(l.name)))
        # drawing order: groups and expanded subprocesses first (they stay
        # behind), boundary events last; sorted() is stable
        def layer(s):
            if s.style == "bpmn group" or s.expanded:
                return 0
            return 2 if s.attached else 1
        for s in sorted(d.shapes, key=layer):
            self.shape(s, tw, th)
        for e in d.edges:
            self.edge(e)
        self.emit(r"\end{tikzpicture}")
        return "\n".join(self.out)

    def shape(self, s, tw, th):
        """Writes one element; tw and th are the standard activity sizes."""
        cx, cy = s.x + s.w / 2, s.y + s.h / 2      # centre of the box
        nid = self.node_id(s.id)
        text = tex(s.name)
        if s.style == "bpmn group" or s.expanded:
            # open box: size from the file and name at the top
            if s.style == "bpmn group":
                style = "bpmn group"
            elif "event" in s.style:
                style = "bpmn expanded event subprocess"
            elif "transaction" in s.style:
                style = "bpmn expanded transaction"
            else:
                style = "bpmn expanded subprocess"
            o = [style, "minimum width=%s" % self.L(s.w),
                 "minimum height=%s" % self.L(s.h), "inner sep=0pt"]
            if text:
                o.append("bpmn title={%s}" % text)
            self.emit(r"\node[%s] (%s) at %s {};" % (", ".join(o), nid, self.P(cx, cy)))
            return
        if s.style == "bpmn text annotation":
            # annotation: anchored at the top left corner, with line breaking
            self.emit(r"\node[bpmn text annotation, anchor=north west, text width=%s, "
                      r"minimum height=%s] (%s) at %s {%s};"
                      % (self.L(max(s.w - 10, 20)), self.L(s.h), nid,
                         self.P(s.x, s.y), text))
            return
        opts = [s.style]
        if s.trigger is not None:
            opts.append("bpmn trigger=%s" % s.trigger)
        if s.markers:
            opts.append("bpmn markers={%s}" % ",".join(s.markers))
        if is_activity(s):
            # activity: text inside; own size only if it differs from the standard
            if abs(s.w - tw) > 1 or abs(s.h - th) > 1:
                opts.append("minimum width=%s, minimum height=%s, text width=%s"
                            % (self.L(s.w), self.L(s.h), self.L(s.w - 16)))
                self.d.warnings.append("activity with a non-standard size: %s"
                                       % s.name)
            self.emit(r"\node[%s] (%s) at %s {%s};"
                      % (", ".join(opts), nid, self.P(cx, cy), text))
            return
        # event, gateway or data: empty symbol and separate label, at the
        # position stored in the file or, if none, just below the symbol
        self.emit(r"\node[%s] (%s) at %s {};" % (", ".join(opts), nid, self.P(cx, cy)))
        if text:
            if s.label and s.label[2] > 0:
                lx, ly, lw, lh = s.label
                self.emit(r"\node[bpmn label, text width=%s] at %s {%s};"
                          % (self.L(lw + 6), self.P(lx + lw / 2, ly + lh / 2), text))
            else:
                self.emit(r"\node[bpmn label, below=1pt of %s, text width=2.4cm] {%s};"
                          % (nid, text))

    def edge(self, e):
        """Writes one connector: the points of the file joined by segments."""
        if len(e.points) < 2:
            self.d.warnings.append("connector without coordinates: %s" % e.id)
            return
        style = EDGE_STYLES.get(e.kind, "bpmn sequence flow")
        if e.default:
            style = "bpmn default flow"
        elif e.conditional:
            style = "bpmn conditional flow"
        path = " -- ".join(self.P(x, y) for x, y in e.points)
        self.emit(r"\draw[%s] %s;" % (style, path))
        if e.name.strip():
            # label: in the stored box or, without it, above the first segment
            if e.label and e.label[2] > 0:
                lx, ly, lw, lh = e.label
                pos = self.P(lx + lw / 2, ly + lh / 2)
            else:
                (x1, y1), (x2, y2) = e.points[0], e.points[1]
                pos = self.P((x1 + x2) / 2, (y1 + y2) / 2 - 8)
            self.emit(r"\node[bpmn label] at %s {%s};" % (pos, tex(e.name)))

# complete document for the --standalone option
STANDALONE = r"""\documentclass[border=5mm]{standalone}
\usepackage[T1]{fontenc}
\usepackage[utf8]{inputenc}
\usepackage{modeltex-bpmn}
\begin{document}
""" + "%s" + r"""
\end{document}
"""

def main(argv=None):
    """Command line: python bpmn2tikz.py input [options]."""
    ap = argparse.ArgumentParser(
        description="Converts BPMN 2.0 (.bpmn), Bizagi (.bpm) or XPDL into TikZ/modeltexbpmn.")
    ap.add_argument("input")
    ap.add_argument("-o", "--output", help="output file (default: input with .tex)")
    ap.add_argument("--standalone", action="store_true",
                    help="writes a complete document (standalone class)")
    ap.add_argument("--scale", type=float, default=0.025,
                    help="cm per pixel (default 0.025)")
    ap.add_argument("--font", default="footnotesize",
                    help="activity font (default footnotesize)")
    ap.add_argument("--colors", action="store_true", help="turns on the modeltexbpmn default colours")
    ap.add_argument("--version", action="version", version="bpmn2tikz " + VERSION)
    a = ap.parse_args(argv)
    pics = []
    for d in load(a.input):
        pics.append(Writer(d, a.scale, a.font, a.colors).write())
        for w in d.warnings:
            sys.stderr.write("bpmn2tikz: warning: %s\n" % w)
    body = "\n\n".join(pics)
    if a.standalone:
        body = STANDALONE % body
    out = a.output or os.path.splitext(a.input)[0] + ".tex"
    with open(out, "w", encoding="utf-8") as f:
        f.write(body + "\n")
    sys.stderr.write("bpmn2tikz: %d diagram(s) written to %s\n" % (len(pics), out))

if __name__ == "__main__":
    main()
