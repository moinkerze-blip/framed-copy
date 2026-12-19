import CameraKit
import SceneGuide

extension TrackingSample {
    /// Vision and preview consume independent streams. Use the displayed frame's zoom
    /// so the next zoomChanged event scales the target exactly once.
    func projected(from frameZoom: Double, to previewZoom: Double) -> TrackingSample {
        guard frameZoom != previewZoom, frameZoom > 0, previewZoom > 0,
              frameZoom.isFinite, previewZoom.isFinite else { return self }
        var result = self
        result.rect = rect?.scaledAroundViewfinderCenter(by: previewZoom / frameZoom)
        return result
    }
}
