#if canImport(CoreImage)
import CoreImage
import XCTest
@testable import PhotoEditing

final class LookRendererTests: XCTestCase {
    private let bounds = CGRect(x: 7, y: 9, width: 1, height: 1)

    private var source: CIImage {
        CIImage(color: CIColor(red: 0.9, green: 0.3, blue: 0.1)).cropped(to: bounds)
    }

    func testEditorAndExportRasterProfiles() throws {
        let context = CIContext()
        let filtered = try LookRenderer().applyingLook(to: source, state: EditState(lookID: LookCatalog.sommer.id))
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let spaces: [CGColorSpace?] = [p3, CGColorSpaceCreateDeviceGray(), nil]
        for space in spaces {
            let image = try XCTUnwrap(LookRenderer.rasterize(filtered, sourceSpace: space, context: context))
            let expected = space?.model == .rgb ? CGColorSpace.displayP3 : CGColorSpace.sRGB
            XCTAssertEqual(image.colorSpace?.name as String?, expected as String)
            XCTAssertEqual(image.width, 1)
            XCTAssertEqual(image.height, 1)
        }
    }

    func testSommerChannelsMatchCPUInSRGB() throws {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = CIContext(options: [.workingColorSpace: space, .useSoftwareRenderer: true])
        let lut = try XCTUnwrap(LookCatalog.lut(for: LookCatalog.sommer))
        let expected = lut.apply(SIMD3<Float>(0.9, 0.3, 0.1))
        let color = try XCTUnwrap(CGColor(colorSpace: space, components: [0.9, 0.3, 0.1, 1]))
        let input = CIImage(color: CIColor(cgColor: color)).cropped(to: bounds)
        let output = try LookRenderer().applyingLook(to: input, state: EditState(lookID: LookCatalog.sommer.id))
        var bytes = [UInt8](repeating: 0, count: 4)
        bytes.withUnsafeMutableBytes {
            context.render(output, toBitmap: $0.baseAddress!, rowBytes: 4,
                           bounds: bounds, format: .RGBA8, colorSpace: space)
        }
        for channel in 0..<3 {
            XCTAssertEqual(Float(bytes[channel]), expected[channel] * 255, accuracy: 2)
        }
    }

    func testIdentityReturnsUnmodifiedInput() throws {
        let renderer = LookRenderer()
        let image = source
        XCTAssertTrue(try renderer.applyingLook(to: image, state: EditState()) === image)
        for look in LookCatalog.all {
            let state = EditState(lookID: look.id, lookIntensity: 0)
            XCTAssertTrue(try renderer.applyingLook(to: image, state: state) === image)
        }
    }

    func testGrafitAndIntermediateIntensityInSRGB() throws {
        let renderer = LookRenderer()
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = CIContext(options: [.workingColorSpace: space, .useSoftwareRenderer: true])
        func pixel(_ intensity: Double) throws -> [UInt8] {
            let state = EditState(lookID: LookCatalog.grafit.id, lookIntensity: intensity)
            let result = try renderer.applyingLook(to: source, state: state)
            XCTAssertEqual(result.extent, bounds)
            var bytes = [UInt8](repeating: 0, count: 4)
            bytes.withUnsafeMutableBytes { buffer in
                context.render(result, toBitmap: buffer.baseAddress!, rowBytes: 4,
                               bounds: bounds, format: .RGBA8, colorSpace: space)
            }
            return bytes
        }
        let original = try pixel(0)
        let full = try pixel(1)
        let half = try pixel(0.5)
        XCTAssertNotEqual(original, full)
        XCTAssertEqual(Int(full[0]), Int(full[1]), accuracy: 2)
        XCTAssertEqual(Int(full[1]), Int(full[2]), accuracy: 2)
        XCTAssertEqual(full[3], 255)
        for channel in 0..<3 {
            let midpoint = (Double(original[channel]) + Double(full[channel])) / 2
            XCTAssertEqual(Double(half[channel]), midpoint, accuracy: 2)
        }
    }

    func testInvalidStateThrows() {
        let renderer = LookRenderer()
        var state = EditState(lookID: "missing")
        XCTAssertThrowsError(try renderer.applyingLook(to: source, state: state))
        state.lookIntensity = .nan
        XCTAssertThrowsError(try renderer.applyingLook(to: source, state: state))
    }
}
#endif
