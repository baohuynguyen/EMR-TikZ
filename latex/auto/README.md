# EMR layout with LuaLaTeX

## First drawing

1. In Overleaf, choose **New Project → Upload Project** and select `EMR-Overleaf.zip`.
2. In Settings, select **LuaLaTeX** as the compiler. Keep `main.tex` as the main document.
3. Recompile to see the buck converter. Edit `auto/Buck.tex` and recompile again.
4. To try a different diagram, switch the active input in the main document to
   `auto/BuckInline.tex`, `auto/Parallel.tex` or `auto/ManualOffsets.tex`.

In the source repository, run `lualatex auto.tex` from the latex directory.
The ZIP renames this entry point to `main.tex`. No Python, JSON or shell escape
is required. To add automatic layout to a paper, put `emr.sty` and
`emr-layout.lua` next to your root document, load `\usepackage{emr}`
and insert a complete drawing inside a figure. Use LuaLaTeX for the paper
or include the standalone PDF when the journal requires another compiler.

## Switch to manual editing

The archive includes four editable pictures in `manual/`. They are independent
copies of the original examples. In the main document, keep just one input
active. For the buck converter, use

```latex
% \input{auto/Buck.tex}
\input{manual/Buck.tex}
```

Open `manual/Buck.tex` and edit the coordinates, dimensions, labels or routes.
For instance, changing the strategy center from `(58mm,-32mm)` to
`(55mm,-32mm)` moves it 3 mm to the left. Named ports follow their elements.
An explicit bend such as `80mm` in a `via` option stays fixed until edited.
You can also add ordinary TikZ commands inside `emrpicture`.

## Export your own drawing

1. Set the opening line to `\begin{emrauto}[spacing=small,export=Drive-v1]`.
   Compile with LuaLaTeX. The PDF still shows the live drawing.
2. Find `Drive-v1.tex` in the compiler output directory. On Overleaf, open
   **Logs and output files** and scroll to **Other logs and files**.
   Download the generated files if necessary. Upload the fragment to your
   project as `manual/Drive-v1.tex` to keep an editable source file.
3. Replace the original input or the complete automatic environment with
   `\input{manual/Drive-v1.tex}`. In a paper this line can go directly inside a
   `figure` environment. Keep `\usepackage{emr}` and any custom label macros
   in the preamble. Do not wrap the fragment in another TikZ picture.
4. Edit the saved fragment. Remove the export option from the automatic
   source before using it again. For a new snapshot choose a fresh name.

Export accepts a base name with letters, digits, hyphens and underscores,
starting with a letter or digit. The `.tex` suffix is optional. Directories
are excluded. Existing files are skipped with a warning. A generated file
in the Overleaf cache can disappear on a clean build. Save it in the project
before editing. Manual pictures need only `emr.sty` and their label dependencies.
The stock examples also work with pdfLaTeX.

## A minimal drawing

```latex
\begin{emrauto}[spacing=small]
  \EMRsource (dc) {DC};
  \EMRconversion (ch) {Chopper};
  \EMRaccumulation (L) {Inductor};
  \EMRpower{dc}{ch}{$u_d$}{$i_d$};
  \EMRpower{ch}{L}{$u_h$}{$i_L$};
  \EMRinversion (inv) [inverse of=ch];
  \EMRcontroller (ci) [inverse of=L];
  \EMRsignal{ci-left}{inv-right}{$u_{h,\mathrm{ref}}$};
  \EMRtuning{inv-top}{ch-bottom}{$d$};
\end{emrauto}
```

End every declaration with a semicolon. Names start with an ASCII letter and
can include letters, digits and underscores. Each picture has its own names.
Use braces around option values containing commas. Labels accept LaTeX math
and macros defined outside the environment.

## Spacing and strategy placement

Set `spacing=small`, `spacing=medium` or `spacing=large` on `emrauto`.
The presets keep symbol and font sizes unchanged.

| Preset | Column gap | Row gap | Branch gap |
| --- | --- | --- | --- |
| `small` (default) | 12mm | 8mm | 12mm |
| `medium` | 16mm | 13mm | 14mm |
| `large` | 21mm | 19mm | 16mm |

Override individual gaps with `[spacing=small,row gap=10mm]`, for example.
The engine may increase the column gap for outgoing fan routes unless you
set `gap` explicitly. It shortens neighbouring caption arrows in tight rows.
Check long labels visually.

Automatic strategies occupy a separate row below the local controllers.
In the buck converter, the reference enters the lower right input first.
The measurement uses the next free input above it.

