import Foundation

/// The capture writer owns only UUID-named subdirectories of this cache.
public struct CaptureFiles: Sendable {
    public let directory: URL

    public init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Captures", isDirectory: true)) {
        self.directory = directory
    }

    private func requireDirectory(_ url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeDirectory else {
            throw CameraError.captureFailed("Kein Aufnahmeordner")
        }
    }

    func createFolder(for id: UUID) throws -> URL {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try requireDirectory(directory)
        let folder = directory.appendingPathComponent(id.uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    /// Removes capture folders left from an earlier launch (killed app, kept last photo).
    /// Only UUID-named folders last changed before `date` are touched.
    public func removeStale(before date: Date) {
        let manager = FileManager.default
        guard (try? requireDirectory(directory)) != nil else { return }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard let folders = try? manager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]
        ) else { return }
        for folder in folders where UUID(uuidString: folder.lastPathComponent) != nil {
            guard let values = try? folder.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink == false,
                  let changed = values.contentModificationDate, changed < date else { continue }
            try? manager.removeItem(at: folder)
        }
    }

    public func discard(_ capture: Capture) throws {
        let folder = capture.originalURL.deletingLastPathComponent().standardizedFileURL
        guard folder.deletingLastPathComponent() == directory.standardizedFileURL,
              folder.lastPathComponent == capture.id.uuidString else {
            throw CameraError.captureFailed("Aufnahme liegt außerhalb des Aufnahmeordners")
        }
        let manager = FileManager.default
        // Inspect the entry itself, including dangling links. A missing folder is already discarded.
        do {
            try requireDirectory(directory)
            try requireDirectory(folder)
        } catch CocoaError.fileReadNoSuchFile {
            return
        }
        try manager.removeItem(at: folder)
    }
}
