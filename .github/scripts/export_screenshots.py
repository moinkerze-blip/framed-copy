"""Kopiert die Bildschirmfotos aus snapshot(app, name:) aus dem xcresult-Export.

Aufruf: export_screenshots.py <Exportordner> <Zielordner> <Test-Ergebnis> [Bildname]
Nur reguläre PNG-Dateien aus dem Exportordner, deren Name einem snapshot-Namen
aus App/CameraUITests.swift entspricht, landen im Ziel. Diagnoseanhänge und
andere Dateitypen bleiben draußen. Das Ziel darf noch nicht existieren. War der
Test erfolgreich, muss jedes erwartete Bild da sein.
"""
import json
import pathlib
import re
import shutil
import sys

export, target, outcome = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
source = pathlib.Path("App/CameraUITests.swift").read_text(encoding="utf-8")
expected = re.findall(r'snapshot\(app, name: "([^"]+)"\)', source)
if len(sys.argv) == 5:
    if sys.argv[4] not in expected:
        sys.exit("Unbekannter Bildname")
    expected = [sys.argv[4]]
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


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def png_file(name):
    """Liefert den Pfad, wenn er eine reguläre PNG-Datei direkt im Exportordner ist."""
    path = export / name
    if path.suffix.lower() != ".png" or path.is_symlink() or not path.is_file():
        return None
    if path.resolve().parent != export.resolve():
        return None
    with path.open("rb") as handle:
        return path if handle.read(8) == PNG_SIGNATURE else None


manifest_path = export / "manifest.json"
manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else []
if target.exists():
    sys.exit(f"Zielordner existiert schon: {target}")
target.mkdir(parents=True)
found = set()
for item in attachments(manifest):
    if item.get("isAssociatedWithFailure"):
        continue
    label = item.get("suggestedHumanReadableName", "")
    # Longest match, so "A" never takes the image of a longer name "A B".
    name = max((n for n in expected if label.startswith(n)), key=len, default=None)
    if name is None or name in found:
        continue
    path = png_file(item["exportedFileName"])
    if path is None:
        print(f"übersprungen (keine PNG-Datei): {label}")
        continue
    shutil.copyfile(path, target / f"{name}.png")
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
