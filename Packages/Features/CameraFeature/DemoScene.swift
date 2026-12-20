import CameraKit
import Foundation
import SceneGuide

/// Ground truth of our synthetic fixture, not image analysis. Only used in explicit demo mode.
public enum DemoScene {
    public static let duration: Double = 12
    public static func rect(at timestamp: Double) -> NormRect? {
        let t = timestamp.truncatingRemainder(dividingBy: duration)
        let x: Double
        if t < 3 { x = 270 - 42 * t }
        else if t < 5 { x = 144 }
        else if t < 6 { x = 144 + 216 * (t - 5) }
        else if t < 8 { return nil }
        else { x = max(144, 360 - 216 * (t - 8)) }
        return NormRect(center: NormPoint(x: (x + 36) / 360, y: 0.5), width: 0.3, height: 0.3)
    }

    public static func suggestion(at timestamp: Double) -> SceneSuggestion? {
        guard let rect = rect(at: timestamp), rect.visibleFraction >= 0.5 else { return nil }
        return SceneSuggestion(subject: "gelbes Testmotiv", rect: rect, analysisZoom: 1,
                               desiredZoom: 1, lightHintKey: "guide.ready", recommendedLookID: "sommer")
    }
}
