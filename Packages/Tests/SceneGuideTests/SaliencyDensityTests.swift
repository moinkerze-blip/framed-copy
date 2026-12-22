import CameraKit
import XCTest
@testable import SceneGuide

final class SaliencyDensityTests: XCTestCase {
    func testCandidateMassPreservesDensity() {
        let table = SummedSaliency(SaliencyMap(columns: 4, rows: 4, values: [
            1, 1, 0, 0,
            1, 1, 0, 0,
            0, 0, 0, 0,
            0, 0, 0, 0
        ]))
        for (rect, expected) in [
            (NormRect.unit, 0.25),
            (NormRect(x: 0, y: 0, width: 0.5, height: 0.5), 1.0),
            (NormRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5), 0.0),
            (NormRect(x: 0.25, y: 0, width: 0.5, height: 0.5), 0.5)
        ] {
            let density = table.density(rect, mass: table.sum(rect))
            XCTAssertEqual(density, expected, accuracy: 1e-12)
            XCTAssertEqual(density, table.density(rect))
        }
    }
}
