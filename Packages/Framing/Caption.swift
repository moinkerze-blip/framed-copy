import CameraKit
import Foundation

/// Ein Stück Text der Bildunterschrift; `strong` = Kameramodell (`captionStrong`, Semibold).
public struct CaptionSegment: Sendable, Equatable {
    public var text: String
    public var strong: Bool

    public init(_ text: String, strong: Bool = false) {
        self.text = text
        self.strong = strong
    }
}

/// Inhalt der Bildunterschrift im Rahmen „White“ (DESIGN.md §5). Fehlende Werte fallen weg.
public struct Caption: Sendable, Equatable {
    /// Zeile 1, z. B. „Aufgenommen mit **iPhone 16 Pro** Apple“. Leer, wenn Modell und
    /// Hersteller fehlen.
    public var modelLine: [CaptionSegment]
    /// Zeile 2, z. B. „24mm   f/1.8   1/8000s   ISO80“. Leer, wenn alle Werte fehlen.
    public var exposureLine: String

    public var isEmpty: Bool { modelLine.isEmpty && exposureLine.isEmpty }
}

/// Formatiert `CaptureMetadata` für die Bildunterschrift (D3).
public enum CaptionFormatter {
    /// Eigener Text statt der Formulierung der Referenz (DESIGN.md §5).
    public static let prefix = "Aufgenommen mit"
    /// Abstand zwischen den Werten der EXIF-Zeile: drei Leerzeichen (DESIGN.md §5).
    public static let separator = "   "

    public static func caption(for metadata: CaptureMetadata) -> Caption {
        Caption(modelLine: modelLine(metadata), exposureLine: exposureLine(metadata))
    }

    public static func modelLine(_ metadata: CaptureMetadata) -> [CaptionSegment] {
        let model = metadata.model.flatMap(cleaned)
        let make = metadata.make.flatMap(cleaned)
        switch (model, make) {
        case (nil, nil):
            return []
        case (let model?, let make?):
            // Steht der Hersteller schon im Modellnamen, nicht doppelt nennen.
            if model.lowercased().hasPrefix(make.lowercased()) {
                return [CaptionSegment(prefix + " "), CaptionSegment(model, strong: true)]
            }
            return [
                CaptionSegment(prefix + " "), CaptionSegment(model, strong: true),
                CaptionSegment(" " + make),
            ]
        case (let model?, nil):
            return [CaptionSegment(prefix + " "), CaptionSegment(model, strong: true)]
        case (nil, let make?):
            return [CaptionSegment(prefix + " "), CaptionSegment(make, strong: true)]
        }
    }

    public static func exposureLine(_ metadata: CaptureMetadata) -> String {
        [
            metadata.focalLength35mm.flatMap(focalLength),
            metadata.aperture.flatMap(aperture),
            metadata.exposureTime.flatMap(exposureTime),
            metadata.iso.flatMap(iso),
        ]
        .compactMap { $0 }
        .joined(separator: separator)
    }

    /// 24 → „24mm“.
    public static func focalLength(_ millimeters: Int) -> String? {
        millimeters > 0 ? "\(millimeters)mm" : nil
    }

    /// Plausible Werte. Alles außerhalb gilt als fehlende Angabe (kein Absturz bei kaputtem EXIF).
    public static let apertureRange: ClosedRange<Double> = 0.5...128
    public static let exposureRange: ClosedRange<Double> = 1e-6...3600

    /// 1.8 → „f/1.8“, 2.0 → „f/2“, 1.78 → „f/1.8“.
    public static func aperture(_ value: Double) -> String? {
        guard value.isFinite, apertureRange.contains(value) else { return nil }
        return oneDecimal((value * 10).rounded() / 10).map { "f/" + $0 }
    }

    /// 0.000125 → „1/8000s“, 0.5 → „1/2s“, 0.8 → „0.8s“, 1 → „1s“, 2.5 → „2.5s“.
    public static func exposureTime(_ seconds: Double) -> String? {
        guard seconds.isFinite, exposureRange.contains(seconds) else { return nil }
        if seconds >= 1 {
            return oneDecimal((seconds * 10).rounded() / 10).map { $0 + "s" }
        }
        // Bruch nur, wenn er die Zeit gut trifft; sonst z. B. 0,8 s → „0.8s“ statt „1/1s“.
        guard let rounded = Int(exactly: (1 / seconds).rounded()) else { return nil }
        let denominator = max(1, rounded)
        let fraction = 1 / Double(denominator)
        if denominator > 1, abs(fraction - seconds) / seconds <= 0.05 {
            return "1/\(denominator)s"
        }
        var text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), seconds)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text + "s"
    }

    /// 80 → „ISO80“.
    public static func iso(_ value: Int) -> String? {
        value > 0 ? "ISO\(value)" : nil
    }

    /// Ganze Zahlen ohne Nachkommastelle, sonst eine Stelle. `nil`, wenn nicht darstellbar.
    private static func oneDecimal(_ value: Double) -> String? {
        guard value.isFinite else { return nil }
        if value == value.rounded() {
            return Int(exactly: value).map(String.init)
        }
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func cleaned(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Maße des Rahmens „White“ (DESIGN.md §5) in Pixeln, Ursprung oben links.
public struct WhiteFrameLayout: Sendable, Equatable {
    public var canvasWidth: Double
    public var canvasHeight: Double
    /// Lage des Fotos auf der Fläche.
    public var photoX: Double
    public var photoY: Double
    public var photoWidth: Double
    public var photoHeight: Double
    /// Mitte des unteren Randes (Bildunterschrift vertikal mittig).
    public var captionCenterY: Double
    /// Schriftgrößen relativ zur Rahmenbreite (DESIGN.md: 3,2 % und 2,3 %).
    public var modelFontSize: Double
    public var exposureFontSize: Double
    /// Abstand zwischen Zeile 1 und Zeile 2: 0,6 × Schriftgröße der EXIF-Zeile
    /// (freigegeben am 2026-12-17, DECISIONS.md).
    public var lineGap: Double
    /// Mitte der Zeilen, wenn beide vorhanden sind; der Zeilenblock ist im unteren Rand
    /// vertikal zentriert. Mit nur einer Zeile steht sie auf `captionCenterY`.
    public var modelLineCenterY: Double
    public var exposureLineCenterY: Double

    /// Rand oben, links, rechts: 2,5 % der Bildbreite; unten: 12 %.
    public static let sideRatio = 0.025
    public static let bottomRatio = 0.12
    public static let modelFontRatio = 0.032
    public static let exposureFontRatio = 0.023
    public static let lineGapToExposureFont = 0.6

    public init(photoWidth: Double, photoHeight: Double) {
        let side = photoWidth * Self.sideRatio
        let bottom = photoWidth * Self.bottomRatio
        canvasWidth = photoWidth + 2 * side
        canvasHeight = photoHeight + side + bottom
        photoX = side
        photoY = side
        self.photoWidth = photoWidth
        self.photoHeight = photoHeight
        captionCenterY = side + photoHeight + bottom / 2
        modelFontSize = canvasWidth * Self.modelFontRatio
        exposureFontSize = canvasWidth * Self.exposureFontRatio
        lineGap = exposureFontSize * Self.lineGapToExposureFont
        let blockHeight = modelFontSize + lineGap + exposureFontSize
        let blockTop = captionCenterY - blockHeight / 2
        modelLineCenterY = blockTop + modelFontSize / 2
        exposureLineCenterY = blockTop + modelFontSize + lineGap + exposureFontSize / 2
    }
}
