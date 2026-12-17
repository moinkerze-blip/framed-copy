import CameraKit
import Foundation

public enum RenderSize: Sendable, Equatable {
    /// Längste Kante in Pixeln, z. B. 256 für Look-Vorschaubilder.
    case maxPixelLength(Int)
    case full
}

public enum RenderError: Error, Sendable, Equatable {
    case sourceUnreadable
    case unknownLook(String)
    case failed(String)
}

#if canImport(CoreGraphics)
    import CoreGraphics

    /// Ein gerendertes Bild. `CGImage` ist unveränderlich und darf weitergegeben werden.
    public struct RenderedImage: @unchecked Sendable {
        public let cgImage: CGImage

        public init(_ cgImage: CGImage) {
            self.cgImage = cgImage
        }
    }

    /// Rendert Foto + Look + Anpassungen (D1). Rahmen und Bildunterschrift kommen aus Framing.
    public protocol PhotoRendering: Sendable {
        func render(_ capture: Capture, state: EditState, size: RenderSize) async throws
            -> RenderedImage
        /// Fertiges Bild mit EXIF als HEIC- oder JPEG-Daten für das Speichern.
        func export(_ capture: Capture, state: EditState) async throws -> Data
    }
#endif
