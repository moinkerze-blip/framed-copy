# Aufgaben

Format: `ID · Zuständig · Titel` – Status `[ ]` offen, `[~]` in Arbeit, `[x]` fertig und geprüft.
Jede Aufgabe auf eigenem Branch (`codex/<id>-…` oder `claude/<id>-…`), Abschluss per Pull Request mit Eintrag in CHAT.md.

**Wichtig:** iOS-Code lässt sich nur auf macOS mit Xcode bauen. Die Cloud-Umgebungen sind Linux; Codex Desktop kann zusätzlich auf dem Mac mit Xcode testen. Deshalb läuft jeder Build und Test über **GitHub Actions (macOS-Runner)** aus A1. Eine Aufgabe ist erst fertig, wenn die CI grün ist.

Frühere Aufgaben T1/T2 sind durch Phase 1–3 (ANALYSE.md, PRD.md, …) erledigt.

---

## Phase A – Grundgerüst

### [x] A1 · Codex · Projekt und CI anlegen
- Xcode-Projekt `App/` (SwiftUI, iOS 17, Swift 6, Bundle-ID Platzhalter `com.example.camera` bis Name feststeht).
- Swift Packages wie in ARCHITECTURE.md §3 (leere Module mit je einem Test).
- `.github/workflows/ios.yml`: `xcodebuild build test` auf `macos-latest`, Simulator iPhone 15.
- SwiftLint- oder swift-format-Konfiguration.
- **Prüfen:** CI grün; App startet im Simulator mit schwarzem Screen; README mit Build-Anleitung.

