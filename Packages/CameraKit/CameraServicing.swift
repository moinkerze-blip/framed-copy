import Foundation

public enum CameraPosition: String, Sendable, Codable {
    case back
    case front
}

public enum FlashMode: String, Sendable, Codable, CaseIterable {
    case off
    case on
    case auto
}

public enum CameraAuthorization: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
}

public enum CameraError: Error, Sendable, Equatable {
    case notAuthorized
    case unavailable
    case captureFailed(String)
}

/// Kameradaten aus den EXIF-Angaben einer Aufnahme. Fehlende Werte bleiben `nil`.
public struct CaptureMetadata: Sendable, Codable, Equatable {
    public var make: String?
    public var model: String?
    /// Brennweite umgerechnet auf Kleinbild (mm).
    public var focalLength35mm: Int?
    public var aperture: Double?
    /// Belichtungszeit in Sekunden, z. B. 0.000125 für 1/8000 s.
    public var exposureTime: Double?
    public var iso: Int?
    public var date: Date?

    public init(
        make: String? = nil,
        model: String? = nil,
        focalLength35mm: Int? = nil,
        aperture: Double? = nil,
        exposureTime: Double? = nil,
        iso: Int? = nil,
        date: Date? = nil
    ) {
        self.make = make
        self.model = model
        self.focalLength35mm = focalLength35mm
        self.aperture = aperture
        self.exposureTime = exposureTime
        self.iso = iso
        self.date = date
    }
}

/// Eine Aufnahme, die bis Save oder Delete im temporären App-Ordner liegt.
public struct Capture: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let createdAt: Date
    /// HEIC im App-Container (`Caches/Captures/<id>/`).
    public let originalURL: URL
    public let metadata: CaptureMetadata

    public init(
        id: UUID = UUID(), createdAt: Date = Date(), originalURL: URL, metadata: CaptureMetadata
    ) {
        self.id = id
        self.createdAt = createdAt
        self.originalURL = originalURL
        self.metadata = metadata
    }
}

/// Zugriff auf die Kamera. Umsetzungen: echte Kamera (`AVCameraService`, B1) und
/// Videodatei für Simulator und CI (`VideoFileCameraService`, B1a), Attrappe für Tests.
public protocol CameraServicing: Sendable {
    func authorization() async -> CameraAuthorization
    func requestAuthorization() async -> CameraAuthorization

    func start() async throws
    func stop() async

    /// Neuer Strom von Kamerabildern. Jeder Aufruf liefert einen eigenen Strom;
    /// Umsetzungen puffern mit `.bufferingNewest(1)` (siehe `PixelBufferRef`).
    func makeFrameStream() -> AsyncStream<CameraFrame>

    /// Zoomstufen, die das Gerät wirklich kann, z. B. [0.5, 1, 2, 4, 8].
    func availableZoomFactors() async -> [Double]
    func zoomRange() async -> ClosedRange<Double>
    func setZoom(_ factor: Double, animated: Bool) async

    func availableFlashModes() async -> [FlashMode]
    func setFlash(_ mode: FlashMode) async
    func setPosition(_ position: CameraPosition) async throws
    /// Fokus und Belichtung auf einen Punkt im normierten Bildraum.
    func focus(at point: NormPoint) async

    func capturePhoto() async throws -> Capture
}

public extension CameraServicing {
    func availableFlashModes() async -> [FlashMode] { [.off] }
}

public extension FlashMode {
    func supported(in modes: [FlashMode]) -> FlashMode {
        modes.contains(self) ? self : .off
    }
}
