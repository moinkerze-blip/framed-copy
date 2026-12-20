import Foundation

enum FocusPoint {
    /// Undo PreviewRenderer's centered 3:4 crop, then undo the rear camera's
    /// clockwise portrait rotation. The frame already includes digital zoom.
    static func rear(_ point: NormPoint, uprightAspect aspect: Double) -> CGPoint? {
        guard aspect.isFinite, aspect > 0,
              (0.0...1.0).contains(point.x), (0.0...1.0).contains(point.y) else { return nil }
        let width = min(1, 0.75 / aspect)
        let height = min(1, aspect / 0.75)
        return CGPoint(x: 0.5 + (point.y - 0.5) * height,
                       y: 0.5 - (point.x - 0.5) * width)
    }
}
