# framed-copy
framed app kopiren für deutschen markt

## Start
Legt in PLAN.md fest, was die erste Version können soll. Startet dann Codex im Projekt mit „Übernimm T1 und schreibe eine Übergabe für Claude“. Öffnet anschließend denselben aktuellen Branch in Claude Code und gebt „Prüfe T1 und ergänze CHAT.md“ ein.

Beide müssen ihre Änderungen über Git teilen. Die Dateien starten keine automatischen Sitzungen.

## iOS entwickeln

Mit Xcode 16 oder neuer auf macOS öffnen: `open App/Camera.xcodeproj`. Das Schema **Camera** und einen iPhone-Simulator ab iOS 17 auswählen. Mit ⌘R starten und mit ⌘U den Starttest ausführen. In A1 ist die Ansicht absichtlich schwarz. Der Test prüft die Ansicht und hängt einen Screenshot zur Sichtkontrolle an. Die App greift noch nicht auf die Kamera zu.

Die elf Module liegen in einem lokalen Swift-Paket. Vom Projektstamm aus mit Swift 6 testen:

```sh
swift test --package-path Packages
```

Die Modultests prüfen zunächst nur, ob alle Module importiert und gelinkt werden können. Für den Simulator verwendet der Workflow bevorzugt das iPhone 15, sonst ein verfügbares iPhone. Die Bundle-ID ist vorläufig.
