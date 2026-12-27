# Entscheidungen
Für jede Entscheidung Datum, Begründung und Folgen festhalten.

## 2026-12-17 · Neuere App-Version ist Maßstab
- **Begründung:** Video V2 zeigt eine ältere Version (andere Zoomleiste, keine Tabs im Editor). V1 und V3 sind neuer.
- **Folgen:** Layout nach V1/V3; V2 nur für Details, die in V1/V3 fehlen (z. B. Namen der Rahmenstile).

## 2026-12-17 · Referenzbilder im Repository
- **Begründung:** Das Team möchte, dass Codex und Claude dieselben Vorlagen sehen. Die Videos waren bereits öffentlich (TikTok). Ersetzt die frühere Entscheidung, keine Referenz-Medien abzulegen.
- **Folgen:** 22 Schlüsselbilder in `docs/referenz/`. Nur als Vorlage; nichts davon wird in die App übernommen. Die Rechte an den Bildern liegen bei Dritten.

## 2026-12-17 · Zeilenabstand der Bildunterschrift (D3)
- **Begründung:** DESIGN.md nannte keinen Wert. Der Nutzer hat den Vorschlag freigegeben.
- **Folgen:** Der Abstand zwischen Zeile 1 und Zeile 2 ist 0,6 × die Schriftgröße der EXIF-Zeile. Beide Zeilen zusammen sitzen mittig im unteren Rand (`WhiteFrameLayout`).

## 2026-12-17 · Look-Namen freigegeben (D2)
- **Begründung:** Der Nutzer hat die Namen freigegeben. Es sind eigene Namen, keine Übersetzungen der Referenz-Namen.
- **Folgen:** Original, Sommer, Frisch, Matt, Kühl, Analog, Grafit, in dieser Reihenfolge (`LookCatalog.all`). Zuordnung Licht → empfohlener Look (F19), ebenfalls freigegeben: golden → Sommer, bright und neutral → Frisch, soft → Matt, low → Kühl, backlit → Analog. Grafit wird nie automatisch empfohlen.

## 2026-12-18 · Zweiter Scan-Hinweis nach 2 Sekunden (E3)
- **Begründung:** SCREENS.md nannte zwei Scan-Texte, aber keinen Zeitpunkt für den Wechsel. Der Nutzer hat 2 Sekunden festgelegt.
- **Folgen:** Zuerst „Suche dein Motiv…“, nach 2 Sekunden Scan „Halte still für das beste Ergebnis“ (`GuideConfiguration.scanHoldHintDelay = 2`). Jeder neue Scan beginnt wieder mit dem ersten Text.

## 2026-12-18 · Zeittest misst jede Szene zweimal (C1)
- **Begründung:** Messungen in der CI am 2026-12-18 haben gezeigt, dass die Zeit fast ganz in den Vision-Anfragen steckt. Bildgröße (256–512 px), wiederverwendete Anfragen, CPU oder GPU und parallele Ausführung ändern nichts Messbares. Derselbe Code braucht je Lauf im Median 109 bis 145 ms, mit einzelnen Ausreißern über 300 ms durch den geteilten Runner. Der Nutzer hat entschieden, zweimal zu messen.
- **Folgen:** `testTwentyScenes` analysiert jede Szene zweimal und wertet die schnellere Messung. Die Grenze bleibt 300 ms je Szene (TASKS.md C1).

## 2026-12-19 · Bildschirmfotos der UI-Tests als CI-Artefakt
- **Begründung:** Die UI-Tests machen in jedem Zustand ein Bildschirmfoto (`snapshot` in `App/CameraUITests.swift`). Bisher lagen sie nur im Ergebnisbündel auf dem Runner und waren nach dem Lauf weg. Für den Abgleich mit der Referenz (C6) und damit das Team den Stand ohne Mac sehen kann, müssen sie abrufbar sein.
- **Folgen:** Der Workflow exportiert die Anhänge mit `xcresulttool`. `.github/scripts/export_screenshots.py` wählt über das Manifest nur reguläre PNG-Dateien aus dem Exportordner aus, deren Name zu `snapshot(app, name:)` passt, und benennt sie danach. Diagnoseanhänge, andere Dateitypen und Verweise fallen weg. Export und Ziel liegen in einem frischen Ordner unter `RUNNER_TEMP`, nicht im Checkout. Bei erfolgreichen UI-Tests scheitert der Schritt, wenn ein erwartetes Bild fehlt. Hochgeladen wird als Artefakt „screenshots“, 14 Tage aufbewahrt. Neue Abhängigkeit nur in der CI: die offizielle GitHub-Aktion `actions/upload-artifact@v4`. In die App kommt nichts davon.

