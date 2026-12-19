#if canImport(CoreImage)
import CameraKit
import CoreGraphics
import Framing
import PhotoEditing

public enum EditorComposition {
    public static func render(_ image: CGImage, metadata: CaptureMetadata, frame: FrameStyle) throws -> CGImage {
        switch frame {
        case .original: return image
        case .white:
            guard let result = WhiteFrameRenderer.render(image, caption: CaptionFormatter.caption(for: metadata))
            else { throw RenderError.failed("White frame") }
            return result
        default: throw RenderError.failed("Unsupported frame")
        }
    }
}
#endif
