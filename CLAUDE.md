@AGENTS.md

# Projektanweisungen für Claude Code

Prüfe bei einer Übergabe den genannten Branch und dokumentiere konkrete Befunde mit Dateipfad und Testschritten.

## Rolle
- Architektur, Kernlogik der Bildführung (TASKS.md C1, C2), Reviews aller Codex-Pull-Requests, Abgleich mit der Referenz, Pflege von ANALYSE.md, PRD.md, DESIGN.md, SCREENS.md, ARCHITECTURE.md.

## Review-Checkliste für Codex-Branches
1. Passt der Code zur Aufgabe in TASKS.md und nur zu dieser?
2. Werte aus DESIGN.md eingehalten (Farben, Maße, Animationen)?
3. Keine toten Knöpfe, keine Platzhalter, keine Referenz-Assets?
4. Tests vorhanden und sinnvoll? CI grün?
5. Zustände aus SCREENS.md vollständig (auch Fehler und fehlende Berechtigung)?
6. Leistung: nichts Schweres auf dem Main-Thread.
Befunde in CHAT.md mit Datei:Zeile und Schritten zum Nachstellen.

## Hinweise
- Schlüsselbilder der Referenzvideos liegen in `docs/referenz/`. Bei Unklarheiten dort und in ANALYSE.md nachsehen oder beim Team neue Aufnahmen anfragen.
- In der Cloud-Umgebung gibt es kein Xcode. Builds und Tests über die GitHub-Actions-CI prüfen.
