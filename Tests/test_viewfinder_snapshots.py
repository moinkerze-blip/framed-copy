from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from Tests.viewfinder_snapshots import MODELS, run, select_devices


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        types = ("iPhone-SE-3rd-generation", "iPhone-15", "iPhone-15-Pro-Max")
        self.phones = [dict(name=model, udid=str(i),
                            deviceTypeIdentifier="com.apple.CoreSimulator.SimDeviceType." + types[i])
                       for i, model in enumerate(MODELS)]

    def test_renamed_simulators_keep_their_hardware(self):
        self.phones[0]["name"], self.phones[1]["name"] = MODELS[1], MODELS[0]
        self.phones[2]["name"] = "Layout"
        _, phones = select_devices({"runtime.iOS-18-0": self.phones})
        self.assertEqual(phones, dict(zip(MODELS, ("0", "1", "2"))))

    def test_matching_name_is_insufficient(self):
        for kind in (None, "com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro"):
            self.phones[2]["deviceTypeIdentifier"] = kind
            with self.assertRaises(ValueError):
                select_devices({"runtime.iOS-18-0": self.phones})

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
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaises(RuntimeError) as result:
                run({"runtime.iOS-18-0": self.phones}, Path(folder))
            for model in MODELS:
                self.assertIn(str(Path(folder) / (model + ".log")), str(result.exception))

    @patch("Tests.viewfinder_snapshots.subprocess.run")
    def test_failed_se_does_not_hide_other_results(self, command):
        def simulate(args, **kwargs):
            if "platform=iOS Simulator,id=0" in args:
                raise subprocess.CalledProcessError(65, args)
            kwargs["stdout"].write("Test Case '-[CameraUITests.CameraUITests testLaunchShowsCameraRoot]' passed (2 seconds).")

        command.side_effect = simulate
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaises(RuntimeError) as result:
                run({"runtime.iOS-18-0": self.phones}, Path(folder))
            self.assertEqual(command.call_count, 3)
            message = str(result.exception)
            self.assertIn("exit 65", message)
            self.assertIn(str(Path(folder) / (MODELS[0] + ".log")), message)
            for model in MODELS[1:]:
                log = Path(folder) / (model + ".log")
                self.assertIn("passed", log.read_text())
                self.assertNotIn(str(log), message)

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
