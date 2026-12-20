import XCTest

@testable import SceneGuide

final class GuideTextsTests: XCTestCase {
    /// Jeder Schlüssel, den `GuideViewState.textKey` liefern kann, hat einen Text.
    func testEveryPossibleKeyHasText() {
        var keys = Set(GuideHintKey.allCases.map(\.rawValue))
        keys.formUnion(GuideDirection.allCases.map(\.hintKey))
        keys.formUnion(LightKind.allCases.map(\.hintKey))
        for key in keys {
            let text = GuideTexts.german[key]
            XCTAssertNotNil(text, key)
            XCTAssertFalse(text?.isEmpty ?? true, key)
        }
        // Keine Texte ohne Schlüssel im Code.
        XCTAssertEqual(Set(GuideTexts.german.keys), keys)
    }

    func testSaveStatesAndRecoveryMessages() {
        XCTAssertEqual(GuideTexts.text(for: .savePhoto), "Speichern")
        XCTAssertEqual(GuideTexts.text(for: .photoSaved), "Gespeichert")
        XCTAssertNotEqual(GuideTexts.text(for: .savingPhoto), GuideTexts.text(for: .photoSaved))
        XCTAssertTrue(GuideTexts.text(for: .saveDenied).contains("Einstellungen"))
        XCTAssertTrue(GuideTexts.text(for: .saveFailed).contains("erneut"))
    }

    func testEditorTabsAndFrameLabels() {
        XCTAssertEqual(GuideTexts.text(for: .looksTab), "Looks")
        XCTAssertEqual(GuideTexts.text(for: .framesTab), "Rahmen")
        XCTAssertEqual(GuideTexts.text(for: .frameOriginal), "Original")
        XCTAssertEqual(GuideTexts.text(for: .frameWhite), "Weiß")
    }

    func testLevelAccessibilityCopyMatchesScreenContract() {
        XCTAssertEqual(CameraTextKey.levelAccessibility.rawValue, "camera.level.accessibility")
        XCTAssertEqual(GuideTexts.text(for: .levelAccessibility), "Wasserwaage")
    }

    func testEveryCameraKeyHasText() {
        for key in CameraTextKey.allCases {
            XCTAssertFalse(GuideTexts.camera[key]?.isEmpty ?? true, key.rawValue)
        }
        XCTAssertEqual(GuideTexts.camera.count, CameraTextKey.allCases.count)
        XCTAssertEqual(GuideTexts.text(for: .retry), "Erneut versuchen")
    }

    func testReadyPill() {
        XCTAssertEqual(
            GuideTexts.readyPill(subject: "hund im gegenlicht"), "hund im gegenlicht · Bereit")
        XCTAssertEqual(GuideTexts.readyPill(subject: nil), "Motiv · Bereit")
    }

    func testPhotoReviewActions() {
        XCTAssertEqual(GuideTexts.text(for: .shutterAction), "Foto aufnehmen")
        XCTAssertEqual(GuideTexts.text(for: .discard), "Verwerfen")
        XCTAssertNotEqual(GuideTexts.text(for: .discarding), GuideTexts.text(for: .discard))
    }

    func testTextsFromViewState() {
        var state = GuideViewState(
            hintKey: .idle, lightHintKey: nil, direction: nil, tone: .neutral, button: .scan,
            frameRect: nil, subject: nil, showsReadyPill: false, isLevel: true)
        XCTAssertEqual(GuideTexts.text(for: state.textKey), "Tippe unten rechts, um eine Szene zu scannen")
        state.hintKey = .move
        state.direction = .downRight
        XCTAssertEqual(GuideTexts.text(for: state.textKey), "Schwenke nach rechts & unten")
        state.hintKey = .ready
        state.lightHintKey = LightKind.golden.hintKey
        XCTAssertEqual(GuideTexts.text(for: state.textKey), "Warmes Licht – genau so halten.")
    }
}
