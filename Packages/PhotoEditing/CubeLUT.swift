import Foundation

public enum CubeLUTError: Error, Sendable, Equatable {
    case missingSize
    case invalidSize(Int)
    case wrongEntryCount(expected: Int, found: Int)
    case invalidLine(Int)
    case unsupportedDomain
    case resourceMissing(String)
    /// NaN oder unendlich in der Tabelle.
    case invalidValue
}

/// 3D-Farbtabelle aus einer `.cube`-Datei. Rot läuft am schnellsten, dann Grün, dann Blau –
/// dieselbe Reihenfolge, die `CIColorCubeWithColorSpace` erwartet.
public struct CubeLUT: Sendable, Equatable {
    public let size: Int
    /// `size³` Einträge mit je r, g, b.
    public let values: [Float]

    public init(size: Int, values: [Float]) throws {
        guard (2...64).contains(size) else { throw CubeLUTError.invalidSize(size) }
        let expected = size * size * size * 3
        guard values.count == expected else {
            throw CubeLUTError.wrongEntryCount(expected: expected / 3, found: values.count / 3)
        }
        guard values.allSatisfy(\.isFinite) else { throw CubeLUTError.invalidValue }
        self.size = size
        self.values = values
    }

    /// Liest das Textformat (Kommentare `#`, `TITLE`, `LUT_3D_SIZE`, `DOMAIN_MIN/MAX` 0…1).
    public init(parsing text: String) throws {
        var size: Int?
        var values: [Float] = []
        for (index, rawLine) in text.split(whereSeparator: \.isNewline).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("TITLE") { continue }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            switch parts.first {
            case "LUT_3D_SIZE":
                guard parts.count == 2, let value = Int(parts[1]) else {
                    throw CubeLUTError.invalidLine(index + 1)
                }
                size = value
                values.reserveCapacity(value * value * value * 3)
            case "DOMAIN_MIN", "DOMAIN_MAX":
                let expected: Float = parts.first == "DOMAIN_MIN" ? 0 : 1
                let numbers = parts.dropFirst().compactMap { Float($0) }
                guard numbers.count == 3, numbers.allSatisfy({ $0 == expected }) else {
                    throw CubeLUTError.unsupportedDomain
                }
            default:
                guard parts.count == 3 else { throw CubeLUTError.invalidLine(index + 1) }
                for part in parts {
                    // `Float` liest auch „nan“ und „inf“; die gehören nicht in eine Tabelle.
                    guard let number = Float(part), number.isFinite else {
                        throw CubeLUTError.invalidLine(index + 1)
                    }
                    values.append(number)
                }
            }
        }
        guard let size else { throw CubeLUTError.missingSize }
        try self.init(size: size, values: values)
    }

    /// Wert am Gitterpunkt (Indizes 0…size-1).
    public func entry(r: Int, g: Int, b: Int) -> SIMD3<Float> {
        let offset = ((b * size + g) * size + r) * 3
        return SIMD3(values[offset], values[offset + 1], values[offset + 2])
    }

    /// Trilineare Abtastung, wie Core Image sie für Farbtabellen verwendet.
    public func apply(_ color: SIMD3<Float>) -> SIMD3<Float> {
        let maxIndex = Float(size - 1)
        let scaled = clampedToUnit(color) * maxIndex
        let lower = SIMD3<Int>(
            min(Int(scaled.x), size - 2), min(Int(scaled.y), size - 2), min(Int(scaled.z), size - 2)
        )
        let f = scaled - SIMD3<Float>(Float(lower.x), Float(lower.y), Float(lower.z))
        var result = SIMD3<Float>(repeating: 0)
        for db in 0...1 {
            for dg in 0...1 {
                for dr in 0...1 {
                    let weight =
                        (dr == 1 ? f.x : 1 - f.x) * (dg == 1 ? f.y : 1 - f.y)
                        * (db == 1 ? f.z : 1 - f.z)
                    result += weight * entry(r: lower.x + dr, g: lower.y + dg, b: lower.z + db)
                }
            }
        }
        return result
    }

    /// RGBA-Float32-Daten für `CIColorCubeWithColorSpace` (`inputCubeData`).
    public func rgbaFloatData() -> Data {
        var rgba = [Float]()
        rgba.reserveCapacity(values.count / 3 * 4)
        for index in stride(from: 0, to: values.count, by: 3) {
            rgba.append(values[index])
            rgba.append(values[index + 1])
            rgba.append(values[index + 2])
            rgba.append(1)
        }
        return rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}

/// Begrenzt auf 0…1. Ungültige Kanäle (NaN) werden 0, damit die Indexbildung nie abbricht.
private func clampedToUnit(_ value: SIMD3<Float>) -> SIMD3<Float> {
    func unit(_ x: Float) -> Float { x.isNaN ? 0 : min(max(x, 0), 1) }
    return SIMD3(unit(value.x), unit(value.y), unit(value.z))
}
