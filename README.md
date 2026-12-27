# Kamera-Projekt

Eigene iOS-Kamera-App für den deutschen Markt. Der endgültige Markenname und die Bundle-ID stehen noch aus. Anforderungen und Aufteilung: `PRD.md`, `TASKS.md`, `AGENTS.md` und `CHAT.md`.

## In Xcode starten

`App/Camera.xcodeproj` öffnen, Schema **Camera** und einen verfügbaren iPhone-Simulator ab iOS 17 auswählen, dann ⌘R. Voraussetzung: Xcode mit Swift 6, bestätigte Ersteinrichtung und installierte iOS-Simulator-Laufzeit.

Der Simulator zeigt ein eigenes 12-Sekunden-Testvideo. Der Scan-Knopf startet die vorgegebene Demo-Führung: Motiv rechts → Mitte/Bereit → Verlust → erneut scannen. Die Koordinaten stammen aus der Testszene, nicht aus KI-Bildanalyse. Abbrechen und erneut Scannen funktionieren über den Zustandsautomaten aus `SceneGuide`.

Auf einem iPhone wird nach Kameraberechtigung die Live-Vorschau der Rückkamera angezeigt. Dafür ein eigenes Signing-Team in Xcode auswählen. Auf dem Gerät nutzt der Scan die Vision-Analyse. Für das Testvideo auf dem iPhone dient `--demo-camera`, für Vision auf dem Testvideo zusätzlich `--vision-demo`.

## Prüfen

```sh
swift test --package-path Packages
xcrun simctl list devices available
xcodebuild -project App/Camera.xcodeproj -scheme Camera \
  -destination 'platform=iOS Simulator,id=<verfügbare UDID>' \
  -resultBundlePath Camera.xcresult CODE_SIGNING_ALLOWED=NO build test
```

Die Pakettests prüfen unter anderem Führungszustände, Verlustfristen, Video-Schleifen, Zeitstempel, Rückstau bei langsamen Verbrauchern und Neustart der Quelle. UI-Tests prüfen Start, Scan/Bereit/Verlust/erneuten Scan und Hintergrundwechsel. Screenshots liegen im Ergebnisbundle. Pixeltests prüfen unter anderem die acht EXIF-Ausrichtungen in Vorschau und Export. Die folgenden Hardwaretests stehen noch aus.

Für die B2-Layoutprüfung auf dem Mac startet `python3 Tests/viewfinder_snapshots.py` den Suchertest nacheinander auf iPhone SE (3. Generation), iPhone 15 und iPhone 15 Pro Max. Alle drei Simulatoren müssen unter derselben iOS-Version ab 17 verfügbar sein. Fehlende Geräte lassen sich in Xcode unter „Window → Devices and Simulators → Simulators“ hinzufügen. Bei einem fehlgeschlagenen Test laufen die übrigen Geräte weiter. Am Ende nennt das Skript alle betroffenen Modelle und Logdateien und beendet sich mit Fehlerstatus. Im ausgegebenen temporären Ordner je Gerät die Datei `.xcresult` in Xcode öffnen und „Sucher – Leerlauf“ auf abgeschnittene Hinweise und verdeckte Bedienelemente prüfen.

Das kleine Video ist als Paketressource enthalten. Auf macOS lässt sich eine neue Datei ohne zusätzliche Programme erzeugen:

```sh
swift Tests/Fixtures/generate-native.swift /tmp/guidance.mp4
```

Alternative mit FFmpeg: `Tests/Fixtures/generate.sh`. Beide erzeugen ausschließlich eigene synthetische Formen; Referenzbilder werden nicht in die App eingebunden.

## Gerätetest auf dem iPhone

Für B1, D1 und D5 das Camera-Schema ohne Demo- oder Testargumente starten. Ein Blatt mit Pfeil nach oben und Schrift vor einer seitlichen Lichtquelle verwenden. Je Fall nur iOS-Version, Gerätemodell, Ergebnis und Abweichungen dokumentieren. Keine privaten Fotos, Standorte oder vollständigen Metadaten hochladen. Nicht unterstützte Funktionen separat kennzeichnen.

- [ ] **Rückkamera** Jede angebotene Zoomstufe wählen. Bildausschnitt und ausgewählte Stufe müssen zusammenpassen. Auf helle und dunkle Bereiche tippen und die Belichtungsreaktion prüfen.
- [ ] **Kamerawechsel** Zur Frontkamera wechseln und zurück. Beide Vorschauen müssen weiterlaufen. Auf beiden Seiten links und rechts fokussieren. Je ein Foto aufnehmen und die Position des Pfeils sowie die Spiegelung der Schrift in Sucher, Editor und Export vergleichen.
- [ ] **Blitz** Auf der Rückkamera bei wenig Licht mit Aus, Ein und Auto fotografieren, soweit angeboten. Aus darf keinen Blitz auslösen. Bei Ein die Auslösung prüfen und bei Auto die Entscheidung protokollieren.
- [ ] **Scan und Aufnahme** Eine Führung starten, abbrechen und erneut scannen. Nach dem Abbruch muss eine freie Aufnahme ohne übernommene Look-Empfehlung möglich sein.
- [ ] **Export** Den [vollständigen D5-Test](docs/INSTALLATION.md#d5--speichern-auf-dem-iphone-prüfen) durchführen. Er umfasst den Umgang mit verweigertem Fotozugriff, erneutes Speichern und eine zweite Aufnahme im Querformat. Nach jedem erfolgreichen Speichern die Rückkehr zum Sucher prüfen.
- [ ] **Ausrichtung und EXIF** Ergänzend zu D5 die Bildmaße beider Aufnahmen prüfen. Beim Foto mit weißem Rahmen ISO und Belichtungszeit aus der Infoansicht mit der Rahmenbeschriftung vergleichen, sofern angezeigt. Kleine Rundungsunterschiede sind in Ordnung.

## Zusammenarbeit

Codex: Kamera, Simulator, Designsystem und UI. Claude: Bildanalyse und Führungslogik. Übergaben und Gegenprüfung laufen über GitHub-PRs; aktueller Teilumfang steht in `TASKS.md`. Vor einem Merge sind Gegenprüfung und erfolgreiche relevante Tests erforderlich.
