#if canImport(ImageIO)
    import CameraKit
    import Foundation
    import Observation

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

        init(camera: any CameraServicing, files: CaptureFiles = CaptureFiles()) {
            self.camera = camera
            self.files = files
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
                    errorMessage = "Die Aufnahme ist fehlgeschlagen. Bitte versuche es erneut."
                }
            }
        }

        func cancelPending() {
            generation += 1
            isCapturing = false
        }

        func discard() async {
            guard let capture, !isDiscarding else { return }
            isDiscarding = true
            let files = files
            do {
                try await Task.detached(priority: .utility) { try files.discard(capture) }.value
                self.capture = nil
                errorMessage = nil
            } catch {
                errorMessage =
                    "Die Aufnahme konnte nicht verworfen werden. Bitte versuche es erneut."
            }
            isDiscarding = false
        }
    }
#endif
