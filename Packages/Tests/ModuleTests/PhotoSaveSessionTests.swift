#if canImport(CoreImage)
import CameraKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import EditorFeature
import PhotoEditing
import Storage
import XCTest

private struct TestExporter: PhotoRendering {
    let bytes: Data
    func render(_ capture: Capture, state: EditState, size: RenderSize) async throws -> RenderedImage {
        throw RenderError.sourceUnreadable
    }
    func export(_ capture: Capture, state: EditState) async throws -> Data { bytes }
}

/// Cancel the caller at a precise point without timing sleeps or real Photos access.
private actor CancellingLibrary: PhotoLibrarySaving {
    enum Point: Sendable { case permission, commit }
    let point: Point
    private(set) var writes = 0

    init(_ point: Point) { self.point = point }

    func authorization() async -> PhotoLibraryAuthorization {
        point == .permission ? .notDetermined : .authorized
    }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        withUnsafeCurrentTask { $0?.cancel() }
        return .authorized
    }

    func save(_ data: Data, as fileType: SavedFileType) async throws {
        writes += 1
        if point == .commit { withUnsafeCurrentTask { $0?.cancel() } }
    }
}

final class PhotoSaveSessionTests: XCTestCase, @unchecked Sendable {
    private func fixture() throws -> (URL, Capture, TestExporter) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let id = UUID()
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        let url = folder.appendingPathComponent("original.jpg")
        let image = CIImage(color: CIColor(red: 1, green: 0, blue: 0))
            .cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        let bytes = try XCTUnwrap(CIContext().jpegRepresentation(of: image,
            colorSpace: CGColorSpaceCreateDeviceRGB(), options: [:]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try bytes.write(to: url)
        return (root, Capture(id: id, originalURL: url, metadata: CaptureMetadata()), TestExporter(bytes: bytes))
    }

    func testExportUsesSelectedFrameAfterLook() async throws {
        let (root, capture, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        // Seed the source with both camera data and geometry tied to its original raster.
        let original = try Data(contentsOf: capture.originalURL)
        let input = try XCTUnwrap(CGImageSourceCreateWithData(original as CFData, nil))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(
            capture.originalURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        let exifKey = kCGImagePropertyExifDictionary as String
        let areaKey = kCGImagePropertyExifSubjectArea as String
        let apertureKey = kCGImagePropertyExifFNumber as String
        let area = [32, 24]
        let metadata: [String: Any] = [areaKey: area, apertureKey: 2.8]
        CGImageDestinationAddImageFromSource(destination, input, 0, [exifKey: metadata] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let renderer = CoreImagePhotoRenderer(compose: EditorComposition.render)
        for frame in [FrameStyle.original, .white] {
            let data = try await renderer.export(capture, state: EditState(lookID: LookCatalog.sommer.id, frame: frame))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            XCTAssertEqual(image.width, frame == .white ? 67 : 64)
            XCTAssertEqual(image.height, frame == .white ? 73 : 64)
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
            let exif = try XCTUnwrap(properties[exifKey] as? [String: Any])
            XCTAssertEqual(try XCTUnwrap(exif[apertureKey] as? Double), 2.8, accuracy: 0.001)
            XCTAssertEqual(exif[kCGImagePropertyExifPixelXDimension as String] as? Int, image.width)
            XCTAssertEqual(exif[kCGImagePropertyExifPixelYDimension as String] as? Int, image.height)
            if frame == .original {
                XCTAssertEqual(exif[areaKey] as? [Int], area)
            } else {
                XCTAssertNil(exif[areaKey])
            }
        }
    }

    func testSecondSaveDuringWriteReportsBusyAndWritesOnlyOnce() async throws {
        // Re-enter the session while it awaits the library, independent of scheduling.
        actor ReentrantLibrary: PhotoLibrarySaving {
            private weak var session: PhotoSaveSession?
            private(set) var writes = 0
            private(set) var rejectedAsBusy = false

            func attach(_ session: PhotoSaveSession) { self.session = session }
            func authorization() async -> PhotoLibraryAuthorization { .authorized }
            func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }

            func save(_ data: Data, as fileType: SavedFileType) async throws {
                writes += 1
                guard writes == 1, let session else { return }
                do {
                    _ = try await session.save(EditState())
                } catch PhotoSaveSession.SaveError.busy {
                    rejectedAsBusy = true
                }
            }
        }

        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ReentrantLibrary()
        let session = PhotoSaveSession(capture: capture, renderer: exporter, library: library,
                                       files: CaptureFiles(directory: root))
        await library.attach(session)
        let first = try await session.save(EditState())
        let busy = await library.rejectedAsBusy
        let writes = await library.writes
        XCTAssertEqual(first, .saved)
        XCTAssertTrue(busy)
        XCTAssertEqual(writes, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: capture.originalURL.path))
    }

    func testKeptOriginalStaysAfterSave() async throws {
        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = FakePhotoLibrary()
        let session = PhotoSaveSession(capture: capture, renderer: exporter, library: library,
                                       files: CaptureFiles(directory: root), keepsOriginal: true)
        let outcome = try await session.save(EditState())
        XCTAssertEqual(outcome, .saved)
        let saved = await library.saved
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: capture.originalURL.path))
    }

