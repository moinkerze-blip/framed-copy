#if os(iOS)
    import CameraKit
    import DesignSystem
    import ImageIO
    import SwiftUI
    import Foundation
    import CoreImage
    import PhotoEditing
    import Storage

    #if targetEnvironment(simulator)
    /// Exercise a failed write after authorization and rendering have succeeded.
    private actor RetryWritePhotoLibrary: PhotoLibrarySaving {
        private var failNextWrite = true
        private let library = FakePhotoLibrary()

        func authorization() async -> PhotoLibraryAuthorization { .authorized }
        func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }

        func save(_ data: Data, as fileType: SavedFileType) async throws {
            if failNextWrite {
                failNextWrite = false
                throw CocoaError(.fileWriteUnknown)
            }
            try await library.save(data, as: fileType)
        }
    }

    /// Simulate a permission change between attempts without touching the device library.
    private actor RetryPhotoLibrary: PhotoLibrarySaving {
        private var firstCheck = true
        private let library = FakePhotoLibrary()

        func authorization() async -> PhotoLibraryAuthorization {
            defer { firstCheck = false }
            return firstCheck ? .denied : .authorized
        }

        func requestAuthorization() async -> PhotoLibraryAuthorization { .denied }

        func save(_ data: Data, as fileType: SavedFileType) async throws {
            try await library.save(data, as: fileType)
        }
    }
    #endif

    #if targetEnvironment(simulator)
    /// Allow for 60 seconds of test waits plus snapshots and app suspension.
    private actor PendingPhotoLibrary: PhotoLibrarySaving {
        func authorization() async -> PhotoLibraryAuthorization { .authorized }
        func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }

        func save(_ data: Data, as fileType: SavedFileType) async throws {
            try await Task.sleep(for: .seconds(180))
            throw CancellationError()
        }
    }

    public enum SimulatorPhotoLibrary: Sendable {
        case pending, retry, retryWrite, denied, allowed

        public static var current: Self? {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--test-photo-pending") { return .pending }
            if args.contains("--test-photo-write-retry") { return .retryWrite }
            if args.contains("--test-photo-retry") { return .retry }
            if args.contains("--test-photo-denied") { return .denied }
            if args.contains("--test-photo-library") { return .allowed }
            return nil
        }
    }
    #endif

    private actor PhotoPreviewLoader {
        #if targetEnvironment(simulator)
        private var failFirstPreview = ProcessInfo.processInfo.arguments.contains("--test-preview-retry")
        #endif

        func preview(_ capture: Capture, look: String, frame: FrameStyle, size: Int = 2048) -> CGImage? {
            #if targetEnvironment(simulator)
            // Tiles and the last-photo thumbnail must not consume the simulated failure.
            if size == 2048 && failFirstPreview && !Task.isCancelled {
                failFirstPreview = false
                return nil
            }
            #endif
            guard let photo = render(capture.originalURL, lookID: look, size: size),
                  !Task.isCancelled else { return nil }
            return try? EditorComposition.render(photo, metadata: capture.metadata, frame: frame)
        }

        private let renderer = LookRenderer()
        private let context = CIContext(options: [.cacheIntermediates: false])
        private var originals: [Int: CGImage] = [:]
        private var currentURL: URL?
        // Keep only recently displayed previews. Tiles are already held by the view.
        private let previews: NSCache<NSString, CGImage> = {
            let cache = NSCache<NSString, CGImage>()
            cache.countLimit = 2
            cache.totalCostLimit = 32 * 1024 * 1024
            return cache
        }()

        func releaseCaches() {
            originals.removeAll()
            previews.removeAllObjects()
            context.clearCaches()
        }

        func render(_ url: URL, lookID: String, size: Int) -> CGImage? {
            guard !Task.isCancelled else { return nil }
            if url != currentURL {
                originals.removeAll()
                previews.removeAllObjects()
                currentURL = url
            }
            let key = "\(size):\(lookID)" as NSString
            if let cached = previews.object(forKey: key) { return cached }
            guard let source = originals[size] ?? load(url, size: size) else { return nil }
            originals[size] = source
            if lookID == Look.original.id { return source }
            guard let output = try? renderer.applyingLook(
                to: CIImage(cgImage: source), state: EditState(lookID: lookID)
            ), !Task.isCancelled else { return nil }
            guard let result = LookRenderer.rasterize(output, sourceSpace: source.colorSpace, context: context),
                  !Task.isCancelled else { return nil }
            if size > 300 {
                previews.setObject(result, forKey: key, cost: result.bytesPerRow * result.height)
            }
            return result
        }

        private func load(_ url: URL, size: Int) -> CGImage? {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            // Decode a display-sized image and apply EXIF orientation without changing the original.
            return CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: size,
                    kCGImageSourceShouldCacheImmediately: true,
                ] as CFDictionary)
        }
    }

    /// Small rendered image of a saved edit, for the camera's last-photo thumbnail (F16).
    public func lastPhotoThumbnail(_ capture: Capture, state: EditState, size: Int) async -> CGImage? {
        await PhotoPreviewLoader().preview(capture, look: state.lookID, frame: state.frame, size: size)
    }

    private struct HistoryButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(isEnabled ? CameraTokens.textPrimary : CameraTokens.secondary)
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }

    /// Non-destructive preview. The original file stays unchanged.
    public struct PhotoReviewView: View {
        public struct Copy {
            let reviewTitle: String
            let photoLabel: String
            let previewFailed: String
            let loadingPhoto: String
            let discarding: String
            let discard: String
            let savePhoto: String
            let savingPhoto: String
            let photoSaved: String
            let saveDenied: String
            let saveFailed: String
            let undo: String
            let redo: String
            let looksTab: String
            let framesTab: String
            let frameOriginal: String
            let frameWhite: String
            let frameAccessibility: String
            let retry: String

            public init(reviewTitle: String,
                        photoLabel: String,
                        previewFailed: String,
                        loadingPhoto: String,
                        discarding: String,
                        discard: String,
                        savePhoto: String,
                        savingPhoto: String,
                        photoSaved: String,
                        saveDenied: String,
                        saveFailed: String,
                        undo: String,
                        redo: String,
                        looksTab: String,
                        framesTab: String,
                        frameOriginal: String,
                        frameWhite: String,
                        frameAccessibility: String,
                        retry: String) {
                self.reviewTitle = reviewTitle
                self.photoLabel = photoLabel
                self.previewFailed = previewFailed
                self.loadingPhoto = loadingPhoto
                self.discarding = discarding
                self.discard = discard
                self.savePhoto = savePhoto
                self.savingPhoto = savingPhoto
                self.photoSaved = photoSaved
                self.saveDenied = saveDenied
                self.saveFailed = saveFailed
                self.undo = undo
                self.redo = redo
                self.looksTab = looksTab
                self.framesTab = framesTab
                self.frameOriginal = frameOriginal
                self.frameWhite = frameWhite
                self.frameAccessibility = frameAccessibility
                self.retry = retry
            }
        }

        private let copy: Copy
        private let capture: Capture
        private let isDiscarding: Bool
        private let errorMessage: String?
        private let finderBounds: CGRect
        @State private var entered = false
        @State private var controlsVisible = false
        private let onSaved: (EditState) -> Void
        private let keepsOriginal: Bool
        @State private var session: PhotoSaveSession?
        @State private var saving = false
        @State private var saved = false
        @State private var saveError: String?

        private func makeLibrary() -> any PhotoLibrarySaving {
            #if targetEnvironment(simulator)
            switch SimulatorPhotoLibrary.current {
            case .pending: return PendingPhotoLibrary()
            case .retry: return RetryPhotoLibrary()
            case .retryWrite: return RetryWritePhotoLibrary()
            case .denied: return FakePhotoLibrary(authorization: .denied)
            case .allowed: return FakePhotoLibrary()
            case nil: break
            }
            #endif
            return SystemPhotoLibrary()
        }

        @MainActor private func save() {
            guard !saving, !isDiscarding, renderedID == selection, renderedFrame == frame, image != nil,
                  renderedCaptureID == capture.id else { return }
            saving = true
            saveError = nil
            let writer = session ?? PhotoSaveSession(capture: capture,
                renderer: CoreImagePhotoRenderer(compose: EditorComposition.render), library: makeLibrary(),
                keepsOriginal: keepsOriginal)
            session = writer
            let state = history.current
            Task {
                do {
                    let outcome = try await writer.save(state)
                    saved = true
                    if outcome == .savedCleanupPending {
                        _ = try? await writer.save(state)
                    }
                    try? await Task.sleep(for: .seconds(1))
                    onSaved(state)
                } catch {
                    saving = false
                    saveError = (error as? PhotoLibrarySaveError) == .notAuthorized
                        ? copy.saveDenied
                        : copy.saveFailed
                }
            }
        }

        private let discard: () -> Void
        @State private var image: CGImage?
        @State private var failed = false
        @State private var retry = 0
        @State private var loader = PhotoPreviewLoader()
        @State private var history: EditHistory
        private var selection: String { history.current.lookID }
        @State private var thumbnailCaptureID: UUID?
        @State private var thumbnails: [String: CGImage] = [:]
        @State private var renderedCaptureID: UUID?
        private var frame: FrameStyle { history.current.frame }
        @State private var renderedFrame: FrameStyle?
        @State private var renderedID: String?
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        @Environment(\.scenePhase) private var phase
        private var inBackground: Bool { phase == .background }

        @State private var showingFrames = false
        private struct FrameTile {
            let captureID: UUID
            let lookID: String
            let image: CGImage
        }

        @State private var frameTiles: [String: FrameTile] = [:]

        private func currentFrameTile(_ id: String) -> FrameTile? {
            guard let tile = frameTiles[id], tile.captureID == capture.id, tile.lookID == selection else { return nil }
            return tile
        }

        private func tab(_ title: String, frames: Bool) -> some View {
            let active = showingFrames == frames
            return Button { showingFrames = frames } label: {
                Text(title)
                    .font(.system(size: 15, weight: active ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .foregroundStyle(active ? CameraTokens.textPrimary : CameraTokens.secondary)
                    .background(active ? CameraTokens.surfaceRaised : Color.clear, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier(frames ? "editor.frames" : "editor.looks")
        }

        private var tiles: some View {
            let options = showingFrames ? [FrameStyle.original.rawValue, FrameStyle.white.rawValue]
                : LookCatalog.all.map(\.id)
            let selected = showingFrames ? frame.rawValue : selection
            return ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(options, id: \.self) { id in
                            let tileForFrame = showingFrames ? currentFrameTile(id) : nil
                            let tileLook = tileForFrame.flatMap { LookCatalog.look(id: $0.lookID) }
                            let name = showingFrames
                                ? (id == FrameStyle.white.rawValue ? copy.frameWhite : copy.frameOriginal)
                                : (LookCatalog.look(id: id).map { LookCatalog.displayName(of: $0) } ?? id)
                            Button {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                    var next = history.current
                                    if showingFrames { next.frame = FrameStyle(rawValue: id) ?? .original }
                                    else { next.lookID = id }
                                    history.apply(next)
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    ZStack {
                                        if let tile = showingFrames ? tileForFrame?.image : thumbnails[id] {
                                            Image(decorative: tile, scale: 1).resizable().aspectRatio(contentMode: showingFrames ? .fit : .fill)
                                        } else {
                                            Color.gray.opacity(0.25)
                                            ProgressView().tint(.white).accessibilityHidden(true)
                                        }
                                    }
                                    .frame(width: 76, height: 100)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay {
                                        if selected == id {
                                            RoundedRectangle(cornerRadius: 17)
                                                .strokeBorder(CameraTokens.accent, lineWidth: 3)
                                                .padding(-7)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    Text(name.uppercased()).font(.system(size: 12, weight: .medium))
                                        .tracking(0.5)
                                        .foregroundStyle(selected == id ? Color.white : CameraTokens.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(name)
                            .accessibilityValue(tileLook.map { LookCatalog.displayName(of: $0) } ?? "")
                            .accessibilityIdentifier((showingFrames ? "frame." : "look.") + id)
                            .accessibilityAddTraits(selected == id ? .isSelected : [])
                            .id(id)
                        }
                    }
                    .padding(7)
                }
                .accessibilityIdentifier("editor.tiles")
                .onChange(of: selected, initial: true) { previous, current in
                    let animate = previous != current && !reduceMotion
                    withAnimation(animate ? .easeInOut(duration: 0.2) : nil) {
                        reader.scrollTo(current, anchor: .center)
                    }
                }
            }
            .id(showingFrames)
            .task(id: inBackground ? nil : capture.id.uuidString + (showingFrames ? "frames-" + selection : "looks")) {
                guard !inBackground else { return }
                if showingFrames {
                    let requestedLook = selection
                    frameTiles.removeAll()
                    for style in [FrameStyle.original, .white] {
                        let tile = await loader.preview(capture, look: requestedLook, frame: style, size: 300)
                        guard !Task.isCancelled else { return }
                        frameTiles[style.rawValue] = tile.map {
                            FrameTile(captureID: capture.id, lookID: requestedLook, image: $0)
                        }
                    }
                    return
                }
                if thumbnailCaptureID != capture.id {
                    thumbnails.removeAll()
                    thumbnailCaptureID = capture.id
                }
                for look in LookCatalog.all {
                    if thumbnails[look.id] != nil { continue }
                    let tile = await loader.render(capture.originalURL, lookID: look.id, size: 300)
                    guard !Task.isCancelled else { return }
                    thumbnails[look.id] = tile
                }
            }
        }

        public init(
            capture: Capture, isDiscarding: Bool, errorMessage: String?,
            copy: Copy, finderBounds: CGRect = .zero, recommendedLookID: String? = nil,
            initialState: EditState? = nil, keepsOriginal: Bool = false,
            onSaved: @escaping (EditState) -> Void, discard: @escaping () -> Void
        ) {
            let look = recommendedLookID.flatMap { LookCatalog.look(id: $0) } ?? Look.original
            // A reopened photo starts from its saved edit; a new one from the recommendation.
            let initial = initialState.flatMap { state in LookCatalog.look(id: state.lookID).map { _ in state } }
                ?? EditState(lookID: look.id, frame: .original)
            _history = State(initialValue: EditHistory(initial: initial))
            self.keepsOriginal = keepsOriginal
            self.finderBounds = finderBounds
            self.onSaved = onSaved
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
                        .visualEffect { [entered, finderBounds, reduceMotion] content, proxy in
                            let start = PreviewOrigin(source: finderBounds, destination: proxy.frame(in: .global),
                                                      reduceMotion: reduceMotion)
                            return content
                                .scaleEffect(entered ? 1 : start.scale)
                                .offset(x: entered ? 0 : start.dx, y: entered ? 0 : start.dy)
                        }
                        .opacity(entered ? 1 : 0)
                        .task {
                            guard !entered else { return }
                            try? await Task.sleep(for: .milliseconds(16))
                            guard !Task.isCancelled else { return }
                            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0)) {
                                entered = true
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(copy.photoLabel)
                        .accessibilityIdentifier("photo.preview")
                        .accessibilityValue(LookCatalog.look(id: renderedID ?? "").map { LookCatalog.displayName(of: $0) } ?? "")
                        .contentTransition(.opacity)
                } else if failed {
                    VStack(spacing: 14) {
                        Text(copy.previewFailed)
                            .accessibilityIdentifier("photo.previewError")
                        Button(copy.retry) { retry += 1 }
                            .accessibilityIdentifier("photo.retryPreview")
                    }
                } else {
                    ProgressView(copy.loadingPhoto).tint(.white)
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    tab(copy.looksTab, frames: false)
                    tab(copy.framesTab, frames: true).accessibilityHint(copy.frameAccessibility)
                }
                .padding(4)
                .background(CameraTokens.surface, in: Capsule())
                .disabled(saving || isDiscarding)
                .opacity(controlsVisible ? 1 : 0)
                tiles.disabled(saving || isDiscarding)
                    .opacity(controlsVisible ? 1 : 0)
                if let errorMessage = saveError ?? errorMessage {
                    Text(errorMessage).font(.caption).multilineTextAlignment(.center)
                        .accessibilityIdentifier(saveError == nil ? "photo.discardError" : "photo.saveError")
                }
                HStack(spacing: 4) {
                    Button(action: { saveError = nil; discard() }) {
                        Label(isDiscarding ? copy.discarding : copy.discard, systemImage: "trash")
                            .frame(width: 44, height: 44)
                    }
                    .disabled(isDiscarding || saving)
                    .foregroundStyle(CameraTokens.secondary)
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("photo.discard")
                    Spacer(minLength: 0)
                    Button { history.undo() } label: {
                        Label(copy.undo, systemImage: "arrow.uturn.backward")
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(HistoryButtonStyle())
                    .disabled(!history.canUndo || saving || isDiscarding)
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("editor.undo")
                    Button { history.redo() } label: {
                        Label(copy.redo, systemImage: "arrow.uturn.forward")
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(HistoryButtonStyle())
                    .disabled(!history.canRedo || saving || isDiscarding)
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("editor.redo")
                    Spacer(minLength: 0)
                    Button(action: save) {
                        if saved {
                            Label(copy.photoSaved, systemImage: "checkmark")
                        } else if saving {
                            ProgressView().accessibilityLabel(copy.savingPhoto)
                        } else {
                            Text(saveError == nil ? copy.savePhoto : copy.retry)
                        }
                    }
                    .buttonStyle(PrimaryPillButton())
                    .accessibilityIdentifier("photo.save")
                    .disabled(saving || isDiscarding || image == nil || renderedID != selection || renderedFrame != frame || renderedCaptureID != capture.id)
                }
                .padding(.bottom, 20)
                .opacity(controlsVisible ? 1 : 0)
            }
            .onAppear {
                withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.45)) {
                    controlsVisible = true
                }
            }
            .padding(.horizontal, 20)
            .foregroundStyle(.white)
            .background(CameraTokens.background.ignoresSafeArea())
            .task(id: inBackground ? "background" : "\(capture.id)-\(selection)-\(frame.rawValue)-\(retry)") {
                if inBackground {
                    await loader.releaseCaches()
                    return
                }
                if image != nil, renderedID == selection, renderedFrame == frame, renderedCaptureID == capture.id { return }
                failed = false
                let requested = selection
                let requestedFrame = frame
                let requestURL = capture.originalURL
                let decoded = await loader.preview(capture, look: requested, frame: requestedFrame)
                guard !Task.isCancelled, selection == requested, frame == requestedFrame, capture.originalURL == requestURL else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    image = decoded
                    renderedCaptureID = capture.id
                    renderedFrame = requestedFrame
                    renderedID = requested
                    failed = decoded == nil
                }
            }
        }
    }
#endif
