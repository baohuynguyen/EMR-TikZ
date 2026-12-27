# Semi-automatic EMR layout

Open [MyDiagram.tex](MyDiagram.tex) in a text editor. Run this command from
the Python directory using Python 3.10 or later.

```powershell
python emr_layout.py MyDiagram.tex
```

Open [output/MyDiagram.pdf](output/MyDiagram.pdf) to review the result.
Edit the original file and rerun the command. To fine-tune individual paths,
copy [output/MyDiagram.tex](output/MyDiagram.tex) before editing it.
Regeneration replaces the output files. For Overleaf, upload the generated
TeX file and the toolbox file `emr.sty`. The input environment is read by
Python and is not a standalone document for pdfLaTeX.

### A minimal input

```latex
\begin{emrauto}[a=8mm,spacing=small]
  \EMRsource (bat) {Battery};
  \EMRconversion (ch) {Chopper};
  \EMRaccumulation (L) {Inductor};
  \EMRpower{bat}{ch}{$u_b$}{$i_b$};
  \EMRpower{ch}{L}{$u_h$}{$i_L$};
  \EMRcontroller (ci) [inverse of=L];
  \EMRinversion (inv) [inverse of=ch];
  \EMRsignal{ci-left}{inv-right}{$u_{h,\mathrm{ref}}$};
  \EMRtuning{inv-top}{ch-bottom}{$d$};
\end{emrauto}
```

Use one environment per file. End each command with a semicolon. The reader
supports a subset of the toolbox syntax and preserves LaTeX inside labels.
Only compile trusted input. Arbitrary TikZ paths, document preambles and
macro definitions belong in the generated copy.

- Set `a`, `gap`, `row gap` and `branch gap` on the environment.
- Set `model`, `branches`, `scale`, `width` and `height` before the identifier.
  Use `[inverse of=L]` or `[under=ci]` for alignment. Use `at (2,0)` for a
  fixed position in centimetres or supply explicit units. Offsets such as
  `[xshift=2mm,yshift=-1mm]` move a block relative to its calculated position.
- Use `bus-1`, `bus-2` for branches. Power options include `fan`, `tap`,
  `tap pos`, `back tap` and `back tap pos`. Named taps create sensors automatically.
- Use `\EMRsignal`, `\EMRtuning` and `\EMRcriterion` with ports such as
  `ci-right`. Declare reference inputs first. Options include `via={|-}`,
  `via={-|}`, `label=left` and `style=emr/optional`.

See [Parallel.tex](examples/Parallel.tex) for a coupling and
[ManualOffsets.tex](examples/ManualOffsets.tex) for manual adjustments.
Run `python emr_layout.py examples/Parallel.tex` to try another diagram.

Use `--no-pdf` to generate only TeX without a TeX installation.
PDF generation uses pdfLaTeX and `../latex/emr.sty`. Override the package
directory with `--style-dir PATH` or the output directory with `--output PATH`.
Run `python -B -m unittest discover -s tests` for tests or `.\check.ps1`
for tests and PDF compilation.

The following reference uses internal field names. In TeX, use `a` for
`unit`, spaces in place of underscores in option names, and `xshift`
and `yshift` for `shift`.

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

## Placement rules

All lengths are in millimetres. Positive x points right and positive y points up.

| Field | Default | Meaning |
| --- | --- | --- |
| `unit` | 8 | Standard symbol size, corresponding to `a` in the toolbox |
| `spacing` | small | Preset for all three clearances |
| `gap` | 12 | Horizontal clearance between successive power columns |
| `branch_gap` | 12 | Vertical clearance between branch bodies in a column |
| `row_gap` | 8 | Clearance between the model and successive control rows |
| `under` | omitted | Align a controller, inversion, estimator or strategy with the named block |
| `at` | automatic | Fix the block centre at `[x, y]` |
| `shift` | `[0, 0]` | Add `[dx, dy]` to the automatic or fixed position |
| `scale` | 1 | Multiply both standard dimensions |
| `width` and `height` | standard | Override each dimension independently after scaling |

Each power pair defines one left-to-right precedence constraint. The
reaction is drawn automatically in reverse. The longest incoming path
determines the column. Numbered coupling branches determine sibling order.
Blocks declared with `under` occupy successive rows. Two automatic control
blocks that need the same horizontal space are placed in separate rows.
The algorithm rejects overlapping block bodies, circular dependencies and
power links without horizontal clearance. A fixed coordinate takes priority
over automatic placement. Shifts are applied last. Following columns use
the actual right edge of the preceding column.

## Optional JSON interface

Block names start with an ASCII letter and may contain letters, digits
and underscores. Types match the lowercase suffixes of the toolbox commands.

- Physical types include `source`, `conversion`, `accumulation`, `transducer`,
  `coupling`, `multicoupling`, `switch`, `amplifier` and `adaptation`.
- Control types include `controller`, `inversion`, `invcoupling`, `invswitch`,
  `invamplifier`, `invadaptation` and `strategy`. Specify `under` or `at` for each.
- Set `model` to `true` for a model or estimator. Set `branches` on couplings
  and switches. Use `bus:1`, `bus:2` and so on to address individual branches.
- Each `power` entry has `from` and `to`, and optional `action` and `reaction`
  labels. Set `route` to `auto`, `fan` or `straight`. A named `tap` or
  `back_tap` creates a sensor on the corresponding path. Choose its fractional
  position with `tap_pos` or `back_tap_pos`, strictly between 0 and 1.
- Each `signals` entry connects a tap name or a port such as `ci.left` to
  a port such as `inv.right`. Ports also include `top`, `bottom`, `lt`,
  `lb`, `rt` and `rb`. Control parallelograms have `lm` and `rm`.
  Declare reference inputs first. The toolbox allocates side inputs from
  bottom to top. Use `kind` values `signal`, `tuning` or `criterion`.
  Set `optional` to `true` for a dashed line. Use `label` for text and
  `label_side` for `above`, `below`, `left` or `right`. Override signal routing
  with `straight`, `|-`, `-|` or `dogleg` between side ports.
- Escape LaTeX backslashes in JSON. For example, `"$\\Omega_m$"` produces
  the motor speed symbol.

## Scope of this prototype

The program handles acyclic power graphs and allows feedback through
signal links. It uses the declared directions, branch numbers, ports and
`under` relationships. It does not infer control laws or import arbitrary
TikZ files. The geometry check covers block bodies only. Long labels, dense
feedback paths, merging branches and obstacles can still require manual
adjustment. For a complex HIL diagram, use the generated TeX as a starting
point and refine the routes in TikZ.

## License

The original software and documentation in this project are distributed under
the [MIT License](../LICENSE). Copyright (c) 2026 Bao-Huy Nguyen.

The license does not grant rights to third-party reference material or other
third-party content. The toolbox imposes no additional licensing requirements
on diagrams independently created by users with the toolbox.
