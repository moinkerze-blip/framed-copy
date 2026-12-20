import Foundation

enum GuideLabelLayout {
    /// Reserve room for the caption when the target approaches the left edge.
    static func trailingEdge(target: CGFloat, width: CGFloat) -> CGFloat {
        min(max(0, width), max(180, target))
    }
}
