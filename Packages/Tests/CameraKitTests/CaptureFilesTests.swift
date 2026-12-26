import CameraKit
import Foundation
import XCTest

final class CaptureFilesTests: XCTestCase {
    func testDiscardRejectsReplacedFolderAndToleratesMissingFolder() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? manager.removeItem(at: root) }
        let id = UUID()
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        let capture = Capture(id: id, originalURL: folder.appendingPathComponent("original.jpg"),
                              metadata: CaptureMetadata())
        let files = CaptureFiles(directory: root)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.discard(capture)
        XCTAssertFalse(manager.fileExists(atPath: folder.path))
        XCTAssertNoThrow(try files.discard(capture))

        let data = Data("keep".utf8)
        try data.write(to: URL(fileURLWithPath: folder.path, isDirectory: false))
        XCTAssertThrowsError(try files.discard(capture))
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: folder.path)), data)
        try manager.removeItem(atPath: folder.path)

        let target = root.appendingPathComponent("keep", isDirectory: true)
        try manager.createDirectory(at: target, withIntermediateDirectories: true)
        try manager.createSymbolicLink(atPath: folder.path, withDestinationPath: target.path)
        XCTAssertThrowsError(try files.discard(capture))
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: folder.path), target.path)
        try manager.removeItem(at: target)
        XCTAssertThrowsError(try files.discard(capture))
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: folder.path), target.path)
    }

    func testRemoveStalePreservesUUIDFilesAndDirectoryLinks() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? manager.removeItem(at: root) }
        let target = root.appendingPathComponent("keep", isDirectory: true)
        try manager.createDirectory(at: target, withIntermediateDirectories: true)
        let file = root.appendingPathComponent(UUID().uuidString)
        let data = Data("keep".utf8)
        try data.write(to: file)
        let link = root.appendingPathComponent(UUID().uuidString)
        try manager.createSymbolicLink(atPath: link.path, withDestinationPath: target.path)

        CaptureFiles(directory: root).removeStale(before: .distantFuture)

        XCTAssertEqual(try Data(contentsOf: file), data)
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: link.path), target.path)
    }

    func testRemoveStaleDeletesOnlyOlderCaptureFolders() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? manager.removeItem(at: root) }
        let old = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let other = root.appendingPathComponent("keep", isDirectory: true)
        try manager.createDirectory(at: old, withIntermediateDirectories: true)
        try manager.createDirectory(at: other, withIntermediateDirectories: true)
        let launch = Date().addingTimeInterval(1)
        let fresh = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: fresh, withIntermediateDirectories: true)
        try manager.setAttributes([.modificationDate: launch.addingTimeInterval(5)], ofItemAtPath: fresh.path)

        CaptureFiles(directory: root).removeStale(before: launch)

        XCTAssertFalse(manager.fileExists(atPath: old.path))
        XCTAssertTrue(manager.fileExists(atPath: other.path))
        XCTAssertTrue(manager.fileExists(atPath: fresh.path))
    }

    func testRemoveStaleIgnoresMissingDirectory() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        CaptureFiles(directory: root).removeStale(before: Date())
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }
}
