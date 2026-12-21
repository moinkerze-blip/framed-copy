import Foundation

/// Bildet den Motivnamen (2–4 Wörter, Kleinbuchstaben) aus Klassifikations-Etiketten und Licht.
///
/// Aufbau: Hauptwort + Lichtzusatz, z. B. „palmen im goldenen licht“. Der Zusatz steht als
/// Präpositionalgruppe hinter dem Hauptwort, damit keine Beugung nach Geschlecht nötig ist.
public struct SubjectNamer: Sendable {
    /// Etiketten der Vision-Klassifikation → deutsches Hauptwort.
    /// Spezifische Etiketten haben Vorrang vor allgemeinen (siehe `genericIdentifiers`).
    public static let nouns: [String: String] = [
        // Natur und Landschaft
        "sunset_sunrise": "sonnenuntergang", "sky": "himmel", "cloudy": "wolken",
        "beach": "strand", "ocean": "meer", "sea": "meer", "lake": "see", "river": "fluss",
        "waterfall": "wasserfall", "water_body": "wasser", "mountain": "berge",
        "hill": "hügel", "forest": "wald", "tree": "baum", "palm_tree": "palmen",
        "flower": "blüte", "plant": "pflanze", "grass": "wiese", "field": "feld",
        "snow": "schnee", "desert": "wüste", "rocks": "felsen", "moon": "mond",
        "night_sky": "nachthimmel", "rainbow": "regenbogen",
        // Winter (Gerätetest 2026-12-21: Weihnachtsbaum hieß „pflanze“)
        "christmas_tree": "weihnachtsbaum", "conifer": "tanne", "snowman": "schneemann",
        "ski": "ski", "skiing": "ski", "snowboard": "snowboard", "snowboarding": "snowboard",
        "sled": "schlitten",
        // Stadt und Bauwerke
        "cityscape": "stadtbild", "skyscraper": "hochhaus", "building": "gebäude",
        "bridge": "brücke", "street": "straße", "road": "straße", "house": "haus",
        "roof": "dächer", "tower": "turm", "church": "kirche", "castle": "burg",
        "window": "fenster", "door": "tür", "stairs": "treppe",
        "doorway": "türöffnung", "front_door": "haustür", "gate": "tor",
        // Menschen und Tiere
        "people": "menschen", "adult": "person", "child": "kind", "baby": "baby",
        "portrait": "porträt", "animal": "tier", "dog": "hund", "cat": "katze",
        "bird": "vogel", "horse": "pferd",
        // Dinge
        "food": "essen", "coffee": "kaffee", "cake": "kuchen", "fruit": "obst",
        "dessert": "dessert", "car": "auto", "bicycle": "fahrrad", "boat": "boot",
        "book": "buch", "person": "person",
        "chair": "stuhl", "armchair": "sessel", "bench": "bank",
        "rocking_chair": "schaukelstuhl", "office_chair": "bürostuhl",
        "folding_chair": "klappstuhl", "stool": "hocker", "wheelchair": "rollstuhl",
        "sofa": "sofa", "couch": "sofa", "table": "tisch", "desk": "schreibtisch",
        "lamp": "lampe", "vase": "vase", "bottle": "flasche", "cup": "tasse",
        "backpack": "rucksack", "umbrella": "regenschirm", "guitar": "gitarre",
    ]

    /// Allgemeine Etiketten, die nur gewählt werden, wenn kein genaueres passt.
    public static let genericIdentifiers: Set<String> = [
        "sky", "cloudy", "water_body", "plant", "building", "people", "adult", "animal",
        "food", "tree", "grass", "street", "road",
    ]

    /// Etiketten für Landschaften und weite Szenen. Ist eines davon das stärkste Etikett,
    /// bleibt der Ausschnitt weit, damit der Kontext erhalten bleibt (F7–F11).
    public static let landscapeIdentifiers: Set<String> = [
        "sunset_sunrise", "sky", "cloudy", "beach", "ocean", "sea", "lake", "river",
        "waterfall", "water_body", "mountain", "hill", "forest", "field", "grass", "snow",
        "desert", "night_sky", "rainbow", "cityscape",
    ]

    /// Lichtzusatz je Lichtart (2–3 Wörter).
    public static func suffix(for light: LightKind) -> String {
        switch light {
        case .golden: "im goldenen licht"
        case .backlit: "im gegenlicht"
        case .soft: "im sanften licht"
        case .bright: "im hellen licht"
        case .low: "im dämmerlicht"
        case .neutral: "im fokus"
        }
    }

    /// Hauptwort, wenn kein Etikett passt.
    public static let fallbackNoun = "motiv"

    /// Motivname für einen von Hand aufgezogenen Rahmen (ohne Analyse), z. B. „motiv im fokus“.
    public static var manualTarget: String { "\(fallbackNoun) \(suffix(for: .neutral))" }

    /// Etiketten unter dieser Sicherheit werden ignoriert.
    public var minimumConfidence: Double
    /// Faktor für allgemeine Etiketten beim Vergleich mit spezifischen.
    public var genericWeight: Double

    public init(minimumConfidence: Double = 0.2, genericWeight: Double = 0.6) {
        self.minimumConfidence = minimumConfidence
        self.genericWeight = genericWeight
    }

    public func noun(for labels: [ClassificationLabel]) -> String {
        bestIdentifier(in: labels).flatMap { Self.nouns[$0] } ?? Self.fallbackNoun
    }

    /// Das Etikett, aus dem der Name gebildet wird (klein geschrieben), oder `nil`.
    public func bestIdentifier(in labels: [ClassificationLabel]) -> String? {
        var best: (key: String, weight: Double)?
        for label in labels where label.confidence >= minimumConfidence {
            let key = label.identifier.lowercased()
            guard Self.nouns[key] != nil else { continue }
            let weight =
                label.confidence * (Self.genericIdentifiers.contains(key) ? genericWeight : 1)
            if weight > (best?.weight ?? -1) {
                best = (key, weight)
            }
        }
        return best?.key
    }

    /// `true`, wenn das stärkste bekannte Etikett eine Landschaft beschreibt.
    public func isLandscape(_ labels: [ClassificationLabel]) -> Bool {
        bestIdentifier(in: labels).map { Self.landscapeIdentifiers.contains($0) } ?? false
    }

    public func name(labels: [ClassificationLabel], light: LightKind) -> String {
        "\(noun(for: labels)) \(Self.suffix(for: light))"
    }
}
