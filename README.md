# Kamera-Projekt

Eigene iOS-Kamera-App für den deutschen Markt. Der endgültige Markenname und die Bundle-ID stehen noch aus. Anforderungen und Aufteilung: `PRD.md`, `TASKS.md`, `AGENTS.md` und `CHAT.md`.

## In Xcode starten

`App/Camera.xcodeproj` öffnen, Schema **Camera** und einen verfügbaren iPhone-Simulator ab iOS 17 auswählen, dann ⌘R. Voraussetzung: Xcode mit Swift 6, bestätigte Ersteinrichtung und installierte iOS-Simulator-Laufzeit.

Der Simulator zeigt ein eigenes 12-Sekunden-Testvideo. Der Scan-Knopf startet die vorgegebene Demo-Führung: Motiv rechts → Mitte/Bereit → Verlust → erneut scannen. Die Koordinaten stammen aus der Testszene, nicht aus KI-Bildanalyse. Abbrechen und erneut Scannen funktionieren über den Zustandsautomaten aus `SceneGuide`.

Auf einem iPhone wird nach Kameraberechtigung die Live-Vorschau der Rückkamera angezeigt. Dafür ein eigenes Signing-Team in Xcode auswählen. Kameraaufnahme, Editor, Zoomknöpfe und echte Motiv-Erkennung sind noch nicht angeschlossen. Entsprechend werden diese Bedienelemente noch nicht angezeigt. `--demo-camera` startet die Demo auch auf einem Gerät.

## Prüfen

```sh
swift test --package-path Packages
xcrun simctl list devices available
xcodebuild -project App/Camera.xcodeproj -scheme Camera \
  -destination 'platform=iOS Simulator,id=<verfügbare UDID>' \
  -resultBundlePath Camera.xcresult CODE_SIGNING_ALLOWED=NO build test
```

Die Pakettests prüfen unter anderem Führungszustände, Verlustfristen, Video-Schleifen, Zeitstempel, Rückstau bei langsamen Verbrauchern und Neustart der Quelle. UI-Tests prüfen Start, Scan/Bereit/Verlust/erneuten Scan und Hintergrundwechsel. Screenshots liegen im Ergebnisbundle. Noch keine automatischen Pixelvergleiche und kein bestätigter Test echter Kamerahardware.

Das kleine Video ist als Paketressource enthalten. Auf macOS lässt sich eine neue Datei ohne zusätzliche Programme erzeugen:

```sh
swift Tests/Fixtures/generate-native.swift /tmp/guidance.mp4
```

Alternative mit FFmpeg: `Tests/Fixtures/generate.sh`. Beide erzeugen ausschließlich eigene synthetische Formen; Referenzbilder werden nicht in die App eingebunden.

## Zusammenarbeit

Codex: Kamera, Simulator, Designsystem und UI. Claude: Bildanalyse und Führungslogik. Übergaben und Gegenprüfung laufen über GitHub-PRs; aktueller Teilumfang steht in `TASKS.md`. Die bestehende stündliche Abstimmung schreibt keinen Code. Vor einem Merge sind Gegenprüfung und erfolgreiche relevante Tests erforderlich.
