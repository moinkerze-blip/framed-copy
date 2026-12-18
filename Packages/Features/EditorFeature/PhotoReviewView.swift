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
        public struct Copy {
            let reviewTitle: String
            let photoLabel: String
            let previewFailed: String
            let loadingPhoto: String
            let discarding: String
            let discard: String
            let retry: String

            public init(reviewTitle: String,
                        photoLabel: String,
                        previewFailed: String,
                        loadingPhoto: String,
                        discarding: String,
                        discard: String,
                        retry: String) {
                self.reviewTitle = reviewTitle
                self.photoLabel = photoLabel
                self.previewFailed = previewFailed
                self.loadingPhoto = loadingPhoto
                self.discarding = discarding
                self.discard = discard
                self.retry = retry
            }
        }

        private let copy: Copy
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
            copy: Copy, discard: @escaping () -> Void
        ) {
            self.copy = copy
            self.capture = capture
            self.isDiscarding = isDiscarding
            self.errorMessage = errorMessage
            self.discard = discard
        }

        public var body: some View {
            VStack(spacing: 20) {
                Text(copy.reviewTitle).font(.headline).padding(.top, 20)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("photo.title")
                Spacer(minLength: 0)
                if let image {
                    Image(image, scale: 1, label: Text(copy.photoLabel)).resizable().scaledToFit()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(copy.photoLabel)
                        .accessibilityIdentifier("photo.preview")
                } else if failed {
                    VStack(spacing: 14) {
                        Text(copy.previewFailed)
                        Button(copy.retry) { retry += 1 }
                    }
                } else {
                    ProgressView(copy.loadingPhoto).tint(.white)
                }
                Spacer(minLength: 0)
                if let errorMessage {
                    Text(errorMessage).font(.caption).multilineTextAlignment(.center)
                }
                Button(action: discard) {
                    Label(isDiscarding ? copy.discarding : copy.discard, systemImage: "trash")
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
                let decoded = await loader.load(capture.originalURL)
                guard !Task.isCancelled else { return }
                image = decoded
                failed = decoded == nil
            }
        }
    }
#endif