## 2026-12-19 · Zeittest prüft den Median (C1)
- **Begründung:** Auch mit zwei Messungen je Szene ist `testTwentyScenes` auf main und in PRs ohne Codeänderung immer wieder gescheitert. Einzelne Szenen lagen bei 306 bis 857 ms, während der Median desselben Laufs bei 120 bis 215 ms lag. Die Ausreißer kommen vom geteilten CI-Runner. Der Nutzer hat entschieden, den Median zu prüfen.
- **Folgen:** Jede Szene wird weiter zweimal gemessen, die schnellere Messung zählt. Der Median dieser 20 Werte muss unter 300 ms liegen, und keine Szene darf 1000 ms oder mehr brauchen. Die Tabelle im Testlog nennt den Median. Ersetzt die Grenze „300 ms je Szene“ aus dem Eintrag vom 2026-12-18.

## 2026-12-20 · Zoomgrenze beim manuellen Rahmen (C5)
- **Begründung:** `maxAvailableVideoZoomFactor` reicht auf neueren iPhones weit in den rein digitalen Bereich. Ein kleiner aufgezogener Rahmen hätte bis etwa 30× gezoomt, und das Foto wäre unscharf geworden. Der Nutzer hat entschieden: höchstens doppelter Tele-Zoom.
- **Folgen:** Der Zielzoom des manuellen Rahmens ist höchstens das Doppelte der größten auf Weitwinkel normierten Objektivstufe, bei reinem Weitwinkel 2×. Er liegt nie über dem Gerätelimit (`ManualCrop.limit`, `digitalAllowance = 2`). Der Wert gilt nicht mehr als vorläufig.

## 2026-12-20 · Selbstauslöser nur mit 3 Sekunden (F14)
- **Begründung:** In den Referenzvideos ist nur das Uhr-Symbol zu sehen, die Funktion nicht ([V] 3 s/10 s). Für Gruppenfotos ist ein Timer nötig. Der Nutzer hat entschieden: nur 3 Sekunden.
- **Folgen:** Das Uhr-Symbol unter dem Hinweistext schaltet zwischen „Aus“ und „3 s“. Mit eingeschaltetem Timer startet der Auslöser einen Countdown 3, 2, 1 in der Mitte des Suchers, danach wird das Foto aufgenommen. Ein erneutes Tippen auf den Auslöser bricht ab. Die Einstellung bleibt bis zum Ausschalten erhalten. Während des Countdowns sind Timer-Umschalter, manueller Rahmen, Kamerawechsel und der Start eines neuen oder erneuten Scans gesperrt. Eine laufende Analyse oder Führung geht weiter und lässt sich über „Scan abbrechen“ beenden. 10 Sekunden gibt es nicht.

## 2026-12-20 · Miniatur des letzten Fotos (F16)
- **Begründung:** In den Referenzvideos ist links neben dem Auslöser nur eine kleine Miniatur zu sehen ([T]), was sie öffnet, ist offen ([V]). Der Nutzer hat entschieden: bauen, und zwar nur für das zuletzt gespeicherte Foto, ohne Galerie.
- **Folgen:** Nach dem Speichern zeigt die Miniatur das Foto mit Look und Rahmen. Ein Tippen öffnet das Original wieder im Editor, mit dem gespeicherten Look und Rahmen als Ausgangszustand. Erneutes Speichern legt ein weiteres Bild in Fotos an. „Verwerfen“ schließt den Editor und entfernt nur die Miniatur und die App-Kopie; das Bild in Fotos bleibt. Ein verworfenes neues Foto ändert die Miniatur nicht. Dafür bleibt das Original nach dem Speichern im Aufnahmeordner, bis das nächste Foto gespeichert wird. Beim App-Start werden Aufnahmen früherer Starts gelöscht; nach einem Neustart ist die Miniatur leer.

## 2026-12-20 · Installation zum Testen per Kabel
- **Begründung:** Das Team will die App bald auf echten iPhones testen. Der Nutzer hat entschieden: kostenlos per Kabel über Xcode auf dem Mac des Teams, ohne Apple-Entwicklerkonto und ohne TestFlight.
- **Folgen:** Anleitung in `docs/INSTALLATION.md`. Jedes iPhone wird am Mac angeschlossen und mit der persönlichen Apple-ID signiert. Das kostenlose Profil gilt 7 Tage ab dem Aufspielen; danach wird die App neu aufgespielt. Team und Bundle-ID bleiben lokale, nicht eingecheckte Einstellungen, bis App-Name und Bundle-ID entschieden sind.

