#if canImport(CoreImage) && canImport(ImageIO)
import CameraKit
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// D1 only. Framing and captions are composed separately.
public actor CoreImagePhotoRenderer: PhotoRendering {
    private let looks = LookRenderer()
    private let context = CIContext(options: [.cacheIntermediates: false])

    public init() {}

    public func render(_ capture: Capture, state: EditState, size: RenderSize) async throws -> RenderedImage {
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithURL(capture.originalURL as CFURL, nil)
        else { throw RenderError.sourceUnreadable }
        return RenderedImage(try image(source, state: state, size: size))
    }

    private func image(_ source: CGImageSource, state: EditState, size: RenderSize) throws -> CGImage {
        guard state.adjustments.values.allSatisfy({ $0 == 0 }) else {
            throw RenderError.failed("Unsupported adjustments")
        }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let width = properties[kCGImagePropertyPixelWidth as String] as? Int,
              let height = properties[kCGImagePropertyPixelHeight as String] as? Int
        else { throw RenderError.sourceUnreadable }
        var limit = max(width, height)
        if case .maxPixelLength(let pixels) = size {
            guard pixels > 0 else { throw RenderError.failed("Invalid size") }
            limit = min(limit, pixels)
        }
        let options: [String: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceThumbnailMaxPixelSize as String: limit
        ]
        guard let input = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw RenderError.sourceUnreadable }
        try Task.checkCancellation()
        if state.lookID == Look.original.id || state.lookIntensity == 0 { return input }
        let filtered: CIImage
        do {
            filtered = try looks.applyingLook(to: CIImage(cgImage: input), state: state)
        } catch LookRenderer.RenderError.unknownLook(let id) {
            throw RenderError.unknownLook(id)
        }
        guard let output = context.createCGImage(filtered, from: filtered.extent)
        else { throw RenderError.failed("Core Image") }
        try Task.checkCancellation()
        return output
    }

    public func export(_ capture: Capture, state: EditState) async throws -> Data {
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithURL(capture.originalURL as CFURL, nil)
        else { throw RenderError.sourceUnreadable }
        let output = try image(source, state: state, size: .full)
        let original = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        let exifKey = kCGImagePropertyExifDictionary as String
        let tiffKey = kCGImagePropertyTIFFDictionary as String
        var exif = original?[exifKey] as? [String: Any] ?? [:]
        exif[kCGImagePropertyExifPixelXDimension as String] = output.width
        exif[kCGImagePropertyExifPixelYDimension as String] = output.height
        var tiff = original?[tiffKey] as? [String: Any] ?? [:]
        tiff[kCGImagePropertyTIFFOrientation as String] = 1
        let metadata: [String: Any] = [
            exifKey: exif, tiffKey: tiff,
            kCGImagePropertyOrientation as String: 1,
            kCGImageDestinationLossyCompressionQuality as String: 0.95
        ]
        for type in [UTType.heic, UTType.jpeg] {
            try Task.checkCancellation()
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
            else { continue }
            CGImageDestinationAddImage(destination, output, metadata as CFDictionary)
            if CGImageDestinationFinalize(destination) {
                try Task.checkCancellation()
                return data as Data
            }
        }
        throw RenderError.failed("HEIC/JPEG")
    }
}
#endif
