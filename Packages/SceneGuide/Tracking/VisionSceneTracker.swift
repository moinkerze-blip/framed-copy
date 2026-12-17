#if canImport(Vision) && canImport(CoreVideo)
    import CameraKit
    import CoreVideo
    import Foundation
    import ImageIO
    import Vision

    /// Verfolgt den Zielrahmen über den Videostrom mit `VNTrackObjectRequest` (C3).
    ///
    /// - Ergebnisse sind im Bildraum des Suchers (aufrecht, oben links), geglättet und nicht
    ///   begrenzt (siehe `TrackingSmoother`).
    /// - Fällt die Sicherheit unter `minimumConfidence`, wird einmal mit dem letzten guten
    ///   Rahmen neu gestartet. Den Zustand „verloren“ und die Frist von 1 s regelt die Führung (A2).
    /// - Läuft als Actor, also nie auf dem Main-Thread. Bilder werden nur gelesen.
    public actor VisionSceneTracker: SceneTracking {
        public let minimumConfidence: Double
        private let trackingLevel: VNRequestTrackingLevel

        private var generation: Int?
        private var handler = VNSequenceRequestHandler()
        private var request: VNTrackObjectRequest?
        private var smoother = TrackingSmoother()
        private var lastGood: NormRect?
        private var restartedSinceLastGood = false

        public init(minimumConfidence: Double = 0.3, accurate: Bool = true) {
            self.minimumConfidence = minimumConfidence
            trackingLevel = accurate ? .accurate : .fast
        }

        public func start(generation: Int, rect: NormRect) async {
            self.generation = generation
            handler = VNSequenceRequestHandler()
            smoother.reset(to: rect)
            lastGood = rect
            restartedSinceLastGood = false
            // Ein Rahmen ganz außerhalb des Bildes lässt sich nicht verfolgen.
            request = rect.clampedToUnit().isEmpty ? nil : makeRequest(for: rect)
        }

        public func stop() async {
            generation = nil
            request = nil
            smoother.reset(to: nil)
            lastGood = nil
        }

        public func track(_ frame: CameraFrame) async -> TrackingSample? {
            guard let generation, let request,
                let orientation = CGImagePropertyOrientation(rawValue: frame.orientation.rawValue)
            else { return nil }

            do {
                try handler.perform(
                    [request], on: frame.pixelBuffer.buffer, orientation: orientation)
            } catch {
                return lost(generation: generation, at: frame.timestamp)
            }
            guard let observation = request.results?.first as? VNDetectedObjectObservation else {
                return lost(generation: generation, at: frame.timestamp)
            }
            // Das Ergebnis ist der Ausgangspunkt für das nächste Bild.
            request.inputObservation = observation

            let confidence = Double(observation.confidence)
            guard confidence >= minimumConfidence else {
                return lost(generation: generation, at: frame.timestamp)
            }
            let box = observation.boundingBox
            let measured = CoordinateMapper.fromVision(
                x: Double(box.origin.x), y: Double(box.origin.y),
                width: Double(box.width), height: Double(box.height))
            let rect = smoother.add(measured)
            lastGood = rect
            restartedSinceLastGood = false
            return TrackingSample(
                generation: generation, rect: rect, confidence: confidence,
                timestamp: frame.timestamp)
        }

        /// Meldet den Verlust und startet einmal neu mit dem letzten guten Rahmen.
        private func lost(generation: Int, at timestamp: TimeInterval) -> TrackingSample {
            if !restartedSinceLastGood, let lastGood, !lastGood.clampedToUnit().isEmpty {
                restartedSinceLastGood = true
                handler = VNSequenceRequestHandler()
                request = makeRequest(for: lastGood.clampedToUnit())
            }
            return TrackingSample(
                generation: generation, rect: nil, confidence: 0, timestamp: timestamp)
        }

        private func makeRequest(for rect: NormRect) -> VNTrackObjectRequest {
            let v = CoordinateMapper.toVision(rect.clampedToUnit())
            let observation = VNDetectedObjectObservation(
                boundingBox: CGRect(x: v.x, y: v.y, width: v.width, height: v.height))
            let request = VNTrackObjectRequest(detectedObjectObservation: observation)
            request.trackingLevel = trackingLevel
            return request
        }
    }
#endif
