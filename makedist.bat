@echo off
REM Build manual, quick reference, and populate dist/ and docs/
echo === Compiling bpmnx.dtx (LuaLaTeX + BibTeX) ===
lualatex -interaction=nonstopmode bpmnx.dtx
bibtex bpmnx
lualatex -interaction=nonstopmode bpmnx.dtx
lualatex -interaction=nonstopmode bpmnx.dtx

echo === Compiling bpmnx-quickref.tex ===
lualatex -interaction=nonstopmode bpmnx-quickref.tex

echo === Updating dist/ and docs/ ===
if not exist dist mkdir dist
if not exist docs mkdir docs
copy /Y bpmnx.dtx dist\ >nul
copy /Y bpmnx.ins dist\ >nul
copy /Y bpmnx.sty dist\ >nul
copy /Y tikzlibrarybpmnx.code.tex dist\ >nul
copy /Y bpmnx.lua dist\ >nul
copy /Y bpmn2tikz.py dist\ >nul
copy /Y bpmnx.pdf dist\ >nul
copy /Y bpmnx-quickref.pdf dist\ >nul
copy /Y images\bpmnx-logo.png dist\ >nul
copy /Y README.md dist\ >nul

copy /Y bpmnx.pdf docs\ >nul
copy /Y bpmnx-quickref.pdf docs\ >nul

echo === Done! ===
