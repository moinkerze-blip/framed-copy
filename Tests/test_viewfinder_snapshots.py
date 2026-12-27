from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from Tests.viewfinder_snapshots import MODELS, run, select_devices


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        self.phones = [dict(name=model, udid=str(i)) for i, model in enumerate(MODELS)]

    def test_latest_complete_runtime(self):
        devices = {"runtime.iOS-18-9": self.phones, "runtime.iOS-18-10": self.phones,
                   "runtime.iOS-26-0": self.phones[1:]}
        self.assertEqual(select_devices(devices)[0], "runtime.iOS-18-10")

    def test_no_substitute_or_unsupported_runtime(self):
        self.phones[0]["isAvailable"] = False
        with self.assertRaises(ValueError):
            select_devices({"runtime.iOS-18-0": self.phones, "runtime.iOS-16-4": [
                dict(d, isAvailable=True) for d in self.phones]})

    @patch("Tests.viewfinder_snapshots.subprocess.run")
    def test_empty_filter_cannot_pass(self, command):
        with tempfile.TemporaryDirectory() as folder, self.assertRaises(RuntimeError):
            run({"runtime.iOS-18-0": self.phones}, Path(folder))

    @patch("Tests.viewfinder_snapshots.subprocess.run")
    def test_each_device_has_its_own_result(self, command):
        def passed(args, **kwargs):
            kwargs["stdout"].write("Test Case '-[CameraUITests.CameraUITests testLaunchShowsCameraRoot]' passed (2 seconds).")
        command.side_effect = passed
        with tempfile.TemporaryDirectory() as folder:
            run({"runtime.iOS-18-0": self.phones}, Path(folder))
            self.assertEqual(command.call_count, 3)
            for i, call in enumerate(command.call_args_list):
                self.assertIn(f"platform=iOS Simulator,id={i}", call.args[0])
                self.assertIn(str(Path(folder) / (MODELS[i] + ".xcresult")), call.args[0])
