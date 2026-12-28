# SCREENS – alle Screens und Abläufe

Kennzeichnung **[S]/[T]/[V]** wie in ANALYSE.md.

## Navigationsstruktur

```
App-Start
 ├─ (erster Start) Onboarding [V] → Kamera-Berechtigung → Fotos-Berechtigung (erst beim ersten Save)
 └─ Kamera  ◄─────────────────────────────┐
      ├─ ✦ Scan → Führung → Bereit         │
      ├─ Rahmen ziehen → Countdown → Führung│
      ├─ Auslöser ──► Editor ──Save/Delete──┘
      ├─ Miniatur ──► Editor (letztes gespeichertes Foto, DECISIONS.md 2026-12-20)
      ├─ 3:4 ▾ ──► Seitenverhältnis-Menü [V Inhalt]
      ├─ Blitz ──► an/aus/auto
      ├─ Objektiv ▾ ──► Menü [V Inhalt]
      └─ ••• ──► Einstellungen [V Inhalt]
```

Die Kamera ist der Start-Screen [V]. Der Editor ist ein Vollbild-Screen ohne eigene Navigation; er schließt sich mit Save oder Delete.

## S1 Kamera

**Aufbau von oben nach unten**
1. Obere Leiste (Höhe 44): Seitenverhältnis „▯ 3:4 ▾“ links; Blitz, Objektiv ▾, ••• rechts. [S]
2. Sucher 3:4, Ränder 20. Darauf: Raster, Wasserwaage, Zoomleiste unten im Sucher (Abstand 12 zum Sucherrand). [S]
3. Hinweistext. [S]
4. Timer-Symbol (Selbstauslöser Aus/3 s, DECISIONS.md 2026-12-20). Pose-Symbol bleibt offen. [S]
5. Untere Leiste: Miniatur links (nur wenn in diesem Start schon ein Foto gespeichert wurde), Auslöser Mitte, ✦ rechts. [S]/[T]

**Zustände**

| Zustand | Hinweistext (DE, Vorschlag) | ✦-Knopf | Overlay |
|---|---|---|---|
| `idle` | „Tippe unten rechts, um eine Szene zu scannen“ (grau) | ✦ | Raster, Wasserwaage |
| `scanning` | „Suche dein Motiv…“ (gelb), nach 2 s „Halte still für das beste Ergebnis“ (gelb) | × | Raster |
| `guiding` | Richtungstext, z. B. „Schwenke nach rechts & unten“ (gelb); nach Zentrierung „Zentriert – rahme ein…“ (gelb) | × | Zielrahmen, Linie, Label mit Pfeil |
| `ready` | Lichttext, z. B. „Schönes Licht, bleib so.“ (grün) | ↻ | grünes Fadenkreuz, Pille „Motiv · Bereit“ |
| `lost` | „Motiv verloren – schwenke zurück“ (gelb) | × | kein Zielrahmen, keine Pille. Kommt das Motiv innerhalb 1 s zurück, läuft die Führung weiter, sonst `subjectLost`. |
| `subjectLost` | „Motiv aus dem Blick. Scanne neu.“ (grau) | ✦ | kein Zielrahmen |
| `manualSizing` | „Rahmen aufziehen.“ (gelb) | × | Rahmen mit Griff |
| `manualAdjusting` | „Rahmen verschieben oder am Griff anpassen.“ | × | Rahmen mit Griffen rechts und unten, Annehmen/Ablehnen |
| `countdown` | wie oben | × | Zahl 2, 1 |
| `timerCountdown` | wie vorher (Führung läuft weiter) | Scan und erneuter Scan gesperrt, „Scan abbrechen“ bleibt aktiv | Zahl 3, 2, 1 in der Suchermitte. Der Auslöser bricht den Selbstauslöser ab. |
| `capturing` | – | gesperrt | Abdunkeln |
| `starting` | „Kamera wird gestartet…“ (Fortschrittsanzeige im Sucher) | ausgeblendet | – |
| `noPermission` | „Erlaube den Kamerazugriff, um dein Motiv im Sucher zu sehen.“ + Knopf „Einstellungen öffnen“ | ausgeblendet | kein Sucher |
| `cameraFailed` | „Die Kamera konnte nicht gestartet werden.“ + Knopf „Erneut versuchen“ | ausgeblendet | kein Sucher. Gilt auch, wenn im Betrieb 30 Vorschaubilder in Folge ausfallen (etwa 1 s). Kürzere Ausfälle behalten das letzte Bild, während einer Aufnahme wird nicht abgebrochen. |
| `scanFailed` | „Kein Motiv gefunden. Versuch es noch mal.“ (grau) | ✦ | – |

