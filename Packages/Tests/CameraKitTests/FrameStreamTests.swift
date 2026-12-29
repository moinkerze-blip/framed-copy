#if canImport(AVFoundation)
import AVFoundation
import ImageIO
@testable import CameraKit
import XCTest

final class FrameStreamTests: XCTestCase, @unchecked Sendable {
    private enum FrameError: Error { case timeout, ended, missingLoop }

    private func firstFrame(in stream: AsyncStream<CameraFrame>, timeout: Duration = .seconds(10))
        async throws -> CameraFrame
    {
        try await readFrame(timeout: timeout) {
            for await frame in stream { return frame }
            throw FrameError.ended
        }
    }

    private func readFrame(timeout: Duration, operation: @escaping @Sendable () async throws -> CameraFrame)
        async throws -> CameraFrame
    {
        try await withThrowingTaskGroup(of: CameraFrame.self) { group in
            defer { group.cancelAll() }
            group.addTask(operation: operation)
            group.addTask {
                try await Task.sleep(for: timeout)
                throw FrameError.timeout
            }
            guard let first = try await group.next() else { throw FrameError.ended }
            return first
        }
    }

    private func playbackProgress(in stream: AsyncStream<CameraFrame>) async throws -> CameraFrame {
        try await readFrame(timeout: .seconds(10)) {
            for await frame in stream {
                if try XCTUnwrap(frame.playbackTime) >= 1 { return frame }
            }
            throw FrameError.ended
        }
    }

    func testSessionTimeAloneCannotProvePlaybackProgress() async throws {
        let (stream, continuation) = AsyncStream<CameraFrame>.makeStream()
        continuation.yield(try frame(120, playbackTime: 0))
        continuation.finish()
        do {
            _ = try await playbackProgress(in: stream)
            XCTFail("Stream ended before one second of playback")
        } catch FrameError.ended { }
    }

    func testSilentStreamTimesOutAndReleasesSubscriber() async throws {
        let (stream, continuation) = AsyncStream<CameraFrame>.makeStream()
        defer { continuation.finish() }
        do {
            _ = try await firstFrame(in: stream, timeout: .milliseconds(50))
            XCTFail("Unexpected frame")
        } catch FrameError.timeout { }
        guard case .terminated = continuation.yield(try frame(0)) else {
            return XCTFail("Timed-out subscriber still active")
        }
    }

    private func frame(_ timestamp: Double, playbackTime: Double? = nil) throws -> CameraFrame {
        var pixel: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 4, 4, kCVPixelFormatType_32BGRA, nil, &pixel), kCVReturnSuccess)
        return CameraFrame(pixelBuffer: PixelBufferRef(try XCTUnwrap(pixel)), timestamp: timestamp,
                           orientation: .up, zoomFactor: 1, playbackTime: playbackTime)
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
        let loop: CameraFrame
        do {
            // The clip lasts 12 seconds. A frozen stream cannot advance its own timestamp.
            loop = try await readFrame(timeout: .seconds(30)) {
                var previous = -1.0, count = 0
                var lastPosition = -1.0
                for await frame in stream {
                    XCTAssertGreaterThan(frame.timestamp, previous)
                    XCTAssertEqual(frame.orientation, .up)
                    XCTAssertEqual(frame.pixelBuffer.width * 4, frame.pixelBuffer.height * 3)
                    let position = try XCTUnwrap(frame.playbackTime)
                    count += 1
                    if position < lastPosition {
                        XCTAssertGreaterThan(count, 100)
                        return frame
                    }
                    guard frame.timestamp <= 14 else { throw FrameError.missingLoop }
                    lastPosition = position
                    previous = frame.timestamp
                }
                throw FrameError.ended
            }
        } catch {
            await camera.stop()
            throw error
        }
        await camera.stop()

        // Require actual playback progress, even if session time jumps on restart.
        let midStream = camera.makeFrameStream()
        try await camera.start()
        let middle: CameraFrame
        do {
            middle = try await playbackProgress(in: midStream)
        } catch {
            await camera.stop()
            throw error
        }
        await camera.stop()
        XCTAssertGreaterThanOrEqual(middle.timestamp - loop.timestamp, 1)
        let restartStream = camera.makeFrameStream()
        try await camera.start()
        let next = try await firstFrameAndStop(camera, in: restartStream)
        XCTAssertGreaterThan(next.timestamp, middle.timestamp)
        XCTAssertLessThan(try XCTUnwrap(next.playbackTime), 0.5)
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
        let first = try await firstFrameAndStop(camera, in: restarted)
        XCTAssertNotNil(first.playbackTime)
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

        _ = try await firstFrameAndStop(camera, in: camera.makeFrameStream())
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

        _ = try await firstFrameAndStop(camera, in: camera.makeFrameStream())
    }

    private func firstFrameAndStop(_ camera: VideoFileCameraService, in stream: AsyncStream<CameraFrame>)
        async throws -> CameraFrame
    {
        do {
            let frame = try await firstFrame(in: stream)
            await camera.stop()
            return frame
        } catch {
            await camera.stop()
            throw error
        }
    }

    func testDemoCaptureWritesReadableHEICAndClearsOnStop() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Features/CameraFeature/Resources/guidance.mp4")
        let camera = VideoFileCameraService(url: file)
        let stream = camera.makeFrameStream()
        try await camera.start()
        let frame: CameraFrame
        let capture: Capture
        do {
            frame = try await firstFrame(in: stream)
            capture = try await camera.capturePhoto()
        } catch {
            await camera.stop()
            throw error
        }
        await camera.stop()
        let folder = capture.originalURL.deletingLastPathComponent()
        guard folder.lastPathComponent == capture.id.uuidString else { return XCTFail("Capture path") }
        defer { try? FileManager.default.removeItem(at: folder) }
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
