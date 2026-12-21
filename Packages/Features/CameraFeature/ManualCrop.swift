import CameraKit
import Foundation

/// Drag endpoints are relative to the visible portrait 3:4 preview.
/// The selection may have independent sides; optical zoom fits the entire selection.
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

    func resizeAxes(at point: CGPoint, in size: CGSize) -> (horizontal: Bool, vertical: Bool) {
        let margin = 22.0
        let left = rect.minX * size.width
        let right = rect.maxX * size.width
        let top = rect.minY * size.height
        let bottom = rect.maxY * size.height
        return (abs(point.x - right) <= margin && point.y >= top - margin && point.y <= bottom + margin,
                abs(point.y - bottom) <= margin && point.x >= left - margin && point.x <= right + margin)
    }

    func resized(dx: Double, dy: Double, maximumZoom: Double) -> ManualCrop {
        guard dx.isFinite, dy.isFinite, maximumZoom.isFinite, maximumZoom >= targetZoom else { return self }
        let currentZoom = targetZoom * max(rect.width, rect.height)
        let minimum = currentZoom / maximumZoom
        let width = min(1 - rect.x, max(minimum, rect.width + dx))
        let height = min(1 - rect.y, max(minimum, rect.height + dy))
        return ManualCrop(rect: NormRect(x: rect.x, y: rect.y, width: width, height: height),
                          targetZoom: min(maximumZoom, currentZoom / max(width, height)))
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

        let minimum = currentZoom / maximumZoom
        let width = max(abs(dx), minimum)
        let height = max(abs(dy), minimum)
        func origin(_ anchor: Double, _ delta: Double, _ length: Double) -> Double {
            min(1 - length, max(0, delta < 0 ? anchor - length : anchor))
        }
        rect = NormRect(x: origin(start.x, dx, width), y: origin(start.y, dy, height),
                        width: width, height: height)
        targetZoom = min(maximumZoom, currentZoom / max(width, height))
    }
}
