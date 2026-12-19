<p align="center">
  <img src="images/modeltex-bpmn-logo.png" alt="modeltex-bpmn — BPMN 2.0 diagrams with TikZ" width="420">
</p>

<p align="center">
  <strong>BPMN 2.0 diagrams with TikZ for LaTeX</strong><br>
  <em>Manual, implementation, LuaLaTeX reader and Python converter from a single literate <code>.dtx</code> source.</em>
</p>

<p align="center">
  <a href="https://xexeo.github.io/ModelTeX-bpmn/">Website &amp; Docs</a> ·
  <a href="modeltex-bpmn.pdf">Complete Manual (PDF)</a> ·
  <a href="modeltex-bpmn-quickref.pdf">Quick Reference (PDF)</a> ·
  <a href="README-pt-br.md">Versão em Português</a>
</p>

---

## Overview

**`modeltex-bpmn`** is a LaTeX/TikZ package for drawing **OMG BPMN 2.0** (*Business Process Model and Notation*) process and collaboration diagrams natively in LaTeX.

- **Complete BPMN 2.0 palette:** activities and task types (`user`, `manual`, `service`, `script`, `send`, `receive`, `business rule`, subprocesses, transactions, call activities), all events (start, intermediate catch/throw, boundary interrupting/non-interrupting, end) with all **13 triggers**, all gateways, data objects/stores, annotations, groups, pools, swimlanes, choreographies and conversations.
- **Clean layout & routing:** absolute, relative, grid (`bpmn cell`), and swimlane (`bpmn in lane`) placement, explicit boundary attachment (`bpmn attach`), orthogonal routing (`bpmn hvh`, `bpmn vhv`, `bpmn via`), and automatic scaling (`\bpmnfit`).
- **Built-in quality checks:** equal task size warnings, flow-crossing detection (`bpmn check crossings`), and OMG BPMN 2.0.2 trigger-position validation.
- **Import from external BPMN tools:** `\includebpmn{model.bpmn}` reads `.bpmn` (bpmn.io, Camunda), `.bpm` (Bizagi), and XPDL 2.2 files directly in **LuaLaTeX** via `modeltex-bpmn.lua`, or converts them to editable TikZ code with `bpmn2tikz.py`.

## Quick start

```latex
\documentclass{article}
\usepackage[colors]{modeltex-bpmn}

\begin{document}
\bpmnfit[\linewidth]{%
\begin{tikzpicture}
  \bpmnpool{Order Process}{0,4.8}{15}{
    cust/Customer/2.4,
    shop/Store/2.4
  }
  \node[bpmn start event, bpmn in lane={cust}{2.2},
    bpmn caption={Start}] (s) {};
  \node[bpmn user task, bpmn in lane={cust}{5.2}] (t1)
    {Submit\\order};
  \node[bpmn service task, bpmn in lane={shop}{8.8}] (t2)
    {Process\\payment};
  \node[bpmn exclusive gateway, bpmn in lane={shop}{11.8},
    bpmn caption={Approved?}] (g) {};
  \node[bpmn end event, bpmn in lane={shop}{14.0},
    bpmn caption={Done}] (e) {};

  \draw[bpmn sequence flow] (s) -- (t1);
  \draw[bpmn sequence flow] (t1) -- (t2);
  \draw[bpmn sequence flow] (t2) -- (g);
  \draw[bpmn sequence flow] (g) -- node[bpmn label, above] {yes} (e);
\end{tikzpicture}}
\end{document}
```

## Installation & Distribution

Copy `modeltex-bpmn.sty` and `tikzlibrarymodeltex-bpmn.code.tex` (plus `modeltex-bpmn.lua` if using `\includebpmn`) from [`dist/`](dist/) into your project folder (works directly on **Overleaf**, **TeX Live**, and **MiKTeX**).

### Rebuilding from the single `.dtx` source

[`modeltex-bpmn.dtx`](modeltex-bpmn.dtx) is the single editable source for the package, TikZ library, Lua reader, Python converter, quick reference, and complete manual:

```sh
lualatex modeltex-bpmn.dtx
bibtex modeltex-bpmn
lualatex modeltex-bpmn.dtx
lualatex modeltex-bpmn.dtx
lualatex modeltex-bpmn-quickref.tex
```

On Windows, run `makedist.bat` to rebuild the PDFs and refresh `dist/` and `docs/`.

## Repository layout

| Path | Description |
| :--- | :--- |
| `modeltex-bpmn.dtx` | Unique literate source (code + manual + examples + readers) |
| `modeltex-bpmn.ins` | Docstrip installer script |
| `modeltex-bpmn.sty`, `tikzlibrarymodeltex-bpmn.code.tex` | Core LaTeX package and TikZ library |
| `modeltex-bpmn.lua`, `bpmn2tikz.py` | Direct LuaLaTeX `.bpmn`/`.bpm` reader and standalone Python converter |
| `modeltex-bpmn.pdf`, `modeltex-bpmn-quickref.pdf` | Complete manual and 1-page quick reference |
| `main.tex`, `quickref.tex`, `referencia-rapida.tex`, `latexmkrc` | Overleaf & `latexmk` entry points |
| `dist/` | Ready-to-copy distribution bundle |
| `docs/` | GitHub Pages documentation site |
| `images/` | Project logo (`modeltex-bpmn-logo.png`) |

## Author & License

- **Author & Maintainer:** Geraldo Xexéo (`xexeo@ufrj.br`) — Programa de Engenharia de Sistemas e Computação, COPPE, Universidade Federal do Rio de Janeiro.
- **License:** [LaTeX Project Public License (LPPL) 1.3c or later](LICENSE).

## Roadmap after 1.0

Version plan for this package (each step is a tagged release; the version number grows by 0.0.1 for fixes between steps):

- **1.1**: more event/task markers and richer data-object notation
- **1.2**: automatic lane layout improvements
- **1.3**: round-trip tests with `.bpmn` files from other tools
- **1.4**: pdfLaTeX parity for the importer

