# ARCHITECTURE – technische Architektur

Status: **Vorschlag**. Plattform und KI-Anbieter sind offene Entscheidungen (siehe Ende). Bis zur Entscheidung gilt der Vorschlag unten.

## 1. Plattform (Vorschlag)
- **iOS 17+, nativ in Swift 6 und SwiftUI.**
- Gründe: Die Referenz ist eine iPhone-App; Live-Kamera mit 60 fps, Objektivwechsel (.5x/1x/2x/4x/8x), Tracking und Bildbearbeitung auf der GPU gehen nativ am zuverlässigsten. Cross-Platform (Flutter/React Native) bräuchte für Kamera und Bildverarbeitung ohnehin native Module.
- Android später als eigenes Projekt (Kotlin, CameraX) mit denselben Dokumenten.

## 2. Bausteine

| Aufgabe | Technik |
|---|---|
| Kamera, Zoom, Objektive, Blitz, Fokus | AVFoundation (`AVCaptureDevice` virtuelle Mehrfachkamera, `videoZoomFactor`, `ramp(toVideoZoomFactor:)`) |
| Sucher | `AVCaptureVideoPreviewLayer` in `UIViewRepresentable` |
| Wasserwaage | Core Motion (`CMDeviceMotion.gravity`) |
| Motiv/Ausschnitt finden (auf dem Gerät) | Vision: `VNGenerateAttentionBasedSaliencyImageRequest`, `VNGenerateObjectnessBasedSaliencyImageRequest`, `VNDetectHorizonRequest`, `VNClassifyImageRequest` (Labels), `VNDetectFaceRectanglesRequest` |
| Ausschnitt verfolgen | Vision `VNTrackObjectRequest` auf dem Videostrom (oder Abgleich über Core Motion als Ergänzung) |
| Motivname und Lichttext | Stufe 1: Regeln + Vision-Labels + Helligkeit/Farbtemperatur (auf dem Gerät). Stufe 2 [offen]: Bild verkleinert an ein Vision-Sprachmodell (z. B. Claude) für bessere Texte – nur mit Einwilligung |
| Looks | Core Image mit `CIColorCubeWithColorSpace` (eigene 3D-LUTs, 33³) + Stärke über Mischung |
| Anpassungen | Core Image-Filter (`CIExposureAdjust`, `CIColorControls`, `CIHighlightShadowAdjust`, `CITemperatureAndTint`, `CISharpenLuminance`) |
| Rahmen + Bildunterschrift | Core Graphics / `ImageRenderer`, volle Auflösung |
| EXIF lesen/schreiben | ImageIO (`CGImageSource`, `CGImageDestination`) |
| Speichern | PhotoKit (`PHPhotoLibrary`, nur „Hinzufügen“-Recht) |
| Haptik | `UIImpactFeedbackGenerator`, `UINotificationFeedbackGenerator` |
| Texte | String Catalog (`Localizable.xcstrings`), DE + EN |

## 3. Struktur (Swift Packages im Repo)

```
App/                      Xcode-Projekt, App-Einstieg, Navigation
Packages/
  DesignSystem/           Farben, Schriften, Abstände, Komponenten (SwiftUI)
  CameraKit/              CameraService (Actor), Zoom, Objektive, Blitz, Aufnahme
  SceneGuide/             Analyse, Vorschlag, Tracking, Führungslogik (reine Logik + Vision)
  Motion/                 Wasserwaage
  PhotoEditing/           Looks, Anpassungen, Rendering-Pipeline
  Framing/                Rahmenstile, Bildunterschrift, Export
  Storage/                Entwürfe, Einstellungen, Speichern in Mediathek
  Features/
    CameraFeature/        CameraView + CameraViewModel (Zustandsautomat)
    EditorFeature/        EditorView + EditorViewModel
    OnboardingFeature/
    SettingsFeature/
Tests/                    Unit- und UI-Tests, Referenzbilder
```

Regeln:
- **MVVM** mit `@Observable`-ViewModels; Services hinter Protokollen, damit Tests ohne Kamera laufen.
- Kamera-Zustand als **expliziter Zustandsautomat** (`idle → scanning → guiding → ready → capturing`, plus `manualSizing`, `countdown`). Übergänge nur über eine Funktion `send(_ event:)`, damit sie testbar sind.
- Bildverarbeitung nie auf dem Main-Thread. Ein `CIContext` für die App (Metal).
- Keine Abhängigkeiten von Drittanbietern ohne Eintrag in DECISIONS.md.

## 4. Datenmodell

```swift
struct Capture {              // eine Aufnahme
  let id: UUID
  let createdAt: Date
  let originalURL: URL        // HEIC im App-Container (temp)
  let metadata: CaptureMetadata
  var suggestion: SceneSuggestion?
}

struct CaptureMetadata {
  var make: String?           // "Apple"
  var model: String?          // "iPhone 16 Pro"
  var focalLength35mm: Int?   // 43
  var aperture: Double?       // 1.8
  var exposureTime: Double?   // 1/8000
  var iso: Int?               // 80
  var date: Date?
}

struct SceneSuggestion {
  let subject: String         // "sonnige palmen"
  let crop: CGRect            // normiert 0...1 im Sucher
  let targetZoom: CGFloat
  let lightHint: String       // "Schönes goldenes Licht, halt den Ausschnitt."
  let recommendedLookID: String?
  let confidence: Float
}

struct EditState: Codable, Equatable {   // nicht-destruktiv, für Rückgängig
  var lookID: String          // "original"
  var lookIntensity: Double   // 0...1
  var adjustments: [AdjustmentKind: Double]
  var frame: FrameStyle       // .original, .white, .paper, .specs, .date
}

struct Look: Identifiable { let id: String; let displayName: String; let lutResource: String }
```

**Speicher**
- Aufnahme bis Save/Delete im temporären App-Ordner (`Caches/Captures/<id>/`). Bei App-Start älter als 24 h löschen.
- Rückgängig/Wiederholen: Stapel von `EditState` im Speicher (max. 50).
- Einstellungen: `UserDefaults` (Seitenverhältnis, Blitz, Raster an/aus).
- Keine Datenbank nötig in Version 1 [V – ändert sich, falls eine Galerie gewünscht ist].

## 5. Leistung
- Sucher 60 fps; Analyse auf verkleinerten Bildern (z. B. 512 px) höchstens 10×/s.
- Look-Vorschaubilder aus einer 256-px-Kopie, parallel gerendert.
- Export in voller Auflösung < 1,5 s auf iPhone 13.
- Speicher: Spitze < 400 MB bei 48-MP-Aufnahmen (dafür Aufnahme auf 12 MP oder 24 MP begrenzen, offen).

## 6. Qualitätssicherung
- Unit-Tests: Zustandsautomat, Richtungstexte, Treffer-Erkennung, EXIF-Formatierung, Rahmen-Maße, EditState-Undo.
- Snapshot-Tests für Komponenten und Rahmen (Referenzbilder in `Tests/`).
- UI-Tests mit Testkamera (`CameraService`-Attrappe liefert Videobilder aus Dateien).
- CI: GitHub Actions auf macOS-Runner mit `xcodebuild test`.

## 7. Offene Entscheidungen
1. iOS nativ bestätigt? Android gleichzeitig nötig?
2. Cloud-KI für Motivnamen/Lichttexte (Kosten, Datenschutz) oder nur auf dem Gerät?
3. Mindest-iOS-Version (Vorschlag 17).
4. Monetarisierung (Abo? Welche Funktionen?).
5. Name und Bundle-ID.
