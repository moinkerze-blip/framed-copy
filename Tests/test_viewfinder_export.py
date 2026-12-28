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


class PartialRunTests(unittest.TestCase):
    def simulate(self, missing=False):
        import runpy
        from unittest.mock import patch
        from Tests.viewfinder_snapshots import MODELS

        script = runpy.run_path(".github/scripts/viewfinder_ci.py")
        with tempfile.TemporaryDirectory() as folder:
            def capture(devices, root):
                for model in MODELS:
                    (root / (model + ".xcresult")).mkdir()
                raise RuntimeError("SE exit 65")

            real_run = subprocess.run

            def export(args, **kwargs):
                if args[0] != "xcrun":
                    return real_run(args, **kwargs)
                output = Path(args[-1])
                output.mkdir()
                if missing and output.name.startswith(MODELS[0]):
                    raise subprocess.CalledProcessError(1, args)
                (output / "frame.png").write_bytes(b"\x89PNG\r\n\x1a\n")
                item = dict(exportedFileName="frame.png", suggestedHumanReadableName="Sucher – Leerlauf")
                (output / "manifest.json").write_text(json.dumps([item]))

            runtime = dict(identifier="runtime.iOS-18-0", version="18.0", isAvailable=True)
            responses = [json.dumps({"runtimes": [runtime]}), "SE", "15", "Max"]
            with patch.dict("os.environ", RUNNER_TEMP=folder), \
                    patch.dict(script["main"].__globals__, run=capture), \
                    patch("subprocess.check_output", side_effect=responses), \
                    patch("subprocess.run", side_effect=export):
                with self.assertRaisesRegex(RuntimeError, "SE exit 65") as error:
                    script["main"]()
            images = Path(folder) / "viewfinder" / "images"
            expected = MODELS[1:] if missing else MODELS
            self.assertEqual({p.stem for p in images.glob("*.png")}, set(expected))
            if missing:
                self.assertIn(MODELS[0], str(error.exception))

    def test_failed_test_preserves_three_images_and_failure(self):
        self.simulate()

    def test_failed_export_does_not_block_remaining_models(self):
        self.simulate(missing=True)
