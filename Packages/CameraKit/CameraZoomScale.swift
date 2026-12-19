import Foundation

/// AVFoundation uses the widest lens as its reference. The UI uses the wide lens.
struct CameraZoomScale {
    let wide: Double
    let native: ClosedRange<Double>
    let steps: [Double]

    init(minimum: Double, maximum: Double, switches: [Double], ultraWide: Bool) {
        let valid = switches.filter { $0.isFinite && $0 > 0 }.sorted()
        let reference = ultraWide ? (valid.first ?? 1) : 1
        wide = reference
        native = minimum...maximum
        let candidates = [1.0, reference] + valid
        steps = Set(candidates.filter { (minimum...maximum).contains($0) }
            .map { $0 / reference }.filter { ultraWide || $0 >= 1 }).sorted()
    }

    var range: ClosedRange<Double> { (native.lowerBound / wide)...(native.upperBound / wide) }

    func target(_ displayed: Double) -> Double? {
        guard displayed.isFinite, displayed > 0 else { return nil }
        return min(native.upperBound, max(native.lowerBound, displayed * wide))
    }
}
