"""Kopiert die Bildschirmfotos aus snapshot(app, name:) aus dem xcresult-Export.

Aufruf: export_screenshots.py <Exportordner> <Zielordner> <Test-Ergebnis>
Nur Anhänge, deren Name einem snapshot-Namen aus App/CameraUITests.swift
entspricht, landen im Ziel. Diagnoseanhänge bleiben draußen. War der Test
erfolgreich, muss jedes erwartete Bild da sein.
"""
import json
import pathlib
import re
import shutil
import sys

export, target, outcome = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
source = pathlib.Path("App/CameraUITests.swift").read_text(encoding="utf-8")
expected = re.findall(r'snapshot\(app, name: "([^"]+)"\)', source)
if not expected:
    sys.exit("Keine snapshot-Namen in App/CameraUITests.swift gefunden")


def attachments(node):
    if isinstance(node, dict):
        if "exportedFileName" in node:
            yield node
        for value in node.values():
            yield from attachments(value)
    elif isinstance(node, list):
        for value in node:
            yield from attachments(value)


manifest_path = export / "manifest.json"
manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else []
target.mkdir(parents=True, exist_ok=True)
found = set()
for item in attachments(manifest):
    if item.get("isAssociatedWithFailure"):
        continue
    label = item.get("suggestedHumanReadableName", "")
    name = next((n for n in expected if label.startswith(n)), None)
    if name is None or name in found:
        continue
    suffix = pathlib.Path(item["exportedFileName"]).suffix or ".png"
    shutil.copyfile(export / item["exportedFileName"], target / f"{name}{suffix}")
    found.add(name)

for name in sorted(found):
    print(f"exportiert: {name}")
missing = [n for n in expected if n not in found]
for name in missing:
    print(f"fehlt: {name}")
if missing:
    labels = [i.get("suggestedHumanReadableName", "?") for i in attachments(manifest)]
    print("Anhänge im Manifest:", labels)
if outcome == "success" and missing:
    sys.exit(f"{len(missing)} von {len(expected)} Bildschirmfotos fehlen trotz erfolgreicher Tests")
