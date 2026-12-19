%%
%% This is file `bpmnx.lua',
%% generated with the docstrip utility.
%%
%% The original source files were:
%%
%% bpmnx.dtx  (with options: `lua')
%% 
%% IMPORTANT NOTICE:
%% 
%% For the copyright see the source file.
%% 
%% Any modified versions of this file must be renamed
%% with new filenames distinct from bpmnx.lua.
%% 
%% For distribution of the original source see the terms
%% for copying and modification in the file bpmnx.dtx.
%% 
%% This generated file may be distributed as long as the
%% original source files, as listed above, are part of the
%% same distribution. (The sources need not necessarily be
%% in the same archive or directory.)
-- bpmnx.lua -- BPMN model reader for the bpmnx package
--
-- Reads BPMN 2.0 XML (.bpmn: bpmn.io, Camunda, Signavio), Bizagi Modeler
-- (.bpm) and XPDL 2.2 (.xpdl) and writes TikZ code that uses the bpmnx styles.
--
-- Two ways of use:
--   * inside LuaLaTeX, called by the package command \includebpmn;
--   * on the command line, with the texlua that comes with TeX:
--       texlua bpmnx.lua input.bpmn [-o output.tex] [--standalone]
--              [--scale 0.025] [--font footnotesize] [--colors] [--cache]
--
-- Uses only what is built into LuaTeX (Lua 5.3, zlib and md5). XML and zip
-- are read by code of its own. The output equals that of bpmn2tikz.py.
-- License: LPPL 1.3c. Author: Geraldo Xexeo (LUDES, PESC/COPPE/UFRJ).

local bpmnx = { version = "1.0.2" }

-- local shortcuts: in Lua, locals are faster than globals
local floor, format = math.floor, string.format
local insert, concat = table.insert, table.concat

-- Are we inside a document? texlua also has the 'tex' table, but without
-- 'tex.print', which only exists while a document is being typeset.
local in_tex = (tex ~= nil and texio ~= nil and tex.print ~= nil)

-- Warning: in LaTeX, goes to the terminal and the log with the prefix that
-- Overleaf and latexmk recognise; on the command line, goes to stderr.
local function warn(msg)
  if in_tex then
    texio.write_nl("term and log", "Package bpmnx Warning: " .. msg)
    texio.write_nl("term and log", "")
  else
    io.stderr:write("bpmnx: warning: " .. msg .. "\n")
  end
end

-- Error: in LaTeX, only logs it (the package decides what to do when the
-- cache file does not appear); on the command line, stops the program.
local function fail(msg)
  if in_tex then
    texio.write_nl("term and log", "Package bpmnx Error: " .. msg)
    texio.write_nl("term and log", "")
    return nil
  end
  io.stderr:write("bpmnx: error: " .. msg .. "\n")
  os.exit(1)
end

-- utf8.char exists in Lua 5.3; the fallback only covers ASCII
local utf8char = utf8 and utf8.char or function(c) return string.char(c % 256) end

-- the five predefined XML entities
local entities = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }

-- Replaces &amp; &lt; ... and the numeric references &#233; and &#xE9; by
-- the corresponding characters, in UTF-8.
local function unescape(s)
  return (s:gsub("&(#?[xX]?)(%w+);", function(kind, v)
    if kind == "" then return entities[v] or ("&" .. v .. ";") end
    local n = (kind == "#") and tonumber(v) or tonumber(v, 16)
    return n and utf8char(n) or ""
  end))
end

-- "bpmn:task" -> "task": the reader only compares local names
local function localname(name)
  return name:match(":([^:]+)$") or name
end

