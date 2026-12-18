import CameraKit

/// Mittiger Sucherausschnitt in einem aufrechten Kamerabild.
///
/// Die Kamera liefert ganze Bilder, z. B. 9:16. Der Sucher zeigt davon die Mitte im
/// Seitenverhältnis 3:4. Zielrahmen und Führung rechnen im Sucherraum. Vision braucht
/// Koordinaten im ganzen Bild. Hier wird in beide Richtungen umgerechnet. Beide Räume sind
/// normiert, aufrecht und haben den Ursprung oben links.
public struct ViewfinderCrop: Sendable, Equatable {
    /// Der Sucher im Bildraum.
    public let rect: NormRect

    public static let identity = ViewfinderCrop(rect: NormRect(x: 0, y: 0, width: 1, height: 1))

    private init(rect: NormRect) {
        self.rect = rect
    }

    /// - Parameters:
    ///   - imageAspect: Breite / Höhe des aufrechten Bildes, z. B. 9/16.
    ///   - viewfinderAspect: Breite / Höhe des Suchers, z. B. 3/4.
    public init(imageAspect: Double, viewfinderAspect: Double) {
        guard imageAspect > 0, viewfinderAspect > 0, imageAspect.isFinite,
            viewfinderAspect.isFinite
        else {
            self = .identity
            return
        }
        if imageAspect < viewfinderAspect {
            // Bild ist schmaler/höher: oben und unten abschneiden.
            let height = imageAspect / viewfinderAspect
            rect = NormRect(x: 0, y: (1 - height) / 2, width: 1, height: height)
        } else {
            let width = viewfinderAspect / imageAspect
            rect = NormRect(x: (1 - width) / 2, y: 0, width: width, height: 1)
        }
    }

    /// Sucherraum → Bildraum.
    public func toImage(_ r: NormRect) -> NormRect {
        NormRect(
            x: rect.x + r.x * rect.width, y: rect.y + r.y * rect.height,
            width: r.width * rect.width, height: r.height * rect.height)
    }

    /// Bildraum → Sucherraum. Nicht begrenzt: Was außerhalb des Suchers liegt, hat Werte
    /// unter 0 oder über 1.
    public func toViewfinder(_ r: NormRect) -> NormRect {
        NormRect(
            x: (r.x - rect.x) / rect.width, y: (r.y - rect.y) / rect.height,
            width: r.width / rect.width, height: r.height / rect.height)
    }
}
