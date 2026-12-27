"""Check permission strings and the cache timestamp declaration in a built Camera.app or .xcarchive."""

import argparse
import plistlib
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("product", type=Path)
app = parser.parse_args().product
if app.suffix == ".xcarchive":
    app = app / "Products/Applications/Camera.app"
if app.suffix != ".app":
    parser.error("Expected a .app or .xcarchive")

manifest = app / "PrivacyInfo.xcprivacy"
with manifest.open("rb") as source:
    entries = plistlib.load(source).get("NSPrivacyAccessedAPITypes")
if not isinstance(entries, list):
    parser.error(f"{manifest}: missing NSPrivacyAccessedAPITypes array")
for entry in entries:
    if entry.get("NSPrivacyAccessedAPIType") == "NSPrivacyAccessedAPICategoryFileTimestamp":
        reasons = entry.get("NSPrivacyAccessedAPITypeReasons")
        if isinstance(reasons, list) and "C617.1" in reasons:
            break
else:
    parser.error(f"{manifest}: missing FileTimestamp reason C617.1")


info = app / "Info.plist"
with info.open("rb") as source:
    metadata = plistlib.load(source)
for key in ("NSCameraUsageDescription", "NSPhotoLibraryAddUsageDescription"):
    value = metadata.get(key)
    if not isinstance(value, str) or not value.strip():
        parser.error(f"{info}: missing or empty {key}")
if "NSPhotoLibraryUsageDescription" in metadata:
    parser.error(f"{info}: unexpected NSPhotoLibraryUsageDescription for add-only access")
