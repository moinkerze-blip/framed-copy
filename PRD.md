# PRD – Produktanforderungen

Grundlage: [ANALYSE.md](ANALYSE.md). Kennzeichnung: **[S]** im Video gesehen, **[T]** teilweise gesehen, **[V]** Vermutung / offen.

## 1. Überblick

Eine Kamera-App für iPhone, die beim Fotografieren hilft:

1. Die App erkennt die Szene und **schlägt einen besseren Bildausschnitt vor**.
2. Sie **führt die Person** mit Rahmen, Pfeil und kurzen Texten dorthin und zoomt automatisch.
3. Nach dem Auslösen zeigt sie das Foto **in einem weißen Rahmen mit Kameradaten** und bietet **Looks** (Farbstile) an.
4. Mit einem Tipp wird das gerahmte Foto gespeichert.

Zielgruppe [V]: Menschen, die mit dem Handy fotografieren, aber keine Fotokenntnisse haben und schnell ein schönes, teilbares Bild wollen. Erste Version für den deutschen Markt.

### Marke
- Eigener Name, eigenes Logo, eigene Looks und eigene Texte. Der Name „Framed“ und die Look-Namen der Referenz werden **nicht** übernommen.
- Oberfläche auf Deutsch, Englisch als zweite Sprache [V – bitte bestätigen].

### Erfolg der ersten Version [V – bitte bestätigen]
- 80 % der Testpersonen schaffen ohne Erklärung: scannen → Ziel erreichen → auslösen → speichern.
- Vom Tippen auf ✦ bis zum ersten Vorschlag höchstens 2 s auf iPhone 13 oder neuer.
- Sucher läuft mit 60 fps, Editor-Vorschau reagiert in unter 100 ms auf Look-Wechsel.
- Keine Abstürze in 100 Testaufnahmen.

## 2. Funktionsliste

| ID | Funktion | Quelle | Priorität |
|---|---|---|---|
| F1 | Live-Kamera mit 3:4-Sucher, Drittel-Raster | [S] | Muss |
| F2 | Wasserwaage (gelb → grün bei gerader Haltung) | [S] | Muss |
| F3 | Zoomleiste .5x/1x/2x/4x/8x, nur vorhandene Objektive, Anzeige von Zwischenwerten | [S] | Muss |
| F4 | Kamera wechseln (vorne/hinten) | [S] Symbol | Muss |
| F5 | Blitz an/aus/auto | [S] Symbol, [V] Menü | Muss |
| F6 | Seitenverhältnis wählen (3:4 sichtbar; weitere [V]) | [T] | Muss |
| F7 | ✦ KI-Scan: Szene analysieren, Motiv benennen, Ausschnitt vorschlagen | [S] | Muss |
| F8 | Führung: Zielrahmen, gestrichelte Linie, Richtungstext, Tracking beim Schwenken | [S] | Muss |
| F9 | Automatischer Zoom auf den vorgeschlagenen Ausschnitt | [S] | Muss |
| F10 | Zustand „Ready“ mit grüner Rückmeldung und kurzem Lichttext | [S] | Muss |
| F11 | Scan abbrechen (×) und neu scannen (↻) | [S] | Muss |
| F12 | Manueller Rahmen: Rahmen aufziehen, Countdown, Zoom auf Ausschnitt | [S] | Muss |
| F13 | Auslösen mit Abdunkel-Effekt und Haptik | [S] / [V] Haptik | Muss |
| F14 | Timer | [S] Symbol, [V] 3 s/10 s | Muss |
| F15 | Pose-Funktion (Personen-Symbol) | [S] Symbol, Funktion unbekannt | **offen** |
| F16 | Miniatur des letzten Fotos, öffnet das Foto im Editor | [T] | Muss |
| F17 | Editor: Foto mit Rahmen und EXIF-Bildunterschrift | [S] | Muss |
| F18 | Looks: Vorschaubilder, Auswahl, Stärke-Regler | [S] / [V] Regler | Muss |
| F19 | Empfohlener Look beim Öffnen vorausgewählt | [S] / [V] Logik | Soll |
| F20 | Tab Adjust (Belichtung, Kontrast, … – Umfang offen) | [S] Tab, [V] Inhalt | Muss, Inhalt offen |
| F21 | Tab Effects (Inhalt offen) | [S] Tab, [V] Inhalt | **offen** |
| F22 | Tab Frames: Original, White, Paper, Specs, Date | [S] alt / [V] neu | Muss |
| F23 | Rückgängig / Wiederholen | [S] | Muss |
| F24 | Delete: Aufnahme verwerfen | [S] | Muss |
| F25 | Save: gerahmtes Bild in Fotomediathek speichern | [S] Knopf, [V] Ziel | Muss |
| F26 | Teilen | nicht gesehen | **offen** |
| F27 | Onboarding, Berechtigungen | nicht gesehen | Muss (technisch nötig), Gestaltung offen |
| F28 | Premium / Abo | nicht gesehen | **offen** |
| F29 | Einstellungen („•••“) | [S] Symbol, Inhalt offen | Muss, Inhalt offen |
| F30 | Foto aus Mediathek importieren | nicht gesehen | **offen** |

