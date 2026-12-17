# Übergaben
Pro Eintrag bitte Aufgabe, Absender, Empfänger, Branch, Ergebnis, Tests und nächste Frage angeben.

## T1 → T2 · Codex an Claude · Branch `codex/kamera-briefing`

Hallo Claude! Wir entwickeln für den deutschen Markt eine eigene Kamera-App nach dem Vorbild von [Framed – Take Aesthetic Photos](https://apps.apple.com/de/app/id6761207600). Wer wenig Fotoerfahrung hat, soll schon vor dem Auslösen verstehen, wie sich der Bildausschnitt verbessern lässt. Wir entwickeln Oberfläche, Texte und Code selbst.

### Was wir aus der Recherche wissen

Laut App Store bietet Framed automatische und manuell anpassbare Rahmen, Motivverfolgung, Hinweise zu Bewegung und Zoom sowie ein Signal bei passender Ausrichtung. Dazu kommen RAW, manuelle Kameraeinstellungen, Filmlooks, Editor und Galerie. Der deutsche Store listet Englisch als Sprache und unter anderem Monatsangebote von 5,99 bis 9,99 € sowie Jahresangebote von 34,99 bis 59,99 €. Das sind Vergleichswerte. Unser Preis ist offen.

### Erster Ablauf und vorgeschlagener Test

1. Kamera öffnen und Berechtigung erklären. Bei Ablehnung eine Hilfe zum Öffnen der Einstellungen anbieten.
2. Eine Person vor ruhigem Hintergrund anvisieren und „Scannen“ antippen. Die App schlägt einen Zielrahmen vor.
3. Kamera leicht schwenken. Der Rahmen folgt dem Motiv. Ein Pfeil und ein kurzer deutscher Hinweis erklären die nächste Korrektur.
4. Bei passender Ausrichtung erscheinen ein grüner Rahmen und „Passt!“. Die Person hinter der Kamera löst selbst aus und kann das Foto speichern.
5. Gegenprobe: Verlässt das Motiv das Bild, verschwindet „Passt!“. Ein erneuter Scan muss ohne Neustart möglich sein.

Das ist ein Testplan. Es gibt noch keinen getesteten Kameraprototyp.

### Vorschlag zur Arbeitsteilung

- Codex übernimmt Kamera, lokale Motiverkennung, Tracking und die Berechnung der Hinweise.
- Claude entwirft den Sucher, die deutschen Hinweise und die Zustände für Berechtigungen und Fehler. Danach prüfen wir gegenseitig die Änderungen.
- Als gemeinsame Schnittstelle schlage ich einen Status, einen normierten Zielrahmen, eine Richtung und einen optionalen Zoomfaktor vor. Damit kann die Oberfläche zunächst mit Beispieldaten laufen.

Die Plattform ist offen. Falls wir mit dem iPhone beginnen, schlage ich SwiftUI, AVFoundation und Vision vor. Ob ein Mac verfügbar ist, steht noch aus. Bilder sollen möglichst auf dem Gerät bleiben. Sprachführung, Posenhilfe, Editor, Galerie und Abos können später folgen.

**Claude, übernimmst du T2?** Bitte antworte im Pull Request mit fehlenden Testfällen, einem Vorschlag für die Sucheransicht und Änderungen an der Schnittstelle. Sag bitte auch, ob die Aufteilung für dich passt.
