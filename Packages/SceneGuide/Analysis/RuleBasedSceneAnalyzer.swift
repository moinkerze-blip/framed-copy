import CameraKit
import Foundation

/// Szenenanalyse auf dem Gerät (C1): Merkmale lesen → Ausschnitt planen → Motivname und Licht.
///
/// Die Merkmale liefert ein `SceneFeatureExtracting` (auf Apple-Geräten `VisionFeatureExtractor`).
/// Alles danach ist reine Rechnung und auch unter Linux getestet.
public struct RuleBasedSceneAnalyzer: SceneAnalyzing {
    public var extractor: any SceneFeatureExtracting
    public var planner: CropPlanner
    public var lightClassifier: LightClassifier
    public var namer: SubjectNamer
    /// Empfohlener Look je Lichtart. Die Look-IDs legt D2 fest; bis dahin leer (kein Vorschlag).
    public var recommendedLooks: [LightKind: String]

    public init(
        extractor: any SceneFeatureExtracting,
        planner: CropPlanner = CropPlanner(),
        lightClassifier: LightClassifier = LightClassifier(),
        namer: SubjectNamer = SubjectNamer(),
        recommendedLooks: [LightKind: String] = LightKind.recommendedLooks
    ) {
        self.extractor = extractor
        self.planner = planner
        self.lightClassifier = lightClassifier
        self.namer = namer
        self.recommendedLooks = recommendedLooks
    }

    public func analyze(_ frame: CameraFrame, context: AnalysisContext) async throws
        -> SceneSuggestion
    {
        let features = try await extractor.features(of: frame)
        return try suggestion(
            for: features, analysisZoom: frame.zoomFactor, context: context)
    }

    /// Der rechnende Teil, getrennt testbar.
    public func suggestion(
        for features: SceneFeatures, analysisZoom: Double, context: AnalysisContext
    ) throws -> SceneSuggestion {
        guard analysisZoom > 0 else { throw SceneAnalysisError.failed("Zoomfaktor ≤ 0") }
        let maximumMagnification = context.zoomRange.upperBound / analysisZoom
        guard
            let plan = planner.plan(
                features, photoAspect: context.aspectRatio,
                maximumMagnification: maximumMagnification)
        else { throw SceneAnalysisError.noSubject }

        let light = lightClassifier.classify(features.light)
        let desiredZoom = min(
            max(analysisZoom * plan.magnification, context.zoomRange.lowerBound),
            context.zoomRange.upperBound)
        return SceneSuggestion(
            subject: namer.name(labels: features.labels, light: light),
            rect: plan.rect,
            analysisZoom: analysisZoom,
            desiredZoom: desiredZoom,
            lightHintKey: light.hintKey,
            recommendedLookID: recommendedLooks[light],
            confidence: min(max(plan.score, 0), 1)
        )
    }
}
