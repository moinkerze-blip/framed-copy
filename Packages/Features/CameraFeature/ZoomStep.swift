import Foundation

struct ZoomStep: Identifiable, Equatable {
    let id: Double
    let value: Double
    let selected: Bool

    // Keep the wide-lens shortcut visible when the current reading rounds away from 1×.
    var showsSeparateReading: Bool {
        selected && id == 1 && (value * 10).rounded(.toNearestOrEven) != 10
    }

    static func display(_ factors: [Double], current: Double) -> [ZoomStep] {
        let valid = Set(factors.filter { $0.isFinite && $0 > 0 }).sorted()
        guard current.isFinite, current > 0,
              let nearest = valid.min(by: { abs($0 - current) < abs($1 - current) }) else { return [] }
        return valid.map {
            ZoomStep(id: $0, value: $0 == nearest ? current : $0, selected: $0 == nearest)
        }
    }
}
