#if os(iOS)
import CameraKit
import DesignSystem
import SceneGuide
import SwiftUI

struct GuideOverlay: View {
    let state: GuideViewState
    let levelAligned: Bool?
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
                    let trailing = GuideLabelLayout.trailingEdge(
                        target: rect.maxX * size.width, width: size.width)
                    let captionHeight = min(CGFloat(labelSize) * 1.4 + 8, 48)
                    Text([state.direction?.arrow, state.subject].compactMap { $0 }.joined(separator: " "))
                        .contentTransition(reduceMotion ? .identity : .opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: state.direction?.arrow)
                        .font(.system(size: labelSize, weight: .medium)).foregroundStyle(CameraTokens.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxHeight: captionHeight - 8)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(4).background(.black.opacity(0.7))
                        .frame(width: trailing, alignment: .trailing)
                        .position(x: trailing / 2,
                                  y: GuideLabelLayout.centerY(
                                    top: rect.minY * size.height, bottom: rect.maxY * size.height,
                                    height: size.height, labelHeight: captionHeight, ready: state.showsReadyPill))
                }
                if state.showsReadyPill {
                    Text(GuideTexts.readyPill(subject: state.subject))
                        .font(.system(size: labelSize, weight: .medium))
                        .foregroundStyle(CameraTokens.success)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(CameraTokens.surface.opacity(0.7), in: Capsule())
                        .padding(.top, 14)
                        .accessibilityIdentifier("guide.ready")
                }
                // The level indicator rotates independently behind this fixed crosshair.
                Path { path in
                    let x = size.width/2, y = size.height/2
                    path.move(to: CGPoint(x: x-8, y: y)); path.addLine(to: CGPoint(x: x+8, y: y))
                    path.move(to: CGPoint(x: x, y: y-8)); path.addLine(to: CGPoint(x: x, y: y+8))
                }
                .stroke(
                    state.crosshairAligned(level: levelAligned) ? CameraTokens.success : CameraTokens.accent,
                    lineWidth: 2
                )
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
}

extension GuideViewState {
    var germanHint: String { GuideTexts.text(for: textKey) }
    var hintColor: Color {
        switch tone {
        case .neutral: CameraTokens.secondary
        case .guiding: CameraTokens.accent
        case .success: CameraTokens.success
        }
    }
}
#endif
