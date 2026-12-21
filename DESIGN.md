# DESIGN – Design-System

Werte aus den Videos gemessen (888 px Bildbreite = 444 pt bei 2×; das Gerät ist ein iPhone mit ~430 pt Breite). Alle Maße in **pt**. Kennzeichnung **[S]/[T]/[V]** wie in ANALYSE.md. Werte mit [V] dürfen nach Prüfung mit neuen Aufnahmen angepasst werden, sonst nicht.

## 1. Grundprinzipien [S]
- Durchgehend dunkle Oberfläche, Foto im Mittelpunkt.
- **Eine** Akzentfarbe (Gelb) für Auswahl, Ziel und Hauptaktion.
- Grün nur für „Ziel erreicht“.
- Kurze, freundliche Hinweistexte unter dem Sucher statt Dialogen.
- Keine Navigationsleiste, keine Tab-Bar: die App hat zwei Hauptscreens.

## 2. Farben

| Token | Wert | Verwendung |
|---|---|---|
| `bg` | #000000 | Hintergrund aller Screens [S] |
| `surface` | #1C1C1E | Tab-Leiste, Zoomleiste (mit 70 % Deckkraft über dem Bild) [S] |
| `surfaceRaised` | #3A3A3C | aktiver Tab, Knopfkreise [S] |
| `textPrimary` | #FFFFFF | Titel, aktiver Tab [S] |
| `textSecondary` | #8E8E93 | inaktive Tabs, Look-Namen, Hinweis im Leerlauf [S] |
| `accent` | #F5D90A | Save, Auswahlrahmen, Zielrahmen, aktiver Zoom, Hinweistexte während der Führung [S, Wert genähert] |
| `onAccent` | #1A1A00 | Text/Haken auf Save [S] |
| `accentMuted` | `accent` 20 % | Hintergrund des ✦- und ↻-Knopfs [S] |
| `success` | #34C759 | Fadenkreuz und Text bei „Bereit“ [S, Wert genähert] |
| `gridLine` | #FFFFFF 30 % | Drittel-Raster [S] |
| `frameWhite` | #FFFFFF | Fotorahmen [S] |
| `captionStrong` | #111111 | Kameramodell in der Bildunterschrift [S] |
| `captionMuted` | #8A8A8A | „Shot on“-Teile und EXIF-Zeile [S] |
| `dot` | `accent` | Punkte an Tabs [S] |

## 3. Schrift
System-Schrift (SF Pro) [S]. Dynamic Type unterstützen, aber Layout bei „Groß“ testen.

| Token | Größe / Gewicht | Verwendung |
|---|---|---|
| `tab` | 15 / Semibold (aktiv), Regular (inaktiv) | Looks, Adjust, … |
| `lookName` | 12 / Medium, GROSSBUCHSTABEN, Laufweite +0,5 | Look-Namen |
| `hint` | 13 / Regular | Hinweistext unter dem Sucher |
| `zoom` | 13 / Semibold | Zoomwerte |
| `pill` | 13 / Medium | Motivname-Pille |
| `button` | 17 / Semibold | Save |
| `countdown` | 40 / Bold | Countdown im manuellen Rahmen und beim Selbstauslöser (Suchermitte) |
| `captionModel` | 3,2 % der Rahmenbreite / Semibold | Kameramodell |
| `captionExif` | 2,3 % der Rahmenbreite / Regular, Ziffern gleich breit | EXIF-Zeile |

## 4. Abstände und Radien

| Token | Wert |
|---|---|
| Rand links/rechts Sucher | 20 [S] |
| Abstand Leiste ↔ Sucher | 8 [S] |
| Abstand Sucher ↔ Hinweis | 14 [S] |
| Radius Zoom-Knopf | Kreis, Ø 34 [S] |
| Radius Zoomleiste | Kapsel [S] |
| Radius Zielrahmen | 8, Strich 3 [S] |
| Radius Look-Kachel | 10, Kachel 76 × 100 [S] |
| Abstand Look-Kacheln | 16 [S] |
| Auswahlrahmen Look | 3, `accent`, 4 pt Abstand zum Bild [S] |
| Tab-Leiste | Höhe 36, Radius Kapsel, Innenabstand 4 [S] |
| Save-Knopf | 110 × 44, Radius Kapsel [S] |
| Auslöser | Ø 72 außen, Ring 4, innen Ø 60 [S] |
| ✦-Knopf | Ø 48 [S] |

## 5. Fotorahmen (Frames)
- **White** [S]: Rand oben/links/rechts 2,5 % der Bildbreite, unten 12 %. Bildunterschrift vertikal mittig im unteren Rand.
  - Zeile 1: „Aufgenommen mit **‹Modell›** ‹Hersteller›“ [S, eigener Text statt „Shot on“].
  - Zeile 2: „‹Brennweite›mm   f/‹Blende›   1/‹Zeit›s   ISO‹ISO›“ [S].
  - Abstand zwischen Zeile 1 und 2: 0,6 × Schriftgröße von Zeile 2; beide Zeilen zusammen mittig im unteren Rand (freigegeben 2026-12-17).
- **Original** [S Name]: ohne Rahmen.
- **Paper**, **Specs**, **Date** [S Namen, V Aussehen]: Gestaltung erst nach neuen Aufnahmen festlegen. Eigene Bezeichnungen auf Deutsch [V]: Papier, Daten, Datum.

