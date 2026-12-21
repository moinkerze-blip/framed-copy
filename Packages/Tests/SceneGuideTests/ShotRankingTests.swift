import XCTest
@testable import SceneGuide

final class ShotRankingTests: XCTestCase {
    func testClearAestheticGainChoosesAlternative() {
        XCTAssertEqual(ShotRanking.preferredIndex(ratings: [
            .init(score: 0.1, isUtility: false), .init(score: 0.4, isUtility: false)
        ]), 1)
    }

    func testSmallDifferenceAndUtilityKeepPrimary() {
        XCTAssertEqual(ShotRanking.preferredIndex(ratings: [
            .init(score: 0.1, isUtility: false), .init(score: 0.19, isUtility: false)
        ]), 0)
        XCTAssertEqual(ShotRanking.preferredIndex(ratings: [
            .init(score: 0.1, isUtility: false), .init(score: 0.9, isUtility: true)
        ]), 0)
    }

    func testInvalidRatingsFallBack() {
        XCTAssertEqual(ShotRanking.preferredIndex(ratings: []), 0)
        XCTAssertEqual(ShotRanking.preferredIndex(ratings: [
            .init(score: 0.1, isUtility: false), .init(score: .nan, isUtility: false)
        ]), 0)
    }
}
