# modeltexbpmn - BPMN 2.0 diagrams with TikZ

LaTeX package for drawing BPMN 2.0 diagrams (OMG/ISO 19510) with TikZ:
activities, all events (with validation of the trigger matrix), gateways, data,
artifacts, connectors, pools and lanes, choreography and conversation. Colours on
and off (per type and per box), absolute, relative, grid and lane placement, a
rule for boundary events, routes with intermediate points, movable labels, and
warnings for task size and flow crossings.

Everything is in `modeltex-bpmn.dtx`, written as a literate program: package, library,
manual, examples, quick reference, bibliography, the reader `modeltex-bpmn.lua`, the
converter `bpmn2tikz.py` and `latexmkrc`.

## Compiling

    latexmk                 # manual and quick reference (MiKTeX or TeX Live)

or `lualatex modeltex-bpmn.dtx`, `bibtex modeltexbpmn`, `lualatex modeltex-bpmn.dtx` (twice). On Overleaf,
the main document is `main.tex` (`\input{modeltex-bpmn.dtx}`) with the LuaLaTeX compiler;
`quickref.tex` compiles the quick reference.

## Using

    \usepackage{modeltex-bpmn}      % or \usepackage[colors]{modeltex-bpmn}

## Including models from other tools

With LuaLaTeX (Overleaf or MiKTeX, no shell-escape):

    \includebpmn[max width=\linewidth]{model.bpmn}   % bpmn.io / Camunda
    \includebpmn[diagram=2]{model.bpm}               % Bizagi (XPDL 2.2)

With pdfLaTeX/XeLaTeX, write the cache first (`texlua` comes with MiKTeX and TeX Live):

    texlua modeltex-bpmn.lua model.bpmn --cache

For an editable `.tex` file:

    texlua modeltex-bpmn.lua model.bpmn --standalone
    python bpmn2tikz.py model.bpmn --standalone     # same output

License: LPPL 1.3c. Author: Geraldo Xexeo (LUDES, PESC/COPPE/UFRJ).
