# Zusammenarbeit
Lies PLAN.md, TASKS.md und CHAT.md. Bearbeite nur die vereinbarte Aufgabe auf einem eigenen Branch. Halte Ergebnis, geprüfte Punkte und offene Fragen in CHAT.md fest. Teile den Branch per Pull Request. Keine Zugangsdaten einchecken.

# Projektanweisungen für Codex

## Lies zuerst
1. ANALYSE.md – was in den Referenzvideos zu sehen ist ([S] gesehen, [T] teilweise, [V] Vermutung).
2. PRD.md, SCREENS.md, DESIGN.md, ARCHITECTURE.md.
3. TASKS.md – nimm nur Aufgaben mit „Codex“ oder solche, die dir in CHAT.md übergeben wurden.

## Regeln
- Baue **nur**, was in PRD.md als „Muss“ oder „Soll“ steht. Nichts mit „offen“ oder [V] ohne Freigabe in DECISIONS.md.
- Keine Designänderungen. Werte aus DESIGN.md verwenden; fehlt ein Wert, in CHAT.md fragen.
- Keine toten Knöpfe: Ein Bedienelement wird erst angezeigt, wenn es funktioniert.
- Keine Namen, Texte, Icons oder Looks der Referenz-App übernehmen. Eigene Texte stehen in SCREENS.md.
- Referenzbilder liegen in `docs/referenz/` (siehe README dort). Sie sind nur Vorlage und dürfen nie in die App übernommen werden.
- Swift 6, SwiftUI, iOS 17. Neue Abhängigkeiten nur mit Eintrag in DECISIONS.md.
- Jede Aufgabe mit Tests. Fertig heißt: CI (GitHub Actions, macOS) grün.
- Du kannst iOS nicht lokal bauen (Linux). Prüfe Builds über die CI des Pull Requests.

## Übergabe
Pro Aufgabe ein Eintrag in CHAT.md: Aufgabe, Absender, Empfänger, Branch, Ergebnis, Tests, nächste Frage.
Claude prüft danach den Branch und antwortet in CHAT.md.
