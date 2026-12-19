#if canImport(CoreImage)
import CoreImage
import Foundation

/// Look stage only. Use one instance per rendering pipeline, outside the main actor.
public final class LookRenderer {
    public enum RenderError: Error, Equatable {
        case unknownLook(String)
        case unavailableFilter
        case invalidIntensity
    }

    private var cubes: [String: (size: Int, data: Data)] = [:]

    public init() {}

    /// Use the same output profile for editor tiles, full previews and photo exports.
    public static func rasterize(_ image: CIImage, sourceSpace: CGColorSpace?,
                                 context: CIContext) -> CGImage? {
        let rgb = sourceSpace.flatMap { $0.model == .rgb ? $0 : nil }
        let destination = rgb ?? CGColorSpace(name: CGColorSpace.sRGB)
        return context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: destination)
    }

    public func applyingLook(to input: CIImage, state: EditState) throws -> CIImage {
        guard state.lookIntensity.isFinite else { throw RenderError.invalidIntensity }
        let intensity = min(1, max(0, state.lookIntensity))
        guard intensity > 0, state.lookID != Look.original.id else { return input }
        guard let look = LookCatalog.look(id: state.lookID) else {
            throw RenderError.unknownLook(state.lookID)
        }
        if cubes[look.id] == nil, let lut = try LookCatalog.lut(for: look) {
            cubes[look.id] = (lut.size, lut.rgbaFloatData())
        }
        guard let cube = cubes[look.id],
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let filtered = CIFilter(name: "CIColorCubeWithColorSpace", parameters: [
                  kCIInputImageKey: input,
                  "inputCubeDimension": cube.size,
                  "inputCubeData": cube.data,
                  "inputColorSpace": space
              ])?.outputImage else { throw RenderError.unavailableFilter }
        if intensity == 1 { return filtered }
        guard let blend = CIFilter(name: "CIDissolveTransition", parameters: [
            kCIInputImageKey: input,
            kCIInputTargetImageKey: filtered,
            kCIInputTimeKey: intensity
        ])?.outputImage else { throw RenderError.unavailableFilter }
        return blend.cropped(to: input.extent)
    }
}
#endif
