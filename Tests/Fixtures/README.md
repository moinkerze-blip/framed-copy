# Testszene für den simulierten Sucher

Vom Projektstamm aus `sh Tests/Fixtures/generate.sh` mit FFmpeg und libx264 ausführen. Die Datei `guidance.mp4` entsteht in diesem Ordner. Das Skript überschreibt keine vorhandene Datei. Die App benötigt kein FFmpeg.

Der Clip hat 360 Bilder bei 30 fps, 720 × 960 Pixel und keine Tonspur. Der helle Fleck markiert die linke obere Ecke des gelben Quadrats, um Spiegelungsfehler zu erkennen.

| Sekunden | Erwartetes Bild |
| --- | --- |
| 0–3 | Quadrat wandert von rechts zur Mitte |
| 3–5 | Zentrum bei (360, 480) |
| 5–6 | Quadrat verlässt das Bild nach rechts |
| 6–8 | Kein Quadrat sichtbar |
| 8–9 | Quadrat kommt zurück |
| 9–12 | Wieder zentriert |

Für einen Test der Führung das Quadrat explizit als Motiv vorgeben. Die Pause erlaubt einen Test der Verlustfrist. Der Clip prüft weder die automatische Motivauswahl noch die Qualität einer echten Kamera.
