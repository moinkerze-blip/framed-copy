enum SelfTimer {
    /// Only delay offered (DECISIONS.md 2026-12-20).
    static let delay = 3

    /// Values shown after each elapsed second; 0 hides the digit and takes the photo.
    static func remaining(after delay: Int) -> [Int] {
        delay > 0 ? Array((0..<delay).reversed()) : []
    }
}
