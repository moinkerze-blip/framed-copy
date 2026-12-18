#if canImport(CoreMotion) && os(iOS)
    import CoreMotion
    import Foundation

    /// Neigungswerte aus Core Motion (B3). Liefert die **ungeglättete** Neigung;
    /// Glättung, Schwelle und Haptik macht `LevelMeter`.
    ///
    /// `@unchecked Sendable`: `CMMotionManager` liefert nur auf die eigene `OperationQueue`;
    /// der Stream endet mit `stopDeviceMotionUpdates`. Ein Verbraucher zur Zeit: ein neuer
    /// Stream startet die Messung neu.
    public final class CoreMotionProvider: MotionProviding, @unchecked Sendable {
        private let manager = CMMotionManager()
        private let queue: OperationQueue = {
            let queue = OperationQueue()
            queue.name = "motion.level"
            queue.maxConcurrentOperationCount = 1
            return queue
        }()
        /// Messrate in Hz.
        public let rate: Double

        public init(rate: Double = 30) {
            self.rate = rate
        }

        public var isAvailable: Bool { manager.isDeviceMotionAvailable }

        public func makeRollStream() -> AsyncStream<MotionSample> {
            let (stream, continuation) = AsyncStream.makeStream(
                of: MotionSample.self, bufferingPolicy: .bufferingNewest(1))
            guard manager.isDeviceMotionAvailable else {
                continuation.finish()
                return stream
            }
            manager.deviceMotionUpdateInterval = 1 / rate
            manager.startDeviceMotionUpdates(to: queue) { motion, _ in
                // Liegt das Handy flach, kommt kein Wert: Die Waage behält den letzten.
                guard let motion,
                    let sample = LevelMeter.sample(
                        gravityX: motion.gravity.x, gravityY: motion.gravity.y,
                        timestamp: motion.timestamp)
                else { return }
                continuation.yield(sample)
            }
            continuation.onTermination = { [self] _ in self.manager.stopDeviceMotionUpdates() }
            return stream
        }
    }
#endif