**Regel:** Alles mit „offen“ wird erst gebaut, wenn das Team es entschieden oder weitere Aufnahmen geliefert hat. Bis dahin wird das Bedienelement **nicht angezeigt** (keine toten Knöpfe).

## 3. Anforderungen je Funktion

### F7–F10 KI-Scan und Führung
- Tippen auf ✦ startet die Analyse des aktuellen Sucherbildes. Knopf wird ×, Text „Suche dein Motiv…“ (gelb).
- Ergebnis: Motivname (2–4 Wörter, Kleinbuchstaben), Zielausschnitt (normiertes Rechteck im Sucher), Zielzoom, kurzer Lichttext.
- Der Zielrahmen wird auf das Bild gelegt und folgt der Bewegung des Handys (Tracking, 30–60 Hz).
- Richtungstext nach Lage des Rahmens: „Schwenke nach rechts & unten“ usw.; Pfeil am Rahmen zeigt dieselbe Richtung.
- Ist der Rahmen mittig genug (Abweichung < 4 % der Breite) und gerade (< 1,5°), springt die App auf **Ready**: Rahmen blendet aus, grünes Fadenkreuz, Pille „‹Motiv› · Bereit“, Knopf wird ↻, Haptik „Erfolg“.
- Verlässt die Person das Ziel wieder, zurück in den Führungszustand.
- × bricht ab und setzt Zoom auf den letzten manuellen Wert zurück.
- Ohne Netz muss der Scan funktionieren (Grundfunktion auf dem Gerät). Ob für Motivname und Lichttext zusätzlich ein Cloud-Modell genutzt wird, ist eine offene Entscheidung (siehe ARCHITECTURE.md).

### F12 Manueller Rahmen
- Finger auf dem Sucher ziehen → gelber frei rechteckiger Motivrahmen mit Griffen rechts und unten. Text „Rahmen aufziehen.“
- Loslassen → Rahmen verschieben oder Breite und Höhe unabhängig anpassen → Annehmen → Countdown 2, 1 → Kamera zoomt so, dass der gesamte Ausschnitt im 3:4-Foto bleibt, und führt wie bei F8.
- Zu kleiner Rahmen (größer als maximaler Zoom) → Rahmen wird auf das Maximum begrenzt.

### F17–F25 Editor
- Öffnet sich direkt nach der Aufnahme mit Übergangsanimation.
- Alle Änderungen sind nicht-destruktiv; das Original bleibt erhalten bis Save oder Delete.
- Save rendert in voller Auflösung: Foto + Look + Anpassungen + Rahmen + Bildunterschrift, speichert als HEIC oder JPEG mit EXIF und zeigt eine kurze Bestätigung.
- Delete fragt nach [V] und verwirft die Aufnahme.

## 4. Nicht-Ziele der ersten Version
- Video, Live Photos, RAW-Bearbeitung, soziale Funktionen, Konten, Cloud-Galerie.
- Android (siehe ARCHITECTURE.md, offene Frage).

## 5. Rechtliches
- Keine Assets, Texte, Look-Namen, Icons oder Markennamen der Referenz übernehmen.
- Datenschutz: Bilder bleiben auf dem Gerät. Falls ein Cloud-Modell genutzt wird, Einwilligung und Datenschutzerklärung nach DSGVO nötig.
- Apple-Logo/Markennamen in der Bildunterschrift: nur Text aus den EXIF-Daten, kein Logo.
