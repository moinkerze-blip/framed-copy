import Foundation

/// The capture writer owns only UUID-named subdirectories of this cache.
public struct CaptureFiles: Sendable {
    public let directory: URL

    public init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Captures", isDirectory: true)) {
        self.directory = directory
    }

    public func discard(_ capture: Capture) throws {
        let folder = capture.originalURL.deletingLastPathComponent().standardizedFileURL
        guard folder.deletingLastPathComponent() == directory.standardizedFileURL,
              folder.lastPathComponent == capture.id.uuidString else {
            throw CameraError.captureFailed("Aufnahme liegt außerhalb des Aufnahmeordners")
        }
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }
}