**Texte der Führung (Schlüssel aus `SceneGuide`, festgelegt in E3, im Code `GuideTexts.german`)**

Den Schlüssel liefert `GuideViewState.textKey`. Die Richtung zeigt vom Sucher zum Zielrahmen, also dahin, wohin die Kamera geschwenkt werden soll.

| Schlüssel | Text |
|---|---|
| `guide.idle` | „Tippe unten rechts, um eine Szene zu scannen“ |
| `guide.scanning` | „Suche dein Motiv…“ |
| `guide.scanning.hold` | „Halte still für das beste Ergebnis“ (nach 2 s Scan) |
| `guide.move` | „Schwenke zum Rahmen“ (nur falls keine Richtung bekannt ist) |
| `guide.move.up` | „Schwenke nach oben“ |
| `guide.move.down` | „Schwenke nach unten“ |
| `guide.move.left` | „Schwenke nach links“ |
| `guide.move.right` | „Schwenke nach rechts“ |
| `guide.move.upLeft` | „Schwenke nach links & oben“ |
| `guide.move.upRight` | „Schwenke nach rechts & oben“ |
| `guide.move.downLeft` | „Schwenke nach links & unten“ |
| `guide.move.downRight` | „Schwenke nach rechts & unten“ |
| `guide.framing` | „Zentriert – rahme ein…“ |
| `guide.lost` | „Motiv verloren – schwenke zurück“ |
| `guide.failed.analysis` | „Kein Motiv gefunden. Versuch es noch mal.“ |
| `guide.failed.lost` | „Motiv aus dem Blick. Scanne neu.“ |
| `guide.ready` | „Bereit“ (Pille neben dem Motiv; ersetzt den Lichttext, falls keiner da ist) |
| `guide.light.golden` | „Warmes Licht – genau so halten.“ |
| `guide.light.backlit` | „Gegenlicht – schön für Silhouetten.“ |
| `guide.light.soft` | „Weiches Licht, bleib so.“ |
| `guide.light.bright` | „Viel Licht – kurz still halten.“ |
| `guide.light.low` | „Wenig Licht – ganz ruhig halten.“ |
| `guide.light.neutral` | „Schönes Licht, bleib so.“ |

**Texte der Kamera (außerhalb der Führung, im Code `GuideTexts.camera`, Schlüssel `CameraTextKey`)**

