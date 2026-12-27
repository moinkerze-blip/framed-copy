#if canImport(ImageIO)
    import CameraKit
    import SceneGuide
    import Foundation
    import Observation
    import PhotoEditing

    /// Owns the temporary photo until discard or future handoff to the editor/export flow.
    @MainActor @Observable
    final class CaptureController {
        private(set) var capture: Capture?
        private(set) var isCapturing = false
        private(set) var isDiscarding = false
        private(set) var errorMessage: String?
        @ObservationIgnored private let camera: any CameraServicing
        @ObservationIgnored private let files: CaptureFiles
        @ObservationIgnored private var generation = 0
        #if targetEnvironment(simulator)
            @ObservationIgnored private var failNextDiscard = ProcessInfo.processInfo.arguments.contains("--test-discard-retry")
        #endif
        /// Last saved photo of this launch and its edit, shown as the thumbnail (F16).
        private(set) var last: Capture?
        private(set) var lastState: EditState?
        var isReopened: Bool { capture != nil && capture?.id == last?.id }

        init(camera: any CameraServicing, files: CaptureFiles = CaptureFiles()) {
            self.camera = camera
            self.files = files
        }

        func reopenLast() {
            guard let last, capture == nil, !isCapturing, !isDiscarding else { return }
            errorMessage = nil
            capture = last
        }

        func takePhoto() async {
            guard !isCapturing, !isDiscarding, capture == nil else { return }
            generation += 1
            let token = generation
            isCapturing = true
            errorMessage = nil
            do {
                let result = try await camera.capturePhoto()
                guard generation == token, !Task.isCancelled else {
                    // A result from before a background transition must never reopen the preview.
                    let files = files
                    _ = await Task.detached(priority: .utility) { try? files.discard(result) }.value
                    if generation == token { isCapturing = false }
                    return
                }
                capture = result
                isCapturing = false
            } catch {
                guard generation == token else { return }
                isCapturing = false
                if !(error is CancellationError) {
                    errorMessage = GuideTexts.text(for: .captureFailed)
                }
            }
        }

        func cancelPending() {
            generation += 1
            isCapturing = false
        }

        func finishSaving(_ saved: Capture, state: EditState) {
            guard capture?.id == saved.id else { return }
            if let previous = last, previous.id != saved.id {
                let files = files
                Task.detached(priority: .utility) { try? files.discard(previous) }
            }
            last = saved
            lastState = state
            capture = nil
            errorMessage = nil
        }

        func discard() async {
            guard let capture, !isDiscarding else { return }
            isDiscarding = true
            let files = files
            do {
                #if targetEnvironment(simulator)
                    if failNextDiscard {
                        failNextDiscard = false
                        throw CocoaError(.fileWriteNoPermission)
                    }
                #endif
                try await Task.detached(priority: .utility) { try files.discard(capture) }.value
                if last?.id == capture.id {
                    last = nil
                    lastState = nil
                }
                self.capture = nil
                errorMessage = nil
            } catch {
                errorMessage =
                    GuideTexts.text(for: .discardFailed)
            }
            isDiscarding = false
        }
    }
#endif
