#if canImport(ImageIO)
import CameraKit
import Foundation
import PhotoEditing
import Storage

/// Keep one session per capture through retries and scene changes.
public actor PhotoSaveSession {
    public enum Outcome: Equatable, Sendable {
        case saved
        case savedCleanupPending
    }

    public enum SaveError: Error, Equatable {
        case busy
        case differentEditAlreadySaved
    }

    private let capture: Capture
    private let renderer: any PhotoRendering
    private let library: any PhotoLibrarySaving
    private let files: CaptureFiles
    private var busy = false
    private var committedState: EditState?
    private let keepsOriginal: Bool

    /// `keepsOriginal`: leave the original in place after saving so the camera can reopen it
    /// from its last-photo thumbnail (F16). The caller then owns its removal.
    public init(capture: Capture, renderer: any PhotoRendering,
                library: any PhotoLibrarySaving, files: CaptureFiles = CaptureFiles(),
                keepsOriginal: Bool = false) {
        self.keepsOriginal = keepsOriginal
        self.capture = capture
        self.renderer = renderer
        self.library = library
        self.files = files
    }

    public func save(_ state: EditState) async throws -> Outcome {
        guard !busy else { throw SaveError.busy }
        busy = true
        defer { busy = false }
        if let committedState {
            guard committedState == state else { throw SaveError.differentEditAlreadySaved }
        } else {
            try Task.checkCancellation()
            let bytes = try await renderer.export(capture, state: state)
            try Task.checkCancellation()
            try await library.saveExport(bytes)
            // PhotoKit has committed. Never submit the same capture again, even if
            // the calling task was cancelled during the write or cleanup fails.
            committedState = state
        }
        if keepsOriginal { return .saved }
        do {
            try files.discard(capture)
            return .saved
        } catch {
            return .savedCleanupPending
        }
    }
}
#endif
