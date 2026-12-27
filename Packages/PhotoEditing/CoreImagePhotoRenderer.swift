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

    public typealias ExportComposition = @Sendable (CGImage, CaptureMetadata, FrameStyle) throws -> CGImage
    private let compose: ExportComposition?

    public init(compose: ExportComposition? = nil) {
        self.compose = compose
    }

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
        guard let output = LookRenderer.rasterize(filtered, sourceSpace: input.colorSpace, context: context)
        else { throw RenderError.failed("Core Image") }
        try Task.checkCancellation()
        return output
    }

    /// EXIF stores a point, a circle or a rectangle. Dimensions here are post-transform.
    static func orientedArea(_ area: [Int], orientation: Int, width: Int, height: Int) -> [Int]? {
        guard (2...4).contains(area.count), (1...8).contains(orientation),
              width > 0, height > 0, area.dropFirst(2).allSatisfy({ $0 > 0 }) else { return nil }
        var result = area
        if orientation >= 5 {
            result.swapAt(0, 1)
            if result.count == 4 { result.swapAt(2, 3) }
        }
        guard (0..<width).contains(result[0]), (0..<height).contains(result[1]) else { return nil }
        if [2, 3, 6, 7].contains(orientation) { result[0] = width - 1 - result[0] }
        if [3, 4, 7, 8].contains(orientation) { result[1] = height - 1 - result[1] }
        return result
    }

    public func export(_ capture: Capture, state: EditState) async throws -> Data {
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithURL(capture.originalURL as CFURL, nil)
        else { throw RenderError.sourceUnreadable }
        let photo = try image(source, state: state, size: .full)
        let output = try compose?(photo, capture.metadata, state.frame) ?? photo
        try Task.checkCancellation()
        let original = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        let exifKey = kCGImagePropertyExifDictionary as String
        let tiffKey = kCGImagePropertyTIFFDictionary as String
        var exif = original?[exifKey] as? [String: Any] ?? [:]
        // SubjectArea is expressed in the original raster, before EXIF orientation.
        let areaKey = kCGImagePropertyExifSubjectArea as String
        let orientation = original?[kCGImagePropertyOrientation as String] as? Int ?? 1
        if output.width == photo.width, output.height == photo.height,
           let area = exif[areaKey] as? [Int] {
            exif[areaKey] = Self.orientedArea(area, orientation: orientation,
                                             width: output.width, height: output.height)
        } else {
            exif.removeValue(forKey: areaKey)
        }
        exif[kCGImagePropertyExifPixelXDimension as String] = output.width
        exif[kCGImagePropertyExifPixelYDimension as String] = output.height
        var tiff = original?[tiffKey] as? [String: Any] ?? [:]
        tiff[kCGImagePropertyTIFFOrientation as String] = 1
        let metadata: [String: Any] = [
            exifKey: exif, tiffKey: tiff,
            kCGImagePropertyOrientation as String: 1,
            kCGImageDestinationLossyCompressionQuality as String: 0.95
        ]
        return try Self.encode(output, metadata: metadata)
    }

    static func encode(_ output: CGImage, metadata: [String: Any],
                       finalize: (CGImageDestination) -> Bool = { CGImageDestinationFinalize($0) },
                       makeDestination: (NSMutableData, UTType) -> CGImageDestination? = { data, type in
                           CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
                       }) throws -> Data {
        for type in [UTType.heic, UTType.jpeg] {
            try Task.checkCancellation()
            let data = NSMutableData()
            guard let destination = makeDestination(data, type)
            else { continue }
            CGImageDestinationAddImage(destination, output, metadata as CFDictionary)
            if finalize(destination) {
                try Task.checkCancellation()
                return data as Data
            }
        }
        throw RenderError.failed("HEIC/JPEG")
    }
}
#endif
