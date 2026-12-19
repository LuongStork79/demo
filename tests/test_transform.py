import sys
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from apply_demo import TARGETS, transform

SOURCE = (ROOT / "CapabilityProbe.swift").read_text(encoding="utf-8")

class OverlayTests(unittest.TestCase):
    def test_reversible_for_both_targets(self):
        for kind, (_, anchor, _) in TARGETS.items():
            with self.subTest(kind=kind):
                raw = "import SwiftUI\n" + anchor + "    // original code\n"
                output = transform(raw, kind, SOURCE)
                self.assertEqual(output.count("private struct SSResearchCapabilityProbeView"), 1)
                self.assertEqual(output.count("NavigationLink(destination: SSResearchCapabilityProbeView())"), 1)
                self.assertEqual(transform(output, kind, SOURCE), output)
                self.assertEqual(transform(output, kind, SOURCE, remove=True), raw)
    def test_unknown_anchor_is_rejected(self):
        for kind in TARGETS:
            with self.assertRaises(ValueError):
                transform("no anchor", kind, SOURCE)
    def test_partial_marker_is_rejected(self):
        for kind in TARGETS:
            with self.assertRaises(ValueError):
                transform("// BEGIN SSResearchCapabilityProbe (local demo)\n", kind, SOURCE)
    def test_duplicate_anchor_is_rejected(self):
        for kind, (_, anchor, _) in TARGETS.items():
            with self.assertRaises(ValueError):
                transform(anchor * 2, kind, SOURCE)
    def test_no_claim_of_bypass(self):
        self.assertIn("3-app bypass: NOT VERIFIED", SOURCE)
        self.assertIn("Erosion-specific access: NOT TESTED", SOURCE)
        self.assertIn("System metadata mutation: NOT ATTEMPTED", SOURCE)

if __name__ == "__main__":
    unittest.main()
