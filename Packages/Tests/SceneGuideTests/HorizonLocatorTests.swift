import XCTest

@testable import SceneGuide

final class HorizonLocatorTests: XCTestCase {
    typealias Color = HorizonLocator.Color

    static let sky = Color(0.55, 0.7, 0.9)
    static let ground = Color(0.35, 0.45, 0.3)

    /// Raster 8 × 64 mit Horizont bei `horizon`, optional mit einem Motiv in einigen Spalten.
    static func grid(
        horizon: Double, rows: Int = 64, columns: Int = 8,
        sky: Color = sky, ground: Color = ground,
        subject: (columns: Range<Int>, rows: Range<Int>, color: Color)? = nil
    ) -> [[Color]] {
        (0..<rows).map { row in
            (0..<columns).map { column in
                if let subject, subject.columns.contains(column), subject.rows.contains(row) {
                    return subject.color
                }
                return (Double(row) + 0.5) / Double(rows) < horizon ? sky : ground
            }
        }
    }

    func testFindsHorizonAtVariousHeights() throws {
        for horizon in [0.3, 0.5, 0.55, 0.7, 0.8] {
            let y = try XCTUnwrap(HorizonLocator.y(grid: Self.grid(horizon: horizon)), "\(horizon)")
            XCTAssertEqual(y, horizon, accuracy: 1.0 / 64, "\(horizon)")
        }
    }

    /// Ein Motiv über zwei von acht Spalten mit starkem Kontrast ist kein Horizont.
    func testSubjectDoesNotMoveHorizon() throws {
        let grid = Self.grid(
            horizon: 0.6, subject: (columns: 3..<5, rows: 10..<26, color: Color(0.9, 0.15, 0.1)))
        let y = try XCTUnwrap(HorizonLocator.y(grid: grid))
        XCTAssertEqual(y, 0.6, accuracy: 1.0 / 64)
    }

    func testNoHorizonInUniformOrFaintImage() {
        let uniform = Self.grid(horizon: 0.5, sky: Self.sky, ground: Self.sky)
        XCTAssertNil(HorizonLocator.y(grid: uniform))
        // Dunkle Szene: Himmel und Boden fast gleich.
        let faint = Self.grid(
            horizon: 0.5, sky: Color(0.06, 0.06, 0.1), ground: Color(0.03, 0.03, 0.03))
        XCTAssertNil(HorizonLocator.y(grid: faint))
    }

    /// Eine Kante dicht am Rand ist eher Bildrand als Horizont.
    func testIgnoresEdgesNearBorder() {
        XCTAssertNil(HorizonLocator.y(grid: Self.grid(horizon: 0.03)))
        XCTAssertNil(HorizonLocator.y(grid: Self.grid(horizon: 0.97)))
    }

    /// Eine schräge Kante trifft je Spalte eine andere Zeile; der Median bleibt klein.
    func testStronglyTiltedEdgeIsRejected() {
        let rows = 64
        let grid = (0..<rows).map { row in
            (0..<8).map { column -> Color in
                let edge = 0.1 + 0.8 * Double(column) / 7
                return (Double(row) + 0.5) / Double(rows) < edge ? Self.sky : Self.ground
            }
        }
        XCTAssertNil(HorizonLocator.y(grid: grid))
    }

    func testRejectsMalformedGrid() {
        XCTAssertNil(HorizonLocator.y(grid: []))
        XCTAssertNil(HorizonLocator.y(grid: Self.grid(horizon: 0.5, rows: 4)))
        var ragged = Self.grid(horizon: 0.5)
        ragged[10].removeLast()
        XCTAssertNil(HorizonLocator.y(grid: ragged))
    }
}