## 6. Komponenten

| Komponente | Zustände |
|---|---|
| `ZoomBar` | normal, aktiv (gelb), Zwischenwert (z. B. „1.8×“ in Gelb an der nächsten Stelle) |
| `ScanButton` | idle (eigener Scan-Marker `ScanMark`, Ecken mit Punkt), scanning (×), ready (↻), disabled |
| `ShutterButton` | normal, gedrückt (innen 90 %), auslösend |
| `LastPhotoThumb` | Bild 48 × 48 pt (wie `scanDiameter`), Radius 8, mit Look und Rahmen; Trefferfläche 56 × 56 pt; ausgeblendet ohne gespeichertes Foto, gesperrt während Countdown, Aufnahme und Rahmenziehen |
| `TimerButton` | aus (Symbol `textPrimary`), an (Symbol und „3 s“ 13 / Semibold in `accent`), gesperrt während Countdown und Aufnahme; Trefferfläche 44 × 44 pt, 8 pt unter dem Hinweistext |
| `HintLabel` | neutral (grau/weiß), Führung (gelb), Erfolg (grün) – Text wechselt mit Überblendung |
| `TargetFrame` | sichtbar, bewegt, Treffer (ausblenden) |
| `ManualFrame` | beim Ziehen; danach offen zur Korrektur (DECISIONS.md „Manueller Rahmen korrigierbar (F12)“): Rahmen verschieben, Griffe rechts und unten ändern Breite bzw. Höhe unabhängig, Griff unten rechts beide; nach „Annehmen“ eingerastet mit Countdown. Maße wie `TargetFrame` (Radius 8, Strich 3, `accent`), Griffe als Kreise 12 pt in `accent`, Trefferbereich 44 pt um die jeweilige Kante |
| `ManualActions` | solange der gezogene Rahmen offen ist: „Ablehnen“ (`textPrimary`), „Annehmen“ (`accent`); Subheadline Bold, Abstand 12, Höhe ≥ 44 pt; ersetzt den `TimerButton` wie `ProposalActions` |
| `ProposalFrame` | Vorschlag nach dem Scan (DECISIONS.md 2026-12-21): Rahmen des Ausschnitts, Radius 8, Strich 2, `accent`, steht still bis zur Entscheidung; keine Linie, kein Pfeil |
| `ProposalActions` | „Ablehnen“, „Neu scannen“ (`textPrimary`), „Annehmen“ (`accent`); Subheadline Bold, Abstand 12, Höhe ≥ 44 pt; ersetzt den `TimerButton` unter dem Hinweistext, solange der Vorschlag offen ist |
| `GuideLine` | gestrichelt, `accent`, 2 pt, Strichlänge 6/4 |
| `LevelIndicator` | schief (gelb), gerade (grün), mit Fadenkreuz |
| `FocusMarker` | Quadrat 60 × 60 pt, Radius 6, Kontur `accent` 2 pt, am Tippunkt; nur bei laufender Rückkamera, nicht in Demo, Aufnahme oder Fotovorschau |
| `SubjectPill` | „Motiv“, „Motiv · Bereit“ |
| `SegmentedTabs` | 4 Tabs, aktiver Tab, Punkt-Badge |
| `LookTile` | laden (Ladekreis), normal, ausgewählt (+ Regler-Symbol) |
| `PrimaryPillButton` | Save |
| `GhostButton` | Delete, Rückgängig, Wiederholen (aktiv/inaktiv) |

## 7. Bewegung und Interaktion

| Ereignis | Animation | Dauer / Kurve |
|---|---|---|
| Hinweistext wechselt | Überblendung | 0,2 s, easeInOut |
| Zielrahmen folgt Bewegung | Position/Größe weich nachgeführt | Feder, Antwort 0,25 s, keine Überschwinger |
| Auto-Zoom | stufenlos | ~1,0 s, easeInOut [S] |
| Ziel erreicht | Rahmen blendet aus, Pille erscheint, Farbe gelb → grün | 0,25 s + Haptik Erfolg |
| ✦ → × → ↻ | Symbol-Überblendung | 0,2 s |
| Auslösen | Bild dunkelt auf ~30 % ab und wieder auf | 0,15 s + 0,15 s, Haptik mittel |
| Kamera → Editor | Foto skaliert vom Sucher in den Rahmen, Steuerelemente blenden ein | 0,45 s, Feder |
| Look wechseln | Kachel scrollt zur Mitte, Vorschau überblendet | 0,2 s |
| Countdown | Zahl skaliert 1,2 → 1,0 und blendet aus | je 1 s |
| Tippen auf Sucher | `FocusMarker` erscheint ohne Animation, neuer Tipp ersetzt ihn | sichtbar 0,85 s |

Alle Animationen ruhig, ohne Überschwingen. „Bewegung reduzieren“ in iOS beachten (dann nur Überblendungen).

## 8. Assets
- App-Icon, Logo, Funkel-Symbol: **eigene** Gestaltung nötig.
- Symbole sonst aus SF Symbols (Blitz, Uhr, Kamera wechseln, Papierkorb, Pfeile, Haken).
- Looks: eigene LUTs (3D-Farbtabellen) mit eigenen Namen.
