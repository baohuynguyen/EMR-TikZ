import unittest

from emr_layout import render
from tex_input import parse_tex


class TexTests(unittest.TestCase):
    def test_preset_and_explicit_gap(self):
        body = r"\begin{emrauto}[spacing=large,gap=15mm]\EMRsource (s);\end{emrauto}"
        data = parse_tex(body)
        self.assertEqual((data["spacing"], data["gap"]), ("large", 15))
        self.assertEqual(render(parse_tex(body.replace("spacing=large,gap=15mm",""))),
                         render(parse_tex(body.replace("large,gap=15mm","small"))))

    def test_formula_and_comments(self):
        data = parse_tex(r"""
          \begin{emrauto}[gap=2cm]
            \EMRsource (s) {DC}; % ignored
            \EMRconversion (ch) {Chopper};
            \EMRpower[tap=u]{s}{ch}
              {$u_{\mathrm{bat,ref}}$}{$i$};
            \EMRsensor{u};
            \EMRcontroller (c) [inverse of=ch];
            \EMRsignal[via={|-}]{u}{c-left}{$u$};
          \end{emrauto}
        """)
        tex = render(data)
        self.assertEqual(data["gap"], 20)
        self.assertIn(r"$u_{\mathrm{bat,ref}}$", tex)
        self.assertEqual(tex.count(r"\EMRsensor{u}"), 1)
        self.assertNotIn("emrauto", tex)

    def test_dimensions(self):
        data = parse_tex(r"""\begin{emrauto}
          \EMRsource[width=2cm] (s) at (1,-2mm) [xshift=3mm] {DC};
          \end{emrauto}""")
        self.assertIn("at (13mm,-2mm)", render(data))

    def test_invalid_input(self):
        for body in [r"\EMRsource (s) {DC}", r"\EMRsource (s) {DC;",
                     r"\EMRsource (s); \EMRsource (s);", r"\EMRsensor{missing};",
                     r"\EMRsource[typo=1] (s);"]:
            with self.assertRaisesRegex(ValueError, "line"):
                parse_tex(r"\begin{emrauto}" + body + r"\end{emrauto}")
