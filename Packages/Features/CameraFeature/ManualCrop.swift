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

    private init(rect: NormRect, targetZoom: Double) {
        self.rect = rect
        self.targetZoom = targetZoom
    }

    func moved(dx: Double, dy: Double) -> ManualCrop {
        guard dx.isFinite, dy.isFinite else { return self }
        return ManualCrop(rect: NormRect(x: min(1 - rect.width, max(0, rect.x + dx)),
                                        y: min(1 - rect.height, max(0, rect.y + dy)),
                                        width: rect.width, height: rect.height), targetZoom: targetZoom)
    }

    func resized(dx: Double, dy: Double, maximumZoom: Double) -> ManualCrop {
        guard dx.isFinite, dy.isFinite, maximumZoom.isFinite, maximumZoom >= targetZoom else { return self }
        let currentZoom = targetZoom * rect.width
        let delta = abs(dx) >= abs(dy) ? dx : dy
        let side = min(1 - max(rect.x, rect.y), max(currentZoom / maximumZoom, rect.width + delta))
        return ManualCrop(rect: NormRect(x: rect.x, y: rect.y, width: side, height: side),
                          targetZoom: min(maximumZoom, currentZoom / side))
    }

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
