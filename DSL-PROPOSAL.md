# `modeltex-bpmn` Surface Syntax Proposal (`bpmndiagram`)

## Architecture (Language-Engineering Framing)

In compiler and Model-Driven Engineering (MDE) terms, `modeltex-bpmn` separates three clean layers inside a **single package** (`modeltex-bpmn.sty`) and **single literate manual** (`modeltex-bpmn.dtx`):

| Layer | Role | Implementation |
| --- | --- | --- |
| **Abstract Syntax** | OMG BPMN 2.0.2 metamodel concepts (Events, Activities, Gateways, Flows, Pools/Lanes, Artifacts) | Conceptual model |
| **Core TikZ API (Target Notation)** | Low-level, explicit TikZ styles (`\node[bpmn user task]`, `\draw[bpmn sequence flow]`, `\bpmnpool`) | `tikzlibrarymodeltex-bpmn.code.tex` *(completely untouched)* |
| **Surface Concrete Syntax (High-Level DSL)** | Human-oriented, Mermaid-inspired notation inside `\begin{bpmndiagram}` (or `\begin{tikzpicture}[bpmn dsl]`) that **desugars** directly to the Core TikZ API | `modeltex-bpmn.sty` (generated from `modeltex-bpmn.dtx`) |

Because the surface DSL is a pure translation (desugaring) layer:
- Existing TikZ styles and commands in `tikzlibrarymodeltex-bpmn.code.tex` and `modeltex-bpmn.sty` are **completely preserved**.
- You can freely **mix both notations** inside the same diagram (`\begin{bpmndiagram}` or `\begin{tikzpicture}[bpmn dsl]`).
- Pure TeX / `expl3` + `pgfkeys` — works in **pdfLaTeX, XeLaTeX, and LuaLaTeX** with `\usepackage{modeltex-bpmn}` and zero extra packages.

---

## Side-by-Side Comparison

### Core TikZ API (`modeltex-bpmn`)
```latex
\begin{tikzpicture}[node distance=1.1cm]
  \node[bpmn start event, bpmn trigger=message, bpmn caption={Order\\received}] (s) {};
  \node[bpmn user task, right=of s] (t1) {Verify order};
  \node[bpmn exclusive gateway, right=of t1, bpmn caption right={In stock?}] (g) {};
  \node[bpmn service task, above right=0.5cm and 1.2cm of g] (t2) {Ship goods};
  \node[bpmn end event, right=of t2, bpmn caption={Shipped}] (e1) {};
  \node[bpmn send task, below right=0.5cm and 1.2cm of g] (t3) {Notify delay};
  \node[bpmn end event, bpmn trigger=error, right=of t3, bpmn caption={Backorder}] (e2) {};

  \draw[bpmn sequence flow] (s) -- (t1);
  \draw[bpmn sequence flow] (t1) -- (g);
  \draw[bpmn sequence flow] (g) |- (t2) node[bpmn label, pos=0.75, above] {Yes};
  \draw[bpmn sequence flow] (t2) -- (e1);
  \draw[bpmn default flow]  (g) |- (t3) node[bpmn label, pos=0.75, below] {No};
  \draw[bpmn sequence flow] (t3) -- (e2);
\end{tikzpicture}
```

### High-Level Surface DSL (`\usepackage{modeltex-bpmn}`)
```latex
\begin{bpmndiagram}[LR, colors, fit]
  \start[message]{s}{Order\\received}
  \usertask{t1}{Verify order}
  \xor[caption right]{g}{In stock?}
  \servicetask[above right=0.5cm and 1.2cm of g]{t2}{Ship goods}
  \endevent{e1}{Shipped}
  \sendtask[below right=0.5cm and 1.2cm of g]{t3}{Notify delay}
  \endevent[error]{e2}{Backorder}

  \flow{s -> t1 -> g}
  \flow{g |->|Yes| t2 -> e1}
  \flow[pos=0.75, below]{g |=>|No| t3 -> e2}
\end{bpmndiagram}
```

---

## Command Reference (Scoped Inside `bpmndiagram`)

### Environment Options
`\begin{bpmndiagram}[LR | TD | RL | BT, gap=1.1cm, colors, fit, check crossings, ...]`
- **Auto-chaining cursor:** each node without an explicit placement option (`at`, `right`, `left`, `above`, `below`, `above right`, `below right`, `cell`, `lane`, `on`) is automatically placed relative to the previous node along the diagram direction (`LR` = right, `TD` = below).
- `\cursor{id}` (alias `\from{id}`) moves the implicit cursor to any existing node.

### Nodes (Exact Translation to `\node[bpmn ...]`)
- **Events** (3rd `{caption}` argument is optional):
  - `\start[opts]{id}{caption}` → `bpmn start event`
  - `\catch[opts]{id}{caption}` → `bpmn intermediate catch event`
  - `\throw[opts]{id}{caption}` → `bpmn intermediate throw event`
  - `\boundary[opts]{id}{caption}` → `bpmn boundary event` (supports `on=<node> at <side> <frac>`)
  - `\endevent[opts]{id}{caption}` / `\finish[opts]{id}{caption}` → `bpmn end event`
  - Trigger shorthands in `[opts]`: `message`, `timer`, `conditional`, `signal`, `error`, `escalation`, `cancel`, `compensation`, `link`, `terminate`, `multiple`, `parallel multiple`, `non-interrupting`.
- **Activities:**
  - `\task`, `\usertask`, `\servicetask`, `\manualtask`, `\scripttask`, `\sendtask`, `\receivetask`, `\ruletask`, `\subprocess`, `\callactivity`, `\transaction`
  - Marker shorthands in `[opts]`: `loop`, `mi parallel`, `mi sequential`, `adhoc`, `compensation marker`.
- **Gateways** (3rd `{caption}` argument is optional):
  - `\xor`, `\andgw`, `\orgw`, `\complexgw`, `\eventgw`
- **Data & Artifacts:**
  - `\dataobject`, `\datainput`, `\dataoutput`, `\datastore`, `\note[for=<target>]{id}{text}`
- **Pools & Lanes:**
  - `\pool{Title}{x,y}{width}{id1/Label 1/h1, ...}` + `lane={id}{x}` option on nodes.

### Mermaid-Inspired Chained Flows (`\flow`, `\msgflow`, `\assoc`)
| Arrow | Desugars to | Meaning |
| --- | --- | --- |
| `a -> b` | `\draw[bpmn sequence flow] (a) -- (b);` | Sequence flow |
| `a \|-> b` | `\draw[bpmn sequence flow] (a) \|- (b);` | Vertical-then-horizontal sequence flow |
| `a -\|> b` | `\draw[bpmn sequence flow] (a) -\| (b);` | Horizontal-then-vertical sequence flow |
| `a => b` | `\draw[bpmn default flow] (a) -- (b);` | Default flow (slash tick) |
| `a \|=> b`, `a -\|=> b` | `\draw[bpmn default flow] (a) \|- / -\| (b);` | Orthogonal default flow |
| `a <>-> b` | `\draw[bpmn conditional flow] (a) -- (b);` | Conditional flow (open diamond) |
| `a ~> b` or `a -.-> b` | `\draw[bpmn message flow] (a) -- (b);` | Message flow (dashed) |
| `a ..> b` | `\draw[bpmn directed association] (a) -- (b);` | Directed / data association |
| `a .. b` | `\draw[bpmn association] (a) -- (b);` | Undirected association |
| `a ->\|Yes\| b` | `... node[bpmn label, ...] {Yes}` | Inline Mermaid-style edge label |

Chains of arbitrary length are supported: `\flow{s -> t1 -> g |->|Yes| t2 -> e1}`.
