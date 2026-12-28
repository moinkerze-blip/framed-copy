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
    /// Höchster Zoom bei Landschaften ohne Gesichter, damit der Kontext bleibt (F7–F11). Er gilt ab
    /// Weitwinkel (1×): Aus dem Ultraweitwinkel sonst nur 0,75×. Bei höherem Zoom relativ zum Analysezoom.
    public var landscapeMaximumMagnification: Double = 1.5
    /// Bis zu dieser Fläche (Anteil am Sucher) wird der Name aus dem Ausschnitt gebildet.
    /// Größere Ausschnitte zeigen fast das ganze Bild, dort reicht die Gesamtklassifikation.
    public var regionLabelMaximumArea: Double = 0.6
    /// Bei Landschaften zählt die Fläche weniger (weiterer Ausschnitt) …
    public var landscapeAreaWeightFactor: Double = 0.5
    /// … und ein Horizont auf einer Drittellinie mehr.
    public var landscapeHorizonWeight: Double = 0.35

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

    func landscapeLimit(analysisZoom: Double) -> Double {
        landscapeMaximumMagnification / min(1, analysisZoom)
    }

    private func validateZoom(_ zoom: Double) throws {
        guard zoom.isFinite, zoom > 0 else {
            throw SceneAnalysisError.failed("Ungültiger Zoomfaktor")
        }
    }

    public func analyze(_ frame: CameraFrame, context: AnalysisContext) async throws
        -> SceneSuggestion
    {
        try Task.checkCancellation()
        try validateZoom(frame.zoomFactor)
        let started = ContinuousClock.now
        let features = try await extractor.features(of: frame)
        try Task.checkCancellation()
        var result = try suggestion(
            for: features, analysisZoom: frame.zoomFactor, context: context)
        // On current iPhones compare two plausible crops with the local aesthetics model.
        // The deterministic planner remains the fallback if the model is unavailable or slow.
        if extractor.supportsAestheticRanking, features.aestheticGrid != nil,
           started.duration(to: .now) < .milliseconds(1100) {
            var rankingPlanner = planner
            var maximum = context.zoomRange.upperBound / frame.zoomFactor
            if features.faces.isEmpty, namer.isLandscape(features.labels) {
                rankingPlanner.configuration.areaWeight *= landscapeAreaWeightFactor
                rankingPlanner.configuration.horizonWeight = max(rankingPlanner.configuration.horizonWeight, landscapeHorizonWeight)
                maximum = min(maximum, max(landscapeLimit(analysisZoom: frame.zoomFactor), result.desiredZoom / frame.zoomFactor))
            }
            if let alternative = rankingPlanner.alternative(to: result.rect, features: features,
                                                             photoAspect: context.aspectRatio, maximumMagnification: maximum),
               !Task.isCancelled,
               let ratings = await extractor.aestheticRatings(of: frame, in: [result.rect, alternative.rect]),
               ratings.count == 2, ShotRanking.preferredIndex(ratings: ratings) == 1 {
                result.rect = alternative.rect
                result.desiredZoom = min(max(frame.zoomFactor * alternative.magnification, context.zoomRange.lowerBound),
                                         context.zoomRange.upperBound)
                result.confidence = min(max(alternative.score, 0), 1)
            }
        }
        try Task.checkCancellation()
        // Der Name soll beschreiben, was im vorgeschlagenen Rahmen liegt, nicht das ganze Bild.
        // Große Ausschnitte behalten den Namen aus dem ganzen Bild (siehe `suggestion(for:)`).
        if result.rect.area <= regionLabelMaximumArea {
            let region = await extractor.labels(of: frame, in: result.rect) ?? []
            result.subject = subject(regionLabels: region, light: lightClassifier.classify(features.light))
        }
        try Task.checkCancellation()
        return result
    }

    /// Motivname eines Teilausschnitts nur aus dessen eigenen Etiketten (ab `SubjectNamer.minimumConfidence`).
    /// Ohne sicheres bekanntes Etikett, auch bei fehlender Klassifikation, bleibt das neutrale Hauptwort:
    /// Ein Etikett des ganzen Bildes könnte etwas außerhalb des Rahmens benennen.
    public func subject(regionLabels: [ClassificationLabel], light: LightKind) -> String {
        namer.name(labels: regionLabels, light: light)
    }

    /// Der rechnende Teil, getrennt testbar.
    public func suggestion(
        for features: SceneFeatures, analysisZoom: Double, context: AnalysisContext
    ) throws -> SceneSuggestion {
        try validateZoom(analysisZoom)
        var maximumMagnification = context.zoomRange.upperBound / analysisZoom
        var planner = self.planner
        let landscape = features.faces.isEmpty && namer.isLandscape(features.labels)
        let landscapeLimit = landscapeLimit(analysisZoom: analysisZoom)
        if landscape {
            // With measured photographic features, also search smaller compositions.
            // Without them, keep the conservative landscape crop used by existing callers.
            // The sun is not a subject to zoom into.
            if features.aestheticGrid == nil || planner.attentionIsOnLightSource(features) {
                maximumMagnification = min(maximumMagnification, landscapeLimit)
            }
            planner.configuration.areaWeight *= landscapeAreaWeightFactor
            planner.configuration.horizonWeight = max(
                planner.configuration.horizonWeight, landscapeHorizonWeight)
        }
        guard
            var plan = planner.plan(
                features, photoAspect: context.aspectRatio,
                maximumMagnification: maximumMagnification)
        else { throw SceneAnalysisError.noSubject }

        // For broad landscapes compare the creative close-up with a conservative
        // panorama. A close-up only wins if the photo-quality gain is meaningful.
        if landscape, let grid = features.aestheticGrid,
           plan.magnification > landscapeLimit,
           let wide = planner.plan(features, photoAspect: context.aspectRatio,
                                   maximumMagnification: min(maximumMagnification, landscapeLimit)) {
            let scoring = AestheticScoring(grid)
            if scoring.score(plan.rect) - scoring.score(wide.rect) < 0.06,
               !planner.hasFocusedGain(plan.rect, over: wide.rect, features: features) { plan = wide }
        }

        // A clearly better independent photo region can beat the obvious object.
        // This is a general visual comparison, not a hierarchy of object names.
        if let opportunity = planner.visualOpportunity(to: plan.rect, features: features,
                                                        photoAspect: context.aspectRatio,
                                                        maximumMagnification: maximumMagnification,
                                                        minimumGain: 0.12) {
            // A broad panorama should retain its context unless a close-up has a
            // compact visual subject or clear gain in localized attention.
            let compactSubject = (features.objects + features.people + features.faces).contains { region in
                region.confidence >= 0.35 && region.rect.area > 0 && region.rect.area < 0.15
                    && region.rect.intersection(opportunity.rect).area / region.rect.area >= 0.98
            }
            if !landscape || opportunity.magnification <= landscapeLimit || compactSubject
                || planner.hasFocusedGain(opportunity.rect, over: plan.rect, features: features) {
                plan = opportunity
            }
        }
        let detail = landscape
            ? self.planner.landscapeDetail(tooSmallIn: plan.rect, features: features,
                                           photoAspect: context.aspectRatio, maximumMagnification: maximumMagnification)
            : planner.focalDetail(missedBy: plan.rect, features: features,
                                  photoAspect: context.aspectRatio, maximumMagnification: maximumMagnification)
        if let detail { plan = detail }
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
