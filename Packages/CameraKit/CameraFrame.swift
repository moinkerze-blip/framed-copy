import Foundation

#if canImport(CoreVideo)
    import CoreVideo
#endif

/// Wie der Kamerapuffer gedreht und gespiegelt werden muss, damit er aufrecht wie das
/// spätere Foto erscheint. Entspricht `CGImagePropertyOrientation`.
///
/// Der Sensorpuffer ist quer. Bei fester Hochformat-Oberfläche gilt:
/// Rückkamera `.right`, Frontkamera `.leftMirrored`.
public enum ImageOrientation: UInt32, Sendable, Codable, CaseIterable {
    case up = 1
    case upMirrored = 2
    case down = 3
    case downMirrored = 4
    case leftMirrored = 5
    case right = 6
    case rightMirrored = 7
    case left = 8

    public var isMirrored: Bool {
        switch self {
        case .upMirrored, .downMirrored, .leftMirrored, .rightMirrored: true
        case .up, .down, .left, .right: false
        }
    }

    /// Ausrichtung für die feste Hochformat-Oberfläche.
    public static func portrait(for position: CameraPosition) -> ImageOrientation {
        position == .front ? .leftMirrored : .right
    }
}

/// Ein Kamerapuffer, der zwischen Isolationsbereichen weitergegeben werden darf.
///
/// **Isolationsvertrag (Swift 6):** `CVPixelBuffer` ist nicht `Sendable`. Wir markieren die
/// Hülle als `@unchecked Sendable` und garantieren dafür:
/// 1. Nach der Übergabe schreibt niemand mehr in den Puffer (nur lesen, auch Vision liest nur).
/// 2. Verbraucher halten den Puffer nur kurz. Die Kamera nimmt Puffer aus einem kleinen Pool;
///    wer Puffer sammelt, bringt die Kamera ins Stocken. Deshalb liefern Kameradienste Bilder
///    über einen Stream mit `.bufferingNewest(1)`: alte Bilder werden verworfen, nicht gestaut.
/// 3. Wer Pixel ändern will, kopiert vorher.
public struct PixelBufferRef: @unchecked Sendable {
    #if canImport(CoreVideo)
        public let buffer: CVPixelBuffer

        public init(_ buffer: CVPixelBuffer) {
            self.buffer = buffer
        }

        public var width: Int { CVPixelBufferGetWidth(buffer) }
        public var height: Int { CVPixelBufferGetHeight(buffer) }
    #else
        // Ersatz für Plattformen ohne CoreVideo (Linux-Tests der reinen Logik).
        public let width: Int
        public let height: Int

        public init(width: Int, height: Int) {
            self.width = width
            self.height = height
        }
    #endif
}

/// Ein Bild aus dem Videostrom der Kamera.
public struct CameraFrame: Sendable {
    /// Der Puffer im Sensorformat (quer). Drehung siehe `orientation`.
    public let pixelBuffer: PixelBufferRef
    /// Präsentationszeit in Sekunden auf der monotonen Uhr der Kamera-Session.
    /// Nur für Abstände zwischen Bildern verwenden, nicht als Uhrzeit.
    public let timestamp: TimeInterval
    /// Position im aktuellen Videodurchlauf. Bei Livebildern nil.
    public let playbackTime: TimeInterval?
    /// Drehung/Spiegelung bis zum aufrechten Bild. An Vision als Orientierung weitergeben.
    public let orientation: ImageOrientation
    /// Zoomfaktor zum Zeitpunkt des Bildes (1 = Weitwinkel 1x).
    public let zoomFactor: Double

    public init(
        pixelBuffer: PixelBufferRef, timestamp: TimeInterval, orientation: ImageOrientation,
        zoomFactor: Double, playbackTime: TimeInterval? = nil
    ) {
        self.pixelBuffer = pixelBuffer
        self.timestamp = timestamp
        self.playbackTime = playbackTime
        self.orientation = orientation
        self.zoomFactor = zoomFactor
    }
}
