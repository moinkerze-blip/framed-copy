#if canImport(CoreImage) && canImport(ImageIO)
import ImageIO
import XCTest
@testable import CameraKit

final class CaptureWriterTests: XCTestCase, @unchecked Sendable {
    func testMetadataUsesCameraFieldsOnly() {
        let properties: [String: Any] = [
            kCGImagePropertyTIFFDictionary as String: [
                kCGImagePropertyTIFFMake as String: "Test",
                kCGImagePropertyTIFFModel as String: "Model"
            ],
            kCGImagePropertyExifDictionary as String: [
                kCGImagePropertyExifFocalLenIn35mmFilm as String: 24,
                kCGImagePropertyExifFNumber as String: 1.8,
                kCGImagePropertyExifExposureTime as String: 0.01,
                kCGImagePropertyExifISOSpeedRatings as String: [125]
            ] as [String: Any]
        ]
        XCTAssertEqual(CaptureWriter.metadata(from: properties),
                       CaptureMetadata(make: "Test", model: "Model", focalLength35mm: 24,
                                       aperture: 1.8, exposureTime: 0.01, iso: 125))
        XCTAssertEqual(CaptureWriter.metadata(from: [:]), CaptureMetadata())
    }

    func testRejectsInvalidData() async {
        do {
            _ = try await CaptureWriter().store(Data([0, 1]), at: Date())
            XCTFail("Expected invalid HEIC to be rejected")
        } catch {
            XCTAssertEqual(error as? CameraError, .captureFailed("HEIC"))
        }
    }
}
#endif