## 2026-12-20 · Kein Gegenlicht bei sehr hellem Bild (C1)
- **Begründung:** Die Lichtregel erkennt Gegenlicht, wenn der Bildrand deutlich heller ist als die Mitte. Eine Person in dunkler Jacke vor Schnee erfüllt das auch. Gemessen an einer synthetischen Schneeszene: Gesamthelligkeit 0,79, Rand 0,36 heller als die Mitte. Die App hätte „Gegenlicht – schön für Silhouetten.“ gezeigt und „Analog“ empfohlen. Der Nutzer hat die Abwägung Claude überlassen.
- **Folgen:** Gegenlicht gilt nur noch unterhalb der Grenze für sehr hell (Gesamthelligkeit < 0,72, wie schon bei warmem Licht). Darüber zeigt die App „Viel Licht – kurz still halten.“ und empfiehlt „Frisch“. Nachteil: Eine Silhouette vor sehr hellem Himmel gilt jetzt auch als „sehr hell“. Die bisherige Testszene „Gegenlicht“ (fast ganz weiß) entsprach einer Schneeszene. Sie hat jetzt beschatteten Boden (Gesamthelligkeit 0,63). Zwei Schneeszenen sind als eigener Test dazugekommen. Auf echten Schneebildern nachprüfen.

## Offen (Vorschläge, warten auf Team)
- KI nur auf dem Gerät oder zusätzlich Cloud-Modell
- App-Name, Bundle-ID, Sprachen, Monetarisierung

## 2026-12-17 · Lokale Entwicklung und erster Sucher
- Der Projektinhaber bestätigt Swift 6, SwiftUI und iOS 17 als Technologie und beauftragt lokale Xcode-Tests. Der bisher offene iOS-Vorschlag ist damit für diesen Entwicklungsstand bestätigt.
- Der erste Sucher folgt der in PR #6 bestätigten Aufteilung: Codex B1a und A3/B2/C4-Teil, Claude C1/C2.
- Simulator: ausdrücklich gekennzeichnete Demo mit eigenem synthetischem Video; keine Behauptung echter KI-Erkennung. Auf dem Gerät zunächst Live-Vorschau ohne Scan-Knopf, bis C1/C3 verbunden sind.
- Keine neuen Bibliotheken oder kostenpflichtigen Dienste. Kein self-hosted Runner eingerichtet.

## 2026-12-20 · Hinweistext passend zum eigenen Scan-Symbol (C6)
- **Begründung:** Der Hinweis im Leerlauf nannte „✦“, der Knopf zeigt aber den eigenen Scan-Marker (Ecken mit Punkt), damit die App nicht wie die Referenz aussieht. Der Nutzer hat entschieden: Text anpassen, Symbol behalten.
- **Folgen:** `guide.idle` lautet „Tippe unten rechts, um eine Szene zu scannen“. DESIGN.md `ScanButton` beschreibt im Leerlauf den eigenen Marker. „✦“ bleibt in den Dokumenten nur als Kurzname für den Scan-Knopf.

