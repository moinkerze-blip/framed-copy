#if os(iOS)
import CameraKit
import CoreImage
import Foundation
import Observation
import Motion
import SceneGuide
import UIKit

private actor PreviewRenderer {
    private let context = CIContext(options: [.cacheIntermediates: false])
    #if targetEnvironment(simulator)
    private var simulatedFailures = ProcessInfo.processInfo.arguments.contains("--test-camera-render-retry")
        ? PreviewFailures.limit : 0
    #endif

    func render(_ frame: CameraFrame) -> CGImage? {
        #if targetEnvironment(simulator)
        if simulatedFailures > 0 {
            simulatedFailures -= 1
            return nil
        }
        #endif
        let source = CIImage(cvPixelBuffer: frame.pixelBuffer.buffer)
            .oriented(forExifOrientation: Int32(frame.orientation.rawValue))
        let extent = source.extent
        // The same centered 3:4 image space is used by the preview and future analysis.
        let width = min(extent.width, extent.height * 0.75)
        let height = width / 0.75
        let crop = CGRect(x: extent.midX-width/2, y: extent.midY-height/2, width: width, height: height)
        let scale = min(1, 720 / width)
        let image = source.cropped(to: crop).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(image, from: image.extent)
    }
}

@MainActor @Observable
final class CameraViewModel {
    enum Status: Equatable { case starting, running, denied, failed }
    private(set) var status: Status = .starting
    private(set) var image: CGImage?
    let guide: GuideController
    #if targetEnvironment(simulator)
    private let holdLostFrame: Bool
    #endif
    let isDemo: Bool
    private let usesVision: Bool
    @ObservationIgnored private var analysis: Task<Void, Never>?
    @ObservationIgnored private var zoomCommand: Task<Void, Never>?
    var isSizing = false
    private(set) var selection: ManualCrop?
    private(set) var seconds = 0
    @ObservationIgnored private var countdown: Task<Void, Never>?

    func release(_ crop: ManualCrop) {
        guard selection == nil, canFocus, case .idle = guide.phase else { return }
        selection = crop
    }

    var canAdjustSelection: Bool { selection != nil && seconds == 0 }

    func adjustSelection(_ crop: ManualCrop) {
        guard canAdjustSelection else { return }
        selection = crop
    }

    func resizedSelection(_ crop: ManualCrop, dx: Double, dy: Double) -> ManualCrop {
        crop.resized(dx: dx, dy: dy, maximumZoom: maximumZoom)
    }

