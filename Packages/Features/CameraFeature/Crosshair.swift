import SceneGuide

extension GuideViewState {
    /// Match the meter's snap threshold in idle. A missing motion sample
    /// must not appear aligned just because the guide defaults to zero roll.
    func crosshairAligned(level: Bool?) -> Bool {
        showsReadyPill || (hintKey == .idle && level == true)
    }
}
