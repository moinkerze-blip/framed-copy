# Videoanalyse der Referenz (Phase 1)

Stand: 17.12.2026 · Autor: Claude Code

## 0. Was die Videos tatsächlich zeigen

Es gibt drei Bildschirmaufnahmen (888 × 1920 px, 60 fps, iPhone):

| Nr. | Datei (Kurzname) | Länge | Inhalt |
|---|---|---|---|
| V1 | `ScreenRecording_12-30-21` | 11,7 s | Palmen bei Sonnenuntergang: KI-Scan, Zielrahmen, Auslösen, Editor mit Looks |
| V2 | `ScreenRecording_12-30-47` | 12,1 s | Häuser am Meer: KI-Scan mit Richtungshinweis, Auslösen, Editor mit Looks und Rahmenstil (ältere App-Version) |
| V3 | `ScreenRecording_12-31-37` | 5,7 s | Roter Sportwagen: Rahmen von Hand aufziehen, Countdown, Auto-Zoom, Editor |

**Wichtig für alle weiteren Dokumente:**

1. Alle drei Aufnahmen sind **abgefilmte TikTok-Werbevideos des Kontos „Framed App“**. Über der App liegen die TikTok-Suchleiste, Like-, Kommentar- und Teilen-Leiste rechts, Kontoname, Beschreibung, Kommentarfeld unten sowie Werbetexte („yours better? drop it below“, „New iPhone Duo camera is 🐐“).
2. Der untere Bereich der App (Auslöser, Galerie, Werkzeugleisten) ist teilweise verdeckt. Werte in diesem Bereich sind deshalb weniger sicher.
3. Die Videos sind geschnitten. Übergänge zwischen Screens können Schnitte sein und nicht App-Animationen.
4. **V2 zeigt eine ältere App-Version** als V1 und V3 (andere Zoomleiste, kein Tab-Umschalter im Editor, andere Symbole oben). Wir orientieren uns an V1/V3 (neuere Version) und verwenden V2 nur ergänzend.
5. Farben wurden aus komprimierten Videobildern gemessen. Sie sind Näherungswerte.

Schlüsselbilder: [docs/referenz/](docs/referenz/README.md).

### Kennzeichnung

- **[S] Gesehen**: im Video eindeutig erkennbar.
- **[T] Teilweise**: erkennbar, aber verdeckt, unscharf oder nur kurz.
- **[V] Vermutung**: abgeleitet, nicht im Video zu sehen.

## 1. Gefundene Screens

Nur **zwei Screens** sind in den Videos zu sehen:

1. **Kamera** (mit drei Zuständen: Leerlauf, KI-Scan/Führung, manueller Rahmen)
2. **Editor** direkt nach der Aufnahme (Looks, Rahmen, Speichern)

**Nicht** zu sehen sind: Onboarding, Berechtigungsabfragen, Paywall/Premium, Einstellungen, Galerie/Fotoverlauf, Fotoimport aus der Mediathek, Teilen-Dialog, Inhalte der Tabs Adjust und Effects, Menü „•••“, Seitenverhältnis-Auswahl, Timer- und Posen-Funktion im Einsatz.

## 2. Kamera-Screen im Detail

### 2.1 Obere Leiste (V1, V3 erstes Bild, bevor TikTok die Suchleiste einblendet)
- [S] Links: Zurück-Pfeil „‹“. [V] Möglicherweise gehört er zu TikTok, nicht zur App.
- [S] Hochformat-Symbol (Smartphone-Umriss) + Text **„3:4“** + kleiner Pfeil nach unten → Auswahl des Seitenverhältnisses.
- [S] Blitz-Symbol, durchgestrichen (Blitz aus).
- [S] Blenden-/Objektiv-Symbol mit kleinem Pfeil nach unten. [V] Auswahl von Objektiv oder Aufnahmemodus.
- [S] „•••“ Mehr-Menü ganz rechts.
- [T] V2 (alte Version): gelbes 2×2-Kachelsymbol links und Sonnensymbol rechts. [V] Galerie bzw. Belichtung.

### 2.2 Sucher
- [S] Seitenverhältnis 3:4, volle Breite mit ca. 20 px Rand (bei 444 pt Breite ≈ 20 pt), oben direkt unter der Leiste. Ecken nicht sichtbar gerundet.
- [S] Drittel-Raster: 2 senkrechte und 2 waagerechte dünne Linien, weiß mit geringer Deckkraft (~30 %).
- [S] **Wasserwaage**: waagerechte Linie in der Mitte (ca. 40 % der Sucherbreite). Gelb, wenn schief; mit kleinem Fadenkreuz „+“ in der Mitte; wird **grün**, wenn das Ziel erreicht ist (V2, V3).
- [S] **Zoomleiste im Sucher unten** (V1, V3): dunkle halbtransparente Kapsel mit runden Knöpfen `.5x  1x  2x  4x  8x | ⟲` (Kamera wechseln). Aktiver Wert gelb auf dunklem Kreis. Bei automatischem Zoom zeigt die Leiste Zwischenwerte wie **„1.8×“** oder **„2.8×“** in Gelb an der passenden Stelle.
- [T] V2 (alte Version): Zoomleiste `.5x 1x 2x 5x` unterhalb des Suchers, Zwischenwert „1.9×“.
- [S] Grauer Hinweis unter dem Sucher: **„Tap ✦ to scan a new scene“**.
- [S] Zwei Symbole unter dem Hinweis: Timer (Uhr) und Person/Pose (gehende Figur).

