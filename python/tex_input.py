"""Parse a single declarative emrauto environment without executing TeX."""
import re

from layout import TYPES, identifier


def length(text, default="mm"):
    match = re.fullmatch(r"([+-]?(?:\d+(?:\.\d*)?|\.\d+))\s*(mm|cm|pt|in)?", text.strip())
    if not match:
        raise ValueError(f"Expected a length, got {text!r}")
    return float(match[1]) * {"mm": 1, "cm": 10, "pt": 25.4/72.27, "in": 25.4}[match[2] or default]


class Reader:
    def __init__(self, text):
        self.text = re.sub(r"(?<!\\)%[^\n]*", "", text)
        self.pos = 0

    def take(self, pattern, required=True):
        match = re.compile(r"\s*(" + pattern + ")").match(self.text, self.pos)
        if match:
            self.pos = match.end()
            return match[1]
        if required:
            raise ValueError(f"Expected {pattern} near {self.text[self.pos:].strip()[:40]!r}")

    def group(self, opening="{", optional=False):
        if not self.take(re.escape(opening), not optional):
            return None
        closing = {"{": "}", "[": "]", "(": ")"}[opening]
        start = self.pos
        depth = 1
        while self.pos < len(self.text):
            c = self.text[self.pos]
            self.pos += 1
            if c == "\\":
                self.pos += 1
            elif c == "{" and opening != "{":
                self.pos -= 1
                self.group()
            elif c == opening:
                depth += 1
            elif c == closing:
                depth -= 1
                if not depth:
                    return self.text[start:self.pos-1].strip()
        raise ValueError(f"Missing closing {closing}")

    def options(self):
        raw = self.group("[", True) or ""
        result = {}
        for item in raw.split(","):
            if not item.strip():
                continue
            key, sep, val = item.partition("=")
            key = key.strip()
            if key in result:
                raise ValueError(f"Repeated option {key}")
            val = val.strip()
            result[key] = val[1:-1] if val.startswith("{") and val.endswith("}") else val if sep else "true"
        return result


def boolean(value):
    if value not in ("true", "false"):
        raise ValueError(f"Expected true or false, got {value!r}")
    return value == "true"


def rename(options, mapping):
    result = {}
    for key, value in options.items():
        if key not in mapping:
            raise ValueError(f"Unsupported option {key!r}")
        name, convert = mapping[key]
        result[name] = convert(value)
    return result


def port_name(ref):
    ref = re.sub(r"-(\d+)(?=-|$)", r":\1", ref)
    return ref.replace("-", ".")


def parse_tex(text):
    reader = Reader(text)
    try:
        return read_diagram(reader)
    except ValueError as exc:
        line = reader.text.count("\n", 0, reader.pos) + 1
        raise ValueError(f"line {line}: {exc}") from exc


def read_diagram(r):
    r.take(r"\\begin\s*\{emrauto\}")
    data = rename(r.options(), {"a": ("unit", length), "spacing": ("spacing", str), "gap": ("gap", length),
                                "row gap": ("row_gap", length), "branch gap": ("branch_gap", length)})
    blocks, power, signals = {}, [], []
    sensors = set()
    while not r.take(r"\\end\s*\{emrauto\}", False):
        cmd = r.take(r"\\EMR[a-z]+")[4:]
        options = r.options()
        if cmd in TYPES:
            name = identifier(r.group("("))
            if name in blocks:
                raise ValueError(f"Duplicate block {name}")
            if r.take(r"at\b", False):
                options["at"] = r.group("(")
            placement = r.options()
            if options.keys() & placement.keys():
                raise ValueError(f"Repeated option for {name}")
            options.update(placement)
            shift = [length(options.pop(key, "0")) for key in ("xshift", "yshift")]
            spec = rename(options, {
                "width": ("width", length), "height": ("height", length),
                "scale": ("scale", float), "branches": ("branches", int),
                "model": ("model", boolean), "under": ("under", str),
                "inverse of": ("under", str),
                "at": ("at", lambda s: [length(x, "cm") for x in s.split(",")]),
            })
            if any(shift):
                spec["shift"] = shift
            spec["type"] = cmd
            spec["label"] = r.group(optional=True) or ""
            blocks[name] = spec
        elif cmd == "power":
            link = rename(options, {
                "tap": ("tap", str), "back tap": ("back_tap", str),
                "tap pos": ("tap_pos", float), "back tap pos": ("back_tap_pos", float),
                "fan": ("route", lambda v: "fan" if boolean(v) else "straight"),
                "route": ("route", str),
            })
            link.update({"from": port_name(r.group()), "to": port_name(r.group()),
                         "action": r.group(), "reaction": r.group()})
            power.append(link)
        elif cmd in ("signal", "tuning", "criterion"):
            if options.get("style") == "emr/optional":
                options.pop("style")
                options["optional"] = "true"
            link = rename(options, {"via": ("route", str), "label": ("label_side", str),
                                    "optional": ("optional", boolean)})
            link.update({"from": port_name(r.group()), "to": port_name(r.group()),
                         "kind": cmd, "label": r.group()})
            signals.append(link)
        elif cmd == "sensor" and not options:
            sensors.add(r.group())
        else:
            raise ValueError(f"Unsupported command or options for \\EMR{cmd}")
        r.take(";")
    if r.text[r.pos:].strip():
        raise ValueError("Expected a single emrauto environment")
    for link in power:
        sensors.discard(link.get("tap"))
        sensors.discard(link.get("back_tap"))
    if sensors:
        raise ValueError(f"Unknown sensor taps {sorted(sensors)}")
    return dict(data, blocks=blocks, power=power, signals=signals)
