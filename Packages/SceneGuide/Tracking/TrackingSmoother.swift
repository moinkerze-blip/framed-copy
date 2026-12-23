import CameraKit
import Foundation

/// Glättet den verfolgten Rahmen (C3) und erkennt, wenn er über den Sucherrand hinausläuft.
///
/// Vision liefert Rechtecke, die im Bild enden. Läuft das Motiv aus dem Bild, schrumpft der
/// gemeldete Rahmen am Rand. Der Glätter hält dann die bisherige Größe und verlängert den Rahmen
/// über den Rand hinaus. So sinkt `visibleFraction`, und die Führung erkennt den Verlust (A2).
public struct TrackingSmoother: Sendable, Equatable {
    /// Gewicht eines neuen Wertes für die Lage (1 = keine Glättung).
    public var positionWeight: Double
    /// Gewicht eines neuen Wertes für die Größe; kleiner, weil die Größe ruhiger sein soll.
    public var sizeWeight: Double
    /// Abstand zum Rand, ab dem ein Rahmen als „am Rand abgeschnitten“ gilt.
    public var edgeTolerance: Double
    /// Schrumpft der Rahmen am Rand unter diesen Anteil der bisherigen Größe, wird verlängert.
    public var shrinkThreshold: Double

    public private(set) var current: NormRect?

    public init(
        positionWeight: Double = 0.5, sizeWeight: Double = 0.25, edgeTolerance: Double = 0.005,
        shrinkThreshold: Double = 0.9
    ) {
        self.positionWeight = positionWeight
        self.sizeWeight = sizeWeight
        self.edgeTolerance = edgeTolerance
        self.shrinkThreshold = shrinkThreshold
    }

    /// Setzt den Startrahmen, z. B. beim Start des Trackings.
    public mutating func reset(to rect: NormRect?) {
        current = rect
    }

    /// Überträgt den bisherigen Rahmen in den Bildraum des neuen Kamerazooms.
    public mutating func reproject(by factor: Double) {
        guard factor.isFinite, factor > 0, let current else { return }
        self.current = current.scaledAroundViewfinderCenter(by: factor)
    }

    /// Nimmt einen gemessenen Rahmen auf und gibt den geglätteten, unbegrenzten Rahmen zurück.
    public mutating func add(_ measured: NormRect) -> NormRect {
        guard let previous = current else {
            current = measured
            return measured
        }
        let width = extended(
            measured.width, previous: previous.width,
            touchesLow: measured.minX <= edgeTolerance,
            touchesHigh: measured.maxX >= 1 - edgeTolerance)
        let height = extended(
            measured.height, previous: previous.height,
            touchesLow: measured.minY <= edgeTolerance,
            touchesHigh: measured.maxY >= 1 - edgeTolerance)
        // Am Rand bleibt die innere Kante fest, der Rahmen wächst nach außen.
        let x = measured.minX <= edgeTolerance ? measured.maxX - width.value : measured.minX
        let y = measured.minY <= edgeTolerance ? measured.maxY - height.value : measured.minY
        let target = NormRect(x: x, y: y, width: width.value, height: height.value)

        let p = positionWeight
        let s = sizeWeight
        let center = NormPoint(
            x: previous.center.x + p * (target.center.x - previous.center.x),
            y: previous.center.y + p * (target.center.y - previous.center.y))
        // Verlängerte Maße sind keine neue Messung: sie werden unverändert übernommen.
        let newWidth =
            width.extended ? width.value : previous.width + s * (width.value - previous.width)
        let newHeight =
            height.extended ? height.value : previous.height + s * (height.value - previous.height)
        let smoothed = NormRect(center: center, width: newWidth, height: newHeight)
        current = smoothed
        return smoothed
    }

    private func extended(
        _ measured: Double, previous: Double, touchesLow: Bool, touchesHigh: Bool
    ) -> (value: Double, extended: Bool) {
        guard touchesLow != touchesHigh, measured < previous * shrinkThreshold else {
            return (measured, false)
        }
        return (previous, true)
    }
}
