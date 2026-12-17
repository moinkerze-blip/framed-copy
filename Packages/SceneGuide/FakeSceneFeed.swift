import CameraKit
import Foundation

/// Simulierte Kameraführung: eine Liste von Ereignissen mit Zeitpunkten.
/// Für Unit-Tests, SwiftUI-Vorschauen und den Simulator-Sucher (C4), bevor echte Kamera,
/// Analyse und Tracking angeschlossen sind.
@MainActor
public struct FakeSceneFeed {
    public struct Step: Sendable, Equatable {
        public var time: TimeInterval
        public var event: GuideEvent

        public init(at time: TimeInterval, _ event: GuideEvent) {
            self.time = time
            self.event = event
        }
    }

    public var steps: [Step]

    public init(_ steps: [Step]) {
        self.steps = steps.sorted { $0.time < $1.time }
    }

    /// Spielt alle Schritte bis `time` ab. Fristen der Uhr laufen dazwischen in richtiger
    /// Reihenfolge ab. Gibt die Zustände nach jedem Schritt zurück.
    @discardableResult
    public func play(
        on controller: GuideController, clock: ManualGuideClock,
        until time: TimeInterval = .infinity
    ) -> [GuidePhase] {
        var phases: [GuidePhase] = []
        for step in steps where step.time <= time {
            clock.advance(to: step.time)
            controller.send(step.event)
            phases.append(controller.phase)
        }
        if time.isFinite { clock.advance(to: time) }
        return phases
    }

    /// Beispielablauf: Motiv rechts unten, Schwenk zur Mitte, bereit, Verlust, Fehler.
    public static func sunsetDemo(subject: String = "sonnige palmen") -> FakeSceneFeed {
        let suggestion = SceneSuggestion(
            subject: subject,
            rect: NormRect(center: NormPoint(x: 0.72, y: 0.66), width: 0.3, height: 0.4),
            analysisZoom: 1,
            desiredZoom: 1,
            lightHintKey: "guide.light.golden",
            recommendedLookID: "abend"
        )
        var steps: [Step] = [
            Step(at: 0, .scanTapped),
            Step(at: 0.4, .analysisFinished(generation: 1, suggestion)),
        ]
        for index in 1...10 {
            let progress = Double(index) / 10
            let center = NormPoint(x: 0.72 - 0.22 * progress, y: 0.66 - 0.16 * progress)
            let rect = NormRect(center: center, width: 0.3, height: 0.4)
            let time = 0.4 + 0.1 * Double(index)
            steps.append(
                Step(
                    at: time,
                    .tracking(
                        TrackingSample(generation: 1, rect: rect, confidence: 0.9, timestamp: time))
                ))
        }
        steps.append(
            Step(
                at: 2.0,
                .tracking(TrackingSample(generation: 1, rect: nil, confidence: 0, timestamp: 2.0))))
        return FakeSceneFeed(steps)
    }
}