| Schlüssel | Text | Wo |
|---|---|---|
| `camera.demoBadge` | „Simulator · Demo“ | obere Leiste, nur mit Demovideo |
| `camera.settings.title` | „Einstellungen“ | Titel von S4; VoiceOver-Name des •••-Knopfs |
| `camera.settings.done` | „Fertig“ | schließt S4 |
| `camera.settings.cameraAccess` | „Kamera“ | S4 · Zugriffsstatus |
| `camera.settings.photoAddAccess` | „Fotos hinzufügen“ | S4 · Zugriffsstatus |
| `camera.settings.simulatedAccess` | „Simuliert“ | S4 · Nur für die Demo-Kamera bzw. eine simulierte Fotomediathek, jeweils unabhängig |
| `camera.settings.accessPending` | „Noch nicht angefragt“ | S4 · Zugriffsstatus |
| `camera.settings.accessAllowed` | „Erlaubt“ | S4 · Zugriffsstatus |
| `camera.settings.accessDenied` | „Nicht erlaubt“ | S4 · Zugriffsstatus |
| `camera.settings.accessRestricted` | „Eingeschränkt“ | S4 · Zugriffsstatus |
| `camera.settings.accessUnknown` | „Unbekannt“ | S4 · Zugriffsstatus |
| `camera.settings.version` | „Version“ | Zeile in S4 mit Versionsnummer (ersatzweise Buildnummer) |
| `camera.starting` | „Kamera wird gestartet…“ | Zustand `starting` |
| `camera.permission.explanation` | „Erlaube den Kamerazugriff, um dein Motiv im Sucher zu sehen.“ | Zustand `noPermission` |
| `camera.permission.openSettings` | „Einstellungen öffnen“ | Knopf in `noPermission` |
| `camera.failed` | „Die Kamera konnte nicht gestartet werden.“ | Zustand `cameraFailed` |
| `camera.retry` | „Erneut versuchen“ | Knopf in `cameraFailed` |
| `camera.scan.accessibility` | „Szene scannen“ | VoiceOver-Name des ✦-Knopfs |
| `camera.cancel.accessibility` | „Scan abbrechen“ | VoiceOver-Name des ×-Knopfs |
| `camera.proposal.accept` | „Annehmen“ | Manueller Rahmen: startet Countdown und Führung |
| `camera.proposal.reject` | „Ablehnen“ | Manueller Rahmen: verwirft den Rahmen |
| `camera.switch` | „Kamera wechseln“ | VoiceOver für den Wechsel zwischen Front- und Rückkamera |
| `camera.flash.title` | „Blitz“ | Menü rechts oben, nur bei mehreren verfügbaren Modi |
| `camera.flash.off` | „Aus“ | Standard |
| `camera.flash.on` | „An“ | Blitz bei Aufnahme |
| `camera.flash.auto` | „Automatisch“ | Kamera entscheidet |
| `camera.level.accessibility` | „Wasserwaage“ | VoiceOver-Name der Wasserwaage im Sucher (`idle`); Wert: Neigung in Grad, z. B. „1,5°“ |
| `camera.subjectFallback` | „Motiv“ | Bereit-Pille ohne Motivnamen |
| `camera.shutterAction` | „Foto aufnehmen“ | VoiceOver-Name des Auslösers |
| `camera.captureFailed` | „Die Aufnahme ist fehlgeschlagen. Bitte versuche es erneut.“ | Fehler beim Auslösen |
| `camera.reviewTitle` | „Deine Aufnahme“ | Titel der Fotovorschau |
| `camera.photoLabel` | „Aufgenommenes Foto“ | VoiceOver-Beschreibung des Fotos in der Vorschau |
| `camera.loadingPhoto` | „Foto wird geladen…“ | Vorschau lädt |
| `camera.previewFailed` | „Die Vorschau konnte nicht geladen werden.“ | Vorschau nicht ladbar, mit „Erneut versuchen“ (`camera.retry`) |
| `camera.discard` | „Verwerfen“ | Knopf in der Vorschau |
| `camera.timer.title` | „Selbstauslöser“ | VoiceOver-Name des Uhr-Symbols |
| `camera.timer.off` | „Aus“ | VoiceOver-Wert, Timer aus |
| `camera.timer.on` | „3 s“ | neben dem Uhr-Symbol und als VoiceOver-Wert, Timer an |
| `camera.timer.cancel` | „Selbstauslöser abbrechen“ | VoiceOver-Name des Auslösers während des Countdowns |
| `camera.lastPhoto` | „Letztes Foto öffnen“ | VoiceOver-Name der Miniatur unten links; VoiceOver-Wert ist der Name des gespeicherten Looks, z. B. „Sommer“ |
| `camera.discarding` | „Wird verworfen…“ | Knopf während des Verwerfens |
| `camera.discardFailed` | „Die Aufnahme konnte nicht verworfen werden. Bitte versuche es erneut.“ | Fehler beim Verwerfen |
| `camera.savePhoto` | „Speichern“ | Save-Knopf in der Vorschau |
| `camera.savingPhoto` | „Wird gespeichert…“ | VoiceOver-Name des Ladekreises im Save-Knopf (`saving`) |
| `camera.photoSaved` | „Gespeichert“ | kurze Bestätigung im Save-Knopf (`saved`), danach zurück zum Sucher |
| `camera.saveDenied` | „Erlaube in den Einstellungen das Hinzufügen von Fotos.“ | Fotos-Zugriff verweigert; Save-Knopf zeigt „Erneut versuchen“ (`camera.retry`) |
| `camera.saveFailed` | „Speichern fehlgeschlagen. Bitte versuche es erneut.“ | `saveFailed`; Save-Knopf zeigt „Erneut versuchen“ (`camera.retry`) |

