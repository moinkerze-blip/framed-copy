#if canImport(ImageIO)
    @testable import CameraFeature
    import CameraKit
    import Foundation
    import XCTest

    private actor DeferredCamera: CameraServicing {
        private var completion: CheckedContinuation<Capture, Error>?
        private let requested: @Sendable () -> Void
        private(set) var count = 0
        init(requested: @escaping @Sendable () -> Void) { self.requested = requested }
        func capturePhoto() async throws -> Capture {
            count += 1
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
            let folder = root.appendingPathComponent(id.uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("original.jpg")
            try Data("owned test file".utf8).write(to: url)
            return Capture(id: id, originalURL: url, metadata: CaptureMetadata())
        }

        @MainActor
        func testDoubleTapTakesOnePhotoAndDiscardDeletesItsFile() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                UUID().uuidString)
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
                UUID().uuidString)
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
