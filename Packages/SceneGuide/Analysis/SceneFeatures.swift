import CameraKit
import Foundation

/// Wichtigkeitskarte eines Bildes (z. B. Vision-Saliency, 68 × 68).
/// Zeile 0 ist **oben**, Spalte 0 **links**, im aufrechten Bild. Werte ≥ 0.
public struct SaliencyMap: Sendable, Equatable {
    public let columns: Int
    public let rows: Int
    /// Zeilenweise, `rows * columns` Werte.
    public let values: [Double]

    public init(columns: Int, rows: Int, values: [Double]) {
        precondition(columns > 0 && rows > 0 && values.count == columns * rows)
        self.columns = columns
        self.rows = rows
        self.values = values.map { $0.isFinite ? max(0, $0) : 0 }
    }

    public func value(column: Int, row: Int) -> Double {
        values[row * columns + column]
    }

    public var total: Double { values.reduce(0, +) }
    public var maximum: Double { values.max() ?? 0 }
    public var mean: Double { total / Double(values.count) }

    /// Karte aus Rechtecken, z. B. wenn nur Objektkästen vorliegen.
    public static func fromRegions(
        _ regions: [DetectedRegion], columns: Int = 48, rows: Int = 64
    ) -> SaliencyMap {
        var values = [Double](repeating: 0, count: columns * rows)
        for region in regions {
            let rect = region.rect.clampedToUnit()
            guard !rect.isEmpty else { continue }
            for row in 0..<rows {
                let y = (Double(row) + 0.5) / Double(rows)
                guard y >= rect.minY, y <= rect.maxY else { continue }
                for column in 0..<columns {
                    let x = (Double(column) + 0.5) / Double(columns)
                    if x >= rect.minX, x <= rect.maxX {
                        values[row * columns + column] += region.confidence
                    }
                }
            }
        }
        return SaliencyMap(columns: columns, rows: rows, values: values)
    }
}

/// Ein erkannter Bereich (Objekt oder Gesicht) im aufrechten Bild, Ursprung oben links.
public struct DetectedRegion: Sendable, Equatable {
    public var rect: NormRect
    public var confidence: Double

    public init(rect: NormRect, confidence: Double) {
        self.rect = rect
        self.confidence = confidence
    }
}

/// Horizont im aufrechten Bild.
public struct HorizonEstimate: Sendable, Equatable {
    /// Neigung in Grad (positiv = gegen den Uhrzeigersinn).
    public var angleDegrees: Double
    /// Höhe der Horizontlinie in Bildmitte (0 = oben, 1 = unten); `nil`, wenn unbekannt.
    public var y: Double?

    public init(angleDegrees: Double, y: Double?) {
        self.angleDegrees = angleDegrees
        self.y = y
    }
}

/// Ein Etikett der Bildklassifikation, z. B. `("dog", 0.82)`.
public struct ClassificationLabel: Sendable, Equatable {
    public var identifier: String
    public var confidence: Double

    public init(_ identifier: String, _ confidence: Double) {
        self.identifier = identifier
        self.confidence = confidence
    }
}

/// Helligkeit und Farbe des Bildes, jeweils 0…1 (linear genug für Regeln).
public struct LightMeasurement: Sendable, Equatable {
    /// Mittlere Helligkeit des ganzen Bildes.
    public var meanLuminance: Double
    /// Mittlere Helligkeit der Bildmitte (mittlere 50 % je Achse).
    public var centerLuminance: Double
    /// Wärme: (Rot − Blau) / (Rot + Blau), −1 (kalt) … +1 (warm).
    public var warmth: Double

    public init(meanLuminance: Double, centerLuminance: Double, warmth: Double) {
        self.meanLuminance = meanLuminance
        self.centerLuminance = centerLuminance
        self.warmth = warmth
    }

    /// Helligkeit des Randes, aus Gesamt- und Mittenwert abgeleitet (Mitte = 25 % der Fläche).
    public var borderLuminance: Double {
        (meanLuminance - 0.25 * centerLuminance) / 0.75
    }
}

/// Alles, was die Analyse aus einem Kamerabild liest. Reine Daten, plattformunabhängig.
public struct SceneFeatures: Sendable, Equatable {
    /// Breite / Höhe des aufrechten Bildes in Pixeln, z. B. 0,75 für 3:4 hochkant.
    public var imageAspect: Double
    public var saliency: SaliencyMap
    public var objects: [DetectedRegion]
    public var faces: [DetectedRegion]
    /// Ganze Menschen, auch ohne sichtbares Gesicht (von hinten, klein vor großer Kulisse).
    public var people: [DetectedRegion]
    public var horizon: HorizonEstimate?
    public var labels: [ClassificationLabel]
    public var light: LightMeasurement
    public var aestheticGrid: AestheticGrid?

    public init(
        imageAspect: Double,
        saliency: SaliencyMap,
        objects: [DetectedRegion] = [],
        faces: [DetectedRegion] = [],
        people: [DetectedRegion] = [],
        horizon: HorizonEstimate? = nil,
        labels: [ClassificationLabel] = [],
        light: LightMeasurement,
        aestheticGrid: AestheticGrid? = nil
    ) {
        self.imageAspect = imageAspect
        self.saliency = saliency
        self.objects = objects
        self.faces = faces
        self.people = people
        self.horizon = horizon
        self.labels = labels
        self.light = light
        self.aestheticGrid = aestheticGrid
    }
}

extension NormRect {
    /// Dieses Rechteck (Sucherraum, Ursprung oben links) in Bildpunkten eines Bildes mit
    /// Ursprung **unten** links, wie Core Image misst. Ganzzahlig gerundet und auf das Bild begrenzt.
    public func bottomLeftPixelRect(in extent: CGRect) -> CGRect {
        CGRect(
            x: extent.minX + x * extent.width,
            y: extent.minY + (1 - y - height) * extent.height,
            width: width * extent.width, height: height * extent.height
        ).integral.intersection(extent)
    }
}

/// Liest Merkmale aus einem Kamerabild (auf Apple-Geräten über Vision, in Tests eine Attrappe).
public protocol SceneFeatureExtracting: Sendable {
    func features(of frame: CameraFrame) async throws -> SceneFeatures
    /// Klassifikations-Etiketten nur für `rect` (Sucherraum, Ursprung oben links), damit der
    /// Motivname zum vorgeschlagenen Rahmen passt (F7–F11). `nil`: nicht verfügbar.
    func labels(of frame: CameraFrame, in rect: NormRect) async -> [ClassificationLabel]?
    var supportsAestheticRanking: Bool { get }
    func aestheticRatings(of frame: CameraFrame, in rects: [NormRect]) async -> [ShotRating]?
}

extension SceneFeatureExtracting {
    public var supportsAestheticRanking: Bool { false }
    public func aestheticRatings(of frame: CameraFrame, in rects: [NormRect]) async -> [ShotRating]? { nil }
    public func labels(of frame: CameraFrame, in rect: NormRect) async -> [ClassificationLabel]? {
        nil
    }
}
