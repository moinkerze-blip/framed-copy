import Foundation

/// Attrappe für Tests und Vorschauen. Liefert keine Bilder von selbst;
/// Tests schieben Bilder mit `emit(_:)` hinein.
public actor FakeCameraService: CameraServicing {
    public private(set) var isRunning = false
    public private(set) var zoom: Double = 1
    public private(set) var flash: FlashMode = .off
    public private(set) var position: CameraPosition = .back
    public private(set) var focusPoints: [NormPoint] = []
    public var authorizationState: CameraAuthorization
    public var zoomFactors: [Double]
    public var captureResult: Result<Capture, CameraError>

    private var continuations: [UUID: AsyncStream<CameraFrame>.Continuation] = [:]

    public init(
        authorization: CameraAuthorization = .authorized,
        zoomFactors: [Double] = [0.5, 1, 2, 4, 8],
        captureResult: Result<Capture, CameraError> = .success(
            Capture(originalURL: URL(fileURLWithPath: "/dev/null"), metadata: CaptureMetadata())
        )
    ) {
        self.authorizationState = authorization
        self.zoomFactors = zoomFactors
        self.captureResult = captureResult
    }

    public func authorization() async -> CameraAuthorization { authorizationState }

    public func requestAuthorization() async -> CameraAuthorization {
        if authorizationState == .notDetermined { authorizationState = .authorized }
        return authorizationState
    }

    public func start() async throws {
        guard authorizationState == .authorized else { throw CameraError.notAuthorized }
        isRunning = true
    }

    public func stop() async { isRunning = false }

    public nonisolated func makeFrameStream() -> AsyncStream<CameraFrame> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: CameraFrame.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        Task { await self.register(id, continuation) }
        return stream
    }

    private func register(_ id: UUID, _ continuation: AsyncStream<CameraFrame>.Continuation) {
        continuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.unregister(id) }
        }
    }

    private func unregister(_ id: UUID) { continuations[id] = nil }

    /// Schickt ein Bild an alle offenen Ströme.
    public func emit(_ frame: CameraFrame) {
        for continuation in continuations.values { continuation.yield(frame) }
    }

    public func availableZoomFactors() async -> [Double] { zoomFactors }

    public func zoomRange() async -> ClosedRange<Double> {
        (zoomFactors.min() ?? 1)...(zoomFactors.max() ?? 1)
    }

    public func setZoom(_ factor: Double, animated: Bool) async {
        let range = await zoomRange()
        zoom = min(max(factor, range.lowerBound), range.upperBound)
    }

    public func setFlash(_ mode: FlashMode) async { flash = mode }
    public func setPosition(_ position: CameraPosition) async throws { self.position = position }
    public func focus(at point: NormPoint) async { focusPoints.append(point) }

    public func capturePhoto() async throws -> Capture {
        try captureResult.get()
    }
}
