import Foundation

/// Neigung des Handys um die Blickachse.
public struct MotionSample: Sendable, Equatable {
    /// Grad, −180…180; 0 = gerade, positiv = im Uhrzeigersinn gekippt.
    public var rollDegrees: Double
    public var timestamp: TimeInterval

    public init(rollDegrees: Double, timestamp: TimeInterval) {
        self.rollDegrees = rollDegrees
        self.timestamp = timestamp
    }
}

/// Liefert Neigungswerte für die Wasserwaage (B3) und die Führung.
public protocol MotionProviding: Sendable {
    /// Neuer Strom von Neigungswerten (Umsetzung mit Core Motion: `CMDeviceMotion.gravity`).
    func makeRollStream() -> AsyncStream<MotionSample>
}

/// Attrappe: spielt feste Werte ab.
public struct FakeMotionProvider: MotionProviding {
    public var samples: [MotionSample]

    public init(samples: [MotionSample]) {
        self.samples = samples
    }

    public func makeRollStream() -> AsyncStream<MotionSample> {
        let samples = samples
        return AsyncStream { continuation in
            for sample in samples { continuation.yield(sample) }
            continuation.finish()
        }
    }
}
