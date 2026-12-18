#if os(iOS)
import DesignSystem
import SceneGuide
import SwiftUI
import UIKit

public struct CameraRootView: View {
    @State private var model = CameraViewModel()
    @State private var retry = 0
    @ScaledMetric(relativeTo: .caption) private var hintSize = 13.0
    @Environment(\.scenePhase) private var scenePhase
    public init() {}

    public var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Text("3:4").font(.system(size: 15, weight: .semibold))
                        Spacer()
                        if model.isDemo { Text(GuideTexts.text(for: .demoBadge)).font(.caption).foregroundStyle(CameraTokens.secondary) }
                    }
                    .frame(height: 44).padding(.bottom, 8)
                    viewfinder
                        .aspectRatio(3.0/4, contentMode: .fit)
                    Text(hint)
                        .font(.system(size: hintSize)).foregroundStyle(model.guide.viewState.hintColor)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                        .accessibilityIdentifier("guide.hint")
                    if model.isDemo, model.status == .running {
                        HStack {
                            Spacer()
                            Button(action: model.scan) {
                                ZStack {
                                    Circle().fill(CameraTokens.accent.opacity(0.2))
                                    if model.guide.viewState.button == .scan {
                                        ScanMark().stroke(CameraTokens.accent, lineWidth: 2).padding(14)
                                    } else {
                                        Image(systemName: model.guide.viewState.button == .cancel ? "xmark" : "arrow.clockwise")
                                            .font(.system(size: 20, weight: .medium)).foregroundStyle(CameraTokens.accent)
                                    }
                                }.frame(width: CameraTokens.scanDiameter, height: CameraTokens.scanDiameter)
                            }
                            .accessibilityLabel(model.guide.viewState.button == .cancel ? GuideTexts.text(for: .cancelAction) : GuideTexts.text(for: .scanAction))
                            .accessibilityIdentifier("camera.scan")
                        }.padding(.top, 20)
                    }
                }
                .frame(maxWidth: min(geometry.size.width-40, max(240, (geometry.size.height-170)*0.75)))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 20)
            }
        }
        .background(CameraTokens.background.ignoresSafeArea()).foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("camera.root")
        .task(id: "\(scenePhase == .active)-\(retry)") {
            if scenePhase == .active { await model.run() }
        }
    }

    private var hint: String {
        if model.status == .running {
            return model.isDemo ? model.guide.viewState.germanHint : GuideTexts.text(for: .liveHint)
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
            }
            switch model.status {
            case .starting: ProgressView(GuideTexts.text(for: .starting)).tint(.white)
            case .denied:
                VStack(spacing: 14) {
                    Text(GuideTexts.text(for: .permissionExplanation))
                    Button(GuideTexts.text(for: .openSettings)) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }.tint(CameraTokens.accent)
                }.padding().multilineTextAlignment(.center)
            case .failed:
                VStack(spacing: 14) {
                    Text(GuideTexts.text(for: .failed))
                    Button(GuideTexts.text(for: .retry)) { retry += 1 }.tint(CameraTokens.accent)
                }.padding().multilineTextAlignment(.center)
            case .running: EmptyView()
            }
        }
        .clipped()
    }
}
#endif
