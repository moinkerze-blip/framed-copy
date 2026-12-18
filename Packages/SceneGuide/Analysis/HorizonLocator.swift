/// Schätzt die Höhe des Horizonts aus einem groben Farbraster des aufrechten Bildes (C2).
///
/// Vision liefert nur den Neigungswinkel (`VNDetectHorizonRequest`), nicht die Höhe. Der
/// Horizont ist eine Kante über die ganze Bildbreite: Für jede Spalte des Rasters wird der
/// Farbsprung zwischen den Zeilen über und unter einer Grenze gemessen, und zählt nur der
/// Median über alle Spalten. Ein einzelnes Motiv ändert wenige Spalten und verschiebt den
/// Median kaum.
public enum HorizonLocator {
    /// Ein Pixel des Rasters, Kanäle 0…1 (sRGB).
    public typealias Color = SIMD3<Double>

    /// Kleinster Median-Sprung, ab dem eine Kante als Horizont gilt (Abstand im RGB-Würfel,
    /// geteilt durch √3, also 0…1).
    public static let defaultMinimumStep = 0.06
    /// Grenzen näher als dieser Anteil am oberen oder unteren Rand zählen nicht.
    public static let edgeMargin = 0.08

    /// - Parameter grid: Zeilen von oben nach unten, jede Zeile gleich viele Spalten.
    /// - Returns: Höhe der Kante (0 = oben, 1 = unten) oder `nil`, wenn keine klare Kante da ist.
    public static func y(grid: [[Color]], minimumStep: Double = defaultMinimumStep) -> Double? {
        let rows = grid.count
        guard rows >= 8, let columns = grid.first?.count, columns > 0,
            grid.allSatisfy({ $0.count == columns })
        else { return nil }
        // Fenster über und unter der Grenze; glättet Rauschen und weiche Übergänge.
        let window = max(2, rows / 16)
        let first = max(window, Int((edgeMargin * Double(rows)).rounded(.up)))
        let last = min(rows - window, Int((Double(rows) * (1 - edgeMargin)).rounded(.down)))
        guard first <= last else { return nil }

        var best: (boundary: Int, step: Double)?
        for boundary in first...last {
            var steps: [Double] = []
            steps.reserveCapacity(columns)
            for column in 0..<columns {
                var above = Color(repeating: 0)
                var below = Color(repeating: 0)
                for offset in 0..<window {
                    above += grid[boundary - 1 - offset][column]
                    below += grid[boundary + offset][column]
                }
                let difference = (above - below) / Double(window)
                steps.append(
                    ((difference * difference).sum()).squareRoot() / Double(3).squareRoot())
            }
            let step = median(steps)
            if step > (best?.step ?? 0) { best = (boundary, step) }
        }
        guard let best, best.step >= minimumStep else { return nil }
        return Double(best.boundary) / Double(rows)
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