### 2.3 Untere Leiste (teilweise verdeckt)
- [S] Mitte: großer runder **Auslöser**, weiß mit Ring.
- [T] Links: kleine Miniatur des letzten Fotos. [V] Öffnet Galerie/letztes Foto.
- [S] Rechts: **✦-Knopf (KI-Scan)**: gelbe Funkel-Sterne auf dunkel-olivem Kreis.
  - während des Scans wird er zu **„×“** (Abbrechen) auf dunkelgrauem Kreis,
  - wenn der Vorschlag steht, zu **„↻“** (neu scannen) in Gelb auf dunkel-olivem Kreis.

### 2.4 KI-Scan und Bildführung (Kernfunktion)
Ablauf aus V1 (Zeiten ungefähr):

| Zeit | Zustand | Text unter dem Sucher | Farbe |
|---|---|---|---|
| 0–2,4 s | Leerlauf | „Tap ✦ to scan a new scene“ | grau |
| 2,5 s | ✦ getippt → × | „Finding your shot…“ | gelb |
| 3,5 s | Analyse | Label „subject“ kurz in der Bildmitte, „take the shot“ | weiß/grau |
| 3,8 s | Vorschlag erscheint | „Beautiful golden light, hold that frame.“ | weiß |
| 3,8–6,5 s | Nutzer schwenkt | Zielrahmen wandert zur Mitte, Zoom steigt auf 1.8× | – |
| 6,8 s | Ziel erreicht | Pille oben „sunlit palm trees · **Ready**“, Knopf wird ↻ | Ready gelb |
| 8,3 s | Auslöser | Bild wird dunkel (Auslöse-Effekt), Wechsel in den Editor | – |

Weitere gesehene Texte (V2, V3):
- „Hold still for best results“ (gelb)
- „Move your phone right & down“ (gelb) – Richtungshinweis
- „Centered — framing up…“ (gelb)
- „Framing your shot…“ (grün)
- „Beautiful light, stay there.“ (grün)
- „Size the frame. It locks when you let go.“ (gelb) – manueller Rahmen

Elemente der Führung:
- [S] **Zielrahmen**: gelbes abgerundetes Rechteck (Strich ca. 3 pt, Radius ca. 8 pt) im Seitenverhältnis des Fotos, zeigt den vorgeschlagenen Bildausschnitt.
- [S] **Beschriftung** am Rahmen unten rechts: Motivname klein in Weiß/Gelb, z. B. „sunlit palm trees“, „sunlit seaside rooftops“, mit kleinem Pfeil, der die Bewegungsrichtung zeigt (→, ↘, ↓).
- [S] **Gestrichelte gelbe Linie** von der Suchermitte zur Rahmenmitte.
- [S] Der Rahmen bewegt sich flüssig mit, wenn das Handy geschwenkt wird (Tracking), und wird größer, während der Zoom automatisch steigt.
- [S] Wenn Rahmen und Sucher übereinstimmen: Rahmen verschwindet, Wasserwaage + Fadenkreuz werden grün, Motivname wandert grün an das Motiv (V2) bzw. als Pille nach oben (V1).
- [S] Kleiner grüner Punkt im Bild (V1, oben links im Himmel). [V] Fokus-/Belichtungspunkt.

### 2.5 Manueller Rahmen (V3)
- [S] Nutzer zieht mit dem Finger einen gelben Rahmen auf; unten rechts ein runder gelber Griff.
- [S] Hinweis „Size the frame. It locks when you let go.“
- [S] Nach dem Loslassen Countdown „2“, „1“ in großer weißer Zahl über dem Rahmen.
- [S] Danach zoomt die Kamera auf den Ausschnitt (2.8×), Fadenkreuz grün.

### 2.6 Auslösen und Übergang zum Editor
- [S] Kurz nach dem Tippen wird das ganze Bild abgedunkelt (~0,25 s).
- [S] Das Foto erscheint mit weißem Rahmen im Editor; Looks-Leiste und Speichern-Knopf blenden ein. Dauer ca. 0,5 s.
- [T] Kurze Überblendung: der Sucher wird transparent, die Editor-Elemente liegen schon darunter. [V] Das Foto „schrumpft“ vom Sucher in den Rahmen.

