import CameraKit

enum CameraSwitch {
    // Live cameras always need a way back, even without selectable zoom steps.
    static func showsBar(demo: Bool, hasZoom: Bool) -> Bool {
        !demo || hasZoom
    }

    static func other(_ position: CameraPosition) -> CameraPosition {
        position == .back ? .front : .back
    }

    static func allowed(live: Bool, takingPhoto: Bool, framing: Bool) -> Bool {
        live && !takingPhoto && !framing
    }
}
