#if canImport(ImageIO)
    @testable import CameraFeature
    import CameraKit
    import Foundation
    import PhotoEditing
    import XCTest

    private actor QueueCamera: CameraServicing {
        private var queue: [Capture]
        init(_ queue: [Capture]) { self.queue = queue }
        func capturePhoto() async throws -> Capture {
            guard !queue.isEmpty else { throw CameraError.captureFailed("empty") }
            return queue.removeFirst()
        }
        func authorization() async -> CameraAuthorization { .authorized }
        func requestAuthorization() async -> CameraAuthorization { .authorized }
        func start() async throws {}
        func stop() async {}
        nonisolated func makeFrameStream() -> AsyncStream<CameraFrame> {
            AsyncStream { $0.finish() }
        }
        func availableZoomFactors() async -> [Double] { [1] }
        func zoomRange() async -> ClosedRange<Double> { 1...1 }
        func setZoom(_ factor: Double, animated: Bool) async {}
        func setFlash(_ mode: FlashMode) async {}
        func setPosition(_ position: CameraPosition) async throws {}
        func focus(at point: NormPoint) async {}
    }

    private actor DeferredCamera: CameraServicing {
        private var completion: CheckedContinuation<Capture, Error>?
        private let requested: @Sendable () -> Void
        private(set) var count = 0
        private let nextPhoto: Capture?
        init(nextPhoto: Capture? = nil, requested: @escaping @Sendable () -> Void) {
            self.nextPhoto = nextPhoto
            self.requested = requested
        }
        func capturePhoto() async throws -> Capture {
            count += 1
            if count == 2, let nextPhoto { return nextPhoto }
            return try await withCheckedThrowingContinuation { completion in
                self.completion = completion
                requested()
            }
        }
        func finish(_ result: Result<Capture, CameraError>) {
            completion?.resume(with: result.mapError { $0 as Error })
            completion = nil
        }
        func authorization() async -> CameraAuthorization { .authorized }
        func requestAuthorization() async -> CameraAuthorization { .authorized }
        func start() async throws {}
        func stop() async {}
        nonisolated func makeFrameStream() -> AsyncStream<CameraFrame> {
            AsyncStream { $0.finish() }
        }
        func availableZoomFactors() async -> [Double] { [1] }
        func zoomRange() async -> ClosedRange<Double> { 1...1 }
        func setZoom(_ factor: Double, animated: Bool) async {}
        func setFlash(_ mode: FlashMode) async {}
        func setPosition(_ position: CameraPosition) async throws {}
        func focus(at point: NormPoint) async {}
    }

    final class CaptureControllerTests: XCTestCase, @unchecked Sendable {
        private func capture(in root: URL) throws -> Capture {
            let id = UUID()
            let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("original.jpg")
            try Data("owned test file".utf8).write(to: url)
            return Capture(id: id, originalURL: url, metadata: CaptureMetadata())
        }

        @MainActor
        func testDoubleTapTakesOnePhotoAndDiscardDeletesItsFile() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let requested = expectation(description: "capture requested")
            let camera = DeferredCamera { requested.fulfill() }
            let controller = CaptureController(camera: camera, files: CaptureFiles(directory: root))
            let task = Task { await controller.takePhoto() }
            await fulfillment(of: [requested], timeout: 2)
            await controller.takePhoto()
            let count = await camera.count
            XCTAssertEqual(count, 1)
            let photo = try capture(in: root)
            await camera.finish(.success(photo))
            await task.value
            XCTAssertEqual(controller.capture, photo)
            XCTAssertFalse(controller.isCapturing)
            await controller.discard()
            XCTAssertNil(controller.capture)
            XCTAssertFalse(FileManager.default.fileExists(atPath: photo.originalURL.path))
        }

        @MainActor
        func testBackgroundCancellationDiscardsLateResult() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let requested = expectation(description: "capture requested")
            let camera = DeferredCamera { requested.fulfill() }
            let controller = CaptureController(camera: camera, files: CaptureFiles(directory: root))
            let task = Task { await controller.takePhoto() }
            await fulfillment(of: [requested], timeout: 2)
            controller.cancelPending()
            let photo = try capture(in: root)
            await camera.finish(.success(photo))
            await task.value
            XCTAssertNil(controller.capture)
            XCTAssertNil(controller.errorMessage)
            XCTAssertFalse(controller.isCapturing)
            XCTAssertFalse(FileManager.default.fileExists(atPath: photo.originalURL.path))
        }

        @MainActor
        func testLateCaptureAfterResumeCannotReplaceNewPreview() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let stale = try capture(in: root)
            let current = try capture(in: root)
            let requested = expectation(description: "first capture pending")
            let camera = DeferredCamera(nextPhoto: current) { requested.fulfill() }
            let controller = CaptureController(camera: camera, files: CaptureFiles(directory: root))

            let first = Task { await controller.takePhoto() }
            await fulfillment(of: [requested], timeout: 2)
            controller.cancelPending()
            await controller.takePhoto()
            XCTAssertEqual(controller.capture, current)

            await camera.finish(.success(stale))
            await first.value
            XCTAssertEqual(controller.capture, current)
            XCTAssertNil(controller.errorMessage)
            XCTAssertFalse(controller.isCapturing)
            XCTAssertFalse(FileManager.default.fileExists(atPath: stale.originalURL.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: current.originalURL.path))
        }

        @MainActor
        func testSavedPhotoBecomesLastAndNextSaveReplacesItsFile() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let first = try capture(in: root)
            let second = try capture(in: root)
            let unsaved = try capture(in: root)
            let controller = CaptureController(camera: QueueCamera([first, unsaved, second]),
                                               files: CaptureFiles(directory: root))
            XCTAssertNil(controller.last)
            await controller.takePhoto()
            let summer = EditState(lookID: "sommer", frame: .white)
            controller.finishSaving(first, state: summer)
            XCTAssertNil(controller.capture)
            XCTAssertEqual(controller.last, first)
            XCTAssertEqual(controller.lastState, summer)
            XCTAssertTrue(FileManager.default.fileExists(atPath: first.originalURL.path))

            // A discarded new photo leaves the last saved one in place.
            await controller.takePhoto()
            XCTAssertFalse(controller.isReopened)
            await controller.discard()
            XCTAssertEqual(controller.last, first)

            await controller.takePhoto()
            controller.finishSaving(second, state: EditState())
            XCTAssertEqual(controller.last, second)
            for _ in 0..<50 where FileManager.default.fileExists(atPath: first.originalURL.path) {
                try await Task.sleep(for: .milliseconds(20))
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: first.originalURL.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: second.originalURL.path))
        }

        @MainActor
        func testReopenedPhotoKeepsEditAndDiscardClearsThumbnail() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let photo = try capture(in: root)
            let controller = CaptureController(camera: QueueCamera([photo]), files: CaptureFiles(directory: root))
            controller.reopenLast()
            XCTAssertNil(controller.capture)
            await controller.takePhoto()
            controller.finishSaving(photo, state: EditState(lookID: "sommer"))
            controller.reopenLast()
            XCTAssertEqual(controller.capture, photo)
            XCTAssertTrue(controller.isReopened)
            controller.finishSaving(photo, state: EditState(lookID: "frisch"))
            XCTAssertEqual(controller.lastState?.lookID, "frisch")
            XCTAssertTrue(FileManager.default.fileExists(atPath: photo.originalURL.path))
            controller.reopenLast()
            await controller.discard()
            XCTAssertNil(controller.capture)
            XCTAssertNil(controller.last)
            XCTAssertNil(controller.lastState)
            XCTAssertFalse(FileManager.default.fileExists(atPath: photo.originalURL.path))
        }

        @MainActor
        func testFailedNextShotPreservesSavedPhotoAndEdit() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let photo = try capture(in: root)
            let controller = CaptureController(camera: QueueCamera([photo]), files: CaptureFiles(directory: root))
            await controller.takePhoto()
            controller.finishSaving(photo, state: EditState(lookID: "sommer"))

            // The queue is now empty, so the second capture throws.
            await controller.takePhoto()
            XCTAssertNotNil(controller.errorMessage)
            XCTAssertFalse(controller.isCapturing)
            XCTAssertNil(controller.capture)
            XCTAssertEqual(controller.last, photo)
            XCTAssertTrue(FileManager.default.fileExists(atPath: photo.originalURL.path))

            controller.reopenLast()
            XCTAssertNil(controller.errorMessage)
            XCTAssertEqual(controller.capture, photo)
            XCTAssertTrue(controller.isReopened)
            XCTAssertEqual(controller.lastState?.lookID, "sommer")
        }

        @MainActor
        func testCaptureFailureLeavesShutterAvailable() async {
            let camera = FakeCameraService(captureResult: .failure(.captureFailed("test")))
            let controller = CaptureController(camera: camera)
            await controller.takePhoto()
            XCTAssertFalse(controller.isCapturing)
            XCTAssertNil(controller.capture)
            XCTAssertNotNil(controller.errorMessage)
        }
    }
#endif
