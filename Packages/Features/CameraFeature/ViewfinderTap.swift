import CameraKit
import Foundation

enum ViewfinderTap {
    /// The preview already fills the 3:4 viewport. Both origins are top left.
    static func normalized(_ location: CGPoint, in size: CGSize) -> NormPoint? {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              (0...size.width).contains(location.x), (0...size.height).contains(location.y)
        else { return nil }
        return NormPoint(x: Double(location.x / size.width), y: Double(location.y / size.height))
    }
}
