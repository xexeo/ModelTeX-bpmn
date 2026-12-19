<p align="center">
  <img src="images/modeltex-bpmn-logo.png" alt="modeltex-bpmn — Diagramas BPMN 2.0 com TikZ" width="420">
</p>

<p align="center">
  <strong>Diagramas BPMN 2.0 com TikZ para LaTeX</strong><br>
  <em>Manual, implementação, leitor em LuaLaTeX e conversor Python a partir de uma única fonte literada <code>.dtx</code>.</em>
</p>

<p align="center">
  <a href="https://xexeo.github.io/ModelTeX-bpmn/">Página Web</a> ·
  <a href="modeltex-bpmn.pdf">Manual Completo (PDF)</a> ·
  <a href="modeltex-bpmn-quickref.pdf">Referência Rápida (PDF)</a> ·
  <a href="README.md">English README</a>
</p>

---

## Visão geral

O pacote **`modeltex-bpmn`** desenha diagramas de processos e colaborações na notação **OMG BPMN 2.0** (*Business Process Model and Notation*) diretamente em LaTeX com TikZ.

- **Conjunto completo BPMN 2.0:** atividades e tipos de tarefa (`user`, `manual`, `service`, `script`, `send`, `receive`, `business rule`, subprocessos, transações e atividades de chamada), todos os eventos (início, intermediários, de fronteira interruptivos/não interruptivos e fim) com os **13 gatilhos**, todos os gateways, objetos/repositórios de dados, anotações, grupos, piscinas (*pools*), raias (*lanes*), coreografias e conversações.
- **Posicionamento e rotas limpas:** posicionamento absoluto, relativo, em grade (`bpmn cell`) e por raia (`bpmn in lane`), acoplamento explícito de eventos de fronteira (`bpmn attach`), roteamento ortogonal (`bpmn hvh`, `bpmn vhv`, `bpmn via`) e ajuste automático à largura da página (`\bpmnfit`).
- **Verificações automáticas:** alertas de tamanho de tarefa, detecção de cruzamento de fluxos (`bpmn check crossings`) e validação de gatilhos segundo a especificação OMG BPMN 2.0.2.
- **Importação de outras ferramentas:** `\includebpmn{modelo.bpmn}` lê arquivos `.bpmn` (bpmn.io, Camunda), `.bpm` (Bizagi) e XPDL 2.2 diretamente ao compilar com **LuaLaTeX** (`modeltex-bpmn.lua`), ou converte para código TikZ editável com `bpmn2tikz.py`.

## Instalação rápida

Copie `modeltex-bpmn.sty` e `tikzlibrarymodeltex-bpmn.code.tex` (e `modeltex-bpmn.lua`, caso utilize `\includebpmn`) da pasta [`dist/`](dist/) para o diretório do seu projeto no **Overleaf**, **TeX Live** ou **MiKTeX**.

## Compilação a partir da fonte única

[`modeltex-bpmn.dtx`](modeltex-bpmn.dtx) gera automaticamente o pacote, a biblioteca TikZ, o leitor Lua, o conversor Python, os exemplos, a referência rápida e o manual completo:

```sh
lualatex modeltex-bpmn.dtx
bibtex modeltex-bpmn
lualatex modeltex-bpmn.dtx
lualatex modeltex-bpmn.dtx
lualatex modeltex-bpmn-quickref.tex
```

No Windows, basta executar `makedist.bat` para recompilar os PDFs e atualizar `dist/` e `docs/`.

## Autoria e licença

- **Autor e mantenedor:** Geraldo Xexéo (`xexeo@ufrj.br`) — Programa de Engenharia de Sistemas e Computação, COPPE, Universidade Federal do Rio de Janeiro.
- **Licença:** [LaTeX Project Public License (LPPL) 1.3c ou posterior](LICENSE).
