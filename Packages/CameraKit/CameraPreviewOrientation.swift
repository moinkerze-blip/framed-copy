/// The video connection has mirroring disabled. Portrait buffers need only
/// a horizontal flip for selfies. Sensor buffers also need a quarter turn.
enum CameraPreviewOrientation {
    static func resolve(front: Bool, upright: Bool) -> ImageOrientation {
        if upright { return front ? .upMirrored : .up }
        return front ? .leftMirrored : .right
    }
}
