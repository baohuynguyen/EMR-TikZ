"""Geometry in millimetres, independent of TeX and the rendering backend."""
from collections import defaultdict
from dataclasses import dataclass
from graphlib import CycleError, TopologicalSorter
from itertools import combinations
from math import isfinite
import re


STACKS = {"coupling", "multicoupling", "invcoupling"}
BANKS = {"switch", "invswitch"}
CONTROL = {"controller", "inversion", "invcoupling", "invswitch",
           "invamplifier", "invadaptation", "strategy"}
TYPES = CONTROL | {"source", "accumulation", "conversion", "transducer",
                   "coupling", "multicoupling", "switch", "amplifier", "adaptation"}
# Horizontal, control-row and branch clearances in mm. Keep in sync with Lua.
SPACING = {"small": (12, 8, 12), "medium": (16, 13, 14), "large": (21, 19, 16)}


def number(value, field, positive=False):
    if (type(value) not in (int, float) or not isfinite(value)
            or (positive and value <= 0)):
        raise ValueError(f"Invalid {field}: {value!r}")
    return value


def pair(value, field):
    if not isinstance(value, list) or len(value) != 2:
        raise ValueError(f"{field} needs [x, y] in mm")
    return tuple(number(v, field) for v in value)


def check_keys(obj, allowed, context):
    if not isinstance(obj, dict):
        raise ValueError(f"{context} must be an object")
    extra = obj.keys() - set(allowed.split())
    if extra:
        raise ValueError(f"Unknown {context} options: {sorted(extra)}")


def identifier(name):
    if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name):
        raise ValueError(f"Invalid identifier: {name!r}")
    return name


@dataclass
class Block:
    name: str
    kind: str
    spec: dict
    width: float
    height: float
    count: int
    x: float = 0
    y: float = 0

    def place(self, x, y):
        if "at" in self.spec:
            x, y = pair(self.spec["at"], self.name + ".at")
        dx, dy = pair(self.spec.get("shift", [0, 0]), self.name + ".shift")
        self.x, self.y = x + dx, y + dy

    def branch_y(self, index):
        if self.kind in STACKS:
            return self.height * (self.count + 1 - 2 * index) / (2 * self.count + 1)
        if self.kind in BANKS and index:
            return self.height * ((self.count + 1) / 2 - index) / self.count
        return 0


def block(name, spec, unit):
    identifier(name)
    check_keys(spec, "type label model under at shift scale width height branches", name)
    kind = spec["type"]
    if kind not in TYPES:
        raise ValueError(f"Unknown element type {kind!r} for {name}")
    if not isinstance(spec.get("model", False), bool):
        raise ValueError(f"{name}.model must be boolean")
    count = spec.get("branches", 2 if kind in STACKS | BANKS else 1)
    if (type(count) is not int or count < (2 if kind in STACKS else 1)
            or ("branches" in spec and kind not in STACKS | BANKS)):
        raise ValueError(f"Invalid branch count for {name}")
    a = unit * number(spec.get("scale", 1), "scale", True)
    w = {"source": 2, "accumulation": .5, "strategy": 3, "coupling": 5/3,
         "invcoupling": 1.25, "invswitch": 1.5 + count/4}.get(kind, 1)
    h = 1 + (count - 1) * 2/3 if kind in STACKS else count
    return Block(name, kind, spec, number(spec.get("width", a*w), "width", True),
                 number(spec.get("height", a*h), "height", True), count)


def endpoint(ref, blocks):
    name, sep, suffix = ref.partition(":")
    if name not in blocks:
        raise ValueError(f"Unknown block {name!r}")
    b = blocks[name]
    if sep:
        if (b.kind not in STACKS | BANKS or not suffix.isdecimal()
                or not 1 <= int(suffix) <= b.count):
            raise ValueError(f"Invalid branch {ref!r}")
        return b, int(suffix)
    return b, 1 if b.kind in STACKS else 0


