#if os(iOS)
import CameraKit
import DesignSystem
import SceneGuide
import SwiftUI

struct GuideOverlay: View {
    let state: GuideViewState
    @ScaledMetric(relativeTo: .caption) private var labelSize = 13.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                if let rect = state.frameRect {
                    Path { path in
                        path.move(to: CGPoint(x: size.width/2, y: size.height/2))
                        path.addLine(to: CGPoint(x: rect.center.x * size.width, y: rect.center.y * size.height))
                    }
                    .stroke(CameraTokens.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    RoundedRectangle(cornerRadius: CameraTokens.frameRadius)
                        .stroke(CameraTokens.accent, lineWidth: CameraTokens.frameStroke)
                        .frame(width: rect.width * size.width, height: rect.height * size.height)
                        .position(x: rect.center.x * size.width, y: rect.center.y * size.height)
                        .accessibilityIdentifier("guide.target")
                    Text([state.direction?.arrow, state.subject].compactMap { $0 }.joined(separator: " "))
                        .font(.system(size: labelSize, weight: .medium)).foregroundStyle(CameraTokens.accent)
                        .padding(4).background(.black.opacity(0.7))
                        .position(x: min(max(rect.center.x * size.width, 90), size.width-90),
                                  y: min(rect.maxY * size.height + 16, size.height-24))
                }
                if state.showsReadyPill {
                    Text("\(state.subject ?? "Motiv") · Bereit")
                        .font(.system(size: labelSize, weight: .medium))
                        .foregroundStyle(CameraTokens.success)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(CameraTokens.surface.opacity(0.7), in: Capsule())
                        .padding(.top, 14)
                        .accessibilityIdentifier("guide.ready")
                }
                // Demo has a level camera by construction. Real motion is added in B3.
                Path { path in
                    let x = size.width/2, y = size.height/2
                    path.move(to: CGPoint(x: x-8, y: y)); path.addLine(to: CGPoint(x: x+8, y: y))
                    path.move(to: CGPoint(x: x, y: y-8)); path.addLine(to: CGPoint(x: x, y: y+8))
                }
                .stroke(state.showsReadyPill ? CameraTokens.success : CameraTokens.accent, lineWidth: 2)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 1), value: state.frameRect)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: state.showsReadyPill)
        }
        .clipped().allowsHitTesting(false)
    }
}

extension GuideDirection {
    var arrow: String {
        switch self {
        case .up: "↑"
        case .down: "↓"
        case .left: "←"
        case .right: "→"
        case .upLeft: "↖"
        case .upRight: "↗"
        case .downLeft: "↙"
        case .downRight: "↘"
        }
    }
    var german: String {
        switch self {
        case .up: "oben"
        case .down: "unten"
        case .left: "links"
        case .right: "rechts"
        case .upLeft: "links & oben"
        case .upRight: "rechts & oben"
        case .downLeft: "links & unten"
        case .downRight: "rechts & unten"
        }
    }
}

extension GuideViewState {
    var germanHint: String {
        switch hintKey {
        case .idle: "Starte die Bildführung mit dem Scan-Knopf."
        case .scanning: "Suche dein Motiv…"
        case .move: "Schwenke nach \(direction?.german ?? "rechts")"
        case .framing: "Zentriert – rahme ein…"
        case .lost: "Motiv verloren. Richte die Kamera wieder darauf."
        case .failedAnalysis, .failedLost: "Kein Motiv gefunden. Versuch es noch mal."
        case .ready: "Motiv im Ziel. Bleib so."
        }
    }
    var hintColor: Color {
        switch tone {
        case .neutral: CameraTokens.secondary
        case .guiding: CameraTokens.accent
        case .success: CameraTokens.success
        }
    }
}
#endif
