import CameraKit
import Foundation

/// Drag endpoints are relative to the visible portrait 3:4 preview.
/// Equal normalized sides preserve the photo aspect ratio.
struct ManualCrop {
    // Quality limit: twice the longest lens step (DECISIONS.md 2026-12-20). Steps use wide-relative units.
    static let digitalAllowance = 2.0

    static func limit(steps: [Double], hardware: Double) -> Double {
        let highest = steps.filter { $0.isFinite && $0 >= 1 }.max() ?? 1
        return min(hardware, highest * digitalAllowance)
    }

    static let dragThreshold: CGFloat = 12

    static func drag(from start: CGPoint, to end: CGPoint, in size: CGSize,
                     currentZoom: Double, maximumZoom: Double) -> ManualCrop? {
        guard let anchor = ViewfinderTap.normalized(start, in: size),
              hypot(end.x - start.x, end.y - start.y) >= dragThreshold else { return nil }
        // The finger may leave the viewport. ManualCrop clamps the endpoint.
        return ManualCrop(from: anchor,
                          to: .init(x: Double(end.x / size.width), y: Double(end.y / size.height)),
                          currentZoom: currentZoom, maximumZoom: maximumZoom)
    }

    let rect: NormRect
    let targetZoom: Double

    init?(from start: NormPoint, to end: NormPoint, currentZoom: Double, maximumZoom: Double) {
        guard currentZoom.isFinite, maximumZoom.isFinite,
              currentZoom > 0, maximumZoom >= currentZoom,
              (0.0...1.0).contains(start.x), (0.0...1.0).contains(start.y),
              end.x.isFinite, end.y.isFinite else { return nil }

        let dx = min(1, max(0, end.x)) - start.x
        let dy = min(1, max(0, end.y)) - start.y
        let span = max(abs(dx), abs(dy))
        guard span > 0 else { return nil }

        let side = max(span, currentZoom / maximumZoom)
        // Keep the starting corner fixed until the frame reaches an edge.
        func origin(_ anchor: Double, _ delta: Double) -> Double {
            min(1 - side, max(0, delta < 0 ? anchor - side : anchor))
        }
        rect = NormRect(x: origin(start.x, dx), y: origin(start.y, dy),
                        width: side, height: side)
        targetZoom = min(maximumZoom, currentZoom / side)
    }
}
