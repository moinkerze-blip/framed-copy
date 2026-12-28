import CameraKit
import Foundation

/// Schwellen der Bildführung. Werte abgestimmt in PR #2 (siehe TASKS.md A2).
public struct GuideConfiguration: Sendable, Equatable {
    /// Abstand Rahmenmitte ↔ Suchermitte, unter dem „bereit“ möglich ist.
    public var readyCenterTolerance: Double = 0.04
    /// Abstand, ab dem „bereit“ wieder verlassen wird (Hysterese).
    public var exitCenterTolerance: Double = 0.07
    /// Neigung in Grad, bis zu der „bereit“ möglich ist (Betrag).
    public var readyRollTolerance: Double = 1.5
    /// Neigung in Grad, ab der „bereit“ verlassen wird.
    public var exitRollTolerance: Double = 3
    /// Relative Zoomabweichung zum Zielzoom für den Eintritt in „bereit“ (≤).
    public var readyZoomTolerance: Double = 0.08
    /// Relative Zoomabweichung, ab der „bereit“ verlassen wird (>).
    public var exitZoomTolerance: Double = 0.12
    /// Tracking-Ergebnisse mit kleinerer Sicherheit gelten als verloren.
    public var minimumTrackingConfidence: Double = 0.3
    /// Liegt weniger als dieser Flächenanteil im Sucher, gilt das Motiv als verloren.
    public var minimumVisibleFraction: Double = 0.5
    /// Frist in Sekunden, nach der ein verlorenes Motiv zum Fehler führt.
    public var lossTimeout: TimeInterval = 1.0
    /// Kleinste Abweichung je Achse, ab der eine Richtung angezeigt wird.
    public var directionDeadZone: Double = 0.02
    /// Nach so vielen Sekunden Scan wechselt der Hinweis zu „Halte still …“
    /// (SCREENS.md S1, freigegeben am 2026-12-18).
    public var scanHoldHintDelay: TimeInterval = 2.0

    public init() {}
}

/// Ergebnis einer Szenenanalyse (C1). Rechteck im Bildraum beim Zoom `analysisZoom`.
public struct SceneSuggestion: Sendable, Equatable {
    /// Motivname, 2–4 Wörter.
    public var subject: String
    public var rect: NormRect
    public var analysisZoom: Double
    /// Zoom, bei dem der Rahmen den Sucher füllt.
    public var desiredZoom: Double
    /// Schlüssel des Lichttextes, z. B. `guide.light.golden`.
    public var lightHintKey: String
    public var recommendedLookID: String?
    public var confidence: Double

    public init(
        subject: String,
        rect: NormRect,
        analysisZoom: Double,
        desiredZoom: Double,
        lightHintKey: String,
        recommendedLookID: String? = nil,
        confidence: Double = 1
    ) {
        self.subject = subject
        self.rect = rect
        self.analysisZoom = analysisZoom
        self.desiredZoom = desiredZoom
        self.lightHintKey = lightHintKey
        self.recommendedLookID = recommendedLookID
        self.confidence = confidence
    }
}

/// Das aktuelle Ziel der Führung.
public struct SceneTarget: Sendable, Equatable {
    /// Zu welchem Scan das Ziel gehört.
    public let generation: Int
    public var subject: String
    /// Wo das Motiv gerade im Sucher liegt (unbegrenzt, kann über 0…1 hinausragen).
    public var rect: NormRect
    public var desiredZoom: Double
    public var lightHintKey: String
    public var recommendedLookID: String?

    public init(
        generation: Int,
        subject: String,
        rect: NormRect,
        desiredZoom: Double,
        lightHintKey: String,
        recommendedLookID: String? = nil
    ) {
        self.generation = generation
        self.subject = subject
        self.rect = rect
        self.desiredZoom = desiredZoom
        self.lightHintKey = lightHintKey
        self.recommendedLookID = recommendedLookID
    }
}

extension NormRect {
    /// Auch teilweise außerhalb des Suchers liegende Rahmen sind zulässig.
    var isValidTrackingRect: Bool {
        x.isFinite && y.isFinite && width.isFinite && height.isFinite && !isEmpty
    }
}

/// Ein Ergebnis des Trackings für ein Kamerabild.
public struct TrackingSample: Sendable, Equatable {
    /// Generation des Scans, für den das Tracking gestartet wurde.
    public var generation: Int
    /// `nil`, wenn das Tracking kein Ergebnis hat. Nicht auf 0…1 begrenzt.
    public var rect: NormRect?
    public var confidence: Double
    public var timestamp: TimeInterval

    public init(generation: Int, rect: NormRect?, confidence: Double, timestamp: TimeInterval) {
        self.generation = generation
        self.rect = rect
        self.confidence = confidence
        self.timestamp = timestamp
    }

    /// Prüft den Verlust. Der Flächenanteil wird auf dem unbegrenzten Rechteck berechnet.
    public func isLost(_ configuration: GuideConfiguration) -> Bool {
        guard let rect, rect.isValidTrackingRect, confidence.isFinite else { return true }
        if confidence < configuration.minimumTrackingConfidence { return true }
        return rect.visibleFraction < configuration.minimumVisibleFraction
    }
}

/// Richtung, in die das Handy geschwenkt werden soll (y nach unten = „unten“).
public enum GuideDirection: String, Sendable, Equatable, CaseIterable {
    case up, down, left, right
    case upLeft, upRight, downLeft, downRight

    /// Richtung von der Suchermitte zur Rahmenmitte; `nil` innerhalb der toten Zone.
    public static func toward(_ point: NormPoint, deadZone: Double) -> GuideDirection? {
        let dx = point.x - 0.5
        let dy = point.y - 0.5
        let horizontal: Int = dx > deadZone ? 1 : (dx < -deadZone ? -1 : 0)
        let vertical: Int = dy > deadZone ? 1 : (dy < -deadZone ? -1 : 0)
        switch (horizontal, vertical) {
        case (0, 0): return nil
        case (0, -1): return .up
        case (0, 1): return .down
        case (-1, 0): return .left
        case (1, 0): return .right
        case (-1, -1): return .upLeft
        case (1, -1): return .upRight
        case (-1, 1): return .downLeft
        default: return .downRight
        }
    }
}

public enum GuideFailureReason: String, Sendable, Equatable {
    case analysisFailed
    case subjectLost
}
