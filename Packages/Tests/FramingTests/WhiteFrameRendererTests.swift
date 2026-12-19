#if canImport(UIKit) || canImport(AppKit)
import Foundation
import CoreGraphics
import XCTest
@testable import Framing

final class WhiteFrameRendererTests: XCTestCase {
    func testWhiteBordersAndCaptionAtThreeSizes() throws {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        for (w, h) in [(400, 600), (800, 800), (1200, 800)] {
            let ctx = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let source = try XCTUnwrap(ctx.makeImage())
            let caption = Caption(modelLine: [CaptionSegment("Test", strong: true)], exposureLine: "ISO80")
            let output = try XCTUnwrap(WhiteFrameRenderer.render(source, caption: caption))
            XCTAssertEqual(output.width, w + w / 20)
            XCTAssertEqual(output.height, h + w / 40 + w * 12 / 100)
            XCTAssertEqual(output.colorSpace?.name as String?, CGColorSpace.displayP3 as String)
            let data = try XCTUnwrap(output.dataProvider?.data)
            defer { withExtendedLifetime(data) {} }
            let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
            func red(_ x: Int, _ y: Int) -> UInt8 { bytes[y * output.bytesPerRow + x * 4] }
            let edge = w / 40
            XCTAssertEqual(red(edge, edge - 1), 255)
            XCTAssertEqual(red(edge - 1, edge), 255)
            XCTAssertEqual(red(edge, edge), 0)
            XCTAssertEqual(red(edge + w - 1, edge + h - 1), 0)
            XCTAssertEqual(red(edge + w, edge), 255)
            let bottom = edge + h
            let middle = (bottom + output.height) / 2
            for rows in [bottom..<middle, middle..<output.height] {
                XCTAssertTrue(rows.contains { y in
                    (0..<output.width).contains { x in red(x, y) < 200 }
                })
            }
        }
    }
}
#endif