**Systemtexte für Berechtigungen (Info.plist, im Projekt `App/Camera.xcodeproj`)**

| Schlüssel | Text | Wann |
|---|---|---|
| `NSCameraUsageDescription` | „Die Kamera zeigt dir dein Motiv im Sucher.“ | Systemabfrage beim ersten Kamerastart |
| `NSPhotoLibraryAddUsageDescription` | „Speichere deine bearbeitete Aufnahme in Fotos.“ | Systemabfrage beim ersten Speichern (nur Hinzufügen) |

Die Bereit-Pille lautet „‹Motivname› · Bereit“ (`GuideTexts.readyPill(subject:)`, „Bereit“ aus `guide.ready`).

**Motivname:** Hauptwort plus Lichtzusatz, 2–4 Wörter, klein geschrieben, z. B. „palmen im goldenen licht“, „hund im gegenlicht“, „motiv im fokus“. Die Wortliste steht in `SubjectNamer`.

**Auto-Zoom:** Der Zoom fährt erst los, wenn der Rahmen zentriert ist (Abstand < 0,04). Verlässt der Rahmen die Mitte (> 0,07), hält der Zoom an und fährt nach erneutem Zentrieren weiter. × stellt den Zoom von vor dem Scan wieder her.

**Gesten**
- Tippen auf Sucher: Fokus und Belichtung an diesem Punkt [V, üblich].
- Ziehen auf Sucher: manueller Rahmen [S].
- Zwei Finger: stufenloser Zoom [V].
- Wischen auf der Zoomleiste: stufenloser Zoom [V].

## S2 Editor

**Aufbau von oben nach unten**
1. Vorschau: gerahmtes Foto, zentriert, max. 75 % der Breite. [S]
2. Tab-Leiste: Looks · Adjust · Effects · Frames. [S]
3. Inhalt des Tabs (Höhe ~150). [S für Looks]
4. Untere Leiste: Delete · ↶ ↷ · ✓ Save. [S]

**Tab Looks** [S]: siehe DESIGN.md `LookTile`. Erstes Tippen wählt, zweites Tippen auf die gewählte Kachel zeigt einen Stärke-Regler 0–100 % [V].

**Look-Namen** (D2, vom Nutzer freigegeben am 2026-12-17, siehe DECISIONS.md; eigene Namen, keine Übersetzung der Referenz-Namen). Anzeige in Großbuchstaben nach DESIGN.md `lookName`.

| Schlüssel | DE | Wirkung | empfohlen bei Licht |
|---|---|---|---|
| `look.original` | Original | unverändert | – |
| `look.sommer` | Sommer | Pfirsichlicht, warmer Sand, ruhiger Himmel | `golden` |
| `look.winter` | Winter | sonnenwarmer Schnee ohne Blaustich, petrolblauer Himmel, kräftige warme Farben | – |
| `look.frisch` | Frisch | klar und lebendig, sauberes Himmelblau | `bright`, `neutral` |
| `look.matt` | Matt | weich, angehobene Schwärzen, zarter Roséton | `soft` |
| `look.kuehl` | Kühl | stahlblau, türkise Schatten, kühle Lichter | `low` |
| `look.analog` | Analog | Filmkurve, honigfarbene Lichter, olivgrünes Laub | `backlit` |
| `look.grafit` | Grafit | Schwarzweiß mit Kontrast | – |

Die Spalte „empfohlen bei Licht“ (PRD F19) ist freigegeben (DECISIONS.md) und steht in `LightKind.recommendedLookID` (SceneGuide).

**Tab Adjust** [V]: Inhalt nicht gesehen. Vorschlag zur Bestätigung: Belichtung, Kontrast, Lichter, Schatten, Sättigung, Wärme, Schärfe – je ein Regler, Werte −100…+100.

**Tab Effects** [V]: Inhalt nicht gesehen. Nicht bauen, bevor geklärt.

