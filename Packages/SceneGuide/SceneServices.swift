import CameraKit
import Foundation

public struct AnalysisContext: Sendable, Equatable {
    /// Seitenverhältnis des Fotos (Breite / Höhe), 3:4 = 0.75.
    public var aspectRatio: Double
    public var zoomRange: ClosedRange<Double>

    public init(aspectRatio: Double = 3.0 / 4.0, zoomRange: ClosedRange<Double>) {
        self.aspectRatio = aspectRatio
        self.zoomRange = zoomRange
    }
}

public enum SceneAnalysisError: Error, Sendable, Equatable {
    case noSubject
    case failed(String)
}

/// Findet Motiv und besseren Ausschnitt (C1).
public protocol SceneAnalyzing: Sendable {
    func analyze(_ frame: CameraFrame, context: AnalysisContext) async throws -> SceneSuggestion
}

/// Verfolgt den Zielrahmen über den Videostrom (C3).
public protocol SceneTracking: Sendable {
    /// Beginnt ein neues Tracking. Alle folgenden Ergebnisse tragen diese `generation`.
    func start(generation: Int, rect: NormRect) async
    func stop() async
    /// Ergebnis für ein Kamerabild; `nil`, wenn kein Tracking läuft.
    func track(_ frame: CameraFrame) async -> TrackingSample?
}

/// Attrappe: liefert eine feste Antwort.
public struct FakeSceneAnalyzer: SceneAnalyzing {
    public var result: Result<SceneSuggestion, SceneAnalysisError>

    public init(result: Result<SceneSuggestion, SceneAnalysisError>) {
        self.result = result
    }

    public func analyze(_ frame: CameraFrame, context: AnalysisContext) async throws
        -> SceneSuggestion
    {
        try result.get()
    }
}

/// Umrechnung zwischen Bildräumen. Die einzige Stelle, an der Ursprung oder Achsen wechseln.
public enum CoordinateMapper {
    /// Vision liefert normierte Rechtecke mit Ursprung **unten links** im bereits gedrehten
    /// Bild (wenn die richtige `ImageOrientation` übergeben wurde).
    public static func fromVision(x: Double, y: Double, width: Double, height: Double) -> NormRect {
        NormRect(x: x, y: 1 - y - height, width: width, height: height)
    }

    public static func toVision(_ rect: NormRect) -> (
        x: Double, y: Double, width: Double, height: Double
    ) {
        (rect.x, 1 - rect.y - rect.height, rect.width, rect.height)
    }

    /// Bildschirmrechteck im Sucher. `viewfinderOrigin`/`viewfinderSize` in Punkten.
    public static func toViewfinder(
        _ rect: NormRect,
        viewfinderOrigin: (x: Double, y: Double),
        viewfinderSize: (width: Double, height: Double)
    ) -> (x: Double, y: Double, width: Double, height: Double) {
        (
            viewfinderOrigin.x + rect.x * viewfinderSize.width,
            viewfinderOrigin.y + rect.y * viewfinderSize.height,
            rect.width * viewfinderSize.width,
            rect.height * viewfinderSize.height
        )
    }

    /// Umkehrung von `toViewfinder`, z. B. für einen von Hand aufgezogenen Rahmen (C5).
    public static func fromViewfinder(
        x: Double, y: Double, width: Double, height: Double,
        viewfinderOrigin: (x: Double, y: Double),
        viewfinderSize: (width: Double, height: Double)
    ) -> NormRect {
        NormRect(
            x: (x - viewfinderOrigin.x) / viewfinderSize.width,
            y: (y - viewfinderOrigin.y) / viewfinderSize.height,
            width: width / viewfinderSize.width,
            height: height / viewfinderSize.height
        )
    }
}
