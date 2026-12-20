import XCTest
@testable import EditorFeature

final class PreviewOriginTests: XCTestCase {
    private let finder = CGRect(x: 20, y: 100, width: 300, height: 400)

    func testFitsPhotoInsideFinderWithoutStretching() {
        let start = PreviewOrigin(source: finder, destination: CGRect(x: 40, y: 40, width: 200, height: 200),
                                  reduceMotion: false)
        XCTAssertEqual(start.scale, 1.5)
        XCTAssertEqual(start.dx, 30)
        XCTAssertEqual(start.dy, 160)
    }

    func testReducedMotionAndMissingBoundsKeepPhotoStill() {
        for source in [finder, .zero] {
            let start = PreviewOrigin(source: source, destination: CGRect(x: 0, y: 0, width: 100, height: 100),
                                      reduceMotion: source == finder)
            XCTAssertEqual(start.scale, 1)
            XCTAssertEqual(start.dx, 0)
            XCTAssertEqual(start.dy, 0)
        }
    }
}
