#if canImport(AVFoundation)
import AVFoundation
import Foundation

/// Realtime, looping playback of an upright 3:4 fixture. Decoding stays on this actor.
/// This deliberately exposes only 1×; simulated zoom/flash/lenses are not presented as hardware.
public actor VideoFileCameraService: CameraServicing {
    private let url: URL
    private let orientation: ImageOrientation
    private nonisolated let frames = FrameBroadcast()
    private var playback: Task<Void, Never>?
    private var reader: AVAssetReader?
    private var lastTimestamp: Double = -1
    private let writer = CaptureWriter()
    private var latestFrame: CameraFrame?
    #if targetEnvironment(simulator)
    private var failNextCapture = ProcessInfo.processInfo.arguments.contains("--test-capture-retry")
    #endif
    private var starting = false
    private var lifecycle = 0
    public private(set) var playbackError: String?

    public init(url: URL, orientation: ImageOrientation = .up) {
        self.url = url
        self.orientation = orientation
    }

    public func authorization() async -> CameraAuthorization { .authorized }
    public func requestAuthorization() async -> CameraAuthorization { .authorized }
    public nonisolated func makeFrameStream() -> AsyncStream<CameraFrame> { frames.stream() }

    public func start() async throws {
        try await start(beforeReading: nil)
    }

    func start(beforeReading: (@Sendable () async -> Void)?) async throws {
        guard playback == nil, !starting else { return }
        starting = true
        let generation = lifecycle
        defer { if generation == lifecycle { starting = false } }
        // Validate before returning so callers can display missing/corrupt-file errors.
        guard FileManager.default.fileExists(atPath: url.path) else { throw CameraError.unavailable }
        let output = try await makeReader(beforeReading: beforeReading)
        guard generation == lifecycle, !Task.isCancelled else {
            if generation == lifecycle { reader?.cancelReading() }
            throw CancellationError()
        }
        guard playback == nil else { return }
        playbackError = nil
        playback = Task { await self.play(firstOutput: output) }
    }

    public func stop() async {
        await stop(beforeCleanup: nil)
    }

    func stop(beforeCleanup: (@Sendable () async -> Void)?) async {
        lifecycle += 1
        starting = false
        latestFrame = nil
        let task = playback
        task?.cancel()
        // Keep playback set while awaiting termination, preventing overlapping starts.
        if let task {
            await task.value
            if let beforeCleanup { await beforeCleanup() }
            // The first returning stop releases this playback. Later stops must leave
            // a replacement reader alone, even while its start is still loading.
            guard playback == task else { return }
        }
        reader?.cancelReading()
        reader = nil
        playback = nil
    }

    private func makeReader(beforeReading: (@Sendable () async -> Void)? = nil) async throws -> AVAssetReaderTrackOutput {
        let generation = lifecycle
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CameraError.unavailable
        }
        if let beforeReading { await beforeReading() }
        // A stop can finish and a new start can install its reader while the track loads.
        guard generation == lifecycle else { throw CancellationError() }
        try Task.checkCancellation()
        let nextReader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        guard nextReader.canAdd(output) else { throw CameraError.unavailable }
        nextReader.add(output)
        guard nextReader.startReading() else { throw CameraError.unavailable }
        reader = nextReader
        return output
    }

    private func play(firstOutput: AVAssetReaderTrackOutput) async {
        var output = firstOutput
        do {
            while !Task.isCancelled {
                let wallStart = ContinuousClock.now
                let offset = max(0, lastTimestamp + 1.0 / 30)
                var firstPTS: Double?
                var count = 0
                while !Task.isCancelled, let sample = output.copyNextSampleBuffer() {
                    let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                    guard pts.isFinite, let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
                    if firstPTS == nil { firstPTS = pts }
                    let elapsed = max(0, pts - (firstPTS ?? pts))
                    try await ContinuousClock().sleep(until: wallStart.advanced(by: .seconds(elapsed)))
                    try Task.checkCancellation()
                    let timestamp = max(offset + elapsed, lastTimestamp + 0.000001)
                    lastTimestamp = timestamp
                    let frame = CameraFrame(pixelBuffer: PixelBufferRef(buffer), timestamp: timestamp,
                                            orientation: orientation, zoomFactor: 1, playbackTime: elapsed)
                    latestFrame = frame
                    frames.yield(frame)
                    count += 1
                }
                try Task.checkCancellation()
                guard count > 0, reader?.status == .completed else { throw CameraError.unavailable }
                output = try await makeReader()
            }
        } catch is CancellationError {
            // Normal stop/background transition.
        } catch {
            latestFrame = nil
            playbackError = String(describing: error)
            frames.finish()
        }
    }

    public func availableZoomFactors() async -> [Double] { [1] }
    public func zoomRange() async -> ClosedRange<Double> { 1...1 }
    public func setZoom(_ factor: Double, animated: Bool) async {}
    public func setFlash(_ mode: FlashMode) async {}
    public func setPosition(_ position: CameraPosition) async throws {
        guard position == .back else { throw CameraError.unavailable }
    }
    public func focus(at point: NormPoint) async {}
    public func capturePhoto() async throws -> Capture {
        try Task.checkCancellation()
        guard let frame = latestFrame else { throw CameraError.unavailable }
        #if targetEnvironment(simulator)
        if failNextCapture {
            failNextCapture = false
            throw CameraError.unavailable
        }
        #endif
        return try await writer.encode(frame, at: Date())
    }
}
#endif
