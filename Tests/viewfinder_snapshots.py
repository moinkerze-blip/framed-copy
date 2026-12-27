"""Run the B2 viewfinder snapshot on three existing iOS simulators."""

import json
from pathlib import Path
import re
import subprocess
import tempfile

DEVICE_TYPES = {
    "iPhone SE (3rd generation)": "com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation",
    "iPhone 15": "com.apple.CoreSimulator.SimDeviceType.iPhone-15",
    "iPhone 15 Pro Max": "com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max",
}
MODELS = tuple(DEVICE_TYPES)
TEST = "testLaunchShowsCameraRoot"


def select_devices(devices):
    for runtime in sorted(devices, key=lambda key: tuple(map(int, re.findall(r"\d+", key))), reverse=True):
        if not re.search(r"\.iOS-(?:1[7-9]|[2-9]\d)-", runtime):
            continue
        # Simulator names are editable, including names that match a different model.
        available = {d.get("deviceTypeIdentifier"): d["udid"] for d in devices[runtime]
                     if d.get("isAvailable", True)}
        phones = {model: available[kind] for model, kind in DEVICE_TYPES.items() if kind in available}
        if all(model in phones for model in MODELS):
            return runtime, {model: phones[model] for model in MODELS}
    raise ValueError("Need one iOS 17+ runtime with available simulators for " + ", ".join(MODELS))


def run(devices, output):
    runtime, phones = select_devices(devices)
    print(runtime, output, flush=True)
    failures = []
    for model, udid in phones.items():
        print(model, udid, flush=True)
        log = output / (model + ".log")
        try:
            with log.open("w") as stream:
                subprocess.run([
                    "xcodebuild", "-project", "App/Camera.xcodeproj", "-scheme", "Camera",
                    "-destination", f"platform=iOS Simulator,id={udid}",
                    "-parallel-testing-enabled", "NO",
                    "-only-testing:CameraUITests/CameraUITests/" + TEST,
                    "-resultBundlePath", str(output / (model + ".xcresult")),
                    "CODE_SIGNING_ALLOWED=NO", "test",
                ], cwd=Path(__file__).resolve().parents[1], stdout=stream, stderr=subprocess.STDOUT, check=True)
        except subprocess.CalledProcessError as error:
            failures.append(f"{model} (xcodebuild exit {error.returncode}): {log}")
            continue
        if not any(line.startswith("Test Case ") and f" {TEST}]' passed (" in line
                   for line in log.read_text(errors="replace").splitlines()):
            failures.append(f"{model} (no passing {TEST}): {log}")
    if failures:
        raise RuntimeError("Viewfinder checks failed:\n" + "\n".join(failures))


if __name__ == "__main__":
    listing = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
    run(json.loads(listing)["devices"], Path(tempfile.mkdtemp(prefix="viewfinder-")))
