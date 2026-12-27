# EMR for TikZ

LaTeX tools for Energetic Macroscopic Representation. Version 0.3.1.

## Automatic placement with LuaLaTeX

Upload [EMR-Overleaf.zip](EMR-Overleaf.zip) as a new Overleaf project and select
LuaLaTeX. The archive uses [auto.tex](auto.tex) as its main.tex. Edit
[Buck.tex](auto/Buck.tex) and recompile to update the [diagram](auto.pdf).
See the [layout guide](auto/README.md) for options and limitations.
Compare [small, medium and large spacing](documentation/Spacing.pdf) at the same scale.

Use `[right=of cv]` or `[right=9mm of cv]` in `emrauto` to override one
automatic placement. The [inline strategy example](auto/BuckInline.tex)
places the strategy in the [control row](documentation/Relative-placement.pdf).
The default example keeps it below the controllers.

## Finish a layout by hand

Switch the active input in `auto.tex` to `\input{manual/Buck.tex}` to edit the
[manual example](manual/Buck.tex). The manual and automatic copies are independent.
For a new drawing add `export=Drive-v1` to the options of `emrauto` and compile
with LuaLaTeX. The result is an editable `emrpicture` fragment. Existing files
are preserved. See the [Overleaf export instructions](auto/README.md#export-your-own-drawing).

Run `./build.ps1 -Automatic` to test the layout, compile the preview and
package the sources. Run `./package-overleaf.ps1` to rebuild just the archive.

## Manual placement with TikZ

Compile `main.tex` with pdfLaTeX from the latex directory. Keep one input line active to choose a diagram. The default is an RC circuit. Open [the manual](documentation/EMR-manual.pdf) or the [symbol chart](tests/All-EMR-pictograms.pdf) for the full command list.

To use a figure in a paper, place `emr.sty` beside the main document, load `\usepackage{emr}`, and copy the `emrpicture` environment from an example. The package works with the document's existing font settings and supports ordinary TikZ paths.

```latex
\begin{emrpicture}[gap=14mm]
  \EMRsource (s) {DC};
  \EMRconversion[span=2.4] (r) [right=of s] {Resistor};
  \EMRaccumulation[span=2.4] (c) [right=of r] {Capacitor};
  \EMRsource (o) [right=of c] {Load};
  \EMRpower{s}{r}{$u_s$}{$i_R$};
  \EMRpower{r}{c}{$i_R$}{$u_C$};
  \EMRpower{c}{o}{$u_C$}{$i_o$};
\end{emrpicture}
```

## Custom placement and dimensions

Relative placement uses the actual size of each element. Absolute positions and
manual offsets can be mixed with relative placement in the same picture.

```latex
\EMRsource[width=24mm] (dc) at (0,0) {DC};
\EMRconversion[scale=1.2] (ch) [right=20mm of dc,yshift=2mm];
\EMRcontroller[width=10mm,height=12mm] (ci) [below=of ch];
\EMRinversion (inv) at (2,-3) [xshift=1mm];
```

Block options `scale`, `width` and `height` modify the symbol dimensions.
`scale` multiplies the standard size in both directions. Explicit dimensions
override the scaled size along their respective axes. For a coupling or switch,
width and height refer to the full assembly. Ports and relative placement
automatically follow the resized geometry. Font size and stroke width remain
uniform. Use uniform scaling to preserve standard EMR proportions. Arbitrary
aspect ratios are available for custom drawings.

Use TikZ placement options such as `right=18mm of dc`, `below=of ch`,
`xshift=2mm`, `yshift=-1mm`, or `[at={(ch |- ci)}]`. Use `at (x,y)` for
absolute coordinates. Put size options before the identifier and placement
options after it. Links follow the actual port coordinates. If different heights
or offsets produce a sloped link, use `via` and `back via` for custom routing.

## Control inputs

Use the same side name for successive inputs. The toolbox assigns the lowest free visible port first, then moves upward on that side. Declare the reference first to keep it aligned with the output of the previous block.

```latex
\EMRsignal[label=below]{cv-left}{ci-right}{$i_{L,\mathrm{ref}}$};
\EMRsignal[via={|-}]{il}{ci-right}{$i_L$};
```

This applies to control and strategy parallelograms in `\EMRsignal`, `\EMRtuning` and `\EMRcriterion`. Fixed ports such as `ci-rt` still select a specific position. For a horizontal reference from an external coordinate, use a projection such as `(load |- cv-right)`.

## Examples

Each source in [examples](examples/) has a matching vector PDF.

| Source | Focus |
| --- | --- |
| [RC circuit](examples/RC-circuit.tex) | Relative placement and power pairs |
| [Buck converter](examples/DC-DC-converter.tex) | Cascaded current and voltage control |
| [DC machine](examples/DC-machine.tex) | Armature current control and back-EMF estimation |
| [Electric vehicle](examples/Electric-vehicle.tex) | Lumped drive, gearbox, wheel and chassis |
| [Coupling](examples/Coupling-elements.tex) | Parallel branches and reference allocation |
| [Battery and SC](examples/Battery-SC-traction.tex) | Lower branch, sensors and duty-ratio feedback |
| [Battery/SC EV](examples/Battery-SC-EV.tex) | Three layers, upper branch and speed control |
| [Custom layout](examples/Custom-layout.tex) | Individual dimensions, absolute and relative placement |
| [Dissertation Figure 3.28](examples/Figure-3-28.tex) | Reduced-scale power HIL system with full-scale battery and traction models |

For HIL power adaptation, use `\EMRadaptation` and `\EMRinvadaptation`.
They accept the usual placement and sizing options, and `direction=left`
reverses the chevron. The Figure 3.28 example also demonstrates multi-drop
signals, named junctions and custom routing in a dense diagram. To adjust link
labels independently of block captions, customize the TikZ style
`emr/link text`.

## Build and verify

Run `.\build.ps1` in PowerShell. It checks the port geometry, compiles the symbol chart, examples and entry point with pdfLaTeX, then compiles the manual with XeLaTeX. Intermediate files go into `build/`. Rebuild after changing the package to refresh the PDFs.

Requirements include LaTeX 2020-10 or newer, TikZ, standalone and mathptmx for the examples, and fontspec, geometry, graphicx and fancyvrb for the manual. The manual uses Arial and Consolas when available, with TeX Gyre Heros and Latin Modern Mono as fallbacks. The package itself only loads TikZ and its bundled libraries.

For manual placement on Overleaf, keep `emr.sty`, `main.tex` and `examples/` together with their current directory structure. Select pdfLaTeX. Alternatively, upload the style file and a single example at the root and compile that example.

## Scope and sources

The author chooses the model, causality and labels. Both placement modes use the same TikZ symbols and ports. Check long labels, routing and signal semantics before publication.

Graphical conventions follow A. Bouscayrol, *Graphical rules of EMR*, L2EP, University of Lille 1, 2014, V2. The two battery/SC examples adapt the supplied HiL drawing (page 8) and B.-H. Nguyen's dissertation (Fig. 2.9, printed page 45). The reference documents are excluded from the repository and are not required for compilation.

## License

The original software and documentation in this project are distributed under
the [MIT License](../LICENSE). Copyright (c) 2026 Bao-Huy Nguyen.

The license does not grant rights to third-party reference material or other
third-party content. The toolbox imposes no additional licensing requirements
on diagrams independently created by users with the toolbox.
