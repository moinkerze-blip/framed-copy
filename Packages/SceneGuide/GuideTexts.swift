/// Deutsche Hinweistexte der Führung (E3). Quelle der Texte ist SCREENS.md S1.
///
/// Übergangslösung als Tabelle in Swift: Sie lässt sich unter Linux und macOS testen. Sobald
/// eine zweite Sprache entschieden ist (PRD: Englisch [V]), wandern die Texte in einen
/// String Catalog; die Schlüssel bleiben gleich.
public enum GuideTexts {
    public static let manualSizing = "Rahmen aufziehen."
    public static let manualAdjusting = "Rahmen verschieben oder am Griff anpassen."
    public static let german: [String: String] = [
        "guide.idle": "Tippe unten rechts, um eine Szene zu scannen",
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

    /// Texte des Kamera-Screens außerhalb der Führung (SCREENS.md S1, „Texte der Kamera“).
    public static let camera: [CameraTextKey: String] = [
        .cameraAccess: "Kamera",
        .photoAddAccess: "Fotos hinzufügen",
        .simulatedAccess: "Simuliert",
        .accessPending: "Noch nicht angefragt",
        .accessAllowed: "Erlaubt",
        .accessDenied: "Nicht erlaubt",
        .accessRestricted: "Eingeschränkt",
        .accessUnknown: "Unbekannt",
        .settingsTitle: "Einstellungen",
        .settingsDone: "Fertig",
        .appVersion: "Version",
        .demoBadge: "Simulator · Demo",
        .starting: "Kamera wird gestartet…",
        .permissionExplanation: "Erlaube den Kamerazugriff, um dein Motiv im Sucher zu sehen.",
        .openSettings: "Einstellungen öffnen",
        .failed: "Die Kamera konnte nicht gestartet werden.",
        .undo: "Rückgängig",
        .redo: "Wiederholen",
        .looksTab: "Looks",
        .framesTab: "Rahmen",
        .frameOriginal: "Original",
        .frameWhite: "Weiß",
        .frameAccessibility: "Rahmen auswählen",
        .savePhoto: "Speichern",
        .savingPhoto: "Wird gespeichert…",
        .photoSaved: "Gespeichert",
        .saveDenied: "Erlaube in den Einstellungen das Hinzufügen von Fotos.",
        .saveFailed: "Speichern fehlgeschlagen. Bitte versuche es erneut.",
        .retry: "Erneut versuchen",
        .switchCamera: "Kamera wechseln",
        .flashTitle: "Blitz",
        .flashOff: "Aus",
        .flashOn: "An",
        .flashAuto: "Automatisch",
        .levelAccessibility: "Wasserwaage",
        .acceptProposal: "Annehmen",
        .rejectProposal: "Ablehnen",
        .rescanProposal: "Neu scannen",
        .scanAction: "Szene scannen",
        .cancelAction: "Scan abbrechen",
        .subjectFallback: "Motiv",
        .shutterAction: "Foto aufnehmen",
        .captureFailed: "Die Aufnahme ist fehlgeschlagen. Bitte versuche es erneut.",
        .discardFailed: "Die Aufnahme konnte nicht verworfen werden. Bitte versuche es erneut.",
        .reviewTitle: "Deine Aufnahme",
        .photoLabel: "Aufgenommenes Foto",
        .previewFailed: "Die Vorschau konnte nicht geladen werden.",
        .loadingPhoto: "Foto wird geladen…",
        .discarding: "Wird verworfen…",
        .discard: "Verwerfen",
        .timerTitle: "Selbstauslöser",
        .timerOff: "Aus",
        .timerOn: "3 s",
        .timerCancel: "Selbstauslöser abbrechen",
        .lastPhoto: "Letztes Foto öffnen",
    ]

    public static func text(for key: CameraTextKey) -> String {
        camera[key] ?? key.rawValue
    }

    /// Pille im Zustand `ready`, z. B. „hund im gegenlicht · Bereit“.
    public static func readyPill(subject: String?) -> String {
        "\(subject ?? text(for: .subjectFallback)) · \(text(for: "guide.ready"))"
    }

    /// Text zum Schlüssel aus `GuideViewState.textKey`. Ein unbekannter Schlüssel ist ein
    /// Programmfehler; die Tests prüfen, dass jeder mögliche Schlüssel einen Text hat.
    public static func text(for key: String) -> String {
        german[key] ?? german["guide.idle"]!
    }
}

/// Schlüssel der Kameratexte außerhalb der Führung (SCREENS.md S1).
public enum CameraTextKey: String, CaseIterable, Sendable {
    case cameraAccess = "camera.settings.cameraAccess"
    case photoAddAccess = "camera.settings.photoAddAccess"
    case simulatedAccess = "camera.settings.simulatedAccess"
    case accessPending = "camera.settings.accessPending"
    case accessAllowed = "camera.settings.accessAllowed"
    case accessDenied = "camera.settings.accessDenied"
    case accessRestricted = "camera.settings.accessRestricted"
    case accessUnknown = "camera.settings.accessUnknown"
    /// Titel des Einstellungsblatts und VoiceOver-Name des •••-Knopfs (SCREENS.md S4).
    case settingsTitle = "camera.settings.title"
    /// Knopf zum Schließen des Einstellungsblatts.
    case settingsDone = "camera.settings.done"
    /// Bezeichnung der Versionszeile im Einstellungsblatt.
    case appVersion = "camera.settings.version"
    /// Kennzeichnung in der oberen Leiste, solange das Demovideo statt der Kamera läuft.
    case demoBadge = "camera.demoBadge"
    /// Hinweis unter dem Sucher bei echter Kamera, solange die Führung dort noch fehlt.
    case starting = "camera.starting"
    case permissionExplanation = "camera.permission.explanation"
    case openSettings = "camera.permission.openSettings"
    case failed = "camera.failed"
    case undo = "editor.undo"
    case redo = "editor.redo"
    case looksTab = "editor.looks"
    case framesTab = "editor.frames"
    case frameOriginal = "frame.original"
    case frameWhite = "frame.white"
    case frameAccessibility = "frame.accessibility"
    case savePhoto = "camera.savePhoto"
    case savingPhoto = "camera.savingPhoto"
    case photoSaved = "camera.photoSaved"
    case saveDenied = "camera.saveDenied"
    case saveFailed = "camera.saveFailed"
    case retry = "camera.retry"
    case switchCamera = "camera.switch"
    case flashTitle = "camera.flash.title"
    case flashOff = "camera.flash.off"
    case flashOn = "camera.flash.on"
    case flashAuto = "camera.flash.auto"
    case levelAccessibility = "camera.level.accessibility"
    /// Knöpfe unter dem Vorschlag nach dem Scan (DECISIONS.md 2026-12-21).
    case acceptProposal = "camera.proposal.accept"
    case rejectProposal = "camera.proposal.reject"
    case rescanProposal = "camera.proposal.rescan"
    /// Bedienungshilfe des ✦-Knopfs.
    case scanAction = "camera.scan.accessibility"
    /// Bedienungshilfe des ×-Knopfs.
    case cancelAction = "camera.cancel.accessibility"
    /// Platzhalter in der Bereit-Pille, wenn kein Motivname bekannt ist.
    case subjectFallback = "camera.subjectFallback"
    case shutterAction = "camera.shutterAction"
    case captureFailed = "camera.captureFailed"
    case discardFailed = "camera.discardFailed"
    case reviewTitle = "camera.reviewTitle"
    case photoLabel = "camera.photoLabel"
    case previewFailed = "camera.previewFailed"
    case loadingPhoto = "camera.loadingPhoto"
    case discarding = "camera.discarding"
    case discard = "camera.discard"
    case timerTitle = "camera.timer.title"
    case timerOff = "camera.timer.off"
    case timerOn = "camera.timer.on"
    case timerCancel = "camera.timer.cancel"
    case lastPhoto = "camera.lastPhoto"
}
