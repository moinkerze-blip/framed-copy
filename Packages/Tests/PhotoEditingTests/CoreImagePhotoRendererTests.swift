#if canImport(CoreImage) && canImport(ImageIO)
import CameraKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PhotoEditing

final class CoreImagePhotoRendererTests: XCTestCase, @unchecked Sendable {
    private func fixture(space: CGColorSpace = CGColorSpaceCreateDeviceRGB(), orientation: Int = 6, subjectArea: [Int]? = nil) throws -> Capture {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("jpg")
        // Core Image uses a bottom-left origin. Mark the top-left quadrant blue.
        let image = CIImage(color: CIColor(red: 0, green: 0, blue: 1))
            .cropped(to: CGRect(x: 0, y: 120, width: 160, height: 120))
            .composited(over: CIImage(color: CIColor(red: 1, green: 0.2, blue: 0.1)))
        let rgb = try XCTUnwrap(CIContext().createCGImage(image,
            from: CGRect(x: 0, y: 0, width: 320, height: 240), format: .RGBA8, colorSpace: space))
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL,
            UTType.jpeg.identifier as CFString, 1, nil))
        var metadata: [String: Any] = [kCGImagePropertyExifFNumber as String: 2.8]
        metadata[kCGImagePropertyExifSubjectArea as String] = subjectArea
        let props: [String: Any] = [
            kCGImagePropertyOrientation as String: orientation,
            kCGImagePropertyExifDictionary as String: metadata
        ]
        CGImageDestinationAddImage(dest, rgb, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return Capture(originalURL: url, metadata: CaptureMetadata())
    }

    func testJPEGFallbackWhenHEICDestinationIsUnavailable() throws {
        let capture = try fixture(orientation: 1)
        defer { try? FileManager.default.removeItem(at: capture.originalURL) }
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(capture.originalURL as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let metadata: [String: Any] = [
            kCGImagePropertyExifDictionary as String: [kCGImagePropertyExifFNumber as String: 2.8]
        ]
        var attempts: [UTType] = []
        let data = try CoreImagePhotoRenderer.encode(image, metadata: metadata, makeDestination: { buffer, type in
            attempts.append(type)
            guard type == .jpeg else { return nil }
            return CGImageDestinationCreateWithData(buffer, type.identifier as CFString, 1, nil)
        })
        XCTAssertEqual(attempts, [.heic, .jpeg])
        let jpeg = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(jpeg) as String?, UTType.jpeg.identifier)
        let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(jpeg, 0, nil))
        XCTAssertEqual(decoded.width, image.width)
        XCTAssertEqual(decoded.height, image.height)
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(jpeg, 0, nil) as? [String: Any])
        let exif = try XCTUnwrap(properties[kCGImagePropertyExifDictionary as String] as? [String: Any])
        let aperture = try XCTUnwrap(exif[kCGImagePropertyExifFNumber as String] as? NSNumber)
        XCTAssertEqual(aperture.doubleValue, 2.8, accuracy: 0.01)
    }

    func testFailedFinalizationDiscardsFirstBufferBeforeJPEGFallback() throws {
        let capture = try fixture(orientation: 1)
        defer { try? FileManager.default.removeItem(at: capture.originalURL) }
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(capture.originalURL as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var buffers: [NSMutableData] = []
        var attempts: [UTType] = []
        let data = try CoreImagePhotoRenderer.encode(image, metadata: [:], finalize: { destination in
            let success = CGImageDestinationFinalize(destination)
            // Report failure after bytes were written, even on a Mac without HEIC.
            return attempts.count > 1 && success
        }, makeDestination: { buffer, type in
            attempts.append(type)
            buffers.append(buffer)
            let format: UTType = type == .heic ? .png : .jpeg
            return CGImageDestinationCreateWithData(buffer, format.identifier as CFString, 1, nil)
        })
        XCTAssertEqual(attempts, [.heic, .jpeg])
        guard buffers.count == 2 else { return XCTFail("Expected two encoding attempts") }
        XCTAssertGreaterThan(buffers[0].length, 0)
        XCTAssertFalse(buffers[0] === buffers[1])
        XCTAssertNotEqual(data, buffers[0] as Data)
        XCTAssertEqual(data, buffers[1] as Data)
        let jpeg = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertNotNil(CGImageSourceCreateImageAtIndex(jpeg, 0, nil))
    }

    func testSommerPreservesDisplayP3Profile() async throws {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let capture = try fixture(space: space)
        defer { try? FileManager.default.removeItem(at: capture.originalURL) }
        let renderer = CoreImagePhotoRenderer()
        let state = EditState(lookID: LookCatalog.sommer.id, frame: .original)
        let preview = try await renderer.render(capture, state: state, size: .maxPixelLength(80))
        XCTAssertEqual(preview.cgImage.colorSpace?.name as String?, CGColorSpace.displayP3 as String)
        let data = try await renderer.export(capture, state: state)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let output = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(output.colorSpace?.name as String?, CGColorSpace.displayP3 as String)
    }

    func testPreviewAndExportApplyOrientationExactlyOnce() async throws {
        let capture = try fixture()
        defer { try? FileManager.default.removeItem(at: capture.originalURL) }
        let renderer = CoreImagePhotoRenderer()
        let state = EditState(lookID: LookCatalog.grafit.id, frame: .original)
        let preview = try await renderer.render(capture, state: state, size: .maxPixelLength(80))
        XCTAssertEqual(preview.cgImage.width, 60)
        XCTAssertEqual(preview.cgImage.height, 80)
        let data = try await renderer.export(capture, state: state)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let type = try XCTUnwrap(CGImageSourceGetType(source) as String?)
        XCTAssertTrue([UTType.heic.identifier, UTType.jpeg.identifier].contains(type))
        let output = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(output.width, 240)
        XCTAssertEqual(output.height, 320)
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        XCTAssertEqual(properties[kCGImagePropertyOrientation as String] as? Int ?? 1, 1)
        let exif = try XCTUnwrap(properties[kCGImagePropertyExifDictionary as String] as? [String: Any])
        let aperture = try XCTUnwrap(exif[kCGImagePropertyExifFNumber as String] as? NSNumber)
        XCTAssertEqual(aperture.doubleValue, 2.8, accuracy: 0.01)
    }

    func testPreviewAndExportPlaceMarkerForEveryExifOrientation() async throws {
        // Quadrants in reading order: top-left, top-right, bottom-left, bottom-right.
        let expected = [0, 1, 3, 2, 0, 1, 3, 2]
        let renderer = CoreImagePhotoRenderer()
        let state = EditState(frame: .original)
        let context = CIContext()
        for orientation in 1...8 {
            let capture = try fixture(orientation: orientation)
            defer { try? FileManager.default.removeItem(at: capture.originalURL) }
            let preview = try await renderer.render(capture, state: state, size: .maxPixelLength(80))
            let data = try await renderer.export(capture, state: state)
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let output = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            for raster in [preview.cgImage, output] {
                XCTAssertEqual(raster.height > raster.width, orientation >= 5)
                let image = CIImage(cgImage: raster)
                for corner in 0..<4 {
                    let x = raster.width * (corner.isMultiple(of: 2) ? 1 : 3) / 4
                    let y = raster.height * (corner < 2 ? 3 : 1) / 4
                    var rgba = [UInt8](repeating: 0, count: 4)
                    rgba.withUnsafeMutableBytes { bytes in
                        context.render(image, toBitmap: bytes.baseAddress!, rowBytes: 4,
                                       bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
                    }
                    // Compare dominant channels to tolerate lossy JPEG/HEIC encoding.
                    XCTAssertEqual(rgba[2] > rgba[0], corner == expected[orientation - 1],
                                   "EXIF \(orientation), corner \(corner), width \(raster.width)")
                }
            }
        }
    }

    func testSubjectAreaFollowsAllExifOrientations() {
        let centers = [[30, 50], [289, 50], [289, 189], [30, 189],
                       [50, 30], [189, 30], [189, 289], [50, 289]]
        for orientation in 1...8 {
            let swapped = orientation >= 5
            let center = centers[orientation - 1]
            for shape in [[], [12], [12, 20]] {
                let result = CoreImagePhotoRenderer.orientedArea([30, 50] + shape,
                    orientation: orientation, width: swapped ? 240 : 320, height: swapped ? 320 : 240)
                XCTAssertEqual(result, center + (swapped ? Array(shape.reversed()) : shape))
            }
        }
        XCTAssertNil(CoreImagePhotoRenderer.orientedArea([320, 0], orientation: 6, width: 240, height: 320))
    }

    func testUprightExportValidatesSubjectArea() async throws {
        let renderer = CoreImagePhotoRenderer()
        for x in [319, 320] {
            let area = [x, 120]
            let capture = try fixture(orientation: 1, subjectArea: area)
            defer { try? FileManager.default.removeItem(at: capture.originalURL) }
            let data = try await renderer.export(capture, state: EditState(frame: .original))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
            let exif = try XCTUnwrap(properties[kCGImagePropertyExifDictionary as String] as? [String: Any])
            XCTAssertEqual(exif[kCGImagePropertyExifSubjectArea as String] as? [Int], x == 319 ? area : nil)
        }
    }

    func testInvalidSubjectGeometryIsRejected() {
        for area in [[10, 20, 0], [10, 20, 5, 0], [10, 20, -1, 5]] {
            XCTAssertNil(CoreImagePhotoRenderer.orientedArea(area, orientation: 1, width: 320, height: 240))
        }
        XCTAssertNil(CoreImagePhotoRenderer.orientedArea([0, 0], orientation: 1, width: -1, height: 240))
    }

    func testInvalidPreviewSizeIsRejected() async throws {
        let capture = try fixture()
        defer { try? FileManager.default.removeItem(at: capture.originalURL) }
        do {
            _ = try await CoreImagePhotoRenderer().render(capture, state: EditState(), size: .maxPixelLength(0))
            XCTFail("Invalid size accepted")
        } catch {
            XCTAssertEqual(error as? RenderError, .failed("Invalid size"))
        }
    }
}
#endif