def layout(data):
    check_keys(data, "unit spacing gap row_gap branch_gap blocks power signals", "diagram")
    spacing = data.get("spacing", "small")
    if not isinstance(spacing, str) or spacing not in SPACING:
        raise ValueError("Invalid spacing. Use small, medium or large.")
    unit, gap, row_gap, lane = [
        number(data.get(key, default), key, True)
        for key, default in zip(("unit", "gap", "row_gap", "branch_gap"), (8, *SPACING[spacing]))
    ]
    blocks = {k: block(k, v, unit) for k, v in data["blocks"].items()}
    if not blocks:
        raise ValueError("At least one block is required")
    plant = {k: b for k, b in blocks.items() if b.kind not in CONTROL and "under" not in b.spec}
    if not plant:
        raise ValueError("A diagram needs a physical element")
    parents = {k: [] for k in plant}
    outgoing = defaultdict(list)
    fan_targets = set()
    for link in data.get("power", []):
        check_keys(link, "from to action reaction tap back_tap tap_pos back_tap_pos route", "power")
        a, i = endpoint(link["from"], blocks)
        b, j = endpoint(link["to"], blocks)
        if a.name not in plant or b.name not in plant:
            raise ValueError("Power links require two physical elements")
        parents[b.name].append((a.name, i, j))
        outgoing[a.name].append((b.name, j, i))
        route = link.get("route", "auto")
        if route == "fan" or (route == "auto" and a.kind in STACKS | BANKS):
            fan_targets.add(b.name)
    # Each pair is one precedence constraint, regardless of reaction direction.
    try:
        order = list(TopologicalSorter({n: [p[0] for p in ps]
                                        for n, ps in parents.items()}).static_order())
    except CycleError as exc:
        raise ValueError(f"Power cycle: {' -> '.join(exc.args[1])}") from exc
    ranks, columns = {}, defaultdict(list)
    for n in order:
        ranks[n] = max((ranks[p] + 1 for p, _, _ in parents[n]), default=0)
        columns[ranks[n]].append(plant[n])
    # Sort siblings by their physical branch number, including converging branches.
    right = 0
    for r, column in columns.items():
        def priority(b):
            if parents[b.name]:
                return min((-plant[p].y, i) for p, i, _ in parents[b.name])
            return (0, min((j for _, j, _ in outgoing[b.name]), default=0))

        column.sort(key=priority)
        width = max(b.width for b in column)
        clearance = gap
        if "gap" not in data and any(b.name in fan_targets for b in column):
            # The TikZ fan uses 1.2 units before its final labelled segment.
            clearance = max(gap, 1.2*unit + 8)
        x = right + clearance + width/2 if r else 0
        cursor = (sum(b.height for b in column) + lane*(len(column)-1))/2
        for b in column:
            y = cursor - b.height/2
            if len(column) == 1 and len(parents[b.name]) == 1:
                p, i, j = parents[b.name][0]
                y = plant[p].y + plant[p].branch_y(i) - b.branch_y(j)
            b.place(x, y)
            cursor -= b.height + lane
        right = max(b.x + b.width/2 for b in column)

    # Align inversions to their declared physical counterparts. Additional
    # "under" dependencies form lower rows, including supervisory strategies.
    pending = [b for b in blocks.values() if b.name not in plant]
    placed = set(plant)
    bottom = min(b.y - b.height/2 for b in plant.values())
    while pending:
        row = []
        # Supervisory blocks belong below all available local control rows,
        # even when their horizontal alignment refers to a physical block.
        local_ready = any(b.kind != "strategy" and
                          ("under" not in b.spec or b.spec["under"] in placed)
                          for b in pending)
        for b in pending:
            parent = b.spec.get("under")
            if parent is None:
                if "at" not in b.spec:
                    raise ValueError(f"{b.name} needs 'under' or 'at'")
            elif parent not in blocks:
                raise ValueError(f"Unknown alignment target {parent!r}")
            elif parent not in placed:
                continue
            if local_ready and b.kind == "strategy" and "at" not in b.spec:
                continue
            # Keep a common control row when possible. If two branches
            # share a column, put the next automatic control on a lower row.
            b.place(blocks[parent].x if parent else 0, 0)
            if "at" not in b.spec and any(
                    "at" not in other.spec and abs(b.x-other.x) < (b.width+other.width)/2
                    for other in row):
                continue
            row.append(b)
        if not row:
            raise ValueError("Circular 'under' constraints")
        y = bottom - row_gap - max(b.height for b in row)/2
        for b in row:
            parent = b.spec.get("under")
            b.place(blocks[parent].x if parent else 0, y)
            placed.add(b.name)
            pending.remove(b)
        bottom = min(bottom, *(b.y - b.height/2 for b in row))
    for a, b in combinations(blocks.values(), 2):
        if (abs(a.x-b.x) < (a.width+b.width)/2 - 1e-5
                and abs(a.y-b.y) < (a.height+b.height)/2 - 1e-5):
            raise ValueError(f"Overlapping blocks {a.name} and {b.name}. Adjust 'shift' or 'at'.")
    return blocks


def outside_bend(source, target, blocks, direction):
    """Route same-side links beyond both outlines, mirrored for left ports."""
    edge = max(direction*b.x + b.width/2 for b in (source, target))
    # Prefer a nearby power column for the vertical leg if it is clear.
    clearance = max(source.height, target.height)/2
    columns = [direction*b.x for b in blocks.values()
               if b.kind not in CONTROL and "under" not in b.spec
               and edge + clearance <= direction*b.x <= edge + 5*clearance]
    return direction * min(columns, default=edge + clearance)
