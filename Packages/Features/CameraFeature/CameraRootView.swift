#if os(iOS)
import SwiftUI

public struct CameraRootView: View {
    public init() {}

    public var body: some View {
        Color.black
            .ignoresSafeArea()
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("camera.root")
    }
}
#endif
