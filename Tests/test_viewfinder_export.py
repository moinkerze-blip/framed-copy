import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class ViewfinderExportTests(unittest.TestCase):
    def test_single_image_is_required_and_full_suite_stays_strict(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            label = "Sucher – Leerlauf"
            (root / "frame.png").write_bytes(b"\x89PNG\r\n\x1a\n")
            item = dict(exportedFileName="frame.png", suggestedHumanReadableName=label)
            manifest = root / "manifest.json"
            manifest.write_text(json.dumps([item]))
            command = [sys.executable, ".github/scripts/export_screenshots.py", folder]

            def export(target, *names):
                return subprocess.run(command + [str(root / target), "success", *names],
                                      capture_output=True).returncode

            self.assertEqual(export("single", label), 0)
            self.assertTrue((root / "single" / (label + ".png")).is_file())
            self.assertNotEqual(export("all"), 0)
            self.assertNotEqual(export("unknown", "missing"), 0)
            item["isAssociatedWithFailure"] = True
            manifest.write_text(json.dumps([item]))
            self.assertNotEqual(export("diagnostic", label), 0)