## 3. Editor-Screen im Detail

### 3.1 Fotovorschau mit Rahmen
- [S] Foto auf weißem Rahmen (Polaroid-ähnlich): schmaler Rand oben/links/rechts (~2 % der Breite), breiter Rand unten (~12 %).
- [S] Bildunterschrift im unteren Rand, zentriert:
  - Zeile 1: „Shot on **iPhone 18 Pro** Apple“ – „Shot on“ und „Apple“ grau, Modell fett schwarz.
  - Zeile 2 (kleiner, grau): „43mm   f/1.8   1/8000s   ISO80“ – Brennweite, Blende, Belichtungszeit, ISO aus den EXIF-Daten.
- [S] Vorschau zentriert, ca. 70 % der Bildschirmbreite, oberhalb der Steuerung.

### 3.2 Tab-Umschalter (V1, V3)
- [S] Dunkle Kapsel mit vier Einträgen: **Looks · Adjust · Effects · Frames**.
- [S] Aktiver Tab: hellere graue Kapsel, weißer fetter Text. Inaktiv: grauer Text.
- [S] Kleiner gelber Punkt oben rechts an Adjust, Effects und Frames. [V] Kennzeichen „neu“ oder „hier gibt es etwas“.
- [V] Inhalte von Adjust, Effects, Frames sind nicht zu sehen.

### 3.3 Looks-Leiste
- [S] Waagerecht scrollbare Reihe von Vorschaubildern des eigenen Fotos (Hochformat, Radius ~10 pt), Name darunter in Großbuchstaben.
- [S] Gesehene Namen: **Original, CLEAN, HARBOR, DUSK, PRESS, ALB…, RELIC**.
- [S] Auswahl: gelber Rahmen (~3 pt), Name gelb, auf dem Bild ein Regler-Symbol (drei Schieberegler) → [V] erneutes Tippen öffnet die Stärke des Looks.
- [S] Beim Öffnen ist bereits ein Look gewählt (V1: DUSK, V2: CLEAN). [V] Die App empfiehlt passend zur Szene einen Look.
- [S] Vorschaubilder laden mit kleinem Ladekreis auf dunklem Feld und erscheinen dann (V2, V3).
- [S] Die gewählte Kachel steht mittig; die Reihe ist links und rechts angeschnitten.

### 3.4 Rahmenstil (nur V2, alte Version)
- [S] Kleine quadratische Symbole: **Original, White, Paper, Specs, Date**. „Specs“ ist gewählt (gelber Rahmen, gelber Text).
- [V] In der neuen Version liegt das im Tab **Frames**.
- [V] Bedeutung: Original = ohne Rahmen, White = weißer Rand, Paper = Papierstruktur, Specs = Rand mit Kameradaten, Date = Datumsstempel.

### 3.5 Untere Leiste
- [S] Links: **Delete** (Papierkorb-Symbol über/neben dem Text, grau).
- [S] Mitte: Rückgängig ↶ und Wiederholen ↷, grau (inaktiv).
- [S] Rechts: **„✓ Save“** – gelbe Kapsel, dunkler Text, Haken.
- [V] Nach Save wird in die Fotomediathek gespeichert und zur Kamera zurückgekehrt. Nicht im Video.

## 4. Gemessene Farben (Näherungswerte)

| Element | Messwert | Empfehlung |
|---|---|---|
| Hintergrund | #000000 | #000000 |
| Akzent (Save, Ready, Auswahl) | #C6BC31 … #FFE626 | #F5D90A |
| Ausgewählter Look-Name | #FFF891 (überstrahlt) | Akzent |
| Tab-Leiste Hintergrund | #1C171C | #1C1C1E |
| Aktiver Tab | #353235 | #3A3A3C |
| Inaktiver Text | #8C898C | #8E8E93 |
| Rahmen weiß | #FFFDFF | #FFFFFF |
| Erfolg (Fadenkreuz, Hinweis) | grün, nicht sauber messbar | #34C759 |
| ✦-Knopf Hintergrund | dunkles Oliv | Akzent mit 20 % Deckkraft |

## 5. Schrift
- [S] Serifenlose Systemschrift, sehr ähnlich SF Pro (iOS). Tab-Texte ~15 pt, Look-Namen ~12 pt Großbuchstaben mit leichter Laufweite, Hinweistexte ~13 pt, Bildunterschrift ~7–9 pt (im Rahmen skaliert).

## 6. Offene Lücken (siehe Rückfragen in CHAT.md)
Onboarding, Berechtigungen, Paywall, Einstellungen, Galerie, Import, Teilen, Adjust, Effects, Frames (neue Version), Seitenverhältnisse, Blitz, Objektiv-Menü, „•••“-Menü, Timer, Pose-Funktion, Verhalten nach Save, Delete-Bestätigung.
