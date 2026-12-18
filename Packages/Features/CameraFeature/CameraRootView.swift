#if os(iOS)
    import DesignSystem
    import EditorFeature
    import SceneGuide
    import SwiftUI
    import UIKit

    public struct CameraRootView: View {
        @State private var model = CameraViewModel()
        @State private var retry = 0
        @ScaledMetric(relativeTo: .caption) private var hintSize = 13.0
        @Environment(\.scenePhase) private var scenePhase
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        public init() {}

        public var body: some View {
            Group {
                if let capture = model.photo.capture {
                    PhotoReviewView(
                        capture: capture, isDiscarding: model.photo.isDiscarding,
                        errorMessage: model.photo.errorMessage
                    ) {
                        Task { await model.photo.discard() }
                    }
                } else {
                    cameraBody
                }
            }
            .preferredColorScheme(.dark)
            .task(id: "\(scenePhase == .active)-\(retry)-\(model.photo.capture == nil)") {
                if scenePhase == .active, model.photo.capture == nil { await model.run() }
            }
            .onChange(of: scenePhase) { _, value in
                if value != .active { model.photo.cancelPending() }
            }
        }

        private var cameraBody: some View {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        HStack {
                            Text("3:4").font(.system(size: 15, weight: .semibold))
                            Spacer()
                            if model.isDemo {
                                Text("Simulator · Demo").font(.caption).foregroundStyle(
                                    CameraTokens.secondary)
                            }
                        }
                        .frame(height: 44).padding(.bottom, 8)
                        viewfinder
                            .aspectRatio(3.0 / 4, contentMode: .fit)
                        Text(hint)
                            .font(.system(size: hintSize)).foregroundStyle(
                                model.guide.viewState.hintColor
                            )
                            .multilineTextAlignment(.center).fixedSize(
                                horizontal: false, vertical: true
                            )
                            .padding(.top, 14)
                            .accessibilityIdentifier("guide.hint")
                        if let error = model.photo.errorMessage {
                            Text(error).font(.caption).foregroundStyle(.white)
                                .accessibilityIdentifier("camera.captureError")
                        }
                        if model.status == .running {
                            ZStack {
                                Button {
                                    Task { await model.takePhoto() }
                                } label: {
                                    ZStack {
                                        Circle().stroke(.white, lineWidth: 4).frame(
                                            width: 72, height: 72)
                                        Circle().fill(.white).frame(width: 60, height: 60)
                                            .scaleEffect(model.photo.isCapturing ? 0.9 : 1)
                                    }.frame(width: 80, height: 80)
                                }
                                .disabled(model.photo.isCapturing)
                                .accessibilityLabel("Foto aufnehmen")
                                .accessibilityIdentifier("camera.shutter")
                                HStack {
                                    Spacer()
                                    if model.isDemo {
                                        Button(action: model.scan) {
                                            ZStack {
                                                Circle().fill(CameraTokens.accent.opacity(0.2))
                                                if model.guide.viewState.button == .scan {
                                                    ScanMark().stroke(
                                                        CameraTokens.accent, lineWidth: 2
                                                    ).padding(14)
                                                } else {
                                                    Image(
                                                        systemName: model.guide.viewState.button
                                                            == .cancel ? "xmark" : "arrow.clockwise"
                                                    )
                                                    .font(.system(size: 20, weight: .medium))
                                                    .foregroundStyle(CameraTokens.accent)
                                                }
                                            }.frame(
                                                width: CameraTokens.scanDiameter,
                                                height: CameraTokens.scanDiameter)
                                        }
                                        .accessibilityLabel(
                                            model.guide.viewState.button == .cancel
                                                ? "Scan abbrechen" : "Szene scannen"
                                        )
                                        .accessibilityIdentifier("camera.scan")
                                        .disabled(model.photo.isCapturing)
                                    }
                                }
                            }.padding(.top, 20)
                        }
                    }
                    .frame(
                        maxWidth: min(
                            geometry.size.width - 40, max(240, (geometry.size.height - 170) * 0.75))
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
            if model.status == .running {
                return model.isDemo ? model.guide.viewState.germanHint : "Dein Motiv im Sucher."
            }
            return ""
        }

        private var viewfinder: some View {
            ZStack {
                CameraTokens.surface
                if let image = model.image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                        .accessibilityIdentifier("camera.preview")
                    ThirdsGrid()
                    if model.isDemo { GuideOverlay(state: model.guide.viewState) }
                    Color.black.opacity(model.shutterDimmed ? 0.7 : 0)
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 0.15),
                            value: model.shutterDimmed
                        )
                        .allowsHitTesting(false)
                }
                switch model.status {
                case .starting: ProgressView("Kamera wird gestartet…").tint(.white)
                case .denied:
                    VStack(spacing: 14) {
                        Text("Erlaube den Kamerazugriff, um dein Motiv im Sucher zu sehen.")
                        Button("Einstellungen öffnen") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }.tint(CameraTokens.accent)
                    }.padding().multilineTextAlignment(.center)
                case .failed:
                    VStack(spacing: 14) {
                        Text("Die Kamera konnte nicht gestartet werden.")
                        Button("Erneut versuchen") { retry += 1 }.tint(CameraTokens.accent)
                    }.padding().multilineTextAlignment(.center)
                case .running: EmptyView()
                }
            }
            .clipped()
        }
    }
#endif
