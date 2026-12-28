#if canImport(AVFoundation)
import AVFoundation
import ImageIO
@testable import CameraKit
import XCTest

final class FrameStreamTests: XCTestCase, @unchecked Sendable {
    private func frame(_ timestamp: Double) throws -> CameraFrame {
        var pixel: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 4, 4, kCVPixelFormatType_32BGRA, nil, &pixel), kCVReturnSuccess)
        return CameraFrame(pixelBuffer: PixelBufferRef(try XCTUnwrap(pixel)), timestamp: timestamp,
                           orientation: .up, zoomFactor: 1)
    }

    func testRegistrationIsImmediateAndSlowSubscribersOnlyReceiveNewestFrame() async throws {
        let broadcast = FrameBroadcast()
        let first = broadcast.stream(), second = broadcast.stream()
        for index in 0..<100 { broadcast.yield(try frame(Double(index))) }
        var a = first.makeAsyncIterator(), b = second.makeAsyncIterator()
        let latestA = await a.next(), latestB = await b.next()
        XCTAssertEqual(latestA?.timestamp, 99)
        XCTAssertEqual(latestB?.timestamp, 99)
        broadcast.yield(try frame(100))
        let next = await a.next()
        XCTAssertEqual(next?.timestamp, 100)
    }

    func testVideoLoopsWithStrictlyIncreasingTimestampsAndRestarts() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Features/CameraFeature/Resources/guidance.mp4")
        let camera = VideoFileCameraService(url: file)
        let stream = camera.makeFrameStream()
        try await camera.start()
        var previous = -1.0, count = 0
        var lastPosition = -1.0
        var looped = false
        for await frame in stream {
            XCTAssertGreaterThan(frame.timestamp, previous)
            XCTAssertEqual(frame.orientation, .up)
            XCTAssertEqual(frame.pixelBuffer.width * 4, frame.pixelBuffer.height * 3)
            let position = try XCTUnwrap(frame.playbackTime)
            if position < lastPosition { looped = true }
            lastPosition = position
            previous = frame.timestamp
            count += 1
            if looped || previous > 14 { break }
        }
        await camera.stop()
        XCTAssertTrue(looped)
        XCTAssertGreaterThan(count, 100)
        // Restart well inside the clip so session time cannot stand in for playback time.
        let restartBase = previous
        let midStream = camera.makeFrameStream()
        try await camera.start()
        for await frame in midStream {
            previous = frame.timestamp
            if frame.timestamp - restartBase >= 1 { break }
        }
        await camera.stop()
        let restartStream = camera.makeFrameStream()
        try await camera.start()
        var iterator = restartStream.makeAsyncIterator()
        let next = await iterator.next()
        XCTAssertGreaterThan(try XCTUnwrap(next).timestamp, previous)
        XCTAssertLessThan(try XCTUnwrap(next?.playbackTime), 0.5)
        await camera.stop()
    }

    func testDemoRestartsAfterStopBeforeFirstRead() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Features/CameraFeature/Resources/guidance.mp4")
        let camera = VideoFileCameraService(url: file)
        let initial = camera.makeFrameStream()
        try await camera.start()
        await camera.stop()
        withExtendedLifetime(initial) {}

        // A fresh subscription cannot consume a frame buffered by the previous run.
        let restarted = camera.makeFrameStream()
        try await camera.start()
        let received = expectation(description: "First frame after immediate demo stop")
        let consumer = Task {
            for await frame in restarted {
                XCTAssertNotNil(frame.playbackTime)
                received.fulfill()
                return
            }
        }
        await fulfillment(of: [received], timeout: 10)
        consumer.cancel()
        await camera.stop()
        await consumer.value
    }

    func testRestartWhilePreviousTrackIsLoading() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Features/CameraFeature/Resources/guidance.mp4")
        let camera = VideoFileCameraService(url: file)
        let loaded = expectation(description: "First track loaded")
        let gate = AsyncStream<Void>.makeStream()
        defer { gate.continuation.finish() }
        let previous = Task {
            try await camera.start {
                loaded.fulfill()
                for await _ in gate.stream { break }
            }
        }
        await fulfillment(of: [loaded], timeout: 10)
        await camera.stop()
        try await camera.start()
        gate.continuation.finish()
        do {
            try await previous.value
            XCTFail("Obsolete start succeeded")
        } catch is CancellationError {}

        await assertNewFramesAndStop(camera)
    }

    func testFirstReturningStopAllowsRestartWhileSecondStopIsPending() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Features/CameraFeature/Resources/guidance.mp4")
        let camera = VideoFileCameraService(url: file)
        try await camera.start()

        let firstReady = expectation(description: "First stop awaiting cleanup")
        let secondReady = expectation(description: "Second stop awaiting cleanup")
        let firstGate = AsyncStream<Void>.makeStream()
        let secondGate = AsyncStream<Void>.makeStream()
        defer {
            firstGate.continuation.finish()
            secondGate.continuation.finish()
        }
        let first = Task {
            await camera.stop {
                firstReady.fulfill()
                for await _ in firstGate.stream { break }
            }
        }
        await fulfillment(of: [firstReady], timeout: 10)
        let second = Task {
            await camera.stop {
                secondReady.fulfill()
                for await _ in secondGate.stream { break }
            }
        }
        await fulfillment(of: [secondReady], timeout: 10)
        firstGate.continuation.finish()
        await first.value
        try await camera.start()
        secondGate.continuation.finish()
        await second.value

        await assertNewFramesAndStop(camera)
    }

    private func assertNewFramesAndStop(_ camera: VideoFileCameraService) async {
        // Subscribe after the obsolete operation exits so buffered frames cannot satisfy this.
        let frames = camera.makeFrameStream()
        let received = expectation(description: "New reader continues delivering frames")
        let consumer = Task {
            for await _ in frames {
                received.fulfill()
                break
            }
        }
        await fulfillment(of: [received], timeout: 10)
        consumer.cancel()
        await camera.stop()
        await consumer.value
    }

    func testDemoCaptureWritesReadableHEICAndClearsOnStop() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Features/CameraFeature/Resources/guidance.mp4")
        let camera = VideoFileCameraService(url: file)
        var iterator = camera.makeFrameStream().makeAsyncIterator()
        try await camera.start()
        let first = await iterator.next()
        let capture: Capture
        do { capture = try await camera.capturePhoto() }
        catch { await camera.stop(); throw error }
        await camera.stop()
        let folder = capture.originalURL.deletingLastPathComponent()
        guard folder.lastPathComponent == capture.id.uuidString else { return XCTFail("Capture path") }
        defer { try? FileManager.default.removeItem(at: folder) }
        let frame = try XCTUnwrap(first)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(capture.originalURL as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.heic")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, frame.pixelBuffer.width)
        XCTAssertEqual(image.height, frame.pixelBuffer.height)
        do { _ = try await camera.capturePhoto(); XCTFail("Stale frame after stop") }
        catch { XCTAssertEqual(error as? CameraError, .unavailable) }
    }

    func testMissingVideoThrowsInsteadOfLeavingBlackPreview() async {
        let camera = VideoFileCameraService(url: URL(fileURLWithPath: "/missing-camera-fixture.mp4"))
        do { try await camera.start(); XCTFail("Expected missing-file error") }
        catch { XCTAssertEqual(error as? CameraError, .unavailable) }
    }
}
#endif