```latex
\EMRstrategy (ems) [under=cv] {Strategy};
\EMRcriterion{ems-right}{cv-right}{$u_{C,\mathrm{ref}}$};
\EMRsignal{uc}{cv-right}{$u_C$};
```

Matching right or left ports route the signal around both blocks.
Use `\EMRcriterion{ems-top}{cv-bottom}{$r$};` for a direct vertical
reference when the two blocks are aligned. Use `under=load` to align
the strategy with the load while keeping it below the controllers.
Fixed coordinates still take precedence.

## Relative placement inside emrauto

Open `auto/BuckInline.tex` for a strategy in the control row. In the
original buck converter, replace the strategy declaration and its criterion
with the following lines, keeping the criterion before the measured voltage.

```latex
\EMRstrategy[width=18mm] (ems) [right=9mm of cv] {Strategy};
\EMRcriterion{ems-left}{cv-right}{$u_{C,\mathrm{ref}}$};
```

The strategy follows the controller if it moves. Use `right=of cv` to
follow the column gap instead of fixing the clearance at 9 mm.
Choose the signal ports separately. In this example the left output
faces the controller's right input.

| Placement | Default clearance | Alignment |
| --- | --- | --- |
| `right=of cv` or `left=of cv` | `gap` | Same center height |
| `above=of cv` or `below=of cv` | `row gap` | Same center column |

The clearance is measured between the edges of the resized layout boxes.
Use a positive length before `of` for a specific gap. Apply offsets with
`[right=9mm of cv,xshift=1mm,yshift=-2mm]`. References may point to a
block declared later. Choose one placement rule per block. Replace
`under`, `inverse of` or `at` when using a directional rule.
The layout rejects circular references, overlapping elements and power
pairs without left-to-right clearance. Export resolves the positions to
fixed coordinates in the manual copy.

## Placement

Each power pair sets a left-to-right constraint. The longest incoming path
determines each element's column. The return arrow is drawn automatically.
Use numbered branches such as `bus-1` and `bus-2` in top-to-bottom order.
Control signals can form loops. They do not affect the power columns.

| Environment option | Default | Effect |
| --- | --- | --- |
| `a` | 8mm | Standard symbol unit |
| `gap` | 12mm | Space between columns |
| `branch gap` | 12mm | Space between bodies in a column |
| `row gap` | 8mm | Space before the next control row |

Give each control element an alignment target or a fixed position.
Use `inverse of` or `under` to align centers in successive rows.
The layout separates automatic controls that compete for the same space.
Use these declarations as replacements when adjusting an existing drawing.

```latex
\EMRsource[width=22mm] (dc) at (0,0) {DC};
\EMRconversion[scale=1.1] (ch) [xshift=3mm] {Chopper};
\EMRcontroller[width=9mm,height=8mm] (ci) [inverse of=L,yshift=-2mm];
\EMRstrategy (ems) [under=ci] {Strategy};
```

Coordinates without units use centimetres. Other layout dimensions default
to millimetres. Supported units are mm, cm, in, pt and bp. Explicit width
and height override scaling. Offsets apply after positioning.

## Measurements and control

Use `tap` or `back tap` on a power pair to create a sensor. The sensor sits
one quarter of the way along the arrow by default. Set `tap pos` or
`back tap pos` to a fraction strictly between 0 and 1. Use the tap name
as the signal source. The signal starts at the sensor boundary.

```latex
\EMRpower[tap=il,tap pos=.3]{L}{load}{$i_L$}{$u_o$};
\EMRsignal{il}{ci-right}{$i_L$};
```

Use `left`, `right`, `top` or `bottom` after a block name. Declare the
reference first. Each control side fills from the lowest free port upward.
Use `via={|-}`, `via={-|}`, `via=straight` or `via=dogleg` (side ports)
to override signal routing. Use `label=left` or `pos=.3` to move text.
Outgoing branches fan out automatically. Set `route=straight` to override.

## Scope

Power pairs must form an acyclic graph and leave horizontal clearance.
The engine checks block bodies for overlaps. Check captions, labels and
crossings visually, especially at merging branches. Adjust offsets and
routes as needed. Use only EMR declarations inside `emrauto`. For native
TikZ paths or additional TikZ positioning keys, use a separate `emrpicture` in the same
document. Manual pictures continue to work with pdfLaTeX without Lua.

## License

The original software and documentation in this project are distributed under
the MIT License (see the LICENSE file in the repository or distribution root). Copyright (c) 2026 Bao-Huy Nguyen.

The license does not grant rights to third-party reference material or other
third-party content. The toolbox imposes no additional licensing requirements
on diagrams independently created by users with the toolbox.