    func testChangedEditCannotReportSuccessForPreviousExport() async throws {
        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = FakePhotoLibrary()
        let session = PhotoSaveSession(capture: capture, renderer: exporter, library: library,
                                       files: CaptureFiles(directory: root))
        let first = try await session.save(EditState(frame: .original))
        XCTAssertEqual(first, .saved)
        do {
            _ = try await session.save(EditState(frame: .white))
            XCTFail("Changed frame was never exported")
        } catch {
            XCTAssertEqual(error as? PhotoSaveSession.SaveError, .differentEditAlreadySaved)
        }
        let saved = await library.saved
        XCTAssertEqual(saved.count, 1)
    }

    func testFailedWritePreservesOriginal() async throws {
        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let session = PhotoSaveSession(capture: capture, renderer: exporter,
            library: FakePhotoLibrary(failure: .failed("disk")), files: CaptureFiles(directory: root))
        do {
            _ = try await session.save(EditState())
            XCTFail("Write should fail")
        } catch {
            XCTAssertEqual(error as? PhotoLibrarySaveError, .failed("disk"))
        }
        XCTAssertEqual(try Data(contentsOf: capture.originalURL), exporter.bytes)
    }

    func testCancellationDuringPermissionPreservesOriginalWithoutWriting() async throws {
        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = CancellingLibrary(.permission)
        let session = PhotoSaveSession(capture: capture, renderer: exporter, library: library,
                                       files: CaptureFiles(directory: root))
        let task = Task { try await session.save(EditState()) }
        do {
            _ = try await task.value
            XCTFail("Cancelled export succeeded")
        } catch is CancellationError {}
        let writes = await library.writes
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(try Data(contentsOf: capture.originalURL), exporter.bytes)
    }

    func testCancellationAtCommitDoesNotDuplicatePhotoOnRetry() async throws {
        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = CancellingLibrary(.commit)
        let session = PhotoSaveSession(capture: capture, renderer: exporter, library: library,
                                       files: CaptureFiles(directory: root))
        let task = Task { try await session.save(EditState()) }
        let first = try await task.value
        XCTAssertTrue(task.isCancelled)
        XCTAssertEqual(first, .saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: capture.originalURL.path))
        let retry = try await session.save(EditState())
        XCTAssertEqual(retry, .saved)
        let writes = await library.writes
        XCTAssertEqual(writes, 1)
    }

    func testCleanupFailureDoesNotRepeatWrite() async throws {
        let (root, capture, exporter) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = FakePhotoLibrary()
        let session = PhotoSaveSession(capture: capture, renderer: exporter, library: library,
            files: CaptureFiles(directory: root.appendingPathComponent("other")))
        for _ in 0..<2 {
            let result = try await session.save(EditState())
            XCTAssertEqual(result, .savedCleanupPending)
        }
        let saved = await library.saved
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: capture.originalURL.path))
    }
}
#endif
