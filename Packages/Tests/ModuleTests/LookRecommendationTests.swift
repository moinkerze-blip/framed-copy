import PhotoEditing
import SceneGuide
import XCTest

/// Verbindet C1 und D2: Jeder vom Scan empfohlene Look muss im Look-Katalog existieren.
final class LookRecommendationTests: XCTestCase {
    func testEveryRecommendedLookExistsInCatalog() throws {
        for kind in LightKind.allCases {
            let id = kind.recommendedLookID
            let look = try XCTUnwrap(LookCatalog.look(id: id), "\(kind) → \(id)")
            XCTAssertNotEqual(look, .original, "\(kind)")
            XCTAssertNotNil(try LookCatalog.lut(for: look), "\(kind) → \(id)")
        }
    }
}
