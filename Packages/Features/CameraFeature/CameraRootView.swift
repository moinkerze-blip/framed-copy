#if os(iOS)
    import AVFoundation
    import Photos
    import CameraKit
    import DesignSystem
    import EditorFeature
    import PhotoEditing
    import SceneGuide
    import SwiftUI
    import UIKit

    private struct PermissionRows: View {
        @Environment(\.scenePhase) private var phase
        let isDemo: Bool
        @State private var camera: AVAuthorizationStatus = .notDetermined
        @State private var photos: PHAuthorizationStatus = .notDetermined

        private var simulatedPhotos: Bool {
            #if targetEnvironment(simulator)
            SimulatorPhotoLibrary.current != nil
            #else
            false
            #endif
        }

        private var cameraKey: CameraTextKey {
            switch camera {
            case .authorized: .accessAllowed
            case .denied: .accessDenied
            case .restricted: .accessRestricted
            case .notDetermined: .accessPending
            @unknown default: .accessUnknown
            }
        }

        private var photosKey: CameraTextKey {
            switch photos {
            case .authorized: .accessAllowed
            case .denied: .accessDenied
            case .restricted, .limited: .accessRestricted
            case .notDetermined: .accessPending
            @unknown default: .accessUnknown
            }
        }

        var body: some View {
            Group {
                LabeledContent(GuideTexts.text(for: .cameraAccess), value: GuideTexts.text(for: isDemo ? .simulatedAccess : cameraKey))
                    .accessibilityValue(GuideTexts.text(for: isDemo ? .simulatedAccess : cameraKey))
                    .accessibilityIdentifier("settings.cameraAccess")
                LabeledContent(GuideTexts.text(for: .photoAddAccess), value: GuideTexts.text(for: simulatedPhotos ? .simulatedAccess : photosKey))
                    .accessibilityValue(GuideTexts.text(for: simulatedPhotos ? .simulatedAccess : photosKey))
                    .accessibilityIdentifier("settings.photoAddAccess")
            }
            .onChange(of: phase, initial: true) { _, newPhase in
                guard newPhase == .active else { return }
                if !isDemo { camera = AVCaptureDevice.authorizationStatus(for: .video) }
                if !simulatedPhotos { photos = PHPhotoLibrary.authorizationStatus(for: .addOnly) }
            }
        }
    }

    /// Countdown digit of the manual frame and the self-timer (DESIGN.md §3 `countdown`, §7 Countdown).
    private struct CountdownDigit: View {
        let value: Int
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var digitScale = 1.2
        @State private var opacity = 1.0

        var body: some View {
            Text(verbatim: String(value))
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(CameraTokens.textPrimary)
                .fixedSize()
                .scaleEffect(reduceMotion ? 1 : digitScale)
                .opacity(opacity)
                .task(id: value) {
                    digitScale = 1.2
                    opacity = 1
                    try? await Task.sleep(for: .milliseconds(16))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.984)) {
                        digitScale = 1
                        opacity = 0
                    }
                }
        }
    }

    private struct FocusLayer: View {
        let model: CameraViewModel
        @State private var tap: (id: UUID, location: CGPoint)?

        @GestureState private var drag: DragGesture.Value?
        @State private var adjustmentStart: ManualCrop?

        var body: some View {
            GeometryReader { proxy in
                Color.clear
                    .contentShape(Rectangle())
                    .onChange(of: drag != nil) { _, active in if active { tap = nil } }
                    .gesture(
                        DragGesture(minimumDistance: ManualCrop.dragThreshold)
                            .exclusively(before: SpatialTapGesture())
                            .updating($drag) { event, state, _ in
                                if case .first(let value) = event { state = value }
                            }
                            .onEnded { result in
                                if case .first(let value) = result,
                                   let crop = model.manualPreview(value.startLocation, value.location, proxy.size) {
                                    model.release(crop)
                                    return
                                }
                                guard case .second(let event) = result,
                                      let point = ViewfinderTap.normalized(event.location, in: proxy.size)
                                else { return }
                                tap = (UUID(), event.location)
                                Task { await model.focus(at: point) }
                            }
                    )
                    .allowsHitTesting(model.selection == nil)
                let preview = drag.flatMap { model.manualPreview($0.startLocation, $0.location, proxy.size) }
                Color.clear.allowsHitTesting(false)
                    .onChange(of: preview != nil) { _, active in model.isSizing = active }
                if let crop = model.selection ?? preview {
                    let rect = crop.rect
                    RoundedRectangle(cornerRadius: CameraTokens.frameRadius)
                        .strokeBorder(CameraTokens.accent, lineWidth: CameraTokens.frameStroke)
                        .frame(width: rect.width * proxy.size.width, height: rect.height * proxy.size.height)
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(CameraTokens.accent).frame(width: 12, height: 12)
                        }
                        .overlay(alignment: .trailing) {
                            if model.canAdjustSelection {
                                Circle().fill(CameraTokens.accent).frame(width: 12, height: 12)
                            }
                        }
                        .overlay(alignment: .bottom) {
                            if model.canAdjustSelection {
                                Circle().fill(CameraTokens.accent).frame(width: 12, height: 12)
                            }
                        }
                        .overlay {
                            if model.seconds > 0 { CountdownDigit(value: model.seconds) }
                        }
                        .position(x: rect.center.x * proxy.size.width, y: rect.center.y * proxy.size.height)
                        .allowsHitTesting(false)
                    if model.canAdjustSelection {
                        Color.clear.contentShape(Rectangle())
                            .highPriorityGesture(adjustmentGesture(size: proxy.size))
                    }

                } else if let tap {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(CameraTokens.accent, lineWidth: 2)
                        .frame(width: 60, height: 60)
                        .position(tap.location)
                        .allowsHitTesting(false)
                        .task(id: tap.id) {
                            try? await Task.sleep(for: .milliseconds(850))
                            if !Task.isCancelled, self.tap?.id == tap.id { self.tap = nil }
                        }
                }
            }
            .accessibilityHidden(true)
            .onChange(of: model.canAdjustSelection) { _, active in
                if !active { adjustmentStart = nil }
            }
        }

        private func adjustmentGesture(size: CGSize) -> some Gesture {
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    guard model.canAdjustSelection, let crop = adjustmentStart ?? model.selection,
                          size.width > 0, size.height > 0 else { return }
                    adjustmentStart = crop
                    let dx = value.translation.width / size.width
                    let dy = value.translation.height / size.height
                    let right = crop.rect.maxX * size.width
                    let bottom = crop.rect.maxY * size.height
                    let resizeX = abs(value.startLocation.x - right) <= 22
                    let resizeY = abs(value.startLocation.y - bottom) <= 22
                    if resizeX || resizeY {
                        model.adjustSelection(model.resizedSelection(crop, dx: resizeX ? dx : 0, dy: resizeY ? dy : 0))
                    } else {
                        model.adjustSelection(crop.moved(dx: dx, dy: dy))
                    }
                }
                .onEnded { _ in adjustmentStart = nil }
        }

    }

    private struct LevelIndicator: View {
        let roll: Double
        let aligned: Bool

        var body: some View {
            ZStack {
                HStack(spacing: 64) {
                    Capsule().frame(width: 18, height: 2)
                    Capsule().frame(width: 18, height: 2)
                }
                // GuideOverlay supplies the single fixed crosshair.
                Capsule().frame(width: 56, height: 2)
                    .rotationEffect(.degrees(-roll))
            }
            .foregroundStyle(aligned ? CameraTokens.success : CameraTokens.accent)
            .shadow(color: .black.opacity(0.6), radius: 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(GuideTexts.text(for: .levelAccessibility))
            .accessibilityValue(Text(roll, format: .number.precision(.fractionLength(1))) + Text("°"))
            .accessibilityIdentifier("camera.level")
        }
    }

    public struct CameraRootView: View {
        @State private var model = CameraViewModel()
        @State private var showsSettings = false
        @State private var retry = 0
        @State private var finderBounds = CGRect.zero
        @State private var lastThumbnail: (key: String, image: CGImage, look: String)?
        @ScaledMetric(relativeTo: .caption) private var hintSize = 13.0
        @Environment(\.scenePhase) private var scenePhase
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        public init() {}

        public var body: some View {
            Group {
                if let capture = model.photo.capture {
                    PhotoReviewView(
                        capture: capture, isDiscarding: model.photo.isDiscarding,
                        errorMessage: model.photo.errorMessage,
                        copy: .init(
                            reviewTitle: GuideTexts.text(for: .reviewTitle),
                            photoLabel: GuideTexts.text(for: .photoLabel),
                            previewFailed: GuideTexts.text(for: .previewFailed),
                            loadingPhoto: GuideTexts.text(for: .loadingPhoto),
                            discarding: GuideTexts.text(for: .discarding),
                            discard: GuideTexts.text(for: .discard),
                            savePhoto: GuideTexts.text(for: .savePhoto),
                            savingPhoto: GuideTexts.text(for: .savingPhoto),
                            photoSaved: GuideTexts.text(for: .photoSaved),
                            saveDenied: GuideTexts.text(for: .saveDenied),
                            saveFailed: GuideTexts.text(for: .saveFailed),
                            undo: GuideTexts.text(for: .undo),
                            redo: GuideTexts.text(for: .redo),
                            looksTab: GuideTexts.text(for: .looksTab),
                            framesTab: GuideTexts.text(for: .framesTab),
                            frameOriginal: GuideTexts.text(for: .frameOriginal),
                            frameWhite: GuideTexts.text(for: .frameWhite),
                            frameAccessibility: GuideTexts.text(for: .frameAccessibility),
                            retry: GuideTexts.text(for: .retry)),
                        finderBounds: finderBounds,
                        recommendedLookID: model.photo.isReopened ? nil : model.captureLookID,
                        initialState: model.photo.isReopened ? model.photo.lastState : nil,
                        keepsOriginal: true,
                        onSaved: { state in model.photo.finishSaving(capture, state: state) }
                    ) {
                        Task { await model.photo.discard() }
                    }
                    .id(capture.id)
                } else {
                    cameraBody
                }
            }
            .preferredColorScheme(.dark)
            .task(id: "\(scenePhase == .active)-\(model.position.rawValue)-\(retry)-\(model.photo.capture == nil)") {
                if scenePhase == .active, model.photo.capture == nil { await model.run() }
            }
            .task(id: lastPhotoKey) { [key = lastPhotoKey] in
                guard let last = model.photo.last, let state = model.photo.lastState else {
                    lastThumbnail = nil
                    return
                }
                let image = await lastPhotoThumbnail(last, state: state, size: 160)
                guard !Task.isCancelled, key == lastPhotoKey else { return }
                let look = LookCatalog.look(id: state.lookID) ?? Look.original
                lastThumbnail = image.map { (key: key, image: $0, look: LookCatalog.displayName(of: look)) }
            }
            .onChange(of: scenePhase) { _, value in
                if value != .active { model.suspend() }
            }
        }

        private var settingsSheet: some View {
            NavigationStack {
                List {
                    PermissionRows(isDemo: model.isDemo)
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link(GuideTexts.text(for: .openSettings), destination: url)
                            .accessibilityIdentifier("settings.permissions")
                    }
                    if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                        ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) {
                        LabeledContent(GuideTexts.text(for: .appVersion), value: version)
                            .accessibilityIdentifier("settings.version")
                    }
                }
                .scrollContentBackground(.hidden)
                .background(CameraTokens.background)
                .navigationTitle(GuideTexts.text(for: .settingsTitle))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(GuideTexts.text(for: .settingsDone)) { showsSettings = false }
                            .accessibilityIdentifier("settings.done")
                    }
                }
            }
            .preferredColorScheme(.dark)
            .tint(CameraTokens.accent)
        }

        private var cameraBody: some View {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        HStack {
                            Text("3:4").font(.system(size: 15, weight: .semibold))
                            Spacer()
                            if model.status == .running && model.flashModes.count > 1 {
                                flashMenu
                            }
                            if model.isDemo {
                                Text(GuideTexts.text(for: .demoBadge)).font(.caption).foregroundStyle(
                                    CameraTokens.secondary)
                            }
                            Button { showsSettings = true } label: {
                                Image(systemName: "ellipsis")
                                    .foregroundStyle(CameraTokens.textPrimary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel(GuideTexts.text(for: .settingsTitle))
                            .accessibilityIdentifier("camera.settings")
                            .disabled(!model.canToggleTimer || model.isSizing)
                            .sheet(isPresented: $showsSettings) { settingsSheet }
                        }
                        .frame(height: 44).padding(.bottom, 8)
                        viewfinder
                            .aspectRatio(3.0 / 4, contentMode: .fit)
                            .background {
                                GeometryReader { proxy in
                                    Color.clear.onChange(of: proxy.frame(in: .global), initial: true) { _, bounds in
                                        finderBounds = bounds
                                    }
                                }
                            }
                        Text(hint)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.2), value: hint)
                            .font(.system(size: hintSize)).foregroundStyle(
                                (model.isSizing || model.canAdjustSelection) ? CameraTokens.accent : model.guide.viewState.hintColor
                            )
                            .multilineTextAlignment(.center).fixedSize(
                                horizontal: false, vertical: true
                            )
                            .padding(.top, 14)
                            .accessibilityIdentifier("guide.hint")
                        if model.status == .running {
                            if let pending = model.proposal {
                                HStack(spacing: 12) {
                                    Button(GuideTexts.text(for: .rejectProposal)) {
                                        model.decide(pending.generation, accept: false)
                                    }.buttonStyle(.borderless).accessibilityIdentifier("proposal.reject")
                                    Button(GuideTexts.text(for: .rescanProposal)) {
                                        model.decide(pending.generation, accept: false, rescan: true)
                                    }.accessibilityIdentifier("proposal.rescan")
                                    Button(GuideTexts.text(for: .acceptProposal)) {
                                        model.decide(pending.generation, accept: true)
                                    }
                                    .foregroundStyle(CameraTokens.accent)
                                    .accessibilityIdentifier("proposal.accept")
                                }
                                .font(.subheadline.bold())
                                .foregroundStyle(CameraTokens.textPrimary)
                                .frame(minHeight: 44)
                            } else if model.canAdjustSelection {
                                HStack(spacing: 12) {
                                    Button(GuideTexts.text(for: .rejectProposal)) { model.clearSelection() }
                                        .buttonStyle(.borderless).accessibilityIdentifier("manual.reject")
                                    Button(GuideTexts.text(for: .acceptProposal)) { model.confirmSelection() }
                                        .foregroundStyle(CameraTokens.accent)
                                        .accessibilityIdentifier("manual.accept")
                                    // Frame size only for the demo UI test; VoiceOver users hear just „Annehmen“.
                                    .accessibilityValue(model.isDemo ? (model.selection.map {
                                        String(format: "%.2f × %.2f", $0.rect.width, $0.rect.height)
                                    } ?? "") : "")
                                }
                                .font(.subheadline.bold())
                                .frame(minHeight: 44)
                            } else {
                                timerButton.padding(.top, 8)
                            }
                        }
                        if let error = model.photo.errorMessage {
                            Text(error).font(.caption).foregroundStyle(.white)
                                .accessibilityIdentifier("camera.captureError")
                        }
                        if model.status == .running {
                            ZStack {
                                Button(action: model.shutterTapped) {
                                    ZStack {
                                        Circle().stroke(.white, lineWidth: 4).frame(
                                            width: 72, height: 72)
                                        Circle().fill(.white).frame(width: 60, height: 60)
                                            .scaleEffect(model.photo.isCapturing ? 0.9 : 1)
                                    }.frame(width: 80, height: 80)
                                }
                                .disabled(model.photo.isCapturing || model.selection != nil)
                                .accessibilityLabel(GuideTexts.text(
                                    for: model.timerSeconds > 0 ? .timerCancel : .shutterAction))
                                .accessibilityIdentifier("camera.shutter")
                                HStack {
                                    if let lastThumbnail, lastThumbnail.key == lastPhotoKey {
                                        Button(action: model.openLast) {
                                            Image(decorative: lastThumbnail.image, scale: 1).resizable().scaledToFill()
                                                .frame(width: CameraTokens.scanDiameter, height: CameraTokens.scanDiameter)
                                                .clipShape(RoundedRectangle(cornerRadius: CameraTokens.frameRadius))
                                                .frame(width: 56, height: 56)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(!model.canOpenLast)
                                        .accessibilityLabel(GuideTexts.text(for: .lastPhoto))
                                        .accessibilityValue(lastThumbnail.look)
                                        .accessibilityIdentifier("camera.lastPhoto")
                                    }
                                    Spacer()
                                    Button(action: model.scan) {
                                        ZStack {
                                            Circle().fill(
                                                model.selection != nil || model.guide.viewState.button == .cancel
                                                    ? CameraTokens.surfaceRaised : CameraTokens.accent.opacity(0.2)
                                            )
                                            if model.selection == nil && model.guide.viewState.button == .scan {
                                                ScanMark().stroke(
                                                    CameraTokens.accent, lineWidth: 2
                                                ).padding(14)
                                                .transition(.opacity)
                                            } else {
                                                Image(
                                                    systemName: (model.selection != nil || model.guide.viewState.button == .cancel) ? "xmark" : "arrow.clockwise"
                                                )
                                                .font(.system(size: 20, weight: .medium))
                                                .foregroundStyle(CameraTokens.accent)
                                                .transition(.opacity)
                                            }
                                        }
                                        .animation(.easeInOut(duration: 0.2), value: model.guide.viewState.button)
                                        .animation(.easeInOut(duration: 0.2), value: model.selection != nil)
                                        .frame(
                                            width: CameraTokens.scanDiameter,
                                            height: CameraTokens.scanDiameter)
                                    }
                                    .accessibilityLabel(
                                        (model.selection != nil || model.guide.viewState.button == .cancel)
                                            ? GuideTexts.text(for: .cancelAction) : GuideTexts.text(for: .scanAction)
                                    )
                                    .accessibilityIdentifier("camera.scan")
                                    .disabled(model.photo.isCapturing)
                                }
                            }.padding(.top, 20)
                        }
                    }
                    .frame(
                        maxWidth: min(
                            // Reserve space for the top bar, hint, timer and shutter on small screens.
                            geometry.size.width - 40, max(240, (geometry.size.height - 260) * 0.75))
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 20)
                }
            }
            .background(CameraTokens.background.ignoresSafeArea()).foregroundStyle(.white)
            .preferredColorScheme(.dark)
            .accessibilityIdentifier("camera.root")
        }

        private var hint: String {
            if model.isSizing { return GuideTexts.manualSizing }
            if model.canAdjustSelection { return GuideTexts.manualAdjusting }
            if model.selection != nil { return "" }
            if model.status == .running {
                return model.proposal?.suggestion.subject ?? model.guide.viewState.germanHint
            }
            return ""
        }

        private func flashName(_ mode: FlashMode) -> String {
            switch mode {
            case .off: GuideTexts.text(for: .flashOff)
            case .on: GuideTexts.text(for: .flashOn)
            case .auto: GuideTexts.text(for: .flashAuto)
            }
        }

        private var flashMenu: some View {
            Menu {
                Picker(GuideTexts.text(for: .flashTitle), selection: $model.flash) {
                    ForEach(model.flashModes, id: \.self) { mode in
                        Text(flashName(mode)).tag(mode)
                    }
                }
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: model.flash == .off ? "bolt.slash" : "bolt.fill")
                    if model.flash == .auto { Text("A").font(.caption.bold()) }
                }
                    .foregroundStyle(model.flash == .off ? Color.white : CameraTokens.accent)
                    .frame(width: 44, height: 44)
            }
            .disabled(model.shutterDimmed)
            .accessibilityIdentifier("camera.flash")
            .accessibilityLabel(GuideTexts.text(for: .flashTitle))
            .accessibilityValue(flashName(model.flash))
        }

        private var lastPhotoKey: String {
            guard let last = model.photo.last, let state = model.photo.lastState else { return "none" }
            return "\(last.id)-\(state.lookID)-\(state.frame.rawValue)"
        }

        private var timerButton: some View {
            Button(action: model.toggleTimer) {
                HStack(spacing: 4) {
                    Image(systemName: "timer").font(.system(size: 18, weight: .medium))
                    if model.timerOn {
                        Text(GuideTexts.text(for: .timerOn)).font(.system(size: 13, weight: .semibold))
                    }
                }
                .foregroundStyle(model.timerOn ? CameraTokens.accent : CameraTokens.textPrimary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!model.canToggleTimer)
            .accessibilityIdentifier("camera.timer")
            .accessibilityLabel(GuideTexts.text(for: .timerTitle))
            .accessibilityValue(GuideTexts.text(for: model.timerOn ? .timerOn : .timerOff))
        }

        private var zoomBar: some View {
            HStack(spacing: 0) {
                ForEach(model.zoomSteps) { step in
                    if step.showsSeparateReading {
                        Text(step.value.formatted(.number.precision(.fractionLength(0...1))) + "×")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(CameraTokens.accent)
                            .accessibilityIdentifier("camera.zoom.current")
                    }
                    let highlighted = step.selected && !step.showsSeparateReading
                    Button { model.selectZoom(step.id) } label: {
                        Text((step.showsSeparateReading ? step.id : step.value).formatted(.number.precision(.fractionLength(0...1))) + "×")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(highlighted ? CameraTokens.accent : CameraTokens.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(highlighted ? CameraTokens.surfaceRaised : Color.clear, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canSelectZoom)
                    .accessibilityIdentifier("camera.zoom.\(step.id)")
                    .accessibilityAddTraits(highlighted ? .isSelected : [])
                }
                if !model.isDemo {
                    if !model.zoomSteps.isEmpty {
                        Rectangle().fill(CameraTokens.secondary).frame(width: 1, height: 20)
                    }
                    Button(action: model.switchCamera) {
                        Image(systemName: "camera.rotate")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(CameraTokens.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(CameraTokens.surfaceRaised, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(GuideTexts.text(for: .switchCamera))
                    .accessibilityIdentifier("camera.switch")
                    .disabled(!model.canSwitchCamera)
                }
            }
            .background(CameraTokens.surface.opacity(0.7), in: Capsule())
        }

        private var showsLevel: Bool {
            switch model.guide.phase {
            case .idle, .guiding, .ready: true
            default: false
            }
        }

        private var viewfinder: some View {
            ZStack {
                CameraTokens.surface
                if let image = model.image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                        .accessibilityIdentifier("camera.preview")
                    ThirdsGrid()
                    if showsLevel, let level = model.level {
                        LevelIndicator(roll: level.rollDegrees, aligned: level.isLevel)
                            .allowsHitTesting(false)
                    }
                    if let pending = model.proposal {
                        GeometryReader { proxy in
                            let rect = pending.suggestion.rect
                            RoundedRectangle(cornerRadius: CameraTokens.frameRadius)
                                .strokeBorder(CameraTokens.accent, lineWidth: 2)
                                .frame(width: rect.width * proxy.size.width, height: rect.height * proxy.size.height)
                                .position(x: rect.center.x * proxy.size.width, y: rect.center.y * proxy.size.height)
                        }
                        .allowsHitTesting(false)
                    } else {
                        GuideOverlay(state: model.guide.viewState, levelAligned: model.level?.isLevel)
                    }
                    Color.black.opacity(model.shutterDimmed ? 0.7 : 0)
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 0.15),
                            value: model.shutterDimmed
                        )
                        .allowsHitTesting(false)
                }
                switch model.status {
                case .starting: ProgressView(GuideTexts.text(for: .starting)).tint(.white)
                case .denied:
                    VStack(spacing: 14) {
                        Text(GuideTexts.text(for: .permissionExplanation))
                        Button(GuideTexts.text(for: .openSettings)) {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }.tint(CameraTokens.accent)
                    }.padding().multilineTextAlignment(.center)
                case .failed:
                    VStack(spacing: 14) {
                        Text(GuideTexts.text(for: .failed))
                        Button(GuideTexts.text(for: .retry)) { model.prepareRetry(); retry += 1 }.tint(CameraTokens.accent)
                    }.padding().multilineTextAlignment(.center)
                case .running: EmptyView()
                }
            }
            .clipped()
            .overlay {
                if model.canFocus { FocusLayer(model: model).clipped().onDisappear { model.clearSelection() } }
            }
            .overlay {
                if model.timerSeconds > 0 {
                    // The digit fades out each second; the stable container keeps it findable for VoiceOver.
                    Color.clear.frame(width: 60, height: 60)
                        .overlay { CountdownDigit(value: model.timerSeconds) }
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(String(model.timerSeconds))
                        .accessibilityIdentifier("camera.timer.countdown")
                }
            }
            .overlay(alignment: .bottom) {
                if model.status == .running,
                   CameraSwitch.showsBar(demo: model.isDemo, hasZoom: !model.zoomSteps.isEmpty) {
                    zoomBar.padding(.bottom, 12)
                }
            }
        }
    }
#endif
