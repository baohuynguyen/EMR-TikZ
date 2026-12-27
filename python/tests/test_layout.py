"""Run from python/ with python -B -m unittest discover -s tests -v."""
import json
from pathlib import Path
import unittest

from emr_layout import render, unique_keys
from layout import layout


def example(name):
    path = Path(__file__).resolve().parents[1] / "examples" / (name + ".json")
    return json.loads(path.read_text(encoding="utf-8"))


class LayoutTests(unittest.TestCase):
    def test_power_chain_and_control_alignment(self):
        data = example("buck")
        b = layout(data)
        self.assertEqual([b[k].x for k in ("dc", "ch", "L", "C", "load")],
                         [0, 24, 42, 58, 80])
        self.assertEqual(b["ci"].x, b["L"].x)
        self.assertEqual(b["cv"].x, b["ems"].x)
        self.assertLess(b["ems"].y, b["cv"].y)
        self.assertEqual(b["ci"].y, b["inv"].y)

    def test_branch_number_not_declaration_order(self):
        data = example("branches")
        data["blocks"] = dict(reversed(data["blocks"].items()))
        data["power"].reverse()
        b = layout(data)
        self.assertGreater(b["a"].y, b["b"].y)
        self.assertEqual(b["a"].y, b["one"].y)
        self.assertEqual(b["b"].y, b["two"].y)
        self.assertAlmostEqual(b["dc"].y, b["bus"].y + b["bus"].branch_y(1))
        self.assertEqual(render(data).count(r"\EMRpower[fan]"), 2)

    def test_automatic_controls_in_shared_column(self):
        data = example("branches")
        data["blocks"]["ctrlA"] = {"type": "inversion", "under": "a"}
        data["blocks"]["ctrlB"] = {"type": "inversion", "under": "b"}
        b = layout(data)
        self.assertEqual(b["ctrlA"].x, b["ctrlB"].x)
        self.assertGreater(abs(b["ctrlA"].y - b["ctrlB"].y), 9)

    def test_pin_shift_and_dimensions(self):
        data = example("custom")
        data["blocks"]["bat"]["at"] = [5, 7]
        b = layout(data)
        self.assertEqual((b["bat"].x, b["bat"].y), (5, 7))
        self.assertEqual(b["drive"].x, 5 + 11 + 16 + 4)
        self.assertEqual(b["gear"].x-b["drive"].x, 4 + 16 + 4 + 4)
        self.assertEqual(b["inv"].x, b["gear"].x - 2)
        self.assertEqual(b["inv"].width, 10)
        self.assertEqual(b["strategy"].x, b["inv"].x)

    def test_spacing(self):
        for name, gap, row, branch in [("small", 12, 8, 12), ("medium", 16, 13, 14),
                                       ("large", 21, 19, 16)]:
            b = layout(dict(example("buck"), spacing=name))
            self.assertEqual(b["ch"].x, 12 + gap)
            self.assertEqual(b["ems"].y, -2*(8 + row))
            p = layout(dict(example("branches"), spacing=name))
            self.assertEqual(p["a"].y - p["b"].y, 9 + branch)
            self.assertGreaterEqual(p["a"].x - p["bus"].x, 12 + 18.8 - 1e-5)
        b = layout(dict(example("buck"), gap=17, row_gap=9))
        self.assertEqual((b["ch"].x, b["ems"].y), (29, -34))
        with self.assertRaisesRegex(ValueError, "spacing"):
            layout(dict(example("buck"), spacing="unknown"))

    def test_strategy_routes(self):
        data = example("buck")
        tex = render(data)
        self.assertIn("(80mm,0mm |- ems-right) |-", tex)
        self.assertLess(tex.index("{ems-right}{cv-right}"), tex.index("{uc}{cv-right}"))
        self.assertIn("span=1.8125", tex)
        data["signals"][3]["from"] = "ems.top"
        self.assertIn("++(0mm,4mm) -- ++(22mm,0mm) |-", render(data))
        data["blocks"]["ems"]["under"] = "load"
        self.assertLess(layout(data)["ems"].y, layout(data)["cv"].y)
        self.assertIn(r"\EMRcriterion[via={|-},pos=.75,label=below]", render(data))
        self.assertIn(r"\EMRcriterion[label=right]{strategy-top}{inv-bottom}", render(example("custom")))

    def test_sensor_order_and_original_style(self):
        tex = render(example("buck"))
        self.assertLess(tex.index(r"\EMRsensor{il}"), tex.index("{il}{ci-right}"))
        self.assertLess(tex.index("{cv-left}{ci-right}"), tex.index("{il}{ci-right}"))
        self.assertIn(r"\usepackage{emr}", tex)
        self.assertIn(r"\EMRtuning", tex)
        self.assertIn(r"\EMRcriterion", tex)

    def test_reaction_measurement(self):
        data = example("buck")
        data["power"][1]["back_tap"] = "current"
        self.assertIn(r"\EMRsensor{current}", render(data))
        data["power"][1]["back_tap"] = "il"
        with self.assertRaisesRegex(ValueError, "Duplicate tap"):
            render(data)

    def test_invalid_topology(self):
        data = example("branches")
        data["power"][1]["from"] = "bus:3"
        with self.assertRaisesRegex(ValueError, "Invalid branch"):
            render(data)
        data = example("buck")
        data["power"].append({"from": "load", "to": "dc"})
        with self.assertRaisesRegex(ValueError, "Power cycle"):
            render(data)
        data = example("buck")
        data["blocks"]["cv"]["under"] = "ems"
        with self.assertRaisesRegex(ValueError, "Circular"):
            render(data)

    def test_invalid_manual_constraints(self):
        data = example("buck")
        data["blocks"]["ci"]["at"] = [0, 0]
        with self.assertRaisesRegex(ValueError, "Overlapping blocks"):
            render(data)
        data = example("custom")
        data["blocks"]["bat"]["width"] = -1
        with self.assertRaisesRegex(ValueError, "width"):
            render(data)

    def test_input_errors(self):
        with self.assertRaisesRegex(ValueError, "Duplicate JSON key"):
            json.loads('{"a": 1, "a": 2}', object_pairs_hook=unique_keys)
        data = example("buck")
        data["signals"][0]["to"] = "missing.top"
        with self.assertRaisesRegex(ValueError, "Unknown block"):
            render(data)
        data["signals"][0]["to"] = "ch.unknown"
        with self.assertRaisesRegex(ValueError, "Invalid signal port"):
            render(data)

    def test_repeatable_output(self):
        for name in ("buck", "branches", "custom"):
            data = example(name)
            self.assertEqual(render(data), render(data))
