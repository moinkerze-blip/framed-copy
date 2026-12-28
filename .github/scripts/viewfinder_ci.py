"""Provision disposable simulators on a GitHub-hosted Mac and export only B2 images."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from Tests.viewfinder_snapshots import DEVICE_TYPES, run


def main():
    root = Path(os.environ["RUNNER_TEMP"]) / "viewfinder"
    images = root / "images"
    images.mkdir(parents=True)
    devices = []
    listing = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "-j"]))
    versions = [r for r in listing["runtimes"] if r["isAvailable"] and ".iOS-" in r["identifier"]
                and int(r["version"].split(".")[0]) >= 17]
    runtime = max(versions, key=lambda r: tuple(map(int, r["version"].split("."))))["identifier"]
    for model, kind in DEVICE_TYPES.items():
        udid = subprocess.check_output(
            ["xcrun", "simctl", "create", "B2 " + model, kind, runtime], text=True).strip()
        devices.append(dict(deviceTypeIdentifier=kind, udid=udid))
    failures = []
    try:
        run({runtime: devices}, root)
    except RuntimeError as error:
        failures.append(str(error))
        for log in root.glob("*.log"):
            print(log.name, log.read_text(errors="replace")[-2000:])
    for model in DEVICE_TYPES:
        result = root / (model + ".xcresult")
        if not result.is_dir():
            failures.append(f"{model} – missing result bundle")
            continue
        try:
            export = root / (model + ".attachments")
            subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(result),
                            "--output-path", str(export)], check=True)
            selected = root / (model + ".selected")
            subprocess.run([sys.executable, ".github/scripts/export_screenshots.py", str(export),
                            str(selected), "success", "Sucher – Leerlauf"], check=True)
            shutil.copyfile(selected / "Sucher – Leerlauf.png", images / (model + ".png"))
        except (OSError, subprocess.CalledProcessError) as error:
            failures.append(f"{model} – screenshot export failed ({error})")
    if failures:
        raise RuntimeError("\n".join(failures))


if __name__ == "__main__":
    main()