    func confirmSelection() {
        guard canAdjustSelection, let crop = selection, canFocus, case .idle = guide.phase else { return }
        seconds = 2
        countdown = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(1))
                try Task.checkCancellation()
                self?.seconds = 1
                try await Task.sleep(for: .seconds(1))
                try Task.checkCancellation()
            } catch { return }
            guard let self else { return }
            self.countdown = nil
            self.clearSelection()
            guard self.canFocus, case .idle = self.guide.phase else { return }
            self.guide.send(.manualTarget(crop.rect, desiredZoom: crop.targetZoom))
            if let generation = self.guide.phase.generation {
                self.startVision(generation, manualRect: crop.rect)
            }
        }
    }

    func clearSelection() {
        countdown?.cancel()
        countdown = nil
        seconds = 0
        isSizing = false
        selection = nil
    }

    private var maximumZoom = 1.0

    func manualPreview(_ start: CGPoint, _ end: CGPoint, _ size: CGSize) -> ManualCrop? {
        guard canFocus, timerSeconds == 0, maximumZoom > currentZoom, case .idle = guide.phase else { return nil }
        return ManualCrop.drag(from: start, to: end, in: size,
                               currentZoom: currentZoom, maximumZoom: maximumZoom)
    }

    private var currentZoom = 1.0
    private(set) var flashModes: [FlashMode] = [.off]
    var flash: FlashMode = .off
    private var factors: [Double] = []
    var zoomSteps: [ZoomStep] { ZoomStep.display(factors, current: currentZoom) }

    var canSelectZoom: Bool {
        guard case .idle = guide.phase else { return false }
        return selection == nil && factors.count > 1 && status == .running && !shutterDimmed && photo.capture == nil
    }

    func selectZoom(_ factor: Double) {
        guard canSelectZoom, factors.contains(factor) else { return }
        queueZoom(factor, animated: false)
    }

    private func queueZoom(_ value: Double, animated: Bool) {
        let previous = zoomCommand
        zoomCommand = Task { [camera] in
            await previous?.value
            guard !Task.isCancelled else { return }
            await camera.setZoom(value, animated: animated)
        }
    }
    let photo: CaptureController
    private(set) var shutterDimmed = false
    @ObservationIgnored private var captureToken = UUID()
    @ObservationIgnored private let camera: any CameraServicing
    @ObservationIgnored private let renderer = PreviewRenderer()
    @ObservationIgnored private var timestamp: Double = 0
    @ObservationIgnored private var scanStart: Double?
    @ObservationIgnored private var activeRun: Task<Void, Never>?

    /// Runs once per process. SwiftUI may build further view models while the app runs
    /// (`@State` initial values), and those must not delete the kept last photo.
    private static let launchCleanup: Void = {
        let launch = Date()
        Task.detached(priority: .utility) { CaptureFiles().removeStale(before: launch) }
    }()

    /// Runs once per process: loads the Vision models in the background so the first scan
    /// is not slower than later ones (E4). A scan started meanwhile does not wait for it.
    private static let visionWarmup: Void = {
        Task.detached(priority: .utility) { VisionFeatureExtractor.prewarm() }
    }()

    init() {
        #if targetEnvironment(simulator)
        let demo = true
        #else
        let demo = ProcessInfo.processInfo.arguments.contains("--demo-camera")
        #endif
        isDemo = demo
        usesVision = !demo || ProcessInfo.processInfo.arguments.contains("--vision-demo")
        #if targetEnvironment(simulator)
        holdLostFrame = !usesVision && ProcessInfo.processInfo.arguments.contains("--hold-lost-frame")
        var configuration = GuideConfiguration()
        // Leave time for accessibility queries and a screenshot before the normal failure state.
        if holdLostFrame { configuration.lossTimeout = 60 }
        guide = GuideController(clock: SystemGuideClock(), configuration: configuration)
        #else
        guide = GuideController(clock: SystemGuideClock())
        #endif
        if demo {
            let url = Bundle.module.url(forResource: "guidance", withExtension: "mp4")
                ?? Bundle.module.bundleURL.appendingPathComponent("missing-guidance.mp4")
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--test-camera-denied") {
                camera = FakeCameraService(authorization: .denied)
            } else {
                camera = VideoFileCameraService(url: url)
            }
            #else
            camera = VideoFileCameraService(url: url)
            #endif
        } else {
            camera = AVCameraService()
        }
        photo = CaptureController(camera: camera)
        _ = Self.launchCleanup
        if usesVision { _ = Self.visionWarmup }
        guide.onEffect = { [weak self] effect in
            if effect == .hapticSuccess { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            guard let self, self.usesVision else { return }
            switch effect {
            case .startAnalysis(let generation):
                self.startVision(generation)
            case .stopTracking:
                self.analysis?.cancel()
            case .setZoom(let value, let animated):
                self.queueZoom(value, animated: animated)
            default: break
            }
        }
    }

    private static var scanSequence = ScanTiming.Sequence()

    private func startVision(_ generation: Int, manualRect: NormRect? = nil) {
        analysis?.cancel()
        let timing = manualRect == nil ? Self.scanSequence.begin(at: .now) : nil
        analysis = Task { [weak self, camera, guide] in
            var measurement = timing
            let tracker = VisionSceneTracker()
            let analyzer = RuleBasedSceneAnalyzer.onDevice()
            let range = await camera.zoomRange()
            let context = AnalysisContext(aspectRatio: 0.75, zoomRange: range)
            var initialized = false
            measurement?.record(.waitingForFrame, at: .now)
            for await frame in camera.makeFrameStream() {
                guard !Task.isCancelled, guide.phase.generation == generation else { break }
                if !initialized, let manualRect {
                    await tracker.start(generation: generation, rect: manualRect)
                    _ = await tracker.track(frame)
                    initialized = true
                    continue
                }
                if !initialized {
                    do {
                        measurement?.record(.analyzing, at: .now)
                        let suggestion = try await analyzer.analyze(frame, context: context)
                        measurement?.record(.startingTracker, at: .now)
                        try Task.checkCancellation()
                        await tracker.start(generation: generation, rect: suggestion.rect)
                        // Seed tracking with the same full sensor frame used for analysis.
                        _ = await tracker.track(frame)
                        guard !Task.isCancelled, guide.phase.generation == generation else { break }
                        initialized = true
                        guide.send(.analysisFinished(generation: generation, suggestion))
                        measurement?.record(.delivered, at: .now)
                    } catch {
                        if !Task.isCancelled {
                            guide.send(.analysisFailed(generation: generation))
                            measurement?.record(.failed, at: .now)
                        }
                        break
                    }
                } else if let sample = await tracker.track(frame) {
                    guard !Task.isCancelled, guide.phase.generation == generation else { break }
                    guard let previewZoom = self?.currentZoom else { break }
                    guide.send(.tracking(sample.projected(from: frame.zoomFactor, to: previewZoom)))
                }
            }
            await tracker.stop()
        }
    }

    func suspend() {
        activeRun?.cancel()
        resetGuidance()
    }

    private func resetGuidance() {
        cancelTimer()
        clearSelection()
        analysis?.cancel()
        captureToken = UUID()
        shutterDimmed = false
        photo.cancelPending()
        guide.send(.captureFinished)
        guide.send(.cancelTapped)
        scanStart = nil
        image = nil
        if status == .running { status = .starting }
    }

    private(set) var position: CameraPosition = .back

    var canSwitchCamera: Bool {
        guard case .idle = guide.phase else { return false }
        return CameraSwitch.allowed(live: status == .running && image != nil && !isDemo,
                                    takingPhoto: shutterDimmed || photo.isCapturing || photo.capture != nil,
                                    framing: selection != nil || isSizing || timerSeconds > 0)
    }

    func switchCamera() {
        guard canSwitchCamera else { return }
        activeRun?.cancel()
        status = .starting
        image = nil
        flash = .off
        position = CameraSwitch.other(position)
    }

    func prepareRetry() {
        position = .back
    }

    func run() async {
        // SwiftUI can start a new scene task before the cancelled task has stopped its session.
        // Serialize teardown/startup so an old stop never shuts down a new preview.
        activeRun?.cancel()
        await activeRun?.value
        guard !Task.isCancelled else { return }
        let task = Task { await self.consumeFrames() }
        activeRun = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private(set) var level: LevelReading?

    private func monitorLevel() async {
        let provider: any MotionProviding
        if isDemo {
            provider = FakeMotionProvider(samples: [MotionSample(rollDegrees: 0, timestamp: 0)])
        } else {
            provider = CoreMotionProvider()
        }
        var meter = LevelMeter()
        for await sample in provider.makeRollStream() {
            guard !Task.isCancelled else { break }
            guard let reading = meter.update(rollDegrees: sample.rollDegrees) else { continue }
            level = reading
            guide.send(.motion(rollDegrees: reading.rollDegrees))
            if reading.didSnapToLevel, case .idle = guide.phase, status == .running, !isDemo {
                UISelectionFeedbackGenerator().selectionChanged()
            }
        }
    }

    private func consumeFrames() async {
        status = .starting
        var permission = await camera.authorization()
        if permission == .notDetermined { permission = await camera.requestAuthorization() }
        guard !Task.isCancelled else { return }
        guard permission == .authorized else { status = .denied; return }
        // Subscribe to the demo before playback. For live input subscribe only
        // after switching, so queued frames from the previous lens cannot appear.
        let demoStream = isDemo ? camera.makeFrameStream() : nil
        do {
            try await camera.start()
            try Task.checkCancellation()
            if !isDemo {
                await zoomCommand?.value
                try Task.checkCancellation()
                try await camera.setPosition(position)
            }
            let stream = demoStream ?? camera.makeFrameStream()
            factors = await camera.availableZoomFactors()
            maximumZoom = ManualCrop.limit(steps: factors, hardware: (await camera.zoomRange()).upperBound)
            if manualFrameDemo { maximumZoom = 4 }
            flashModes = await camera.availableFlashModes()
            flash = flash.supported(in: flashModes)
            try Task.checkCancellation()
            let motionTask = Task { await self.monitorLevel() }
            defer {
                motionTask.cancel()
                level = nil
                guide.send(.motion(rollDegrees: 0))
            }
            #if targetEnvironment(simulator)
            // Keep pixels and fixture coordinates together while a UI test inspects or acts on this state.
            // The stream clock must still advance for the normal scan delay.
            let holdArguments = isDemo && !usesVision ? ProcessInfo.processInfo.arguments : []
            let heldCenter: ClosedRange<Double>? = holdArguments.contains("--hold-guidance-frame") ? 0.68...0.82
                : holdArguments.contains("--hold-ready-frame") ? 0.49...0.51 : nil
            var heldPosition: Double?
            #endif
            var failures = PreviewFailures()
            for await frame in stream {
                if Task.isCancelled { break }
                #if targetEnvironment(simulator)
                if holdLostFrame, case .lost = guide.phase { continue }
                if let heldCenter {
                    if let heldPosition {
                        timestamp = frame.timestamp
                        advanceDemo(at: heldPosition)
                        continue
                    }
                    guard let position = frame.playbackTime,
                          let rect = DemoScene.rect(at: position),
                          heldCenter.contains(rect.center.x) else { continue }
                }
                #endif
                let result = await renderer.render(frame)
                guard !Task.isCancelled else { break }
                // Skip isolated failures. Breaking enters the normal failure and teardown path.
                guard let rendered = result else {
                    let capturing = shutterDimmed || photo.isCapturing || photo.capture != nil
                    if failures.shouldStopAfterFailure(capturing: capturing) { break }
                    continue
                }
                failures.reset()
                #if targetEnvironment(simulator)
                if heldCenter != nil {
                    heldPosition = frame.playbackTime
                }
                #endif
                image = rendered
                status = .running
                timestamp = frame.timestamp
                if currentZoom != frame.zoomFactor {
                    currentZoom = frame.zoomFactor
                    guide.send(.zoomChanged(currentZoom))
                }
                if !usesVision, let position = frame.playbackTime { advanceDemo(at: position) }
            }
            if !Task.isCancelled { status = .failed }
        } catch is CancellationError {
            // Scene teardown still needs to stop the camera and reset guidance.
        } catch {
            if !Task.isCancelled { status = .failed }
        }
        resetGuidance()
        await camera.stop()
    }

    private var manualFrameDemo: Bool {
        #if targetEnvironment(simulator)
        isDemo && ProcessInfo.processInfo.arguments.contains("--test-manual-frame")
        #else
        false
        #endif
    }

    var canFocus: Bool {
        status == .running && (!isDemo || manualFrameDemo) && image != nil && !shutterDimmed
            && !photo.isCapturing && photo.capture == nil
    }

    func focus(at point: NormPoint) async {
        guard canFocus else { return }
        await camera.focus(at: point)
    }

    private(set) var captureLookID: String?

    // Self-timer (DECISIONS.md 2026-12-20): off or 3 s, the shutter starts and cancels it.
    private(set) var timerOn = false
    private(set) var timerSeconds = 0
    @ObservationIgnored private var timerTask: Task<Void, Never>?

    private var canShoot: Bool {
        selection == nil && status == .running && !shutterDimmed && !photo.isCapturing && photo.capture == nil
    }

    var canToggleTimer: Bool { canShoot && timerSeconds == 0 }

    func toggleTimer() {
        guard canToggleTimer else { return }
        timerOn.toggle()
    }

    func shutterTapped() {
        if timerSeconds > 0 { cancelTimer(); return }
        guard timerOn else {
            Task { await takePhoto() }
            return
        }
        guard canShoot else { return }
        timerSeconds = SelfTimer.delay
        timerTask = Task { [weak self] in
            for remaining in SelfTimer.remaining(after: SelfTimer.delay) {
                do {
                    try await Task.sleep(for: .seconds(1))
                    try Task.checkCancellation()
                } catch { return }
                self?.timerSeconds = remaining
            }
            guard let self else { return }
            self.timerTask = nil
            await self.takePhoto()
        }
    }

    /// Last-photo thumbnail (F16): reopens the last saved photo of this launch in the editor.
    var canOpenLast: Bool { photo.last != nil && canShoot && timerSeconds == 0 && !isSizing }

    func openLast() {
        guard canOpenLast else { return }
        photo.reopenLast()
    }

    func cancelTimer() {
        timerTask?.cancel()
        timerTask = nil
        timerSeconds = 0
    }

    func takePhoto() async {
        guard canShoot else { return }
        let token = UUID()
        captureToken = token
        analysis?.cancel()
        // Capture the recommendation before the guide drops its target.
        switch guide.phase {
        case .guiding(let target), .ready(let target):
            captureLookID = target.recommendedLookID
        default:
            captureLookID = nil
        }
        guide.send(.shutterTapped)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        shutterDimmed = true
        // Finish any queued zoom hold before submitting the photo request.
        await zoomCommand?.value
        guard captureToken == token else { return }
        await camera.setFlash(flash)
        guard captureToken == token else { return }
        await photo.takePhoto()
        guard captureToken == token else { return }
        shutterDimmed = false
        guide.send(.captureFinished)
        scanStart = nil
    }

    private func cancelScan() {
        analysis?.cancel()
        analysis = nil
        scanStart = nil
        guide.send(.cancelTapped)
    }

    var canUseScanButton: Bool {
        !photo.isCapturing && (timerSeconds == 0 || guide.viewState.button == .cancel || selection != nil)
    }

    func scan() {
        guard canUseScanButton else { return }
        if selection != nil { clearSelection(); return }
        guard status == .running, !shutterDimmed, !photo.isCapturing, photo.capture == nil else { return }
        switch guide.viewState.button {
        case .cancel:
            cancelScan()
        case .scan, .rescan:
            scanStart = timestamp
            guide.send(.scanTapped)
            #if targetEnvironment(simulator)
            // Only delay the first scan, regardless of how it ends.
            if heldDemoGeneration == nil && ProcessInfo.processInfo.arguments.contains("--test-slow-demo-scan") {
                heldDemoGeneration = guide.phase.generation
            }
            #endif
        case .disabled: break
        }
    }

    #if targetEnvironment(simulator)
    @ObservationIgnored private var heldDemoGeneration: Int?
    @ObservationIgnored private var failNextDemoScan = ProcessInfo.processInfo.arguments.contains("--test-analysis-retry")
    #endif

    private func advanceDemo(at position: Double) {
        guard let generation = guide.phase.generation else { return }
        if case .scanning = guide.phase {
            guard let scanStart, timestamp - scanStart >= 0.4 else { return }
            #if targetEnvironment(simulator)
            // Keep the real hint timer running while the simulated result is pending.
            if heldDemoGeneration == generation { return }
            if failNextDemoScan {
                failNextDemoScan = false
                guide.send(.analysisFailed(generation: generation))
                return
            }
            #endif
            if let suggestion = DemoScene.suggestion(at: position) {
                guide.send(.analysisFinished(generation: generation, suggestion))
            } else { guide.send(.analysisFailed(generation: generation)) }
        } else {
            let rect = DemoScene.rect(at: position)
            guide.send(.tracking(TrackingSample(generation: generation, rect: rect,
                                               confidence: rect == nil ? 0 : 1, timestamp: timestamp)))
        }
    }
}
#endif
