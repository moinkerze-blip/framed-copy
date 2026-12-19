#if canImport(CoreImage)
import CoreImage
import Storage
import XCTest

final class PhotoLibraryExportTests: XCTestCase, @unchecked Sendable {
    private func jpeg() throws -> Data {
        let image = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        return try XCTUnwrap(CIContext().jpegRepresentation(of: image,
            colorSpace: CGColorSpaceCreateDeviceRGB(), options: [:]))
    }

    func testJpegFallbackPreservesBytesAndRequestsPermission() async throws {
        let library = FakePhotoLibrary(authorization: .notDetermined)
        let data = try jpeg()
        try await library.saveExport(data)
        let saved = await library.saved
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.fileType, .jpeg)
        XCTAssertEqual(saved.first?.data, data)
    }

    func testInvalidInputDoesNotAskForAccess() async {
        let library = FakePhotoLibrary(authorization: .notDetermined)
        do {
            try await library.saveExport(Data())
            XCTFail("Invalid data accepted")
        } catch {
            let status = await library.authorization()
            XCTAssertEqual(status, .notDetermined)
        }
    }

    func testDeniedOrFailedSaveNeverRecordsAnAsset() async throws {
        let data = try jpeg()
        for expected in [PhotoLibrarySaveError.notAuthorized, .failed("disk")] {
            let library = FakePhotoLibrary(
                authorization: expected == .notAuthorized ? .denied : .authorized,
                failure: expected == .notAuthorized ? nil : expected)
            do {
                try await library.saveExport(data)
                XCTFail("Unexpected save")
            } catch {
                XCTAssertEqual(error as? PhotoLibrarySaveError, expected)
            }
            let saved = await library.saved
            XCTAssertTrue(saved.isEmpty)
        }
    }
}
#endif
