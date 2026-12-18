/// Deutsche Hinweistexte der Führung (E3). Quelle der Texte ist SCREENS.md S1.
///
/// Übergangslösung als Tabelle in Swift: Sie lässt sich unter Linux und macOS testen. Sobald
/// eine zweite Sprache entschieden ist (PRD: Englisch [V]), wandern die Texte in einen
/// String Catalog; die Schlüssel bleiben gleich.
public enum GuideTexts {
    public static let german: [String: String] = [
        "guide.idle": "Tippe ✦, um eine Szene zu scannen",
        "guide.scanning": "Suche dein Motiv…",
        "guide.scanning.hold": "Halte still für das beste Ergebnis",
        "guide.move": "Schwenke zum Rahmen",
        "guide.move.up": "Schwenke nach oben",
        "guide.move.down": "Schwenke nach unten",
        "guide.move.left": "Schwenke nach links",
        "guide.move.right": "Schwenke nach rechts",
        "guide.move.upLeft": "Schwenke nach links & oben",
        "guide.move.upRight": "Schwenke nach rechts & oben",
        "guide.move.downLeft": "Schwenke nach links & unten",
        "guide.move.downRight": "Schwenke nach rechts & unten",
        "guide.framing": "Zentriert – rahme ein…",
        "guide.lost": "Motiv verloren – schwenke zurück",
        "guide.failed.analysis": "Kein Motiv gefunden. Versuch es noch mal.",
        "guide.failed.lost": "Motiv aus dem Blick. Scanne neu.",
        "guide.ready": "Bereit",
        "guide.light.golden": "Warmes Licht – genau so halten.",
        "guide.light.backlit": "Gegenlicht – schön für Silhouetten.",
        "guide.light.soft": "Weiches Licht, bleib so.",
        "guide.light.bright": "Viel Licht – kurz still halten.",
        "guide.light.low": "Wenig Licht – ganz ruhig halten.",
        "guide.light.neutral": "Schönes Licht, bleib so.",
    ]

    /// Text zum Schlüssel aus `GuideViewState.textKey`. Ein unbekannter Schlüssel ist ein
    /// Programmfehler; die Tests prüfen, dass jeder mögliche Schlüssel einen Text hat.
    public static func text(for key: String) -> String {
        german[key] ?? german["guide.idle"]!
    }
}
