struct PreviewFailures {
    // About one second at 30 rendered frames per second.
    static let limit = 30
    private var count = 0

    mutating func reset() {
        count = 0
    }

    mutating func shouldStopAfterFailure(capturing: Bool) -> Bool {
        // Preview teardown cancels pending photos. Give the preview a fresh
        // recovery window after a capture, including flash and zoom setup.
        if capturing {
            reset()
            return false
        }
        count += 1
        return count >= Self.limit
    }
}
