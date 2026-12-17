# Entscheidungen
Für jede Entscheidung Datum, Begründung und Folgen festhalten.

## 2026-12-17 · Neuere App-Version ist Maßstab
- **Begründung:** Video V2 zeigt eine ältere Version (andere Zoomleiste, keine Tabs im Editor). V1 und V3 sind neuer.
- **Folgen:** Layout nach V1/V3; V2 nur für Details, die in V1/V3 fehlen (z. B. Namen der Rahmenstile).

## 2026-12-17 · Referenzbilder im Repository
- **Begründung:** Das Team möchte, dass Codex und Claude dieselben Vorlagen sehen. Die Videos waren bereits öffentlich (TikTok). Ersetzt die frühere Entscheidung, keine Referenz-Medien abzulegen.
- **Folgen:** 22 Schlüsselbilder in `docs/referenz/`. Nur als Vorlage; nichts davon wird in die App übernommen. Die Rechte an den Bildern liegen bei Dritten.

## Offen (Vorschläge, warten auf Team)
- KI nur auf dem Gerät oder zusätzlich Cloud-Modell
- App-Name, Bundle-ID, Sprachen, Monetarisierung

## 2026-12-17 · Lokale Entwicklung und erster Sucher
- Der Projektinhaber bestätigt Swift 6, SwiftUI und iOS 17 als Technologie und beauftragt lokale Xcode-Tests. Der bisher offene iOS-Vorschlag ist damit für diesen Entwicklungsstand bestätigt.
- Der erste Sucher folgt der in PR #6 bestätigten Aufteilung: Codex B1a und A3/B2/C4-Teil, Claude C1/C2.
- Simulator: ausdrücklich gekennzeichnete Demo mit eigenem synthetischem Video; keine Behauptung echter KI-Erkennung. Auf dem Gerät zunächst Live-Vorschau ohne Scan-Knopf, bis C1/C3 verbunden sind.
- Keine neuen Bibliotheken oder kostenpflichtigen Dienste. Kein self-hosted Runner eingerichtet.
