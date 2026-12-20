import CameraKit

/// Drag endpoints are relative to the visible portrait 3:4 preview.
/// Equal normalized sides preserve the photo aspect ratio.
struct ManualCrop {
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
