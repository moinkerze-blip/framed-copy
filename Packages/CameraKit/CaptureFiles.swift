import Foundation

/// The capture writer owns only UUID-named subdirectories of this cache.
public struct CaptureFiles: Sendable {
    public let directory: URL

    public init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Captures", isDirectory: true)) {
        self.directory = directory
    }

    /// Removes capture folders left from an earlier launch (killed app, kept last photo).
    /// Only UUID-named folders last changed before `date` are touched.
    public func removeStale(before date: Date) {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]
        ) else { return }
        for folder in folders where UUID(uuidString: folder.lastPathComponent) != nil {
            let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let changed, changed < date { try? manager.removeItem(at: folder) }
        }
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
