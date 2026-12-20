import Foundation

struct PreviewOrigin {
    let scale: CGFloat
    let dx: CGFloat
    let dy: CGFloat

    init(source: CGRect, destination: CGRect, reduceMotion: Bool) {
        guard !reduceMotion, !source.isEmpty, !destination.isEmpty,
              !source.isInfinite, !destination.isInfinite else {
            scale = 1
            dx = 0
            dy = 0
            return
        }
        scale = min(source.width / destination.width, source.height / destination.height)
        dx = source.midX - destination.midX
        dy = source.midY - destination.midY
    }
}
