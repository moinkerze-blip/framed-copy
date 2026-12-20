import CameraKit

enum CameraSwitch {
    static func other(_ position: CameraPosition) -> CameraPosition {
        position == .back ? .front : .back
    }

    static func allowed(live: Bool, takingPhoto: Bool, framing: Bool) -> Bool {
        live && !takingPhoto && !framing
    }
}
