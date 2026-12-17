import Foundation

/// Ergebnis der Wasserwaage für ein Messwert-Paar.
public struct LevelReading: Sendable, Equatable {
    /// Geglättete Neigung um die Blickachse, Grad, positiv = im Uhrzeigersinn.
    public var rollDegrees: Double
    /// Grün (≤ Schwelle) oder gelb.
    public var isLevel: Bool
    /// `true` genau in dem Moment, in dem die Waage gerade wird (einmal Haptik).
    public var didSnapToLevel: Bool
}

/// Wasserwaage (B3): Neigung aus der Schwerkraft, Tiefpass, Schwelle und einmalige Haptik.
///
/// Geglättet werden die Komponenten der Schwerkraft, nicht der Winkel. So gibt es keinen
/// Sprung beim Übergang von +180° nach −180°.
public struct LevelMeter: Sendable, Equatable {
    /// Grün bis einschließlich dieser Neigung (DESIGN.md: gelb > 1,5°, grün ≤ 1,5°).
    public var levelTolerance: Double
    /// Erst wenn die Neigung darüber war, kann die Haptik erneut auslösen. Verhindert Dauersummen
    /// bei Werten um 1,5°. Gleicher Wert wie das Verlassen von „bereit“ (A2).
    public var rearmTolerance: Double
    /// Gewicht eines neuen Messwertes im Tiefpass (0…1).
    public var smoothing: Double
    /// Liegt das Handy flach, ist die Neigung um die Blickachse nicht bestimmbar.
    public var minimumInPlaneGravity: Double

    private var filteredX: Double?
    private var filteredY: Double?
    private var hapticArmed = true
    public private(set) var last: LevelReading?

    public init(
        levelTolerance: Double = 1.5, rearmTolerance: Double = 3, smoothing: Double = 0.2,
        minimumInPlaneGravity: Double = 0.2
    ) {
        self.levelTolerance = levelTolerance
        self.rearmTolerance = rearmTolerance
        self.smoothing = smoothing
        self.minimumInPlaneGravity = minimumInPlaneGravity
    }

    /// Neigung aus der Schwerkraft im Gerätesystem (Core Motion `gravity`, Hochformat).
    /// Aufrecht: (0, −1) → 0°. Oberkante nach rechts gekippt: x > 0 → positiv.
    public static func rollDegrees(gravityX x: Double, gravityY y: Double) -> Double {
        atan2(x, -y) * 180 / .pi
    }

    /// Nimmt eine Neigung auf, z. B. aus `MotionProviding.makeRollStream()`.
    public mutating func update(rollDegrees: Double) -> LevelReading? {
        let radians = rollDegrees * .pi / 180
        return update(gravityX: sin(radians), gravityY: -cos(radians))
    }

    /// Nimmt einen Messwert auf. `nil`, solange das Handy flach liegt und noch nichts bekannt ist.
    public mutating func update(gravityX x: Double, gravityY y: Double) -> LevelReading? {
        guard hypot(x, y) >= minimumInPlaneGravity else { return last }
        let a = smoothing
        let fx = filteredX.map { $0 + a * (x - $0) } ?? x
        let fy = filteredY.map { $0 + a * (y - $0) } ?? y
        filteredX = fx
        filteredY = fy

        let roll = Self.rollDegrees(gravityX: fx, gravityY: fy)
        let isLevel = abs(roll) <= levelTolerance
        var snapped = false
        if isLevel, hapticArmed, last?.isLevel == false {
            snapped = true
            hapticArmed = false
        }
        if abs(roll) > rearmTolerance { hapticArmed = true }
        let reading = LevelReading(rollDegrees: roll, isLevel: isLevel, didSnapToLevel: snapped)
        last = reading
        return reading
    }
}
