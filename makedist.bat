@echo off
REM Build manual, quick reference, and populate dist/ and docs/
echo === Compiling modeltex-bpmn.dtx (LuaLaTeX + BibTeX) ===
lualatex -interaction=nonstopmode modeltex-bpmn.dtx
bibtex modeltexbpmn
lualatex -interaction=nonstopmode modeltex-bpmn.dtx
lualatex -interaction=nonstopmode modeltex-bpmn.dtx

echo === Compiling modeltex-bpmn-quickref.tex ===
lualatex -interaction=nonstopmode modeltex-bpmn-quickref.tex

echo === Updating dist/ and docs/ ===
if not exist dist mkdir dist
if not exist docs mkdir docs
copy /Y modeltex-bpmn.dtx dist\ >nul
copy /Y modeltex-bpmn.ins dist\ >nul
copy /Y modeltex-bpmn.sty dist\ >nul
copy /Y tikzlibrarymodeltex-bpmn.code.tex dist\ >nul
copy /Y modeltex-bpmn.lua dist\ >nul
copy /Y bpmn2tikz.py dist\ >nul
copy /Y modeltex-bpmn.pdf dist\ >nul
copy /Y modeltex-bpmn-quickref.pdf dist\ >nul
copy /Y images\modeltex-bpmn-logo.png dist\ >nul
copy /Y README.md dist\ >nul

copy /Y modeltex-bpmn.pdf docs\ >nul
copy /Y modeltex-bpmn-quickref.pdf docs\ >nul

echo === Done! ===
