import Foundation

/// Ein Farbstil (LUT). Namen und Dateien sind eigene Assets (D2).
public struct Look: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    /// Schlüssel des Anzeigenamens im String Catalog.
    public let displayNameKey: String
    /// Name der `.cube`-Datei im Bundle; `nil` für „Original“.
    public let lutResource: String?

    public init(id: String, displayNameKey: String, lutResource: String?) {
        self.id = id
        self.displayNameKey = displayNameKey
        self.lutResource = lutResource
    }

    public static let original = Look(
        id: "original", displayNameKey: "look.original", lutResource: nil)
}

/// Regler im Tab Adjust. Liste wartet auf Freigabe (D6); hier nur der Datentyp.
public enum AdjustmentKind: String, Sendable, Codable, CaseIterable {
    case exposure
    case contrast
    case highlights
    case shadows
    case saturation
    case warmth
    case sharpness
}

/// Rahmenstil (Tab Frames). Paper, Specs und Date sind noch nicht freigegeben (PRD F22).
public enum FrameStyle: String, Sendable, Codable, CaseIterable {
    case original
    case white
    case paper
    case specs
    case date
}

/// Nicht-destruktiver Bearbeitungsstand eines Fotos.
public struct EditState: Sendable, Equatable, Codable {
    public var lookID: String
    /// 0…1.
    public var lookIntensity: Double
    /// Je Regler −1…1; fehlender Eintrag = 0.
    public var adjustments: [AdjustmentKind: Double]
    public var frame: FrameStyle

    public init(
        lookID: String = Look.original.id,
        lookIntensity: Double = 1,
        adjustments: [AdjustmentKind: Double] = [:],
        frame: FrameStyle = .white
    ) {
        self.lookID = lookID
        self.lookIntensity = min(max(lookIntensity, 0), 1)
        self.adjustments = adjustments
        self.frame = frame
    }

    public func value(for kind: AdjustmentKind) -> Double {
        adjustments[kind] ?? 0
    }

    public mutating func setValue(_ value: Double, for kind: AdjustmentKind) {
        let clamped = min(max(value, -1), 1)
        adjustments[kind] = clamped == 0 ? nil : clamped
    }
}

/// Rückgängig/Wiederholen für den Editor. Hält höchstens `limit` frühere Stände.
public struct EditHistory: Sendable, Equatable {
    public private(set) var current: EditState
    private var undoStack: [EditState] = []
    private var redoStack: [EditState] = []
    public let limit: Int

    public init(initial: EditState = EditState(), limit: Int = 50) {
        self.current = initial
        self.limit = max(1, limit)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Neuer Stand. Gleiche Stände werden nicht doppelt gespeichert.
    public mutating func apply(_ state: EditState) {
        guard state != current else { return }
        undoStack.append(current)
        if undoStack.count > limit { undoStack.removeFirst(undoStack.count - limit) }
        redoStack.removeAll()
        current = state
    }

    public mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(current)
        current = previous
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(current)
        current = next
    }
}
