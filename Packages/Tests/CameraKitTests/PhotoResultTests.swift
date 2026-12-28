import Foundation
import XCTest
@testable import CameraKit

final class PhotoResultTests: XCTestCase {
    func testStopAndLateCallbackDoNotConsumeNewRequest() {
        var pending = PendingPhoto<String>()
        pending.begin(id: 1, value: "first")
        XCTAssertEqual(pending.cancel(), "first")
        XCTAssertNil(pending.cancel())
        pending.begin(id: 2, value: "second")
        XCTAssertNil(pending.take(id: 1))
        XCTAssertEqual(pending.take(id: 2), "second")
        XCTAssertNil(pending.take(id: 2))
        XCTAssertTrue(pending.isEmpty)
    }

    func testFinalFailureOverridesProcessedData() {
        XCTAssertThrowsError(try PhotoResult.resolve(Data([1]), error: CameraError.unavailable).get()) {
            XCTAssertEqual($0 as? CameraError, .unavailable)
        }
    }

    func testSuccessfulCompletionPreservesProcessingFailure() {
        for bytes in [nil, Data([1])] {
            let result = PhotoResult.resolve(bytes, processingError: CameraError.unavailable, error: nil)
            XCTAssertThrowsError(try result.get()) {
                XCTAssertEqual($0 as? CameraError, .unavailable)
            }
        }
    }

    func testFinalFailureTakesPriorityOverProcessingFailure() {
        let result = PhotoResult.resolve(nil, processingError: CameraError.unavailable,
                                         error: CameraError.captureFailed("final"))
        XCTAssertThrowsError(try result.get()) {
            XCTAssertEqual($0 as? CameraError, .captureFailed("final"))
        }
    }

    func testRequiresNonemptyData() throws {
        XCTAssertThrowsError(try PhotoResult.resolve(nil, error: nil).get())
        XCTAssertThrowsError(try PhotoResult.resolve(Data(), error: nil).get())
        let bytes = Data([1, 2])
        XCTAssertEqual(try PhotoResult.resolve(bytes, error: nil).get(), bytes)
    }
}
#if os(iOS)
extension PhotoResultTests {
    @MainActor
    func testStoppedSessionCannotCapture() async {
        do {
            _ = try await AVCameraService().capturePhoto()
            XCTFail("Expected inactive session")
        } catch {
            XCTAssertEqual(error as? CameraError, .unavailable)
        }
    }
}
#endif
