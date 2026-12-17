import Foundation

/// Ein Punkt im normierten Bildraum des späteren Fotos.
///
/// Koordinatensystem (gilt für die gesamte Logik der App):
/// - aufrecht (Hochformat), so wie das gespeicherte Foto aussieht,
/// - Ursprung **oben links**, x nach rechts, y nach unten,
/// - Werte 0…1 bezogen auf den sichtbaren 3:4-Ausschnitt beim **aktuellen** Zoom.
///
/// Werte außerhalb von 0…1 sind erlaubt: Sie beschreiben Bereiche außerhalb des Suchers.
/// Umrechnungen von Vision (Ursprung unten links) oder auf Bildschirmpunkte passieren
/// ausschließlich in `CoordinateMapper`.
public struct NormPoint: Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let center = NormPoint(x: 0.5, y: 0.5)

    public func distance(to other: NormPoint) -> Double {
        let dx = other.x - x
        let dy = other.y - y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// Ein Rechteck im normierten Bildraum (siehe `NormPoint`).
public struct NormRect: Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(center: NormPoint, width: Double, height: Double) {
        self.init(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    /// Der gesamte Sucher.
    public static let unit = NormRect(x: 0, y: 0, width: 1, height: 1)

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var center: NormPoint { NormPoint(x: x + width / 2, y: y + height / 2) }
    public var area: Double { max(0, width) * max(0, height) }
    public var isEmpty: Bool { width <= 0 || height <= 0 }

    /// Schnittmenge zweier Rechtecke; leer (Fläche 0), wenn sie sich nicht überlappen.
    public func intersection(_ other: NormRect) -> NormRect {
        let left = max(minX, other.minX)
        let top = max(minY, other.minY)
        let right = min(maxX, other.maxX)
        let bottom = min(maxY, other.maxY)
        return NormRect(x: left, y: top, width: max(0, right - left), height: max(0, bottom - top))
    }

    /// Anteil der Fläche, der im Sucher (0…1) liegt.
    ///
    /// Muss auf dem **unbegrenzten** Rechteck berechnet werden. Nach `clampedToUnit()`
    /// wäre der Anteil immer 1 und ein herausgewanderter Rahmen würde nie als verloren erkannt.
    public var visibleFraction: Double {
        guard area > 0 else { return 0 }
        return intersection(.unit).area / area
    }

    /// Auf den Sucher begrenzt. Nur für die Anzeige verwenden, nie für die Verlustprüfung.
    public func clampedToUnit() -> NormRect {
        intersection(.unit)
    }

    /// Skaliert um die Suchermitte. Ein Zoom um den Faktor `factor` bildet jeden Punkt `p`
    /// auf `0,5 + (p − 0,5) · factor` ab.
    public func scaledAroundViewfinderCenter(by factor: Double) -> NormRect {
        NormRect(
            x: 0.5 + (x - 0.5) * factor,
            y: 0.5 + (y - 0.5) * factor,
            width: width * factor,
            height: height * factor
        )
    }
}
