#if canImport(SwiftUI)
import SwiftUI

public enum CameraTokens {
    public static let background = Color.black
    public static let surface = Color(red: 28/255, green: 28/255, blue: 30/255)
    public static let surfaceRaised = Color(red: 58/255, green: 58/255, blue: 60/255)
    public static let textPrimary = Color.white
    public static let secondary = Color(red: 142/255, green: 142/255, blue: 147/255)
    public static let accent = Color(red: 245/255, green: 217/255, blue: 10/255)
    public static let onAccent = Color(red: 26/255, green: 26/255, blue: 0)
    public static let success = Color(red: 52/255, green: 199/255, blue: 89/255)
    public static let viewfinderInset: CGFloat = 20
    public static let frameRadius: CGFloat = 8
    public static let frameStroke: CGFloat = 3
    public static let scanDiameter: CGFloat = 48
}

public struct PrimaryPillButton: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(CameraTokens.onAccent)
            .tint(CameraTokens.onAccent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(minWidth: 110, minHeight: 44)
            .background(CameraTokens.accent, in: shape)
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

public struct ThirdsGrid: View {
    public init() {}
    public var body: some View {
        Canvas { context, size in
            var path = Path()
            for fraction in [1.0/3, 2.0/3] {
                path.move(to: CGPoint(x: size.width * fraction, y: 0))
                path.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                path.move(to: CGPoint(x: 0, y: size.height * fraction))
                path.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
            }
            context.stroke(path, with: .color(.white.opacity(0.3)), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

/// Own scan mark: four detached corners around a central point, not the reference's sparkle.
public struct ScanMark: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = rect.width * 0.1, arm = rect.width * 0.25
        for (x, y, dx, dy) in [(inset,inset,1.0,1.0), (rect.width-inset,inset,-1.0,1.0),
                               (inset,rect.height-inset,1.0,-1.0), (rect.width-inset,rect.height-inset,-1.0,-1.0)] {
            path.move(to: CGPoint(x: x, y: y + arm * dy))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + arm * dx, y: y))
        }
        path.addEllipse(in: CGRect(x: rect.midX-1, y: rect.midY-1, width: 2, height: 2))
        return path
    }
}
#endif
