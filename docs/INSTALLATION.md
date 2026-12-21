# Test-App per Kabel aufs iPhone (kostenlos)

Entscheidung: DECISIONS.md 2026-12-20 „Installation zum Testen“. Kein Apple-Entwicklerkonto, nur eine normale Apple-ID.

## Voraussetzungen
- Mac mit Xcode, das Swift 6 enthält und die auf dem iPhone installierte iOS-Version unterstützt (sonst meldet Xcode das iPhone als nicht unterstützt), und diesem Repository.
- iPhone mit iOS 17 oder neuer (iPhone XS/XR und neuer).
- Lightning- bzw. USB-C-Kabel.

## Einmal auf dem Mac
1. Neuesten Stand holen: `git pull` auf `main`.
2. `App/Camera.xcodeproj` in Xcode öffnen.
3. Xcode → **Settings → Accounts** → **+** → Apple-ID anmelden.
4. Links das Projekt **Camera** wählen, dann das Ziel **Camera** → Reiter **Signing & Capabilities**:
   - **Automatically manage signing** an.
   - **Team**: das persönliche Team („Vorname Nachname (Personal Team)“).
   - **Bundle Identifier**: einen eindeutigen Namen eintragen, z. B. `de.vorname.kamera`. `com.example.camera` ist ein Platzhalter und funktioniert nicht.
5. Diese beiden Änderungen **nicht committen**, solange App-Name und Bundle-ID nicht entschieden sind (DECISIONS.md „Offen“). Vor einem `git pull` bei Konflikten mit `git stash` beiseitelegen und danach mit `git stash pop` zurückholen.

## Für jedes iPhone
1. iPhone per Kabel anschließen, entsperren, „Diesem Computer vertrauen“ bestätigen.
2. Auf dem iPhone **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** einschalten. Das iPhone startet neu; danach „Einschalten“ bestätigen. (Der Schalter erscheint erst, nachdem das iPhone einmal mit Xcode verbunden war.)
3. In Xcode oben in der Leiste das iPhone als Ziel wählen und ▶ (Run) drücken.
4. Beim ersten Mal meldet das iPhone „Nicht vertrauenswürdiger Entwickler“: **Einstellungen → Allgemein → VPN und Geräteverwaltung** → Apple-ID des Mac-Besitzers → **Vertrauen**. Dann in Xcode erneut ▶.
5. Kabel abziehen. Die App bleibt auf dem Home-Bildschirm und startet auch ohne Mac.

## Grenzen der kostenlosen Variante
- Die App läuft **7 Tage** ab dem Aufspielen. Danach startet sie nicht mehr und muss per Kabel neu aufgespielt werden (Schritte 1 und 3 genügen).
- Für einen geplanten Testzeitraum so kurz wie möglich vorher aufspielen; die 7 Tage zählen ab dem Aufspielen.
- Pro Apple-ID höchstens 3 selbst aufgespielte Apps je Gerät.
- Fotos bleiben beim erneuten Aufspielen in der Fotos-App erhalten.

## Wenn etwas nicht klappt
- „Failed to register bundle identifier“: Bundle Identifier ist schon vergeben → anderen Namen eintragen.
- „Device is busy“ / „Preparing device“: warten, bis Xcode die Gerätedaten geladen hat (beim ersten Mal einige Minuten).
- iPhone wird nicht angezeigt: Kabel prüfen, iPhone entsperren, Vertrauen bestätigen.
- Fehlermeldungen bitte nur bereinigt weitergeben (CHAT.md ist öffentlich): Text der Meldung und Schritte, aber keine Apple-ID, keine Team- oder Geräte-IDs, keine Seriennummern und keine privaten Fotos. Bildschirmfotos vorher entsprechend zuschneiden.

## D5 · Speichern auf dem iPhone prüfen

Die Demo in der CI verwendet Testbibliotheken. Für diesen Test die App auf einem iPhone ohne Demo- oder Testargumente starten. Ein neutrales Testmotiv mit erkennbarer Oberkante wählen. Der Test legt Bilder in „Fotos“ an.

1. Im Hochformat aufnehmen, „Sommer“ und den weißen Rahmen wählen. Die Vorschau mit der späteren Ausgabe vergleichen.
2. Falls iOS erstmals nach dem Hinzufügen fragt, den Zugriff für den Fehlerfall ablehnen. Die Vorschau muss erhalten bleiben. Bei Schriftgröße „Groß“ müssen der Hinweis, „Erneut versuchen“ und die Aktion zum Verwerfen gleichzeitig lesbar und erreichbar sein. Bei bereits erteilter Freigabe diesen Teil als ungeprüft markieren.
3. Nach einer Ablehnung in den iOS-Einstellungen das Hinzufügen erlauben. Zurück in der App prüfen, ob Aufnahme und Bearbeitung noch vorhanden sind. Auf „Frisch“ wechseln und erneut speichern. Falls iOS die App neu gestartet hat, dies getrennt protokollieren.
4. In „Fotos“ prüfen, dass genau ein Bild hinzugekommen ist. Ausrichtung, Rahmen und zuletzt gewählten Look vergleichen. Über ⓘ Aufnahmedatum, Kameramodell, Brennweite und Belichtungszeit prüfen, soweit für die Aufnahme vorhanden. Fehlende Angaben getrennt von falschen Werten notieren.
5. Mit einer zweiten Aufnahme im Querformat ohne Rahmen wiederholen. Die Bildoberkante muss auch hier stimmen.

Je Fall nur iOS-Version, Gerätemodell, Ergebnis und Abweichungen dokumentieren. Keine privaten Fotos, Standorte oder vollständigen Metadaten hochladen.
