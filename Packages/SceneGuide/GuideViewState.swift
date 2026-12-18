import CameraKit
import Foundation

/// Schlüssel der Hinweistexte. Die Texte selbst werden in E3 festgelegt (String Catalog).
public enum GuideHintKey: String, Sendable, Equatable, CaseIterable {
    case idle = "guide.idle"
    case scanning = "guide.scanning"
    /// Zweiter Scan-Hinweis nach `GuideConfiguration.scanHoldHintDelay`.
    case scanningHold = "guide.scanning.hold"
    case move = "guide.move"
    case framing = "guide.framing"
    case lost = "guide.lost"
    case failedAnalysis = "guide.failed.analysis"
    case failedLost = "guide.failed.lost"
    /// Beim Zustand „bereit“ wird stattdessen `GuideViewState.lightHintKey` angezeigt.
    case ready = "guide.ready"
}

/// Farbe des Hinweistextes (DESIGN.md `HintLabel`).
public enum GuideTone: Sendable, Equatable {
    case neutral
    case guiding
    case success
}

/// Zustand des ✦-Knopfs (DESIGN.md `ScanButton`).
public enum ScanButtonMode: Sendable, Equatable {
    case scan
    case cancel
    case rescan
    case disabled
}

/// Alles, was die Kameraansicht (C4) für die Führung braucht.
public struct GuideViewState: Sendable, Equatable {
    public var hintKey: GuideHintKey
    /// Lichttext bei „bereit“, z. B. `guide.light.golden`.
    public var lightHintKey: String?
    /// Richtung für `guide.move` und den Pfeil am Rahmen.
    public var direction: GuideDirection?
    public var tone: GuideTone
    public var button: ScanButtonMode
    /// Zielrahmen in normierten Koordinaten. `nil` = Rahmen ausblenden.
    /// Nicht begrenzt: Er darf über den Sucherrand hinausragen, die Ansicht schneidet ab.
    public var frameRect: NormRect?
    public var subject: String?
    /// Pille „Motiv · bereit“ oben im Sucher.
    public var showsReadyPill: Bool
    /// Wasserwaage grün (gerade) oder gelb.
    public var isLevel: Bool
}

extension GuideStateMachine {
    public var viewState: GuideViewState {
        let isLevel = abs(rollDegrees) <= configuration.readyRollTolerance
        switch phase {
        case .idle:
            return GuideViewState(
                hintKey: .idle, lightHintKey: nil, direction: nil, tone: .neutral, button: .scan,
                frameRect: nil, subject: nil, showsReadyPill: false, isLevel: isLevel)

        case .scanning(let generation):
            return GuideViewState(
                hintKey: scanHoldGeneration == generation ? .scanningHold : .scanning,
                lightHintKey: nil, direction: nil, tone: .guiding,
                button: .cancel,
                frameRect: nil, subject: nil, showsReadyPill: false, isLevel: isLevel)

        case .guiding(let target):
            let direction = GuideDirection.toward(
                target.rect.center, deadZone: configuration.directionDeadZone)
            let centered = centerOffset(of: target) < configuration.readyCenterTolerance
            return GuideViewState(
                hintKey: centered ? .framing : .move, lightHintKey: nil,
                direction: centered ? nil : direction, tone: .guiding, button: .cancel,
                frameRect: target.rect, subject: target.subject, showsReadyPill: false,
                isLevel: isLevel)

        case .ready(let target):
            return GuideViewState(
                hintKey: .ready, lightHintKey: target.lightHintKey, direction: nil, tone: .success,
                button: .rescan, frameRect: nil, subject: target.subject, showsReadyPill: true,
                isLevel: isLevel)

        case .lost(let target, _):
            return GuideViewState(
                hintKey: .lost, lightHintKey: nil, direction: nil, tone: .guiding, button: .cancel,
                frameRect: nil, subject: target.subject, showsReadyPill: false, isLevel: isLevel)

        case .failed(_, let reason):
            return GuideViewState(
                hintKey: reason == .analysisFailed ? .failedAnalysis : .failedLost,
                lightHintKey: nil,
                direction: nil, tone: .neutral, button: .scan, frameRect: nil, subject: nil,
                showsReadyPill: false, isLevel: isLevel)

        case .capturing:
            return GuideViewState(
                hintKey: .idle, lightHintKey: nil, direction: nil, tone: .neutral,
                button: .disabled,
                frameRect: nil, subject: nil, showsReadyPill: false, isLevel: isLevel)
        }
    }
}

extension GuideDirection {
    /// Schlüssel des Richtungstextes, z. B. `guide.move.downRight` (Texte in SCREENS.md).
    public var hintKey: String { "guide.move.\(rawValue)" }
}

extension GuideViewState {
    /// Der Textschlüssel, den die Ansicht anzeigt: bei `move` der Richtungstext,
    /// bei `ready` der Lichttext, sonst `hintKey`.
    public var textKey: String {
        switch hintKey {
        case .move: direction?.hintKey ?? hintKey.rawValue
        case .ready: lightHintKey ?? hintKey.rawValue
        default: hintKey.rawValue
        }
    }
}
