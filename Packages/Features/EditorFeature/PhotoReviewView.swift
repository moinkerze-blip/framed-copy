#if os(iOS)
    import CameraKit
    import DesignSystem
    import ImageIO
    import SwiftUI

    private actor PhotoPreviewLoader {
        func load(_ url: URL) -> CGImage? {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            // Decode a display-sized image and apply EXIF orientation without changing the original.
            return CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2048,
                    kCGImageSourceShouldCacheImmediately: true,
                ] as CFDictionary)
        }
    }

    /// First editor slice: inspect the original photo and discard it. No nonfunctional editing tabs.
    public struct PhotoReviewView: View {
        private let capture: Capture
        private let isDiscarding: Bool
        private let errorMessage: String?
        private let discard: () -> Void
        @State private var image: CGImage?
        @State private var failed = false
        @State private var retry = 0
        private let loader = PhotoPreviewLoader()

        public init(
            capture: Capture, isDiscarding: Bool, errorMessage: String?,
            discard: @escaping () -> Void
        ) {
            self.capture = capture
            self.isDiscarding = isDiscarding
            self.errorMessage = errorMessage
            self.discard = discard
        }

        public var body: some View {
            VStack(spacing: 20) {
                Text("Deine Aufnahme").font(.headline).padding(.top, 20)
                Spacer(minLength: 0)
                if let image {
                    Image(image, scale: 1, label: Text("Aufgenommenes Foto")).resizable().scaledToFit()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Aufgenommenes Foto")
                        .accessibilityIdentifier("photo.preview")
                } else if failed {
                    VStack(spacing: 14) {
                        Text("Die Vorschau konnte nicht geladen werden.")
                        Button("Erneut versuchen") { retry += 1 }
                    }
                } else {
                    ProgressView("Foto wird geladen…").tint(.white)
                }
                Spacer(minLength: 0)
                if let errorMessage {
                    Text(errorMessage).font(.caption).multilineTextAlignment(.center)
                }
                Button(action: discard) {
                    Label(isDiscarding ? "Wird verworfen…" : "Verwerfen", systemImage: "trash")
                        .frame(minHeight: 44)
                }
                .disabled(isDiscarding)
                .foregroundStyle(CameraTokens.secondary)
                .accessibilityIdentifier("photo.discard")
                .padding(.bottom, 20)
            }
            .padding(.horizontal, 20)
            .foregroundStyle(.white)
            .background(CameraTokens.background.ignoresSafeArea())
            .task(id: "\(capture.id)-\(retry)") {
                failed = false
                image = await loader.load(capture.originalURL)
                failed = image == nil
            }
        }
    }
#endif