-- Parses the XML text and returns the root element. Each element is a table
--   { tag = local name, attr = {attributes}, kids = {children}, text = text }
-- Reading jumps from '<' to '<' and keeps a stack of open elements.
local function parse_xml(s)
  s = s:gsub("^\239\187\191", "")              -- drops the UTF-8 byte order mark
  local root = { tag = "#document", attr = {}, kids = {}, text = "" }
  local stack, top = { root }, root             -- top = current open element
  local pos, len = 1, #s
  while pos <= len do
    local lt = s:find("<", pos, true)
    if not lt then break end
    -- text between tags belongs to the open element
    if lt > pos then top.text = top.text .. unescape(s:sub(pos, lt - 1)) end
    local c = s:sub(lt + 1, lt + 1)
    if s:sub(lt, lt + 3) == "<!--" then                     -- comment
      pos = (s:find("-->", lt + 4, true) or len) + 3
    elseif s:sub(lt, lt + 8) == "<![CDATA[" then            -- literal text
      local e = s:find("]]>", lt + 9, true) or len
      top.text = top.text .. s:sub(lt + 9, e - 1)
      pos = e + 3
    elseif c == "?" then                                    -- <?xml ...?>
      pos = (s:find("?>", lt + 2, true) or len) + 2
    elseif c == "!" then                                    -- <!DOCTYPE ...>
      pos = (s:find(">", lt + 2, true) or len) + 1
    elseif c == "/" then                                    -- </closing>
      local gt = s:find(">", lt + 2, true) or len
      if #stack > 1 then
        table.remove(stack); top = stack[#stack]
      end
      pos = gt + 1
    else                                                    -- <opening ...>
      local name, p = s:match("^([%w_:%.%-]+)()", lt + 1)
      if not name then return nil, "malformed XML near position " .. lt end
      local el = { tag = localname(name), attr = {}, kids = {}, text = "",
                   parent = top }
      local closed = false                      -- <empty/> closes at once
      while true do                             -- reads the attributes
        local _, q = s:match("^(%s*)()", p)
        p = q
        local ch = s:sub(p, p)
        if ch == ">" then p = p + 1; break end
        if s:sub(p, p + 1) == "/>" then p = p + 2; closed = true; break end
        local an, quote, ap = s:match("^([%w_:%.%-]+)%s*=%s*([\"'])()", p)
        if not an then
          return nil, "malformed attribute near position " .. p
        end
        local ae = s:find(quote, ap, true)      -- closing quote
        local key = an:match("^xmlns") and an or localname(an)
        el.attr[key] = unescape(s:sub(ap, ae - 1))
        p = ae + 1
      end
      insert(top.kids, el)
      if not closed then insert(stack, el); top = el end
      pos = p
    end
  end
  return root.kids[1]
end

-- Queries on the tree, equivalent to those of Python's ElementTree.

-- el and all its descendants, in preorder (like Element.iter())
local function iter(el, out)
  out = out or {}
  insert(out, el)
  for _, k in ipairs(el.kids) do iter(k, out) end
  return out
end

-- all descendants (and el itself) with the given tag
local function find_all(el, tag)
  local r = {}
  for _, e in ipairs(iter(el)) do if e.tag == tag then insert(r, e) end end
  return r
end

-- the first direct child with the given tag (like Element.find(tag))
local function child(el, tag)
  if not el then return nil end
  for _, k in ipairs(el.kids) do if k.tag == tag then return k end end
  return nil
end

-- all direct children with the given tag (like Element.findall(tag))
local function children(el, tag)
  local r = {}
  for _, k in ipairs(el.kids) do if k.tag == tag then insert(r, k) end end
  return r
end

-- Reads a zip archive held in a string and returns
--   files = { [name] = content },  order = { names in archive order }
-- Uses the central directory (at the end of the archive) to find each entry
-- and LuaTeX's zlib to inflate. Does not use the 'zip' library, which not
-- every LuaTeX version provides.
local function unzip(data)
  -- 1. the end record ("PK\5\6") lies in the last 22 to 65557 bytes
  local eocd
  for i = #data - 21, math.max(1, #data - 65557), -1 do
    if data:sub(i, i + 3) == "PK\5\6" then eocd = i; break end
  end
  if not eocd then return nil, "zip without central directory" end
  local count = string.unpack("<I2", data, eocd + 10)   -- number of entries
  local cdofs = string.unpack("<I4", data, eocd + 16)   -- start of the directory
  -- 2. each central directory entry ("PK\1\2") points to a local
  --    header, followed by the compressed data
  local files, order = {}, {}
  local p = cdofs + 1                                   -- Lua counts from 1
  for _ = 1, count do
    if data:sub(p, p + 3) ~= "PK\1\2" then break end
    local method = string.unpack("<I2", data, p + 10)   -- 0 stored, 8 deflate
    local csize, _, nlen, xlen, clen = string.unpack("<I4I4I2I2I2", data, p + 20)
    local lofs = string.unpack("<I4", data, p + 42)     -- local header
    local name = data:sub(p + 46, p + 45 + nlen)
    -- the local header has 30 bytes, the name and its own extra field
    local lp = lofs + 1
    local lnlen, lxlen = string.unpack("<I2I2", data, lp + 26)
    local first = lp + 30 + lnlen + lxlen
    local raw = data:sub(first, first + csize - 1)
    local content
    if method == 0 then content = raw
    elseif method == 8 then content = zlib.decompress(raw, -15)   -- raw deflate
    end
    files[name] = content
    insert(order, name)
    p = p + 46 + nlen + xlen + clen                     -- next entry
  end
  return files, order
end

-- Intermediate model, the same for all input formats.
-- Coordinates in pixels of the source file, with the y axis pointing down.

-- element with a box: activity, event, gateway, data or artifact
local function Shape(id, kind, name, x, y, w, h)
  return { id = id, kind = kind, name = name or "",
           x = x or 0, y = y or 0, w = w or 0, h = h or 0,
           style = "",          -- bpmnx style, e.g. "bpmn user task"
           trigger = nil,       -- event trigger: "message", "timer" ...
           markers = {},        -- bottom markers: "loop", "adhoc" ...
           label = nil,         -- label box {x, y, w, h}, if any
           expanded = false,    -- subprocess drawn expanded
           attached = nil }     -- boundary event: id of the activity
end

-- connector: sequence flow, message flow or association
local function Edge(id, kind, src, tgt, name, points)
  return { id = id, kind = kind, src = src, tgt = tgt, name = name or "",
           points = points or {},     -- points {x, y} of the path
           label = nil, default = false, conditional = false }
end

-- pool or lane; band is the width of the name band
local function Container(id, kind, name, x, y, w, h, band, blackbox)
  return { id = id, kind = kind, name = name or "", x = x, y = y, w = w, h = h,
           band = band or 30.0, blackbox = blackbox or false }
end

-- a diagram (one page of the model)
local function Diagram()
  return { shapes = {}, edges = {}, pools = {}, lanes = {}, warnings = {} }
end

-- number of an attribute; missing attributes are 'default' (or 0)
local function num(v, default)
  return tonumber(v) or default or 0
end

-- Translation of BPMN 2.0 element names into bpmnx styles.
local TASKS = {
  task = "bpmn task", userTask = "bpmn user task",
  manualTask = "bpmn manual task", serviceTask = "bpmn service task",
  scriptTask = "bpmn script task", sendTask = "bpmn send task",
  receiveTask = "bpmn receive task",
  businessRuleTask = "bpmn business rule task",
  callActivity = "bpmn call activity", subProcess = "bpmn subprocess",
  transaction = "bpmn transaction", adHocSubProcess = "bpmn subprocess" }
local GATEWAYS = {
  exclusiveGateway = "bpmn exclusive gateway",
  inclusiveGateway = "bpmn inclusive gateway",
  parallelGateway = "bpmn parallel gateway",
  complexGateway = "bpmn complex gateway",
  eventBasedGateway = "bpmn event-based gateway" }
-- event definition (child of the event element) -> trigger
local EVENTDEFS = {
  messageEventDefinition = "message", timerEventDefinition = "timer",
  conditionalEventDefinition = "conditional",
  signalEventDefinition = "signal", errorEventDefinition = "error",
  escalationEventDefinition = "escalation",
  compensateEventDefinition = "compensation",
  cancelEventDefinition = "cancel", linkEventDefinition = "link",
  terminateEventDefinition = "terminate" }

-- <dc:Bounds> box of a shape or label: {x, y, width, height}
local function bounds(el)
  local b = child(el, "Bounds")
  if not b then return nil end
  return { num(b.attr.x), num(b.attr.y), num(b.attr.width), num(b.attr.height) }
end

-- Converts the <definitions> root into a Diagram. The graphical part (BPMNDI)
-- says where each thing is; the semantic part says what it is. They are linked
-- by the bpmnElement attribute, which holds the id of the semantic element.
local function read_bpmn(root)
  local d = Diagram()
  local all = iter(root)
  -- index id -> semantic element
  local semantic = {}
  for _, el in ipairs(all) do
    if el.attr.id and el.attr.id ~= "" then semantic[el.attr.id] = el end
  end
  -- participants without processRef are collapsed ("black box") pools
  local blackboxes = {}
  for _, part in ipairs(all) do
    if part.tag == "participant" and not part.attr.processRef then
      blackboxes[part.attr.id or ""] = true
    end
  end
  for _, shp in ipairs(all) do
    if shp.tag == "BPMNShape" then
      local ref = shp.attr.bpmnElement
      local el = ref and semantic[ref]
      local bb = bounds(shp)
      if el and bb then
        local kind, name = el.tag, el.attr.name or ""
        local lab = child(shp, "BPMNLabel")
        local lb = lab and bounds(lab) or nil
        if kind == "participant" then
          insert(d.pools, Container(ref, "pool", name, bb[1], bb[2], bb[3], bb[4],
                                    nil, blackboxes[ref] or false))
        elseif kind == "lane" then
          insert(d.lanes, Container(ref, "lane", name, bb[1], bb[2], bb[3], bb[4]))
        else
          local s = Shape(ref, kind, name, bb[1], bb[2], bb[3], bb[4])
          s.label = lb
          local ok = true                       -- false: element skipped
          if TASKS[kind] then
            s.style = TASKS[kind]
            if kind == "subProcess" or kind == "transaction"
               or kind == "adHocSubProcess" then
              s.expanded = shp.attr.isExpanded == "true"
              if el.attr.triggeredByEvent == "true" then
                s.style = "bpmn event subprocess"
              end
              if kind == "adHocSubProcess" then insert(s.markers, "adhoc") end
            end
            -- markers: loop, multi-instance and compensation
            if child(el, "standardLoopCharacteristics") then
              insert(s.markers, "loop")
            end
            local mi = child(el, "multiInstanceLoopCharacteristics")
            if mi then
              insert(s.markers, mi.attr.isSequential == "true"
                                and "misequential" or "miparallel")
            end
            if el.attr.isForCompensation == "true" then
              insert(s.markers, "compensationmarker")
            end
          elseif GATEWAYS[kind] then
            s.style = GATEWAYS[kind]
            -- the X of the exclusive gateway is optional in the notation
            if kind == "exclusiveGateway" and shp.attr.isMarkerVisible ~= "true" then
              s.style = "bpmn exclusive gateway unmarked"
            end
            -- event-based gateway that starts the process
            if kind == "eventBasedGateway" and el.attr.instantiate == "true" then
              s.style = (el.attr.eventGatewayType == "Parallel")
                        and "bpmn parallel event-based gateway"
                        or "bpmn exclusive event-based gateway"
            end
          elseif kind:match("Event$") then
            -- trigger: no definition = none; several = multiple
            local defs = {}
            for _, c in ipairs(el.kids) do
              if EVENTDEFS[c.tag] then insert(defs, EVENTDEFS[c.tag]) end
            end
            if #defs == 0 then s.trigger = "none"
            elseif #defs == 1 then s.trigger = defs[1]
            elseif el.attr.parallelMultiple == "true" then
              s.trigger = "parallel multiple"
            else
              s.trigger = "multiple"
            end
            -- position: start, end, throw, boundary or catch
            if kind == "startEvent" then
              s.style = ((el.attr.isInterrupting or "true") == "true")
                        and "bpmn start event" or "bpmn start event non-interrupting"
            elseif kind == "endEvent" then
              s.style = "bpmn end event"
            elseif kind == "intermediateThrowEvent" then
              s.style = "bpmn intermediate throw event"
            elseif kind == "boundaryEvent" then
              s.attached = el.attr.attachedToRef
              s.style = ((el.attr.cancelActivity or "true") == "true")
                        and "bpmn boundary event"
                        or "bpmn boundary event non-interrupting"
            else
              s.style = "bpmn intermediate catch event"
            end
          elseif kind == "dataObjectReference" or kind == "dataObject" then
            s.style = "bpmn data object"
            -- the collection is marked on the data object, not on the reference
            local obj = el.attr.dataObjectRef and semantic[el.attr.dataObjectRef]
            if obj and obj.attr.isCollection == "true" then
              insert(s.markers, "collection")
            end
          elseif kind == "dataInput" then s.style = "bpmn data input"
          elseif kind == "dataOutput" then s.style = "bpmn data output"
          elseif kind == "dataStoreReference" then s.style = "bpmn data store"
          elseif kind == "textAnnotation" then
            local t = child(el, "text")         -- the text is a child element
            s.name = t and t.text or ""
            s.style = "bpmn text annotation"
          elseif kind == "group" then
            s.style = "bpmn group"
            -- the group name is in a categoryValue, linked by id
            local cat = el.attr.categoryValueRef and semantic[el.attr.categoryValueRef]
            if cat then s.name = cat.attr.value or "" end
          else
            insert(d.warnings, format("unsupported element: %s (%s)", kind, ref))
            ok = false
          end
          if ok then insert(d.shapes, s) end
        end
      end
    end
  end
  -- Connectors: <BPMNEdge> with the <di:waypoint> points.
  for _, edg in ipairs(all) do
    if edg.tag == "BPMNEdge" then
      local ref = edg.attr.bpmnElement
      local el = ref and semantic[ref]
      if el then
        local kind = el.tag
        local pts = {}
        for _, w in ipairs(children(edg, "waypoint")) do
          insert(pts, { num(w.attr.x), num(w.attr.y) })
        end
        local src, tgt = el.attr.sourceRef, el.attr.targetRef
        -- in data associations, source and target are child elements
        if kind == "dataInputAssociation" or kind == "dataOutputAssociation" then
          local sr, tr = child(el, "sourceRef"), child(el, "targetRef")
          src = sr and sr.text or nil
          tgt = tr and tr.text or nil
        end
        local e = Edge(ref, kind, src, tgt, el.attr.name or "", pts)
        local lab = child(edg, "BPMNLabel")
        e.label = lab and bounds(lab) or nil
        if kind == "sequenceFlow" then
          -- default: the source points to this flow in its 'default' attribute;
          -- conditional (diamond): has a condition and leaves an activity
          local srcel = src and semantic[src]
          e.default = (srcel ~= nil and srcel.attr.default == ref)
          e.conditional = child(el, "conditionExpression") ~= nil
                          and srcel ~= nil and TASKS[srcel.tag] ~= nil
        end
        local dir = el.attr.associationDirection
        if kind == "association" and (dir == "One" or dir == "Both") then
          e.kind = (dir == "One") and "directedAssociation" or "bidiAssociation"
        end
        insert(d.edges, e)
      end
    end
  end
  return d
end

-- Translation of XPDL 2.2 (Bizagi) names into bpmnx styles.
local XPDL_TASKS = {
  TaskUser = "bpmn user task", TaskManual = "bpmn manual task",
  TaskService = "bpmn service task", TaskScript = "bpmn script task",
  TaskSend = "bpmn send task", TaskReceive = "bpmn receive task",
  TaskBusinessRule = "bpmn business rule task" }
local XPDL_TRIG = {
  None = "none", Message = "message", Timer = "timer",
  Conditional = "conditional", Signal = "signal", Error = "error",
  Escalation = "escalation", Compensation = "compensation",
  Cancel = "cancel", Link = "link", Terminate = "terminate",
  Multiple = "multiple", ParallelMultiple = "parallel multiple" }
local XPDL_GW = {
  Exclusive = "bpmn exclusive gateway", XOR = "bpmn exclusive gateway",
  Inclusive = "bpmn inclusive gateway", OR = "bpmn inclusive gateway",
  Parallel = "bpmn parallel gateway", AND = "bpmn parallel gateway",
  Complex = "bpmn complex gateway", EventBased = "bpmn event-based gateway" }

-- Geometry of a node: {x, y, w, h, text box}. Reads only the direct child
-- NodeGraphicsInfos; searching the whole subtree would pick up, in a pool,
-- the geometry of its lanes.
local function ngi(el)
  local infos = child(el, "NodeGraphicsInfos")
  if not infos then return nil end
  for _, g in ipairs(infos.kids) do
    local c = child(g, "Coordinates")
    if c then
      local x, y = num(c.attr.XCoordinate), num(c.attr.YCoordinate)
      local w, h = num(g.attr.Width), num(g.attr.Height)
      local lab
      if g.attr.TextX and g.attr.TextWidth then
        lab = { num(g.attr.TextX), num(g.attr.TextY, y), num(g.attr.TextWidth),
                num(g.attr.TextHeight, 20) }
      end
      return { x, y, w, h, lab }
    end
  end
  return nil
end

-- Geometry of a connector: list of points and text box.
local function cgi(el)
  local infos = child(el, "ConnectorGraphicsInfos")
  if infos then
    for _, g in ipairs(infos.kids) do
      local pts = {}
      for _, c in ipairs(g.kids) do
        if c.tag == "Coordinates" then
          insert(pts, { num(c.attr.XCoordinate), num(c.attr.YCoordinate) })
        end
      end
      local lab
      if g.attr.TextX then
        lab = { num(g.attr.TextX), num(g.attr.TextY), num(g.attr.TextWidth, 90),
                num(g.attr.TextHeight, 20) }
      end
      return pts, lab
    end
  end
  return {}, nil
end

local function read_xpdl(root)
  local d = Diagram()
  -- Pools and lanes. In Bizagi, lane coordinates are relative to the pool;
  -- the pool name band is half the indentation of the lanes.
  for _, pool in ipairs(find_all(root, "Pool")) do
    local g = ngi(pool)
    -- the invisible "pool" of the main process has width 0
    if g and pool.attr.BoundaryVisible ~= "false" and g[3] ~= 0 then
      local px, py, pw, ph = g[1], g[2], g[3], g[4]
      local lanebox = {}
      for _, l in ipairs(find_all(pool, "Lane")) do
        local lg = ngi(l)
        if lg then insert(lanebox, { l, lg }) end
      end
      local band = 30.0
      if #lanebox > 0 then
        local off = math.huge                   -- smallest lane indentation
        for _, lb in ipairs(lanebox) do off = math.min(off, lb[2][1]) end
        band = (off > 0) and off / 2.0 or 25.0
      end
      insert(d.pools, Container(pool.attr.Id, "pool", pool.attr.Name,
                                px, py, pw, ph, band))
      -- a single unnamed lane is just the pool body: not drawn
      if #lanebox > 1 or (#lanebox == 1 and (lanebox[1][1].attr.Name or "") ~= "") then
        for _, lb in ipairs(lanebox) do
          local l, lg = lb[1], lb[2]
          insert(d.lanes, Container(l.attr.Id, "lane", l.attr.Name,
                                    px + lg[1] - band, py + lg[2],
                                    lg[3] + band, lg[4], band))
        end
      end
    end
  end
  -- Activities. In XPDL, events and gateways are also <Activity>: the kind
  -- is given by the child <Event>, <Route> or <Implementation>.
  for _, act in ipairs(find_all(root, "Activity")) do
    local g = ngi(act)
    if g then
      local x, y, w, h, lab = g[1], g[2], g[3], g[4], g[5]
      local s = Shape(act.attr.Id, "activity", act.attr.Name or "", x, y, w, h)
      local ev = child(act, "Event")
      local route = child(act, "Route")
      local impl = child(act, "Implementation")
      -- Bizagi stores a text box equal to the element box when the label was
      -- not moved; then the label goes under the symbol
      local function own_label()
        if lab and not (lab[1] == x and lab[2] == y) then return lab end
        return nil
      end
      if ev then
        local e = ev.kids[1]                    -- StartEvent, EndEvent ...
        local k = e.tag
        s.trigger = XPDL_TRIG[e.attr.Trigger or e.attr.Result or "None"] or "none"
        if k == "StartEvent" then s.style = "bpmn start event"
        elseif k == "EndEvent" then s.style = "bpmn end event"
        elseif e.attr.IsAttached == "true" then
          s.attached = e.attr.Target
          s.style = "bpmn boundary event"
          if e.attr.Interrupting == "false" or e.attr.CancelActivity == "false" then
            s.style = "bpmn boundary event non-interrupting"
          end
        else
          -- intermediate: it is a throw event if some descendant says THROW
          local throw = false
          for _, c in ipairs(iter(e)) do
            if c.attr.CatchThrow == "THROW" then throw = true end
          end
          s.style = throw and "bpmn intermediate throw event"
                          or "bpmn intermediate catch event"
        end
        s.label = own_label()
      elseif route then
        s.style = XPDL_GW[route.attr.GatewayType or "Exclusive"]
                  or "bpmn exclusive gateway"
        if route.attr.GatewayType == nil and route.attr.MarkerVisible == "false" then
          s.style = "bpmn exclusive gateway unmarked"
        end
        s.label = own_label()
      else
        s.style = "bpmn task"
        if impl then
          local task = child(impl, "Task")      -- <Task><TaskUser/></Task>
          if task and #task.kids > 0 then
            s.style = XPDL_TASKS[task.kids[1].tag] or "bpmn task"
          end
          if child(impl, "SubFlow") or child(impl, "Reference") then
            s.style = "bpmn subprocess"
          end
        end
        if child(act, "BlockActivity") then s.style = "bpmn subprocess" end
        local loop = child(act, "Loop")
        if loop and loop.attr.LoopType == "Standard" then insert(s.markers, "loop") end
        if loop and loop.attr.LoopType == "MultiInstance" then
          local mi = child(loop, "LoopMultiInstance")
          local seq = mi and mi.attr.MI_Ordering == "Sequential"
          insert(s.markers, seq and "misequential" or "miparallel")
        end
      end
      insert(d.shapes, s)
    end
  end
  -- Data objects and data stores (those at (0,0) were not drawn in the
  -- diagram) and artifacts (annotations and groups).
  for _, pair in ipairs({ { "DataObject", "bpmn data object" },
                          { "DataStoreReference", "bpmn data store" } }) do
    for _, o in ipairs(find_all(root, pair[1])) do
      local g = ngi(o)
      if g and not (g[1] == 0 and g[2] == 0) then
        local s = Shape(o.attr.Id, pair[1], o.attr.Name or "", g[1], g[2], g[3], g[4])
        s.style = pair[2]
        insert(d.shapes, s)
      end
    end
  end
  local ART = { Annotation = "bpmn text annotation", Group = "bpmn group",
                DataObject = "bpmn data object" }
  for _, a in ipairs(find_all(root, "Artifact")) do
    local g = ngi(a)
    if g then
      local t = a.attr.ArtifactType or ""
      local text = a.attr.TextAnnotation
      if not text or text == "" then text = a.attr.Name or "" end
      local s = Shape(a.attr.Id, t, text, g[1], g[2], g[3], g[4])
      s.style = ART[t] or "bpmn text annotation"
      insert(d.shapes, s)
    end
  end
  -- Transitions (sequence flows), message flows and associations.
  for _, t in ipairs(find_all(root, "Transition")) do
    local pts, lab = cgi(t)
    local e = Edge(t.attr.Id, "sequenceFlow", t.attr.From, t.attr.To,
                   t.attr.Name or "", pts)
    e.label = lab
    -- default flow: condition of type OTHERWISE (or DEFAULTEXCEPTION)
    local cond = child(t, "Condition")
    e.default = cond ~= nil and (cond.attr.Type == "OTHERWISE"
                                 or cond.attr.Type == "DEFAULTEXCEPTION")
    insert(d.edges, e)
  end
  for _, m in ipairs(find_all(root, "MessageFlow")) do
    local pts, lab = cgi(m)
    local e = Edge(m.attr.Id, "messageFlow", m.attr.Source, m.attr.Target,
                   m.attr.Name or "", pts)
    e.label = lab
    insert(d.edges, e)
  end
  for _, a in ipairs(find_all(root, "Association")) do
    local pts = cgi(a)
    local dir = a.attr.AssociationDirection
    local kind = (dir == "To" or dir == "From") and "directedAssociation" or "association"
    insert(d.edges, Edge(a.attr.Id, kind, a.attr.Source, a.attr.Target, "", pts))
  end
  return d
end

-- Detects the format from the content and returns the list of diagrams.
--   * starts with "PK": Bizagi zip; each .diag is another zip, holding the
--     Diagram.xml of one page;
--   * root <definitions>: BPMN 2.0;  root <Package>: plain XPDL.
local function load_data(data)
  if data:sub(1, 2) == "PK" then
    local files, order = unzip(data)
    if not files then return nil, order end     -- order carries the message
    local result = {}
    for _, n in ipairs(order) do
      if n:match("%.diag$") and files[n] then
        local inner = unzip(files[n])
        local xml = inner and inner["Diagram.xml"]
        if xml then
          local root, err = parse_xml(xml)
          if not root then return nil, err end
          insert(result, read_xpdl(root))
        end
      end
    end
    return result
  end
  local root, err = parse_xml(data)
  if not root then return nil, err end
  if root.tag == "definitions" then return { read_bpmn(root) } end
  if root.tag == "Package" then return { read_xpdl(root) } end
  return nil, "unrecognised format: " .. root.tag
end

-- LaTeX special characters and their replacements.
local SPECIAL = {
  ["\\"] = "\\textbackslash{}", ["&"] = "\\&", ["%"] = "\\%", ["$"] = "\\$",
  ["#"] = "\\#", ["_"] = "\\_", ["{"] = "\\{", ["}"] = "\\}",
  ["~"] = "\\textasciitilde{}", ["^"] = "\\textasciicircum{}" }

-- Model text -> LaTeX text: protects specials, turns line breaks into \\
-- and collapses repeated spaces.
local function texify(s)
  s = (s or ""):gsub("\194\160", " ")           -- no-break space
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  s = s:gsub("[\\&%%$#_{}~^]", SPECIAL)
  s = s:gsub("%s*\n%s*", "\\\\ ")
  s = s:gsub("%s+", " ")
  return s
end

-- Python's round(): ties (x.5) go to the even neighbour
local function pyround(v)
  local r = floor(v + 0.5)
  if v + 0.5 == r and r % 2 == 1 then r = r - 1 end
  return r
end

-- Mode (most frequent value) of a list, rounded; ties go to the value seen
-- first, as in Python's Counter.most_common.
local function mode(values, default)
  local count, first, best, bestn = {}, {}, nil, 0
  for _, v in ipairs(values) do
    if v > 0 then
      local r = pyround(v)
      if not count[r] then count[r] = 0; insert(first, r) end
      count[r] = count[r] + 1
    end
  end
  for _, r in ipairs(first) do
    if count[r] > bestn then best, bestn = r, count[r] end
  end
  return best or default
end

local function endswith(s, suf) return s:sub(-#suf) == suf end

-- is it an activity? (tasks of all types and subprocesses)
local ACTIVITY_STYLES = { ["bpmn subprocess"] = true, ["bpmn call activity"] = true,
  ["bpmn transaction"] = true, ["bpmn event subprocess"] = true }
local function is_activity(s) return endswith(s.style, "task") or ACTIVITY_STYLES[s.style] end

-- connector kind -> style
local EDGE_STYLES = {
  sequenceFlow = "bpmn sequence flow", messageFlow = "bpmn message flow",
  association = "bpmn association", directedAssociation = "bpmn directed association",
  bidiAssociation = "bpmn bidirectional association",
  dataInputAssociation = "bpmn data association",
  dataOutputAssociation = "bpmn data association" }

-- Writes one diagram as a tikzpicture. k = centimetres per pixel.
local function write_diagram(d, k, font, colors)
  local out = {}
  local function emit(line) insert(out, line or "") end
  -- conversions: pixels -> cm, with the y axis flipped
  local function X(x) return format("%.3f", x * k) end
  local function Y(y) return format("%.3f", -y * k) end
  local function P(x, y) return "(" .. X(x) .. "," .. Y(y) .. ")" end
  local function L(v) return format("%.2fcm", v * k) end
  -- TikZ node name: "n" + only the letters and digits of the id
  local function node_id(id) return "n" .. (id or "x"):gsub("[^A-Za-z0-9]", "") end

  -- standard sizes = the most frequent ones in the model; only activities
  -- that really differ get a size of their own
  local tw_list, th_list, ev_list, gw_list = {}, {}, {}, {}
  for _, s in ipairs(d.shapes) do
    if is_activity(s) then insert(tw_list, s.w); insert(th_list, s.h) end
    if s.trigger ~= nil and not s.attached then insert(ev_list, s.w) end
    if s.style:find("gateway", 1, true) then insert(gw_list, s.w) end
  end
  local tw, th = mode(tw_list, 100), mode(th_list, 80)
  local ev, gw = mode(ev_list, 36), mode(gw_list, 50)

  emit("% generated by bpmnx.lua " .. bpmnx.version .. " -- edit freely")
  emit("\\begin{tikzpicture}[font=\\" .. font .. "]")
  -- the bpmnx diamond diagonal is larger than the file box: 0.85
  local opts = { "task width=" .. L(tw), "task height=" .. L(th), "event size=" .. L(ev),
    "gateway size=" .. L(gw * 0.85), "font=\\" .. font, "label font=\\scriptsize",
    "pool band width=" .. L(30) }
  if colors then insert(opts, "colors") end
  emit("\\bpmnset{" .. concat(opts, ", ") .. "}")

  -- pools (black boxes become a node; open ones, \bpmnpoolbox) and lanes
  for _, p in ipairs(d.pools) do
    if p.blackbox then
      emit(format("\\node[bpmn black box pool, minimum width=%s, " ..
                  "minimum height=%s] at %s {%s};",
        L(p.w), L(p.h), P(p.x + p.w / 2, p.y + p.h / 2), texify(p.name)))
    else
      emit("\\begin{scope}\\bpmnset{pool band width=" .. L(p.band) .. "}")
      emit(format("\\bpmnpoolbox{%s}{%s}{%s}\\end{scope}",
        P(p.x, p.y + p.h), P(p.x + p.w, p.y), texify(p.name)))
    end
  end
  for _, l in ipairs(d.lanes) do
    emit("\\begin{scope}\\bpmnset{pool band width=" .. L(l.band) .. "}")
    emit(format("\\bpmnlanebox{%s}{%s}{%s}\\end{scope}",
      P(l.x, l.y + l.h), P(l.x + l.w, l.y), texify(l.name)))
  end

  -- Drawing order: groups and expanded subprocesses first (they stay behind),
  -- boundary events last (they sit on the activity border). The original
  -- index breaks ties, because table.sort is not stable.
  local order = {}
  for i, s in ipairs(d.shapes) do
    local key = (s.style == "bpmn group" or s.expanded) and 0 or (s.attached and 2 or 1)
    insert(order, { key = key, i = i, s = s })
  end
  table.sort(order, function(a, b)
    if a.key ~= b.key then return a.key < b.key end
    return a.i < b.i
  end)

  for _, o in ipairs(order) do
    local s = o.s
    local cx, cy = s.x + s.w / 2, s.y + s.h / 2   -- centre of the box
    local nid = node_id(s.id)
    local text = texify(s.name)
    if s.style == "bpmn group" or s.expanded then
      -- open box: size from the file and name at the top
      local style = "bpmn group"
      if s.style ~= "bpmn group" then
        if s.style:find("event", 1, true) then style = "bpmn expanded event subprocess"
        elseif s.style:find("transaction", 1, true) then style = "bpmn expanded transaction"
        else style = "bpmn expanded subprocess" end
      end
      local o2 = { style, "minimum width=" .. L(s.w), "minimum height=" .. L(s.h),
                   "inner sep=0pt" }
      if text ~= "" then insert(o2, "bpmn title={" .. text .. "}") end
      emit(format("\\node[%s] (%s) at %s {};", concat(o2, ", "), nid, P(cx, cy)))
    elseif s.style == "bpmn text annotation" then
      -- annotation: anchored at the top left corner, with line breaking
      emit(format("\\node[bpmn text annotation, anchor=north west, text width=%s, " ..
                  "minimum height=%s] (%s) at %s {%s};",
        L(math.max(s.w - 10, 20)), L(s.h), nid, P(s.x, s.y), text))
    else
      local nopts = { s.style }
      if s.trigger ~= nil then insert(nopts, "bpmn trigger=" .. s.trigger) end
      if #s.markers > 0 then insert(nopts, "bpmn markers={" .. concat(s.markers, ",") .. "}") end
      if is_activity(s) then
        -- activity: text inside; own size only if it differs from the standard
        if math.abs(s.w - tw) > 1 or math.abs(s.h - th) > 1 then
          insert(nopts, format("minimum width=%s, minimum height=%s, text width=%s",
            L(s.w), L(s.h), L(s.w - 16)))
          insert(d.warnings, "activity with a non-standard size: " .. s.name)
        end
        emit(format("\\node[%s] (%s) at %s {%s};", concat(nopts, ", "), nid, P(cx, cy), text))
      else
        -- event, gateway or data: empty symbol and separate label, at the
        -- position stored in the file or, if none, just below the symbol
        emit(format("\\node[%s] (%s) at %s {};", concat(nopts, ", "), nid, P(cx, cy)))
        if text ~= "" then
          if s.label and s.label[3] > 0 then
            local lx, ly, lw, lh = s.label[1], s.label[2], s.label[3], s.label[4]
            emit(format("\\node[bpmn label, text width=%s] at %s {%s};",
              L(lw + 6), P(lx + lw / 2, ly + lh / 2), text))
          else
            emit(format("\\node[bpmn label, below=1pt of %s, text width=2.4cm] {%s};",
              nid, text))
          end
        end
      end
    end
  end

  -- connectors: the points of the file joined by straight segments
  for _, e in ipairs(d.edges) do
    if #e.points < 2 then
      insert(d.warnings, "connector without coordinates: " .. tostring(e.id))
    else
      local style = EDGE_STYLES[e.kind] or "bpmn sequence flow"
      if e.default then style = "bpmn default flow"
      elseif e.conditional then style = "bpmn conditional flow" end
      local parts = {}
      for _, p in ipairs(e.points) do insert(parts, P(p[1], p[2])) end
      emit(format("\\draw[%s] %s;", style, concat(parts, " -- ")))
      if e.name:match("%S") then
        -- label: in the stored box or, without it, above the first segment
        local pos
        if e.label and e.label[3] > 0 then
          local lx, ly, lw, lh = e.label[1], e.label[2], e.label[3], e.label[4]
          pos = P(lx + lw / 2, ly + lh / 2)
        else
          local p1, p2 = e.points[1], e.points[2]
          pos = P((p1[1] + p2[1]) / 2, (p1[2] + p2[2]) / 2 - 8)
        end
        emit(format("\\node[bpmn label] at %s {%s};", pos, texify(e.name)))
      end
    end
  end
  emit("\\end{tikzpicture}")
  return concat(out, "\n")
end

-- Reading and writing whole files (binary mode: the content may be a zip,
-- and UTF-8 must pass untouched).
local function read_file(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

local function write_file(path, text)
  local f = io.open(path, "wb")
  if not f then return false end
  f:write(text)
  f:close()
  return true
end

-- Finds the file: first as given (relative to the compilation folder);
-- inside TeX, also through the kpathsea search paths.
local function locate(path)
  local f = io.open(path, "rb")
  if f then f:close(); return path end
  if kpse and kpse.find_file then
    local ok, found = pcall(kpse.find_file, path)
    if ok and found then return found end
  end
  return nil
end

-- content signature (LuaTeX md5; zlib crc32 as a fallback)
local function hexmd5(data)
  if md5 and md5.sumhexa then return md5.sumhexa(data) end
  return format("%08x", zlib.crc32(0, data))
end

-- "folder/model.bpmn" -> "folder/model"
local function stem(path) return (path:gsub("%.[^./\\]*$", "")) end

-- complete document for the --standalone option
local STANDALONE = "\\documentclass[border=5mm]{standalone}\n" ..
  "\\usepackage[T1]{fontenc}\n\\usepackage[utf8]{inputenc}\n" ..
  "\\usepackage{bpmnx}\n\\begin{document}\n%s\n\\end{document}\n"

-- Converts a file; returns the list of pictures (one per diagram).
function bpmnx.convert(path, scale, font, colors)
  local real = locate(path)
  if not real then return nil, "file not found: " .. path end
  local data = read_file(real)
  local diagrams, err = load_data(data)
  if not diagrams then return nil, err end
  local pics = {}
  for _, d in ipairs(diagrams) do
    insert(pics, write_diagram(d, scale, font, colors))
    for _, w in ipairs(d.warnings) do warn(path .. ": " .. w) end
  end
  return pics
end

-- Called by \includebpmn. Writes
--   x.bpmn.tex    all diagrams, separated by \bpmnxsep
--   x.bpmn-N.tex  only diagram N
-- with each picture inside \bpmnxpicture{...}, which applies width/max width.
-- The first line keeps the signature (md5 of the model and options); if it
-- did not change, nothing is redone. Returns the number of diagrams (0 on error).
function bpmnx.cache(path, scale, font, colors)
  scale = tonumber(scale) or 0.025
  font = (font and font ~= "") and font or "footnotesize"
  local real = locate(path)
  if not real then fail("file not found: " .. path); return 0 end
  local data = read_file(real)
  local sig = format("%% bpmnx-cache md5=%s scale=%s font=%s colors=%s",
    hexmd5(data), tostring(scale), font, tostring(colors and true or false))
  local old = read_file(path .. ".tex")
  if old and old:sub(1, #sig) == sig then       -- cache is up to date
    return tonumber(old:match("diagrams=(%d+)")) or 1
  end
  local pics, err = bpmnx.convert(path, scale, font, colors)
  if not pics then fail(err); return 0 end
  local header = sig .. format(" diagrams=%d\n", #pics)
  local wrapped = {}
  for i, pic in ipairs(pics) do
    wrapped[i] = "\\bpmnxpicture{%\n" .. pic .. "}"
    if not write_file(format("%s-%d.tex", path, i), header .. wrapped[i] .. "\n") then
      fail("could not write " .. path .. "-" .. i .. ".tex"); return 0
    end
  end
  if not write_file(path .. ".tex", header .. concat(wrapped, "\n\\bpmnxsep\n") .. "\n") then
    fail("could not write " .. path .. ".tex"); return 0
  end
  return #pics
end

-- Command line: texlua bpmnx.lua input [options]
local function main(args)
  local input, output, standalone, cache, colors
  local scale, font = 0.025, "footnotesize"
  local i = 1
  while i <= #args do
    local a = args[i]
    if a == "-o" or a == "--output" then i = i + 1; output = args[i]
    elseif a == "--standalone" then standalone = true
    elseif a == "--scale" then i = i + 1; scale = tonumber(args[i]) or scale
    elseif a == "--font" then i = i + 1; font = args[i]
    elseif a == "--colors" then colors = true
    elseif a == "--cache" then cache = true
    elseif a == "--version" then print("bpmnx.lua " .. bpmnx.version); return
    elseif a == "-h" or a == "--help" then
      print("usage: texlua bpmnx.lua input.(bpmn|bpm|xpdl) [-o output.tex] [--standalone]\n" ..
            "       [--scale 0.025] [--font footnotesize] [--colors] [--cache]")
      return
    else input = a end
    i = i + 1
  end
  if not input then fail("give the input file (see --help)") end
  if cache then                                 -- same cache as \includebpmn
    local n = bpmnx.cache(input, scale, font, colors)
    io.stderr:write(format("bpmnx: %d diagram(s) in %s.tex\n", n, input))
    return
  end
  local pics, err = bpmnx.convert(input, scale, font, colors)
  if not pics then fail(err) end
  local body = concat(pics, "\n\n")
  if standalone then body = format(STANDALONE, body) end
  output = output or (stem(input) .. ".tex")
  if not write_file(output, body .. "\n") then fail("could not write " .. output) end
  io.stderr:write(format("bpmnx: %d diagram(s) written to %s\n", #pics, output))
end

-- Runs main only when this file is the program called by texlua; when it is
-- loaded with require (by \includebpmn), it just returns the module.
if not in_tex and arg and arg[0] and arg[0]:match("bpmnx%.lua$") then
  main(arg)
end

return bpmnx
\endinput
%%
%% End of file `bpmnx.lua'.
