#if os(iOS)
@preconcurrency import AVFoundation
import Foundation

/// Every capture-session/device operation and delegate callback is confined to `queue`.
/// Only the immutable broadcast and Apple's authorization API are accessed outside it.
public final class AVCameraService: NSObject, CameraServicing, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "camera.session", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let frames = FrameBroadcast()
    private var device: AVCaptureDevice?
    private var configured = false

    public func authorization() async -> CameraAuthorization {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    public func requestAuthorization() async -> CameraAuthorization {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        return granted ? .authorized : .denied
    }

    public func start() async throws {
        guard await authorization() == .authorized else { throw CameraError.notAuthorized }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    if !self.configured { try self.configure() }
                    if !self.session.isRunning { self.session.startRunning() }
                    guard self.session.isRunning else { throw CameraError.unavailable }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    private func configure() throws {
        let selected = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        guard let selected else { throw CameraError.unavailable }
        let input = try AVCaptureDeviceInput(device: selected)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: queue)
        // On a virtual device the native minimum can be the ultra-wide camera.
        // Normalize the initial position to the first switch-over (physical wide = displayed 1×).
        try selected.lockForConfiguration()
        selected.videoZoomFactor = min(selected.maxAvailableVideoZoomFactor,
            max(selected.minAvailableVideoZoomFactor, selected.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1))
        selected.unlockForConfiguration()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input) else { throw CameraError.unavailable }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            throw CameraError.unavailable
        }
        session.addOutput(output)
        // Request upright buffers, so preview and future Vision input use identical coordinates.
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        device = selected
        configured = true
    }

    public func stop() async {
        await withCheckedContinuation { continuation in
            queue.async {
                if self.session.isRunning { self.session.stopRunning() }
                continuation.resume()
            }
        }
    }

    public nonisolated func makeFrameStream() -> AsyncStream<CameraFrame> { frames.stream() }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer,
                              from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        frames.yield(CameraFrame(pixelBuffer: PixelBufferRef(buffer),
                                 timestamp: CMSampleBufferGetPresentationTimeStamp(sample).seconds,
                                 orientation: connection.videoRotationAngle == 90 ? .up : .right,
                                 zoomFactor: 1))
    }

    // First vertical slice: preview only. Lens/flash/capture controls remain absent until B1 is complete.
    public func availableZoomFactors() async -> [Double] { [1] }
    public func zoomRange() async -> ClosedRange<Double> { 1...1 }
    public func setZoom(_ factor: Double, animated: Bool) async {}
    public func setFlash(_ mode: FlashMode) async {}
    public func setPosition(_ position: CameraPosition) async throws {
        guard position == .back else { throw CameraError.unavailable }
    }
    public func focus(at point: NormPoint) async {}
    public func capturePhoto() async throws -> Capture { throw CameraError.unavailable }
}
#endif
