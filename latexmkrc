# latexmkrc -- bpmnx
# Works on Overleaf, MiKTeX and TeX Live.
# Local use: `latexmk` compiles the manual (bpmnx.dtx) and the quick reference.
# On Overleaf the main document is main.tex (which does \input{bpmnx.dtx}).

@default_files = ('bpmnx.dtx', 'bpmnx-quickref.tex');

$pdf_mode = 4;              # lualatex -> PDF (\includebpmn reads .bpmn/.bpm); 1 = pdflatex
$bibtex_use = 2;            # runs BibTeX when needed and deletes the .bbl on cleanup
$max_repeat = 6;

$hash_calc_ignore_pattern{'bib'} = '^';

$clean_ext = 'hd glo gls ilg ind idx out synctex.gz run.xml bcf';
$clean_full_ext = 'pdf';
