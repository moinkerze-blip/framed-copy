#if canImport(CoreImage) && canImport(ImageIO)
import Foundation
import CoreImage
import ImageIO

/// Keeps encoding and file I/O off the playback and camera session executors.
actor CaptureWriter {
    private lazy var context = CIContext(options: [.cacheIntermediates: false])

    func encode(_ frame: CameraFrame, at date: Date) throws -> Capture {
        try Task.checkCancellation()
        let image = CIImage(cvPixelBuffer: frame.pixelBuffer.buffer)
            .oriented(forExifOrientation: Int32(frame.orientation.rawValue))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let data = context.heifRepresentation(of: image, format: .RGBA8,
                                                        colorSpace: space, options: [:])
        else { throw CameraError.captureFailed("HEIC") }
        return try store(data, at: date)
    }

    func store(_ data: Data, at date: Date) throws -> Capture {
        let id = UUID()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == "public.heic",
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        else { throw CameraError.captureFailed("HEIC") }
        let metadata = Self.metadata(from: properties)
        try Task.checkCancellation()
        let files = FileManager.default
        let root = try files.url(for: .cachesDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)
        let cache = CaptureFiles(directory: root.appendingPathComponent("Captures", isDirectory: true))
        let folder = try cache.createFolder(for: id)
        let original = folder.appendingPathComponent("original.heic")
        let capture = Capture(id: id, createdAt: date, originalURL: original, metadata: metadata)
        do {
            try data.write(to: original, options: .atomic)
            try Task.checkCancellation()
            return capture
        } catch {
            try? cache.discard(capture)
            throw error
        }
    }

    nonisolated static func metadata(from properties: [String: Any]) -> CaptureMetadata {
        let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]
        let iso = exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber]
        return CaptureMetadata(
            make: tiff?[kCGImagePropertyTIFFMake as String] as? String,
            model: tiff?[kCGImagePropertyTIFFModel as String] as? String,
            focalLength35mm: (exif?[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? NSNumber)?.intValue,
            aperture: (exif?[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue,
            exposureTime: (exif?[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue,
            iso: iso?.first?.intValue)
    }
}
#endif
