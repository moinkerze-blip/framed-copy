import CameraKit
import Foundation
import XCTest

final class CaptureFilesTests: XCTestCase {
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
