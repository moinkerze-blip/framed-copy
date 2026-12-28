#if os(iOS)
@preconcurrency import AVFoundation
import Foundation

enum CameraDiscovery {
    // Dual Wide combines ultra-wide and wide. Dual combines wide and telephoto.
    static func preferredTypes(for position: CameraPosition) -> [AVCaptureDevice.DeviceType] {
        switch position {
        case .back:
            [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        case .front:
            [.builtInWideAngleCamera]
        }
    }
}

private extension FlashMode {
    var avMode: AVCaptureDevice.FlashMode {
        switch self {
        case .off: .off
        case .auto: .auto
        case .on: .on
        }
    }
}

/// Session operations and video callbacks are confined to `queue`. Each photo has its own delegate.
/// Only the immutable broadcast and Apple's authorization API are accessed outside it.
public final class AVCameraService: NSObject, CameraServicing, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "camera.session", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let frames = FrameBroadcast()
    private var uprightAspect: Double?
    private var device: AVCaptureDevice?
    private var wideReference = 1.0

    private func scale(for device: AVCaptureDevice) -> CameraZoomScale {
        CameraZoomScale(
            minimum: Double(device.minAvailableVideoZoomFactor),
            maximum: Double(device.maxAvailableVideoZoomFactor),
            switches: device.virtualDeviceSwitchOverVideoZoomFactors.map { $0.doubleValue },
            ultraWide: device.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera })
    }
    private let photoOutput = AVCapturePhotoOutput()
    private let writer = CaptureWriter()
    private var pending = PendingPhoto<(delegate: PhotoRequest, reply: CheckedContinuation<Data, Error>)>()
    private var configured = false
    private var needsInitialZoom = false

    // Session configuration can change the active format and available zoom range.
    // Apply once per input, preserving user zoom on a normal resume.
    private func applyInitialZoom() throws {
        guard needsInitialZoom, let device else { return }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        let active = scale(for: device)
        wideReference = active.wide
        if let initial = active.target(1) {
            device.videoZoomFactor = CGFloat(initial)
        }
        needsInitialZoom = false
    }
    private var previewOutput: AVCaptureVideoDataOutput?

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
                    try self.applyInitialZoom()
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    private func camera(for position: CameraPosition) -> AVCaptureDevice? {
        let side: AVCaptureDevice.Position = position == .front ? .front : .back
        for type in CameraDiscovery.preferredTypes(for: position) {
            if let device = AVCaptureDevice.default(type, for: .video, position: side) {
                return device
            }
        }
        return nil
    }

    private func configure() throws {
        guard let selected = camera(for: .back) else { throw CameraError.unavailable }
        let input = try AVCaptureDeviceInput(device: selected)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: queue)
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
        guard session.canAddOutput(photoOutput) else {
            session.removeOutput(output)
            session.removeInput(input)
            throw CameraError.unavailable
        }
        session.addOutput(photoOutput)
        previewOutput = output
        configureConnections()
        device = selected
        needsInitialZoom = true
        configured = true
    }

    private func configureConnections() {
        // Mirror the front preview once via ImageOrientation. Keep photos unmirrored.
        for output in session.outputs {
            guard let connection = output.connection(with: .video) else { continue }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        }
        uprightAspect = nil
    }

    public func stop() async {
        await withCheckedContinuation { continuation in
            queue.async {
                if let device = self.device, device.isRampingVideoZoom,
                   (try? device.lockForConfiguration()) != nil {
                    device.cancelVideoZoomRamp()
                    device.unlockForConfiguration()
                }
                if self.session.isRunning { self.session.stopRunning() }
                self.uprightAspect = nil
                self.pending.cancel()?.reply.resume(throwing: CameraError.unavailable)
                continuation.resume()
            }
        }
    }

    public nonisolated func makeFrameStream() -> AsyncStream<CameraFrame> { frames.stream() }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer,
                              from connection: AVCaptureConnection) {
        guard connection === previewOutput?.connection(with: .video),
              let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        let width = Double(CVPixelBufferGetWidth(buffer))
        let height = Double(CVPixelBufferGetHeight(buffer))
        uprightAspect = connection.videoRotationAngle == 90 ? width / height : height / width
        frames.yield(CameraFrame(pixelBuffer: PixelBufferRef(buffer),
                                 timestamp: CMSampleBufferGetPresentationTimeStamp(sample).seconds,
                                 orientation: CameraPreviewOrientation.resolve(
                                    front: device?.position == .front, upright: connection.videoRotationAngle == 90),
                                 zoomFactor: Double(device?.videoZoomFactor ?? 1) / wideReference))
    }

    public func availableZoomFactors() async -> [Double] {
        await withCheckedContinuation { reply in
            queue.async {
                guard let device = self.device else { reply.resume(returning: [1]); return }
                reply.resume(returning: self.scale(for: device).steps)
            }
        }
    }

    public func zoomRange() async -> ClosedRange<Double> {
        await withCheckedContinuation { reply in
            queue.async {
                guard let device = self.device else { reply.resume(returning: 1...1); return }
                reply.resume(returning: self.scale(for: device).range)
            }
        }
    }

    public func setZoom(_ factor: Double, animated: Bool) async {
        await withCheckedContinuation { (reply: CheckedContinuation<Void, Never>) in
            queue.async {
                defer { reply.resume() }
                guard self.session.isRunning, let device = self.device else { return }
                do { try device.lockForConfiguration() } catch { return }
                defer { device.unlockForConfiguration() }
                guard let target = self.scale(for: device).target(factor) else { return }
                if device.isRampingVideoZoom { device.cancelVideoZoomRamp() }
                let current = Double(device.videoZoomFactor)
                if animated && abs(current - target) > 0.001 {
                    // AVFoundation measures ramp speed in powers of two per second.
                    device.ramp(toVideoZoomFactor: CGFloat(target),
                                withRate: Float(max(0.01, abs(log2(target / current)))))
                } else {
                    device.videoZoomFactor = CGFloat(target)
                }
            }
        }
    }

    private var flash: FlashMode = .off

    private var supportedFlash: [FlashMode] {
        guard session.isRunning, device?.isFlashAvailable == true else { return [.off] }
        return FlashMode.allCases.filter { photoOutput.supportedFlashModes.contains($0.avMode) }
    }

    public func availableFlashModes() async -> [FlashMode] {
        await withCheckedContinuation { reply in
            queue.async { reply.resume(returning: self.supportedFlash) }
        }
    }

    public func setFlash(_ mode: FlashMode) async {
        await withCheckedContinuation { (reply: CheckedContinuation<Void, Never>) in
            queue.async {
                self.flash = mode.supported(in: self.supportedFlash)
                reply.resume()
            }
        }
    }
    public func setPosition(_ position: CameraPosition) async throws {
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.replaceCamera(position)
                    try self.applyInitialZoom()
                    reply.resume()
                } catch { reply.resume(throwing: error) }
            }
        }
    }

    private func replaceCamera(_ position: CameraPosition) throws {
        guard session.isRunning, pending.isEmpty,
              let previous = session.inputs.first as? AVCaptureDeviceInput,
              let selected = camera(for: position) else { throw CameraError.unavailable }
        guard previous.device.uniqueID != selected.uniqueID else { return }
        let next = try AVCaptureDeviceInput(device: selected)

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.removeInput(previous)
        if session.canAddInput(next) {
            session.addInput(next)
            if previewOutput?.connection(with: .video) != nil,
               photoOutput.connection(with: .video) != nil {
                device = selected
                needsInitialZoom = true
                flash = .off
                configureConnections()
                return
            }
            session.removeInput(next)
        }
        if session.canAddInput(previous) {
            session.addInput(previous)
            configureConnections()
        } else {
            // Allow the next start to rebuild the session from scratch.
            if let previewOutput { session.removeOutput(previewOutput) }
            session.removeOutput(photoOutput)
            previewOutput = nil
            device = nil
            configured = false
        }
        throw CameraError.unavailable
    }
    public func focus(at point: NormPoint) async {
        await withCheckedContinuation { (reply: CheckedContinuation<Void, Never>) in
            queue.async {
                defer { reply.resume() }
                guard self.session.isRunning, self.pending.isEmpty,
                      let device = self.device,
                      let aspect = self.uprightAspect,
                      let target = FocusPoint.devicePoint(
                        point, uprightAspect: aspect, mirrored: device.position == .front
                      ) else { return }
                do { try device.lockForConfiguration() } catch { return }
                defer { device.unlockForConfiguration() }
                if device.isFocusPointOfInterestSupported {
                    let mode: AVCaptureDevice.FocusMode = device.isFocusModeSupported(.continuousAutoFocus)
                        ? .continuousAutoFocus : .autoFocus
                    if device.isFocusModeSupported(mode) {
                        device.focusPointOfInterest = target
                        device.focusMode = mode
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    let mode: AVCaptureDevice.ExposureMode = device.isExposureModeSupported(.continuousAutoExposure)
                        ? .continuousAutoExposure : .autoExpose
                    if device.isExposureModeSupported(mode) {
                        device.exposurePointOfInterest = target
                        device.exposureMode = mode
                    }
                }
            }
        }
    }
    public func capturePhoto() async throws -> Capture {
        try Task.checkCancellation()
        let date = Date()
        let bytes: Data = try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning, self.pending.isEmpty,
                      self.photoOutput.availablePhotoCodecTypes.contains(.hevc),
                      let connection = self.photoOutput.connection(with: .video),
                      connection.isActive, connection.isVideoRotationAngleSupported(90)
                else {
                    continuation.resume(throwing: CameraError.unavailable)
                    return
                }
                connection.videoRotationAngle = 90
                let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                let mode = self.flash.supported(in: self.supportedFlash).avMode
                if self.photoOutput.supportedFlashModes.contains(mode) {
                    settings.flashMode = mode
                }
                let id = settings.uniqueID
                let request = PhotoRequest { result in
                    self.queue.async {
                        self.pending.take(id: id)?.reply.resume(with: result)
                    }
                }
                self.pending.begin(id: id, value: (request, continuation))
                self.photoOutput.capturePhoto(with: settings, delegate: request)
            }
        }
        try Task.checkCancellation()
        return try await writer.store(bytes, at: date)
    }
}

/// AVFoundation delivers processing and final completion in order for a single request.
/// Wait for the final callback, which can report failure even after successful processing.
private final class PhotoRequest: NSObject, AVCapturePhotoCaptureDelegate {
    private var bytes: Data?
    private var processingError: Error?
    private let finish: @Sendable (Result<Data, Error>) -> Void

    init(finish: @escaping @Sendable (Result<Data, Error>) -> Void) {
        self.finish = finish
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error {
            processingError = error
        } else {
            bytes = photo.fileDataRepresentation()
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        finish(PhotoResult.resolve(bytes, processingError: processingError, error: error))
    }
}

#endif