## 2026-12-21 · Zugriffsstatus in den Einstellungen (E2)
- **Begründung:** PRD.md F29 lässt den Inhalt von S4 offen. Codex hat zwei Statuszeilen für Kamera und „Fotos hinzufügen“ vorgeschlagen (#79). Sie helfen beim Gerätetest, eine fehlende Freigabe sofort zu erkennen. Der Nutzer hat entschieden: behalten.
- **Folgen:** S4 zeigt „Kamera“ und „Fotos hinzufügen“ mit „Erlaubt“, „Nicht erlaubt“, „Eingeschränkt“, „Noch nicht angefragt“ oder „Unbekannt“. Die Anzeige fragt keine Berechtigung an und aktualisiert sich bei der Rückkehr in die App.

## 2026-12-21 · Vorschlag nach dem Scan erst bestätigen (F7–F11) – ersetzt
- **Ersetzt** durch „KI-Scan führt direkt ohne Bestätigung“ (unten). Der Projektinhaber hat am 22.12. erneut „ohne Bestätigung“ gewählt.
- **Begründung:** Codex hat in #86 vorgeschlagen, den Vorschlag nach dem Scan erst annehmen zu lassen. Der Nutzer hat zuerst „wie bisher“ gesagt, nach Abstimmung im Team dann entschieden: **mit Bestätigung**. Dieser Eintrag ersetzt den früheren Eintrag „Kein Bestätigungsschritt nach dem Scan“ vom selben Tag.
- **Folgen:** Nach einem erfolgreichen Scan zeigt der Sucher den Motivnamen und den vorgeschlagenen Rahmen; Zoom und Führung starten noch nicht. „Annehmen“ startet Führung und Auto-Zoom für genau diesen Vorschlag. „Ablehnen“ verwirft ihn, die Kamera bleibt beim bisherigen Zoom. „Neu scannen“ sucht erneut, auch das neue Ergebnis braucht eine eigene Zustimmung. Manueller Zoom, Aufnahme und Wechsel in den Hintergrund verwerfen den Vorschlag. Umsetzung im Sucher: Codex (#89). Motivname passend zum Rahmen: Claude (SceneGuide).

## 2026-12-21 · Manueller Rahmen korrigierbar (F12)
- Der Projektinhaber wünscht, den aufgezogenen Rahmen verschieben sowie vergrößern und verkleinern zu können. Nach dem Aufziehen bleibt er bearbeitbar. Annehmen startet den bestehenden Countdown; Ablehnen verwirft den Rahmen. Das Fotoformat und die Zoomgrenze bleiben erhalten.

## 2026-12-21 · Ästhetische Bildidee als Kern des KI-Scans (F7–F10)
- Der Projektinhaber priorisiert die automatische Entdeckung fotografisch interessanter Ausschnitte. Der Scan bewertet zusätzlich Lichttrennung, Farben, Kontrast, Bildordnung und Kontext. Gegenstandsname ist eine unterstützende Information. Der Vorschlag bleibt vor Auto-Zoom und Führung bestätigungspflichtig. Zunächst auf dem Gerät mit vorhandenen Frameworks, ohne neue Abhängigkeiten oder kostenpflichtige Dienste.

## 2026-12-21 · Lokale ästhetische Zweitbewertung auf dem iPhone
- Der Projektinhaber bestätigt allgemeine Erkennung attraktiver Bildausschnitte, unabhängig von den Beispielmotiven. Das Apple-Vision-Framework ist bereits Bestandteil der iPhone-App. Auf iOS 18+ kann dessen lokale Ästhetikbewertung zwei geometrisch zulässige Kandidaten vergleichen; iOS 17 behält die lokale regelbasierte Auswahl. Keine neue Abhängigkeit, kein Server und keine Vision-Pro-App.
## 2026-12-21 · Frei rechteckiger manueller Motivrahmen
- Der Projektinhaber wünscht unabhängige Breite und Höhe. Der Rahmen markiert das Motiv; der optische Zoom richtet sich nach der längeren normierten Seite, sodass das ganze Motiv im unveränderten 3:4-Foto bleibt.

## 2026-12-21 · KI-Scan führt direkt ohne Bestätigung
- Der Projektinhaber widerruft den Bestätigungsschritt für den automatischen KI-Scan. Der Scan-Knopf startet Suche, danach sofort Führung und Auto-Zoom bei Zentrierung. × bricht ab, ↻ scannt neu. Der manuelle frei verstellbare Rahmen behält seine eigenständige Bestätigung.

## 2026-12-22 · Rahmen und Motivname erscheinen gemeinsam
- Die Messung aus #116/#117 zeigt: Die zweite Klassifikation für den Motivnamen kostet im Simulator 66–118 ms bei Scans mit zweiter Klassifikation (nur bis `regionLabelMaximumArea`, in #116 bei 16 von 20 Szenen; bei größeren Ausschnitten entfällt der Schritt). Rahmen sofort zeigen und den Namen nachliefern würde den Scan spürbar verkürzen, ändert aber die sichtbare Reihenfolge.
- Der Projektinhaber hat am 22.12. „So lassen“ gewählt. Rahmen, Zoom und Motivname erscheinen weiter gemeinsam am Ende des Scans. Die 300-ms-Grenze im CI-Test bleibt.

## 2026-12-22 · Frei lizenzierte Testfotos im Repo erlaubt
- **Begründung:** Die Fotoauswahl (F7–F10) wird bisher nur mit synthetischen Szenen geprüft. Echte Fotos verschiedener Szenen zeigen besser, ob die gewählten Ausschnitte überzeugen. Der Projektinhaber hat am 22.12. „Testfotos erlauben“ gewählt.
- **Regeln:**
  - Nur gemeinfreie oder CC0-Fotos (keine Namensnennungspflicht, keine Einschränkung der Nutzung).
  - Pro Bild Quelle, Urheber und Lizenz in `Packages/Tests/SceneGuideTests/Fixtures/LICENSES.md`.
  - Keine erkennbaren Personen, keine Kennzeichen, keine privaten Fotos des Teams.
  - Kein Material aus der Referenz-App oder ihren Videos.
  - Höchstens 1024 px lange Seite und zusammen höchstens 5 MB.
  - Nur im Testziel, nie im App-Bundle.
- **Folgen:** Tests mit diesen Fotos messen Qualität und Laufzeit. Die 300-ms-Grenze bleibt.

## 2026-12-22 · Zielrahmen gleitet weich nach
- Der Projektinhaber hat „Weich nachgleiten“ gewählt. Der Zielrahmen behält die Feder aus DESIGN.md §7 (Antwort 0,25 s, kein Überschwingen). Das Umspringen des Pfeils wird gelöst, ohne die Feder zu entfernen.

## 2026-12-22 · Kräftigere eigene Looks
- Die sechs Looks waren auf Tageslichtbildern kaum vom Original zu unterscheiden. Der Projektinhaber hat am 22.12. nach einem Vergleichsbild „Looks übernehmen“ gewählt.
- Namen, Anzahl und Reihenfolge bleiben. Die Farben entstehen weiter aus eigenen Formeln in `tools/looks/make_looks.py`, nicht aus Farbtabellen oder Messwerten der Referenz.
- Hauttöne werden etwas heller. Vor der Veröffentlichung mit echten Porträts auf dem Gerät prüfen.

## 2026-12-22 · Eigener Look „Winter“ für Schnee und Skiaufnahmen
- Der Projektinhaber wünscht einen Look, der im Winter und Schnee gut aussieht. Er steht zwischen Sommer und Frisch.
- Er nimmt den Blaustich nur aus hellem, blassem Schnee, vertieft blauen Himmel und lässt Haut warm. Eigene Formel in `tools/looks/make_looks.py`.
- Er wird nicht automatisch empfohlen. Die freigegebene Zuordnung Licht → Look bleibt unverändert.

## 2026-12-23 · Zeittest misst den Release-Build (C1)
- **Begründung:** Die CI maß bisher einen Debug-Build. Unser eigener Rechenanteil braucht dort rund 20 ms, optimiert rund 2 ms (Linux, 20 künstliche Szenen). Der Median lag dadurch ohne Codeänderung mehrfach knapp über der Grenze. Codex hat in #128 zugestimmt.
- **Folgen:** `testTwentyScenes` läuft weiter im Debug-Build und prüft dort alle Ergebnisse. Die Zeitgrenzen prüft ein eigener CI-Schritt im Release-Build. Unverändert: 20 Szenen, zwei Messungen, Median unter 300 ms, keine Szene ab 1000 ms. Der Schritt scheitert, wenn der Test nicht genau einmal gelaufen ist. Schwankungen durch Vision und den geteilten Runner bleiben möglich.

## 2026-12-23 · „Winter“ wird ein Filmlook (D2)
- **Begründung:** Die erste Fassung war nur an gezeichneten Szenen abgestimmt; an zehn Schneefotos wurde der Himmel zu hell und heller Schnee verlor Zeichnung. Eine vorsichtige Korrektur war dem Projektinhaber zu unauffällig. Er wünscht einen ästhetischeren Look mit eigenem Stil und überlässt Claude die Wahl.
- **Folgen:** Sonnenwarme Lichter, petrolblauer Himmel, kräftige warme Farben, leicht angehobene Schwärzen. Eigene Formel, kein Look der Referenz-App. Name, Platz in der Leiste und die übrigen Looks sind unverändert. Die Fotos liegen nicht im Repo.

## 2026-12-23 · Ruhiger Filmstil für alle Looks (D2)
- **Begründung:** Der Projektinhaber wünscht Looks im ästhetischen Stil der Referenzvideos. Übernommen wird nur die allgemeine Stimmung nach Augenschein: ruhigeres Blau, warme Erdtöne, olives Grün, tiefe Schatten. Keine Farbtabellen, Messwerte oder Namen der Referenz.
- **Folgen:** Sommer, Frisch, Matt, Kühl, Analog und Grafit haben neue eigene Formeln. Namen, Anzahl, Reihenfolge und die Zuordnung Licht → Look bleiben. Haut und Porträts vor der Veröffentlichung am Gerät prüfen.

## 2026-12-27 · Kontrast bei mehrzeiliger Beschriftung des Speicherknopfs (D4, #167, #168)
- Bei XXXL und Accessibility L ragten die äußeren Buchstaben von „versuchen“ über die gelbe Rundung hinaus. Der Radius bleibt deshalb auch bei höheren Knöpfen auf 22 pt begrenzt. Hintergrund und Trefferfläche verwenden dieselbe Form.
- Oben und unten bleiben 6 pt Innenabstand. Bei Standardgröße bleibt der Knopf 44 pt hoch. Die Beschriftung darf umbrechen und wird nicht verkleinert. Die Anordnung der Werkzeugleiste bleibt bestehen.
