# EMR drawing tools

The two projects share a drawing format. Each keeps its own examples, tests and build files.

| Directory | Purpose | Start here |
| --- | --- | --- |
| [latex](latex/auto/README.md) | Automatic placement in LuaLaTeX | [Overleaf ZIP](latex/EMR-Overleaf.zip), [auto.tex](latex/auto.tex) and [preview](latex/auto.pdf) |
| [latex](latex/auto/README.md#export-your-own-drawing) | Export a layout and edit it by hand | [Editable buck converter](latex/manual/Buck.tex) |
| [latex](latex/README.md) | Manual and relative TikZ placement | [main.tex](latex/main.tex) and [manual](latex/documentation/EMR-manual.pdf) |
| [python](python/README.md) | Independent layout engine for future integration | [Buck converter input](python/MyDiagram.tex) and [PDF](python/output/MyDiagram.pdf) |
| EMR guidance | Original reference material | Local files, excluded from version control |

Run these commands from this directory in PowerShell.

```powershell
# Test LuaLaTeX layout and rebuild the standalone preview and Overleaf ZIP.
.\latex\build.ps1 -Automatic

# Build the original toolbox, nine examples and manual.
.\latex\build.ps1

# Generate one editable drawing and its PDF.
python python/emr_layout.py python/MyDiagram.tex

# Run the layout tests and render the Python examples.
.\python\check.ps1
```

The LaTeX toolbox works independently of Python. The Python layout engine
uses only the standard library. Optional PDF generation reads `latex/emr.sty`
and writes all drawing outputs and compilation intermediates under `python/`.

## License

The original software and documentation in this project are distributed under
the [MIT License](LICENSE). Copyright (c) 2026 Bao-Huy Nguyen.

The license does not grant rights to third-party reference material or other
third-party content. The toolbox imposes no additional licensing requirements
on diagrams independently created by users with the toolbox.
