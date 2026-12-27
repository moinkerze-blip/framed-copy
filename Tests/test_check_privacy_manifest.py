import plistlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


class BundleTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.archive = Path(temp.name) / "Camera.xcarchive"
        self.app = self.archive / "Products/Applications/Camera.app"
        self.app.mkdir(parents=True)
        self.metadata = {
            "NSCameraUsageDescription": "Sucher",
            "NSPhotoLibraryAddUsageDescription": "Foto speichern",
        }
        self.manifest = self.app / "PrivacyInfo.xcprivacy"
        self.manifest.write_bytes(plistlib.dumps({
            "NSPrivacyAccessedAPITypes": [{
                "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryFileTimestamp",
                "NSPrivacyAccessedAPITypeReasons": ["C617.1"],
            }]
        }))

    def check_product(self, product, error=None):
        (self.app / "Info.plist").write_bytes(
            plistlib.dumps(self.metadata, fmt=plistlib.FMT_BINARY)
        )
        script = Path(__file__).with_name("check_privacy_manifest.py")
        result = subprocess.run(
            [sys.executable, str(script), str(product)], capture_output=True, text=True
        )
        if error is None:
            self.assertEqual(result.returncode, 0, result.stderr)
        else:
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn(error, result.stderr)

    def test_app_and_archive(self):
        self.check_product(self.app)
        self.check_product(self.archive)

    def test_missing_camera(self):
        del self.metadata["NSCameraUsageDescription"]
        self.check_product(self.app, "NSCameraUsageDescription")

    def test_blank_save_description(self):
        self.metadata["NSPhotoLibraryAddUsageDescription"] = "  "
        self.check_product(self.archive, "NSPhotoLibraryAddUsageDescription")

    def test_broader_library_access(self):
        self.metadata["NSPhotoLibraryUsageDescription"] = "Lesen"
        self.check_product(self.app, "NSPhotoLibraryUsageDescription")

    def test_wrong_timestamp_reason(self):
        self.manifest.write_bytes(self.manifest.read_bytes().replace(b"C617.1", b"INVALID"))
        self.check_product(self.app, "C617.1")
