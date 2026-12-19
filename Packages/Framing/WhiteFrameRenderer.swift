#if canImport(UIKit) || canImport(AppKit)
import CoreText
import Foundation
#if canImport(UIKit)
import UIKit
private typealias FrameFont = UIFont
#else
import AppKit
private typealias FrameFont = NSFont
#endif

public enum WhiteFrameRenderer {
    /// Input pixels must already be oriented. Layout coordinates start at the top left.
    public static func render(_ photo: CGImage, caption: Caption) -> CGImage? {
        let layout = WhiteFrameLayout(photoWidth: Double(photo.width), photoHeight: Double(photo.height))
        let width = Int(layout.canvasWidth.rounded())
        let height = Int(layout.canvasHeight.rounded())
        let rgb = photo.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        guard let space = rgb ?? CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let side = Int(layout.photoX.rounded())
        ctx.draw(photo, in: CGRect(x: side, y: height - side - photo.height,
                                   width: photo.width, height: photo.height))

        func draw(_ parts: [CaptionSegment], size: CGFloat, center: CGFloat, digits: Bool) {
            let text = NSMutableAttributedString(string: "")
            for part in parts {
                let font = digits ? FrameFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
                    : FrameFont.systemFont(ofSize: size, weight: part.strong ? .semibold : .regular)
                let color = CGColor(gray: part.strong ? 17.0/255 : 138.0/255, alpha: 1)
                text.append(NSAttributedString(string: part.text, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
                ]))
            }
            let line = CTLineCreateWithAttributedString(text)
            let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            guard box.width > 0, box.height > 0 else { return }
            let scale = min(1, CGFloat(photo.width) / box.width)
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) - center)
            ctx.scaleBy(x: scale, y: scale)
            ctx.textPosition = CGPoint(x: -box.midX, y: -box.midY)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        let both = !caption.modelLine.isEmpty && !caption.exposureLine.isEmpty
        if !caption.modelLine.isEmpty {
            draw(caption.modelLine, size: layout.modelFontSize,
                 center: both ? layout.modelLineCenterY : layout.captionCenterY, digits: false)
        }
        if !caption.exposureLine.isEmpty {
            draw([CaptionSegment(caption.exposureLine)], size: layout.exposureFontSize,
                 center: both ? layout.exposureLineCenterY : layout.captionCenterY, digits: true)
        }
        return ctx.makeImage()
    }
}
#endif
