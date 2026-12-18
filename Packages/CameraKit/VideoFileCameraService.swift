#if canImport(AVFoundation)
import AVFoundation
import Foundation
import CoreImage
import ImageIO

/// Realtime, looping playback of an upright 3:4 fixture. Decoding stays on this actor.
/// This deliberately exposes only 1×; simulated zoom/flash/lenses are not presented as hardware.
public actor VideoFileCameraService: CameraServicing {
    private let url: URL
    private let orientation: ImageOrientation
    private nonisolated let frames = FrameBroadcast()
    private var playback: Task<Void, Never>?
    private var reader: AVAssetReader?
    private var lastTimestamp: Double = -1
    private var latestFrame: CameraFrame?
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
        guard playback == nil, !starting else { return }
        starting = true
        defer { starting = false }
        let generation = lifecycle
        // Validate before returning so callers can display missing/corrupt-file errors.
        guard FileManager.default.fileExists(atPath: url.path) else { throw CameraError.unavailable }
        let output = try await makeReader()
        guard generation == lifecycle, !Task.isCancelled else {
            reader?.cancelReading()
            throw CancellationError()
        }
        guard playback == nil else { return }
        playbackError = nil
        playback = Task { await self.play(firstOutput: output) }
    }

    public func stop() async {
        lifecycle += 1
        latestFrame = nil
        let task = playback
        task?.cancel()
        // Keep playback set while awaiting termination, preventing overlapping starts.
        await task?.value
        reader?.cancelReading()
        reader = nil
        playback = nil
    }

    private func makeReader() async throws -> AVAssetReaderTrackOutput {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CameraError.unavailable
        }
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
        let date = Date()
        let id = UUID()
        let image = CIImage(cvPixelBuffer: frame.pixelBuffer.buffer)
            .oriented(forExifOrientation: Int32(frame.orientation.rawValue))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let data = CIContext().heifRepresentation(of: image, format: .RGBA8,
                                                        colorSpace: space, options: [:])
        else { throw CameraError.captureFailed("HEIC") }
        try Task.checkCancellation()
        let files = FileManager.default
        let root = try files.url(for: .cachesDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)
        let folder = root.appendingPathComponent("Captures").appendingPathComponent(id.uuidString)
        let original = folder.appendingPathComponent("original.heic")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try data.write(to: original, options: .atomic)
            try Task.checkCancellation()
            return Capture(id: id, createdAt: date, originalURL: original, metadata: CaptureMetadata())
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
    }
}
#endif
