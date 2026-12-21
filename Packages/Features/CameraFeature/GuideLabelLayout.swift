import Foundation

enum GuideLabelLayout {
    /// Keep the caption clear of the bottom controls (44 pt plus 12 pt inset).
    static func centerY(top: CGFloat, bottom: CGFloat, height: CGFloat,
                        labelHeight: CGFloat, ready: Bool) -> CGFloat {
        let offset = labelHeight / 2 + 4
        let lower = (ready ? CGFloat(60) : 0) + offset
        let upper = height - 56 - offset
        guard upper >= lower else { return max(0, height - 56) / 2 }
        if bottom + offset <= upper { return max(lower, bottom + offset) }
        if top - offset >= lower { return min(upper, top - offset) }
        // A nearly full-height frame leaves room only inside the target.
        return min(upper, max(lower, bottom - offset))
    }

    /// Reserve room for the caption when the target approaches the left edge.
    static func trailingEdge(target: CGFloat, width: CGFloat) -> CGFloat {
        min(max(0, width), max(180, target))
    }
}
