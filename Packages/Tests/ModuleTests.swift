import XCTest
import DesignSystem
import CameraKit
import SceneGuide
import Motion
import PhotoEditing
import Framing
import Storage
import CameraFeature
import EditorFeature
import OnboardingFeature
import SettingsFeature

final class ModuleTests: XCTestCase {
    func testDesignSystemLinks() {
        XCTAssertEqual(String(describing: DesignSystemModule.self), "DesignSystemModule")
    }

    func testCameraKitLinks() {
        XCTAssertEqual(String(describing: CameraKitModule.self), "CameraKitModule")
    }

    func testSceneGuideLinks() {
        XCTAssertEqual(String(describing: SceneGuideModule.self), "SceneGuideModule")
    }

    func testMotionLinks() {
        XCTAssertEqual(String(describing: MotionModule.self), "MotionModule")
    }

    func testPhotoEditingLinks() {
        XCTAssertEqual(String(describing: PhotoEditingModule.self), "PhotoEditingModule")
    }

    func testFramingLinks() {
        XCTAssertEqual(String(describing: FramingModule.self), "FramingModule")
    }

    func testStorageLinks() {
        XCTAssertEqual(String(describing: StorageModule.self), "StorageModule")
    }

    func testCameraFeatureLinks() {
        XCTAssertEqual(String(describing: CameraFeatureModule.self), "CameraFeatureModule")
    }

    func testEditorFeatureLinks() {
        XCTAssertEqual(String(describing: EditorFeatureModule.self), "EditorFeatureModule")
    }

    func testOnboardingFeatureLinks() {
        XCTAssertEqual(String(describing: OnboardingFeatureModule.self), "OnboardingFeatureModule")
    }

    func testSettingsFeatureLinks() {
        XCTAssertEqual(String(describing: SettingsFeatureModule.self), "SettingsFeatureModule")
    }
}
