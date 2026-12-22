import CameraKit
import Foundation

/// A small, upright RGB grid from the actual viewfinder. Evaluates photographic
/// qualities without identifying an object or requiring a network service.
public struct AestheticGrid: Sendable, Equatable {
    public let columns: Int
    public let rows: Int
    public let colors: [SIMD3<Double>]
    /// Summed tables for scoring, built once per grid. Planner, alternative
    /// search and landscape comparison share them instead of rebuilding.
    let scoring: AestheticScoring

    public init?(grid: [[SIMD3<Double>]]) {
        guard let columns = grid.first?.count, columns >= 4, grid.count >= 4,
              grid.allSatisfy({ $0.count == columns }),
              grid.joined().allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        else { return nil }
        self.columns = columns
        rows = grid.count
        let colors = grid.flatMap { $0 }.map { color in
            SIMD3(min(1, max(0, color.x)), min(1, max(0, color.y)), min(1, max(0, color.z)))
        }
        self.colors = colors
        scoring = AestheticScoring(columns: columns, rows: grid.count, colors: colors)
    }

    public static func == (lhs: AestheticGrid, rhs: AestheticGrid) -> Bool {
        lhs.columns == rhs.columns && lhs.rows == rhs.rows && lhs.colors == rhs.colors
    }
}

/// The tables are built once per scan. Candidate rectangles can then be scored
/// in constant time, including their border and interior.
struct AestheticScoring: Sendable {
    private let luminance: SummedSaliency
    private let luminanceSquared: SummedSaliency
    private let red: SummedSaliency
    private let blue: SummedSaliency
    private let redSquared: SummedSaliency
    private let blueSquared: SummedSaliency
    private let edges: SummedSaliency
    private let clipped: SummedSaliency
    private let saturation: SummedSaliency
    private let leftDiagonals: SummedSaliency
    private let rightDiagonals: SummedSaliency
    let visualInterest: SaliencyMap

    init(_ grid: AestheticGrid) {
        self = grid.scoring
    }

    init(columns: Int, rows: Int, colors: [SIMD3<Double>]) {
        func map(_ values: [Double]) -> SaliencyMap {
            SaliencyMap(columns: columns, rows: rows, values: values)
        }
        let light = colors.map { 0.2126 * $0.x + 0.7152 * $0.y + 0.0722 * $0.z }
        let chroma = colors.map { max($0.x, $0.y, $0.z) - min($0.x, $0.y, $0.z) }
        var gradients = [Double](repeating: 0, count: colors.count)
        var left = gradients
        var right = gradients
        for row in 0..<rows {
            for column in 0..<columns {
                let i = row * columns + column
                let neighbors = [row > 0 ? i - columns : i,
                                 row + 1 < rows ? i + columns : i,
                                 column > 0 ? i - 1 : i,
                                 column + 1 < columns ? i + 1 : i]
                let gx = light[neighbors[3]] - light[neighbors[2]]
                let gy = light[neighbors[1]] - light[neighbors[0]]
                let strength = min(1, hypot(gx, gy))
                let diagonal = strength * 2 * abs(gx * gy) / max(gx * gx + gy * gy, 1e-9)
                if gx * gy > 0 { left[i] = diagonal }
                else { right[i] = diagonal }
                gradients[i] = neighbors.map { j in
                    let delta = colors[i] - colors[j]
                    return ((delta * delta).sum() / 3).squareRoot()
                }.reduce(0, +) / 4
            }
        }
        luminance = SummedSaliency(map(light))
        luminanceSquared = SummedSaliency(map(light.map { $0 * $0 }))
        red = SummedSaliency(map(colors.map(\.x)))
        blue = SummedSaliency(map(colors.map(\.z)))
        redSquared = SummedSaliency(map(colors.map { $0.x * $0.x }))
        blueSquared = SummedSaliency(map(colors.map { $0.z * $0.z }))
        edges = SummedSaliency(map(gradients))
        leftDiagonals = SummedSaliency(map(left))
        rightDiagonals = SummedSaliency(map(right))
        clipped = SummedSaliency(map(light.map { $0 > 0.97 ? 1 : 0 }))
        saturation = SummedSaliency(map(chroma))
        visualInterest = map(zip(gradients, chroma).map { edge, color in
            // A colored boundary can reveal a scene even with no semantic object.
            edge * (0.5 + color)
        })
    }

    private func mean(_ table: SummedSaliency, in rect: NormRect) -> Double {
        guard rect.area > 0 else { return 0 }
        return table.sum(rect) / (rect.area * Double(table.columns * table.rows))
    }

    private func deviation(_ first: SummedSaliency, _ second: SummedSaliency, in rect: NormRect) -> Double {
        let average = mean(first, in: rect)
        return max(0, mean(second, in: rect) - average * average).squareRoot()
    }

    /// A little photographic detail can be missed by whole-frame averages. Look
    /// for coherent regions at several scales before declaring a flat-saliency
    /// scene empty. A uniform wall and random texture still fail these checks.
    func hasOpportunity() -> Bool {
        guard visualInterest.maximum > 0.02 else { return false }
        for side in [1.0, 0.5, 0.25] {
            let steps = side == 1 ? 1 : 7
            for row in 0..<steps {
                for column in 0..<steps {
                    let denominator = Double(max(1, steps - 1))
                    let rect = NormRect(x: (1 - side) * Double(column) / denominator,
                                        y: (1 - side) * Double(row) / denominator,
                                        width: side, height: side)
                    if score(rect) > 0.25 && mean(edges, in: rect) > 0.01 { return true }
                }
            }
        }
        return false
    }

    /// Paired diagonal structure in the lower half can lead the eye into a scene.
    /// Both sides must support the composition, so a single slanted edge is not enough.
    func leadingLineScore(_ rect: NormRect) -> Double {
        let left = NormRect(x: rect.x, y: rect.y + rect.height * 0.35,
                            width: rect.width * 0.5, height: rect.height * 0.65)
        let right = NormRect(x: rect.center.x, y: left.y, width: left.width, height: left.height)
        let a = max(0, mean(leftDiagonals, in: left) - mean(rightDiagonals, in: left))
        let b = max(0, mean(rightDiagonals, in: right) - mean(leftDiagonals, in: right))
        return min(1, min(a, b) / 0.035)
    }

    /// Light separation (silhouettes), color separation (sky/water, warm/cool),
    /// coherent detail and uncluttered edges. All terms are bounded and calibrated
    /// against synthetic scenes; this is a heuristic, not a learned taste model.
    func score(_ rect: NormRect) -> Double {
        let contrast = min(1, deviation(luminance, luminanceSquared, in: rect) / 0.28)
        let colorRange = min(1, (deviation(red, redSquared, in: rect) + deviation(blue, blueSquared, in: rect)) / 0.55)
        let color = min(1, mean(saturation, in: rect) / 0.5)
        let detail = mean(edges, in: rect)
        let coherence = max(0, 1 - detail / 0.24)
        let inner = NormRect(x: rect.x + rect.width * 0.10, y: rect.y + rect.height * 0.10,
                             width: rect.width * 0.8, height: rect.height * 0.8)
        let border = max(0, (edges.sum(rect) - edges.sum(inner)) / max(edges.sum(rect), 1e-9) - 0.36)
        return (0.45 * contrast + 0.35 * colorRange + 0.20 * color) * coherence
            + 0.15 * leadingLineScore(rect) * coherence
            - 0.30 * border - 0.35 * mean(clipped, in: rect)
    }
}
