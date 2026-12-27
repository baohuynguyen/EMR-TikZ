"""Generate editable LaTeX from an emrauto TeX file or a JSON diagram."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

from layout import BANKS, STACKS, check_keys, endpoint, identifier, layout, number, outside_bend
from tex_input import parse_tex


HERE = Path(__file__).resolve().parent
SIDES = {"left", "right", "top", "bottom", "lt", "lb", "rt", "rb", "lm", "rm"}


def fmt(x):
    return f"{x:.5f}".rstrip("0").rstrip(".") or "0"


def opts(items):
    return "[" + ",".join(items) + "]" if items else ""


def legend_spans(blocks, unit):
    # Leave a small gap between neighbouring caption arrows on the same row.
    captions = [b for b in blocks.values() if b.spec.get("label")
                and b.kind not in ("source", "strategy")]
    for b in captions:
        top = b.y + b.height/2
        pitch = min((abs(b.x-other.x) for other in captions if other is not b
                     and abs(top - other.y - other.height/2) < 1), default=float("inf"))
        if 1.5 < pitch < 3*unit + 1.5:
            yield b.name, (pitch - 1.5)/unit


def symbol(b, span=None):
    spec = b.spec
    keys = ["model"] if spec.get("model") else []
    if span is not None:
        keys.append("span=" + fmt(span))
    if b.kind in STACKS | BANKS:
        keys.append(f"branches={b.count}")
    for key in ("scale", "width", "height"):
        if key in spec:
            keys.append(key + "=" + fmt(spec[key]) + ("" if key == "scale" else "mm"))
    label = " {" + spec["label"] + "}" if spec.get("label") else ""
    return (rf"\EMR{b.kind}{opts(keys)} ({b.name}) "
            rf"at ({fmt(b.x)}mm,{fmt(b.y)}mm){label};")


def power(link, blocks, taps):
    src, dst = link["from"], link["to"]
    a, i = endpoint(src, blocks)
    b, j = endpoint(dst, blocks)
    if b.x-a.x <= (a.width+b.width)/2:
        raise ValueError(f"Leave a horizontal gap from {src} to {dst}")
    src, dst = src.replace(":", "-"), dst.replace(":", "-")
    args = []
    route = link.get("route", "auto")
    if route not in ("auto", "straight", "fan"):
        raise ValueError(f"Invalid power route {route!r}")
    diff = a.y + a.branch_y(i) - b.y - b.branch_y(j)
    fan = route == "fan" or (route == "auto" and a.kind in STACKS | BANKS and abs(diff) > .01)
    if fan:
        args.append("fan")
    for key, pos, labelpos in (("tap", "tap pos", "pos"), ("back_tap", "back tap pos", "back pos")):
        if key in link:
            name = identifier(link[key])
            if name in taps or name in blocks:
                raise ValueError(f"Duplicate tap {name}")
            fraction = number(link.get(key + "_pos", .25), key + "_pos")
            if not 0 < fraction < 1:
                raise ValueError("Tap positions must be between 0 and 1")
            args.extend([("tap" if key == "tap" else "back tap") + "=" + name,
                         f"{pos}={fmt(fraction)}", labelpos + ("=.7" if fraction < .5 else "=.3")])
            taps.append(name)
    if a.spec.get("model") and b.spec.get("model"):
        args.extend(["action=emr/signal", "reaction=emr/signal"])
    return (rf"\EMRpower{opts(args)}{{{src}}}{{{dst}}}"
            rf"{{{link.get('action', '')}}}{{{link.get('reaction', '')}}};")


def port(ref, blocks):
    name, _, side = ref.partition(".")
    block, index = endpoint(name, blocks)
    if side not in SIDES:
        raise ValueError(f"Invalid signal port {ref!r}. Use block.side")
    if side in ("lm", "rm") and block.kind not in {
            "controller", "inversion", "invamplifier", "invswitch", "invcoupling",
            "strategy", "adaptation", "invadaptation"}:
        raise ValueError(f"No middle port {ref}")
    if ":" in name and block.kind in BANKS and side in ("top", "bottom"):
        raise ValueError(f"Use a side port on switch branch {ref}")
    return name.replace(":", "-") + "-" + side, block, side


def signal(link, blocks, taps):
    check_keys(link, "from to kind label optional route label_side", "signal")
    start, end = link["from"], link["to"]
    dst, target, side = port(end, blocks)
    kind = link.get("kind", "signal")
    if kind not in ("signal", "criterion", "tuning"):
        raise ValueError(f"Unknown signal kind {kind!r}")
    vertical = side in ("top", "bottom")
    if start in taps:
        src = start
        route = "-|" if vertical else "|-"
    else:
        src, source, origin = port(start, blocks)
        aligned = abs(source.x-target.x if vertical else source.y-target.y) < .01
        route = "straight" if aligned else ("-|" if vertical else "|-")
        if not aligned and not vertical and origin not in ("top", "bottom"):
            route = "dogleg"
    route = link.get("route", route)
    if route not in ("straight", "|-", "-|", "dogleg"):
        raise ValueError(f"Invalid signal route {route!r}")
    args = []
    if route == "dogleg":
        if start in taps or vertical or origin in ("top", "bottom"):
            raise ValueError("A dogleg needs horizontal block ports")
        if origin[0] == side[0]:
            mid = fmt(outside_bend(source, target, blocks, 1 if side[0] == "r" else -1))
        else:
            mid = fmt((source.x + target.x)/2)
        args.append("via={-- (" + mid + "mm,0mm |- " + src + ") |-}")
        args.append("pos=.75")
    elif route != "straight":
        path = route
        # If the top output lies under the controller, turn in the free
        # space between rows before approaching the requested side.
        if (start not in taps and "route" not in link and source.kind == "strategy"
                and origin == "top" and not vertical):
            direction = 1 if side[0] == "r" else -1
            space = target.y - source.y - (target.height + source.height)/2
            if space > 0 and direction*(source.x-target.x) < target.width/2 + 2:
                dx = outside_bend(source, target, blocks, direction) - source.x
                path = f"-- ++(0mm,{fmt(space/2)}mm) -- ++({fmt(dx)}mm,0mm) |-"
        args.append("via={" + path + "}")
        args.append("pos=.75" if kind == "criterion" and route == "|-" else "pos=.25")
    if not isinstance(link.get("optional", False), bool):
        raise ValueError("optional must be boolean")
    if link.get("optional"):
        args.append("style=emr/optional")
    default = "right" if ((route == "|-" and kind != "criterion")
                          or (vertical and route == "straight")) else "below"
    label_side = link.get("label_side", default)
    if label_side not in {"above", "below", "left", "right"}:
        raise ValueError(f"Invalid label side {label_side!r}")
    args.append("label=" + label_side)
    return rf"\EMR{kind}{opts(args)}{{{src}}}{{{dst}}}{{{link.get('label', '')}}};"


def render(data):
    blocks = layout(data)
    taps = []
    lines = [r"\documentclass[border=5pt]{standalone}", r"\usepackage{mathptmx}",
             r"\usepackage{emr}", r"\begin{document}",
             r"\begin{emrpicture}[a=" + fmt(data.get("unit", 8)) + "mm]",
             "% Block positions in millimetres"]
    spans = dict(legend_spans(blocks, data.get("unit", 8)))
    lines.extend(symbol(b, spans.get(b.name)) for b in blocks.values())
    lines.append("% Power pairs")
    lines.extend(power(link, blocks, taps) for link in data.get("power", []))
    lines.append("% Measurements and control signals")
    lines.extend(rf"\EMRsensor{{{name}}};" for name in taps)
    lines.extend(signal(link, blocks, taps) for link in data.get("signals", []))
    return "\n".join(lines + [r"\end{emrpicture}", r"\end{document}", ""])


def compile_pdf(tex, style_dir):
    engine = shutil.which("pdflatex")
    if not engine or not (style_dir / "emr.sty").is_file():
        raise ValueError("PDF output needs pdflatex and emr.sty. Check --style-dir.")
    build = HERE / "build" / tex.stem
    build.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env.update(TEMP=str(build), TMP=str(build), TMPDIR=str(build))
    env["TEXINPUTS"] = str(style_dir.resolve()) + os.pathsep + env.get("TEXINPUTS", "")
    result = subprocess.run([engine, "-no-shell-escape", "-halt-on-error",
                             "-interaction=nonstopmode", "-file-line-error", str(tex)],
                            cwd=build, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if result.returncode:
        raise ValueError(result.stdout.decode(errors="replace")[-1600:])
    pdf = tex.with_suffix(".pdf")
    shutil.copyfile(build / pdf.name, pdf)
    print(pdf)


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate JSON key {key!r}")
        result[key] = value
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", nargs="+", type=Path, help="Trusted .tex or .json diagrams")
    parser.add_argument("--pdf", action=argparse.BooleanOptionalAction, default=None,
                        help="Compile PDF (default for .tex input)")
    parser.add_argument("--style-dir", type=Path, default=HERE.parent / "latex")
    parser.add_argument("--output", type=Path, default=HERE / "output", help="Output directory")
    args = parser.parse_args()
    failed = False
    if len({p.stem.casefold() for p in args.inputs}) != len(args.inputs):
        parser.error("Input filenames must have distinct stems")
    for path in args.inputs:
        try:
            source = path.read_text(encoding="utf-8-sig")
            is_tex = path.suffix.lower() == ".tex"
            if is_tex:
                data = parse_tex(source)
            elif path.suffix.lower() == ".json":
                data = json.loads(source, object_pairs_hook=unique_keys)
            else:
                raise ValueError("Expected a .tex or .json file")
            document = render(data)
            tex = args.output.resolve() / (path.stem + ".tex")
            if tex.resolve() == path.resolve():
                raise ValueError("Choose another --output directory to preserve the source")
            tex.parent.mkdir(parents=True, exist_ok=True)
            tex.write_text(document, encoding="utf-8")
            print(tex)
            if args.pdf is True or (args.pdf is None and is_tex):
                compile_pdf(tex, args.style_dir)
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            print(f"{path}: {exc}", file=sys.stderr)
            failed = True
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