**Tab Frames** [S Namen aus V2]: Kacheln Original, White, Paper, Specs, Date. Gebaut sind Original und Weiß. Paper, Specs und Date folgen erst nach Klärung (DESIGN.md §5). Die Kacheln zeigen das Foto mit dem aktiven Look und dem jeweiligen Rahmen.

**Texte im Editor** (eigene Texte; „Weiß“ statt des Referenz-Namens „White“)

| Schlüssel | DE | Ort |
|---|---|---|
| `editor.undo` | „Rückgängig“ | Letzten Bearbeitungsschritt zurücknehmen |
| `editor.redo` | „Wiederholen“ | Zurückgenommenen Schritt erneut anwenden |
| `editor.looks` | „Looks“ | Tab-Leiste |
| `editor.frames` | „Rahmen“ | Tab-Leiste |
| `frame.original` | „Original“ | Rahmen-Kachel ohne Rahmen |
| `frame.white` | „Weiß“ | Rahmen-Kachel mit weißem Rahmen (DESIGN.md §5 White) |
| `frame.accessibility` | „Rahmen auswählen“ | VoiceOver-Hinweis des Tabs „Rahmen“ |

**Zustände**: `loading` (Vorschaubilder mit Ladekreis), `editing`, `saving` (Save zeigt Ladekreis), `saved` (kurze Bestätigung „Gespeichert“, dann zurück zur Kamera [V]), `saveFailed` (Meldung + erneut versuchen), `confirmDelete` [V].

## S3 Onboarding [V – nicht gesehen]
Minimal nötig: Erklärung, warum die Kamera gebraucht wird, dann Systemabfrage. Gestaltung wartet auf Aufnahmen.

## S4 Einstellungen [V – nicht gesehen]
Mindestens nötig: Sprache folgt System, Datenschutz, Impressum (Pflicht in Deutschland), Version. Weitere Punkte warten auf Aufnahmen.
- Stand (#77): Blatt über ••• oben rechts mit „Einstellungen öffnen“ (`camera.permission.openSettings`, öffnet die iOS-Einstellungen der App) und Version. ••• ist gesperrt, solange auch der Timer-Umschalter gesperrt ist (Countdown, Aufnahme, Rahmenziehen, Kamera nicht bereit).
- S4 zeigt die Kamerafreigabe und die Berechtigung zum Hinzufügen von Fotos. Beim Zurückkehren aus iOS werden beide Werte ohne Freigabeanfrage aktualisiert.
- Offen: Datenschutz und Impressum (Inhalte fehlen noch), Sprache folgt ohnehin dem System.

## User Flows

**UF1 Geführtes Foto** [S]
Kamera öffnen → ✦ → „Suche dein Motiv…“ → Zielrahmen erscheint automatisch → Handy schwenken, App zoomt → „Bereit“ → Auslöser → Editor mit empfohlenem Look → evtl. anderen Look wählen → Save → Foto in Mediathek.

**UF2 Eigener Ausschnitt** [S]
Kamera → Rahmen aufziehen → loslassen → verschieben oder Größe ändern → Annehmen → Countdown → Zoom → Führung → Auslöser → Editor → Save.

**UF3 Schnell auslösen** [S teilweise]
Kamera → Auslöser ohne Scan → Editor → Save.

**UF4 Verwerfen** [S Knopf]
Editor → Delete → (Bestätigung [V]) → Kamera.

**UF5 Erster Start** [V]
App → Onboarding → Kamera-Berechtigung → Kamera.

### Zwischenstand Fotoaufnahme (B1/B2/D4)

- Auslöser: Bedienungshilfe „Foto aufnehmen“; während der Aufnahme gesperrt.
- Aufnahmefehler: „Die Aufnahme ist fehlgeschlagen. Bitte versuche es erneut.“
- Vorschau: „Deine Aufnahme“, Bild mit Bedienungshilfe „Aufgenommenes Foto“, „Foto wird geladen…“, „Die Vorschau konnte nicht geladen werden.“ und „Erneut versuchen“.
- Verwerfen: „Verwerfen“, „Wird verworfen…“, Fehler „Die Aufnahme konnte nicht verworfen werden. Bitte versuche es erneut.“
- Die Vorschau zeigt zunächst das Original und führt nach Verwerfen zurück zur Kamera. Die übrigen Editor-Funktionen folgen in D1–D5.
