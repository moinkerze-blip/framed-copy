import Foundation

/// Lichtart einer Szene. Bestimmt Lichttext, Motivzusatz und empfohlenen Look.
public enum LightKind: String, Sendable, Equatable, CaseIterable {
    /// Warmes Licht, z. B. Abend- oder Morgensonne.
    case golden
    /// Helles Motiv vor dunklerem Rand oder umgekehrt heller Rand um dunkle Mitte.
    case backlit
    /// Kühles, gleichmäßiges Licht (Schatten, Bewölkung).
    case soft
    /// Sehr hell.
    case bright
    /// Wenig Licht.
    case low
    /// Nichts davon trifft deutlich zu.
    case neutral

    /// Schlüssel des Lichttextes bei „bereit“ (Texte in SCREENS.md).
    public var hintKey: String { "guide.light.\(rawValue)" }

    /// Empfohlener Look (PRD F19), freigegeben am 2026-12-17 (DECISIONS.md).
    /// Die IDs entsprechen `LookCatalog` in PhotoEditing.
    public var recommendedLookID: String {
        switch self {
        case .golden: "sommer"
        case .bright, .neutral: "frisch"
        case .soft: "matt"
        case .low: "kuehl"
        case .backlit: "analog"
        }
    }

    /// Tabelle aller Empfehlungen, Standard für `RuleBasedSceneAnalyzer`.
    public static let recommendedLooks: [LightKind: String] = Dictionary(
        uniqueKeysWithValues: allCases.map { ($0, $0.recommendedLookID) })
}

/// Schwellen der Lichtregeln. Startwerte, Feinabstimmung auf echten Bildern.
public struct LightClassifierConfiguration: Sendable, Equatable {
    public var lowLuminance: Double = 0.18
    public var brightLuminance: Double = 0.72
    /// Rand mindestens so viel heller als die Mitte → Gegenlicht.
    public var backlightDifference: Double = 0.2
    public var warmThreshold: Double = 0.15
    public var coolThreshold: Double = -0.08

    public init() {}
}

/// Ordnet eine Messung einer Lichtart zu. Reihenfolge: wenig Licht, Gegenlicht, warm,
/// sehr hell, kühl, sonst neutral. Gegenlicht und warm gelten nur unterhalb der Grenze
/// für sehr hell: Eine dunkle Jacke vor Schnee hat ebenfalls einen hellen Rand, ist aber
/// kein Gegenlicht (DECISIONS.md 2026-12-20).
public struct LightClassifier: Sendable {
    public var configuration: LightClassifierConfiguration

    public init(configuration: LightClassifierConfiguration = LightClassifierConfiguration()) {
        self.configuration = configuration
    }

    public func classify(_ light: LightMeasurement) -> LightKind {
        let c = configuration
        if light.meanLuminance < c.lowLuminance { return .low }
        if light.meanLuminance < c.brightLuminance,
           light.borderLuminance - light.centerLuminance >= c.backlightDifference {
            return .backlit
        }
        if light.warmth >= c.warmThreshold, light.meanLuminance < c.brightLuminance {
            return .golden
        }
        if light.meanLuminance >= c.brightLuminance { return .bright }
        if light.warmth <= c.coolThreshold { return .soft }
        return .neutral
    }
}