### [x] A2 · Claude · Architektur-Gerüst und Protokolle
- Protokolle `CameraServicing`, `SceneAnalyzing`, `MotionProviding`, `PhotoRendering`, `PhotoLibrarySaving`.
- Datenmodelle aus ARCHITECTURE.md §4.
- Attrappen (`Fake…`) für alle Protokolle für Tests und Previews.
- Kern des Führungs-Zustandsautomaten aus C2 schon hier, weil C4 darauf aufbaut (abgestimmt in PR #2):
  - Ein Koordinatensystem `NormRect`: aufrecht, Ursprung oben links, 0…1; Umrechnung Vision/Bildschirm nur im `CoordinateMapper`.
  - Jedes Analyse- **und** Tracking-Ereignis trägt die `generation` des Scans; Ereignisse älterer Scans werden ignoriert.
  - Verlust: `rect == nil`, `confidence < 0.3` oder sichtbarer Flächenanteil < 50 % – Anteil **vor** dem Begrenzen auf 0…1 berechnen.
  - `ready` endet beim Verlust im selben Ereignis → `lost`; Frist 1 s über testbare Uhr (`Clock`-Protokoll), auch ohne weitere Kamerabilder → `failed`. Rückkehr vor Ablauf macht den alten Timer wirkungslos, auch bei erneutem Verlust im selben Scan.
  - `ready` bei Mitte < 0,04, |Neigung| ≤ 1,5°, Zoomabweichung ≤ 8 %; verlassen bei Mitte > 0,07, |Neigung| > 3° oder Zoomabweichung > 12 %.
  - Texte nur als Schlüssel (`guide.ready` …), deutsche Texte in E3.
  - Ausgabe `GuideViewState` mit `frameRect: NormRect?` (`nil` = Rahmen ausblenden), Hinweis-Schlüssel, Farbe, Knopf ✦/×/↻, Pfeilrichtung.
- **Prüfen:** Unit-Tests für Codable/Equatable von `EditState`; Paket baut ohne UIKit-Abhängigkeit in Modellen.
- **Prüfen (Führung):** Ablauf scan → guiding → ready → Verlust → lost → failed → neuer Scan; verspätetes `analysisFinished(1)` und `tracking(1, nil)` nach Scan 2 ohne Wirkung; Timer: Rückkehr nach 0,9 s, erneuter Verlust; Zoom bei Ziel 2,0×: 2,0 bereit, 2,20 bleibt bereit, 2,26 Führung, 2,14 wieder bereit; Rauschtest ohne Flackern. Ergebnisse im A2-PR festhalten.

### [~] A3 · Codex · DesignSystem
- Farben, Schriften, Abstände als Tokens (DESIGN.md §2–4).
- Komponenten aus DESIGN.md §6 als SwiftUI-Views mit allen Zuständen und Previews.
- **Prüfen:** Snapshot-Tests je Komponente und Zustand (hell irrelevant, nur dunkel); Dynamic Type „Groß“ ohne abgeschnittene Texte.

## Phase B – Kamera

### [~] B1 · Codex · CameraService
- Stand: Zoomstufen (#41), Blitz (#42), Fokus/Belichtung per Punkt (#43, #44), Kamerawechsel im Dienst (#48), Knopf im Sucher in #49. Offen bleibt die Durchführung der [Gerätetests](README.md#gerätetest-auf-dem-iphone).
- Session mit rückwärtiger virtueller Mehrfachkamera, Fallback auf Weitwinkel.
- Zoomstufen nur anzeigen, wenn das Gerät sie kann (`virtualDeviceSwitchOverVideoZoomFactors`); .5x nur mit Ultraweitwinkel.
- `setZoom(_:animated:)` mit `ramp`, Kamera wechseln, Blitz an/aus/auto, Fokus/Belichtung per Punkt, Foto-Aufnahme als HEIC mit EXIF.
- Seitenverhältnis 3:4 (weitere erst nach Entscheidung).
- **Prüfen:** Unit-Tests mit Attrappe für Zoom-Grenzen; manueller Test auf Gerät (Checkliste im PR): alle Zoomstufen, Wechsel vorne/hinten, Blitz, Aufnahme hat EXIF.

### [~] B2 · Codex · Kamera-Screen (ohne KI)
- Layout nach SCREENS.md S1 mit Raster, Zoomleiste, Hinweistext, Timer-Symbol, Auslöser, Miniatur. Miniatur (F16, DECISIONS.md 2026-12-20) von Claude gebaut, solange Codex pausiert.
- Berechtigungszustand `noPermission`.
- Auslöse-Animation und Haptik (DESIGN.md §7).
- Timer: nur 3 s (DECISIONS.md 2026-12-20), Countdown in der Suchermitte. Erledigt von Claude (`claude/determined-hawking-q7rnn4`), solange Codex pausiert.
- Pose-Symbol **nicht anzeigen**, bis F15 geklärt ist.
- **Prüfen:** UI-Test mit Attrappe: Auslöser → Editor öffnet sich.
- [x] Sucher im Leerlauf auf iPhone SE (3. Generation), 15 und 15 Pro Max im Simulator geprüft. Der Scan-Hinweis ist vollständig lesbar. Einstellungen, Timer, Auslöser und Scan sind frei sichtbar. [Bildvergleich aus Lauf 52192951193](https://github.com/moinkerze-blip/framed-copy/actions/runs/52192951193) in #178.

### [x] B3 · Claude (übernommen, solange Codex pausiert) · Wasserwaage (Branch `claude/B3-wasserwaage`, Logik und Core Motion; Anzeige in CameraFeature bleibt bei Codex)
- Core Motion, Neigung um die Blickachse, Glättung (Tiefpass), gelb > 1,5°, grün ≤ 1,5°, Haptik beim Einrasten (einmal).
- **Prüfen:** Unit-Tests für Winkelberechnung und Schwelle mit Testdaten.

## Phase C – KI-Scan und Führung (Kern)

### [x] C1 · Claude · SceneAnalyzer (auf dem Gerät) (Branch `claude/determined-hawking-q7rnn4`)
- Eingabe: Einzelbild (CVPixelBuffer) + Sucher-Seitenverhältnis + verfügbarer Zoombereich.
- Ablauf: Saliency + Objektheit + Horizont + Gesichter → Kandidaten-Ausschnitte (Drittelregel, Horizont auf Drittel, Motiv nicht am Rand) → Bewertung → bester Ausschnitt + Zoom.
- Motivname aus `VNClassifyImageRequest` (Top-Labels → deutsche Wortliste, 2–4 Wörter) und Licht aus Helligkeit/Farbtemperatur → Lichttext aus fester Textliste.
- Empfohlener Look aus Lichtart (z. B. warm/Abend → Abend-Look).
- **Prüfen:** Unit-Tests mit 20 Testbildern in `Tests/Fixtures` (eigene oder lizenzfreie Fotos): Ausschnitt liegt innerhalb des Bildes, Seitenverhältnis stimmt, Laufzeit im Median der 20 Szenen < 300 ms in der CI (je Szene die schnellere von zwei Messungen, keine Szene ≥ 1000 ms, gemessen im Release-Build, siehe DECISIONS.md 2026-12-19 und 2026-12-23); Ergebnis-Tabelle im PR.

### [x] C2 · Claude · Führungslogik (Zustandsautomat) – Kern bereits in A2, hier: Richtungstexte, Auto-Zoom, Feinabstimmung auf echten Daten
- Stand: in main (#8), von Codex geprüft. Offen bleibt die Feinabstimmung auf echten Fotos vom Gerät, zusammen mit E4, sobald die Kamera angeschlossen ist.
- Zustände und Übergänge aus SCREENS.md S1; Eingaben: Tracking-Position des Zielrahmens, Neigung, aktueller Zoom.
- Richtungstexte aus Abweichung (8 Richtungen), Treffer bei < 4 % Abweichung und ≤ 1,5° Neigung, Hysterese, damit „Bereit“ nicht flackert.
- Auto-Zoom: Zielzoom schrittweise anfahren, sobald der Rahmen zentriert ist.
- **Prüfen:** Unit-Tests für jeden Übergang und jede Richtung; Test „kein Flackern“ mit verrauschten Eingaben.

### [x] C3 · Claude (übernommen, solange Codex pausiert) · Tracking des Zielrahmens (Branch `claude/C3-tracking`)
- `VNTrackObjectRequest` auf dem Videostrom, Ergebnis in Sucherkoordinaten, Glättung.
- Neustart des Trackings bei Verlust; nach 1 s Verlust → Zustand `scanFailed`.
- **Prüfen:** Test mit aufgezeichneter Videodatei als Attrappe (Rahmen bleibt auf Motiv, Abweichung < 5 %).

### [~] C4 · Codex · Overlay und Animationen der Führung
- `TargetFrame`, `GuideLine`, Label mit Pfeil, `SubjectPill`, ✦/×/↻-Knopf, Hinweistexte mit Farben.
- Animationen nach DESIGN.md §7.
- **Prüfen:** Snapshot-Tests für jeden Zustand; Bildschirmaufnahme vom Gerät im PR.

### [x] C5 · Codex · Manueller Rahmen
- Stand: in main (#45, #46, #47, #50). Zoomgrenze doppelte Telestufe (DECISIONS.md 2026-12-20). Gerätetest offen: Führungslinie zeigt auf die aufgezogene Stelle.
- Ziehen erzeugt Rahmen im Seitenverhältnis, Griff unten rechts, Loslassen → Countdown 2, 1 → Zoom → Führung (C2).
- **Prüfen:** UI-Test mit Ziehgeste; Unit-Test für Umrechnung Rahmen → Zoom und Begrenzung.

### [~] C6 · Claude · Review Kamera-Erlebnis gegen Referenz
- Stand: erster Abgleich Code ↔ ANALYSE.md in CHAT.md (2026-12-20). Abgleich mit CI-Bildschirmfotos erledigt (CHAT.md 2026-12-20, drei Befunde). Gerätevideo steht aus.
- Vergleich mit den Videos Bild für Bild; Abweichungen als Liste in CHAT.md.

## Phase D – Editor

### [~] D1 · Codex · Render-Pipeline
- Stand: Look-LUT in Vorschau und Export, Farbraum erhalten, Rahmen-Komposition (#25, #26, #27, #34, #37, #38). Offen: Stärke des Looks ([V], wartet auf Freigabe), Anpassungen (F20 offen), EXIF-Ausrichtung auf dem Gerät prüfen.
- `EditState` → `CIImage` (Look-LUT mit Stärke, Anpassungen), Vorschau in Bildschirmgröße, Export in voller Größe.
- **Prüfen:** Unit-Tests mit Referenzbild: Look „original“ ändert nichts; Stärke 0 = original; Export behält EXIF und Ausrichtung.
- Hinweis aus B1 (#20): Kamerafotos kommen als HEIC mit `videoRotationAngle = 90`. Beim Laden das EXIF-Orientation-Tag anwenden (z. B. `.applyOrientationProperty`); Pixelmaße und Tag beim ersten Gerätetest prüfen.

### [x] D2 · Claude + Designer · Looks erstellen
- 7 eigene Looks (seit 22.12. mit Winter, DECISIONS.md) mit eigenen Namen (Anzahl wie Referenz: Original + 6 sichtbar) als `.cube`-Dateien, Lizenz klären.
- **Prüfen:** Vorschau-Tafel mit 5 Testbildern pro Look im PR.

### [~] D3 · Claude (Logik, übernommen) / Codex (Zeichnen mit D1) · Rahmen und Bildunterschrift (Branch `claude/D3-rahmen`)
- Stil White exakt nach DESIGN.md §5; Bildunterschrift aus `CaptureMetadata`, fehlende Werte weglassen.
- Original = ohne Rahmen. Paper/Specs/Date erst nach Klärung.
- **Prüfen:** Snapshot-Tests in 3 Bildgrößen; Unit-Test EXIF-Formatierung (z. B. 0.000125 → „1/8000s“).

### [~] D4 · Codex · Editor-Screen
- Stand: Tabs Looks und Rahmen, Kacheln, Rückgängig/Wiederholen, Verwerfen, Speichern (#38, #39). Der Übergang vom Sucher zur ersten Vorschau ist umgesetzt (#56). Der Stärke-Regler wartet auf Freigabe ([V]).
- Layout nach SCREENS.md S2, Tabs (nur Tabs mit fertigem Inhalt zeigen), Looks-Leiste mit Ladezustand, Auswahl, Stärke-Regler, Rückgängig/Wiederholen, Delete, Save.
- Übergang Kamera → Editor.
- **Prüfen:** UI-Test UF1 mit Attrappen bis Save; Snapshot je Zustand.

### [~] D5 · Codex · Speichern
- Stand: Speichern mit Look und Rahmen, Rechte „Nur hinzufügen“, Fehlerzustände (#35). Offen: manueller Test, ob das Foto mit EXIF in „Fotos“ erscheint.
- Rechteabfrage „Nur hinzufügen“, Speichern als HEIC (Fallback JPEG), Bestätigung, Rückkehr zur Kamera, Aufräumen des temporären Ordners.
- **Prüfen:** Unit-Test mit Attrappe; manueller Test: Foto erscheint in „Fotos“ mit EXIF.

### [ ] D6 · Codex · Tab Adjust (nach Freigabe der Regler-Liste)

## Phase E – Rahmenbedingungen

### [ ] E1 · Codex · Onboarding und Berechtigungen (nach neuen Aufnahmen)
### [ ] E2 · Codex · Einstellungen inkl. Impressum/Datenschutz
### [~] E3 · Claude · Lokalisierung DE/EN, Texte prüfen (DE fertig in `GuideTexts` und `LookCatalog.germanNames`; EN wartet auf Entscheidung)
### [ ] E4 · Claude · Leistung messen (Instruments), Bericht in CHAT.md
### [ ] E5 · Codex · App-Store-Vorbereitung (Icons, Screenshots, Datenschutz-Angaben)

## Wartet auf Entscheidungen / Aufnahmen
- Pose-Funktion (F15), Effects (F21), Paper/Specs/Date (F22), Teilen (F26), Premium (F28), Import (F30), Menüs „3:4 ▾“, „Objektiv ▾“, „•••“.

## Erster Sucher · laufender Teilumfang

- **Branch:** `codex/kamerasucher`; vereinbart mit Claude in PR #6.
- **B1a:** Videodatei, Echtzeitwiedergabe, Schleife, `.bufferingNewest(1)`, monotone Zeitstempel und gebündeltes synthetisches Testvideo.
- **B1-Teil:** Live-Vorschau der Rückkamera, Berechtigungsabfrage und Session-Lebenszyklus. Aufnahme, Zoomsteuerung, Blitz, Frontkamera und Fokus bleiben offen.
- **A3/B2/C4-Teil:** 3:4-Sucher, Raster, Scanzeichen, Zielrahmen, Führungslinie, Hinweise und Bereit-Pille. Demo nutzt echte Zustandslogik, aber vorgegebene Motivkoordinaten, keine Bildanalyse.
- **Noch offen:** echte C1/C3-Anbindung, Core Motion, vollständige Komponenten-/Snapshot-Abdeckung und Gerätetest. Aufgaben deshalb weiter `[~]`.
