import CameraKit
import Foundation

/// Gewichte und Raster der Ausschnittsuche. Startwerte, Feinabstimmung auf echten Bildern in C2.
public struct CropPlannerConfiguration: Sendable, Equatable {
    /// Zoomstufen relativ zum Analysezoom, die als Ausschnitt geprüft werden.
    public var zoomSteps: [Double] = [1.25, 1.5, 1.75, 2, 2.5, 3, 4]
    /// Positionen je Achse im Grobraster (inklusive Rand).
    public var positionSteps: Int = 13
    /// Abzug für die Fläche des Ausschnitts (bevorzugt engere Ausschnitte mit gleichem Inhalt).
    public var areaWeight: Double = 0.5
    /// Gewicht der Drittelregel für den Schwerpunkt des Motivs.
    public var compositionWeight: Double = 0.25
    /// Gewicht für einen Horizont auf einer Drittellinie.
    public var horizonWeight: Double = 0.15
    /// Abzug je angeschnittenem Objekt (mal Sicherheit, am stärksten bei halbem Anschnitt).
    public var cutPenalty: Double = 0.6
    /// Abzug je angeschnittenem Gesicht.
    public var faceCutPenalty: Double = 1.2
    /// Abzug für Wichtigkeit am Rand des Ausschnitts (über dem Anteil bei gleichmäßiger Verteilung).
    public var edgePenalty: Double = 0.8
    /// Breite des Randstreifens relativ zum Ausschnitt.
    public var edgeBand: Double = 0.08
    /// Verhältnis Maximum / Mittelwert der Wichtigkeitskarte, unter dem kein Motiv erkannt wird.
    public var minimumPeakRatio: Double = 2.0
    /// Weight of the local photo composition and color/light quality.
    public var aestheticWeight: Double = 0.55
    /// Größte Fläche (Anteil am Bild), bis zu der ein Aufmerksamkeitsgipfel als kleines Motiv gilt.
    public var focalDetailMaximumArea: Double = 0.05
    /// Füllt ein Gegenstand in einer Landschaft weniger (längere Seite relativ zum Rahmen), wird näher herangegangen …
    public var landscapeDetailMinimumShare: Double = 0.35
    /// … bis er höchstens so viel des Rahmens füllt.
    public var landscapeDetailShare: Double = 0.65

    public init() {}
}

/// Ergebnis der Ausschnittsuche.
public struct CropPlan: Sendable, Equatable {
    /// Ausschnitt im aufrechten Bild, vollständig innerhalb 0…1.
    public var rect: NormRect
    /// Vergrößerung relativ zum Analysezoom (Ausschnitt füllt den Sucher bei Zoom × `magnification`).
    public var magnification: Double
    public var score: Double
}

/// Findet den besten Ausschnitt: Inhalt, Drittelregel, Horizont, keine angeschnittenen Motive.
/// Reine Rechnung auf `SceneFeatures`, ohne Vision.
public struct CropPlanner: Sendable {
    public var configuration: CropPlannerConfiguration

    public init(configuration: CropPlannerConfiguration = CropPlannerConfiguration()) {
        self.configuration = configuration
    }

    /// - Parameters:
    ///   - photoAspect: Breite / Höhe des Fotos (3:4 hochkant = 0,75).
    ///   - maximumMagnification: höchste erlaubte Vergrößerung (Zoomgrenze / Analysezoom).
    /// - Returns: `nil`, wenn kein eindeutiges Motiv zu finden ist.
    public func plan(
        _ features: SceneFeatures, photoAspect: Double, maximumMagnification: Double
    ) -> CropPlan? {
        let regions = features.objects + features.faces + features.people
        let aesthetics = features.aestheticGrid.map(AestheticScoring.init)
        var map = aesthetics == nil ? features.saliency : focusedMap(features.saliency)
        let peakRatio = map.mean > 0 ? map.maximum / map.mean : 0
        if peakRatio < configuration.minimumPeakRatio {
            if !regions.isEmpty {
                map = SaliencyMap.fromRegions(regions)
            } else if let aesthetics, aesthetics.hasOpportunity() {
                map = aesthetics.visualInterest
            } else { return nil }
        }
        let table = SummedSaliency(map)
        guard table.total > 0 else { return nil }

        let base = baseSize(imageAspect: features.imageAspect, photoAspect: photoAspect)
        var steps = configuration.zoomSteps.filter { $0 <= maximumMagnification + 1e-9 }
        if steps.isEmpty { steps = [1] }

        var best: CropPlan?
        for magnification in steps {
            let width = base.width / magnification
            let height = base.height / magnification
            let candidate = bestPosition(
                width: width, height: height, magnification: magnification,
                features: features, table: table, aesthetics: aesthetics)
            if let current = best, current.score >= candidate.score { continue }
            best = candidate
        }
        // Avoid shifting a well-framed subject for a negligible color/light gain.
        // In particular a broad uniform sky should not make a stable object crop drift.
        if let aesthetics, let best {
            var baselineFeatures = features
            baselineFeatures.aestheticGrid = nil
            if let baseline = plan(baselineFeatures, photoAspect: photoAspect,
                                   maximumMagnification: maximumMagnification),
               aesthetics.score(best.rect) - aesthetics.score(baseline.rect) < 0.06,
               score(best.rect, features: features, table: table, aesthetics: aesthetics)
                   - score(baseline.rect, features: features, table: table, aesthetics: aesthetics) < 0.12 {
                return baseline
            }
        }
        return best
    }

    /// Independent photo search: a region can be worth photographing even when
    /// Vision's strongest attention peak is elsewhere. Evaluate local light,
    /// color, structure and framing without requiring global object coverage.
    func visualOpportunity(to primary: NormRect, features: SceneFeatures, photoAspect: Double,
                           maximumMagnification: Double, minimumGain: Double = 0.10) -> CropPlan? {
        guard let grid = features.aestheticGrid else { return nil }
        let aesthetics = AestheticScoring(grid)
        guard aesthetics.hasOpportunity() else { return nil }
        let interest = SummedSaliency(aesthetics.visualInterest)
        guard interest.total > 0 else { return nil }
        let base = baseSize(imageAspect: features.imageAspect, photoAspect: photoAspect)
        let protected = features.faces + features.people
        func photographicScore(_ rect: NormRect, mass: Double, aestheticScore: Double? = nil) -> Double {
            guard mass > 0 else { return -.infinity }
            let coverage = min(1, mass / interest.total / 0.25)
            let centroid = interest.centroid(rect, mass: mass)
            let relative = NormPoint(x: (centroid.x - rect.x) / rect.width,
                                     y: (centroid.y - rect.y) / rect.height)
            var value = (aestheticScore ?? aesthetics.score(rect)) + 0.20 * interest.density(rect, mass: mass)
                + 0.12 * coverage + 0.10 * thirdsScore(relative)
            // Avoid an aggressive crop that leaves a person or prominent shape cut in half.
            for region in protected {
                value -= configuration.faceCutPenalty * region.confidence * cutAmount(region.rect, by: rect)
            }
            for object in features.objects {
                value -= 0.30 * object.confidence * cutAmount(object.rect, by: rect)
            }
            return value
        }
        let known = features.objects + protected
        func hasAnchor(_ rect: NormRect, mass: Double) -> Bool {
            // A well-contained region supplies a trackable focal point even when
            // its attention weight was low. A long uniform edge alone does not.
            if known.contains(where: { region in
                guard region.confidence >= 0.45, region.rect.area > 0 else { return false }
                let fraction = region.rect.intersection(rect).area / region.rect.area
                let center = region.rect.center
                let x = (center.x - rect.x) / rect.width
                let y = (center.y - rect.y) / rect.height
                return fraction >= 0.98 && (0.10...0.90).contains(x) && (0.10...0.90).contains(y)
            }) { return true }
            if aesthetics.leadingLineScore(rect) > 0.35 { return true }
            guard mass > 0 else { return false }
            var horizontal = 0.0
            var vertical = 0.0
            for index in 0..<3 {
                let band = Double(index) / 3
                horizontal = max(horizontal, interest.sum(NormRect(x: rect.x + rect.width * band, y: rect.y,
                                                                   width: rect.width / 3, height: rect.height)))
                vertical = max(vertical, interest.sum(NormRect(x: rect.x, y: rect.y + rect.height * band,
                                                               width: rect.width, height: rect.height / 3)))
            }
            return horizontal / mass > 0.46 && vertical / mass > 0.46
        }
        let primaryScore = photographicScore(primary, mass: interest.sum(primary))
        guard primaryScore.isFinite else { return nil }
        var best: CropPlan?
        func consider(_ rect: NormRect, magnification: Double) {
            let intersection = rect.intersection(primary).area
            let union = rect.area + primary.area - intersection
            // Cheap geometric checks first; summed-table and aesthetic queries only after.
            guard union > 0, intersection / union < 0.70 else { return }
            let mass = interest.sum(rect)
            guard mass > 0 else { return }
            // The independent search is for a different visual idea. Tighter
            // views of the same subject are already handled by the main planner.
            let shared = interest.sum(rect.intersection(primary))
            guard shared / mass < 0.75,
                  protected.allSatisfy({ cutAmount($0.rect, by: rect) == 0 }),
                  features.objects.allSatisfy({ object in
                      object.confidence < 0.30 || cutAmount(object.rect, by: primary) > 0
                          || cutAmount(object.rect, by: rect) == 0
                  }) else { return }
            let aestheticScore = aesthetics.score(rect)
            guard aestheticScore >= 0.22, hasAnchor(rect, mass: mass) else { return }
            let value = photographicScore(rect, mass: mass, aestheticScore: aestheticScore)
            guard value > (best?.score ?? -.infinity) else { return }
            best = CropPlan(rect: rect, magnification: magnification, score: value)
        }
        // Bounded coarse search across the entire view, including areas with low semantic attention.
        for magnification in configuration.zoomSteps where magnification <= maximumMagnification + 1e-9 {
            let width = base.width / magnification
            let height = base.height / magnification
            for row in 0..<7 {
                for column in 0..<7 {
                    let rect = NormRect(x: (1 - width) * Double(column) / 6,
                                        y: (1 - height) * Double(row) / 6, width: width, height: height)
                    consider(rect, magnification: magnification)
                }
            }
        }
        // Refine the independent idea between coarse grid points. This preserves
        // small subjects and lets their surroundings determine the final framing.
        if let coarse = best {
            let width = coarse.rect.width
            let height = coarse.rect.height
            for divisor in [12.0, 24.0, 48.0] {
                guard let center = best?.rect else { break }
                let stepX = (1 - width) / divisor
                let stepY = (1 - height) / divisor
                for dx in [-stepX, 0, stepX] {
                    for dy in [-stepY, 0, stepY] where dx != 0 || dy != 0 {
                        let rect = NormRect(x: min(max(center.x + dx, 0), 1 - width),
                                            y: min(max(center.y + dy, 0), 1 - height),
                                            width: width, height: height)
                        consider(rect, magnification: coarse.magnification)
                    }
                }
            }
        }
        guard let best, best.score >= primaryScore + minimumGain else { return nil }
        return best
    }

    /// One different but geometrically plausible candidate for the second-stage
    /// model. The same scoring and zoom constraints apply to every candidate.
    func alternative(to primary: NormRect, features: SceneFeatures, photoAspect: Double,
                     maximumMagnification: Double) -> CropPlan? {
        if let photographic = visualOpportunity(to: primary, features: features, photoAspect: photoAspect,
                                                maximumMagnification: maximumMagnification, minimumGain: 0.045) {
            return photographic
        }
        let aesthetics = features.aestheticGrid.map(AestheticScoring.init)
        var map = aesthetics == nil ? features.saliency : focusedMap(features.saliency)
        if map.mean == 0 || map.maximum / map.mean < configuration.minimumPeakRatio {
            let regions = features.objects + features.faces + features.people
            if !regions.isEmpty { map = SaliencyMap.fromRegions(regions) }
            else if let aesthetics, aesthetics.hasOpportunity() { map = aesthetics.visualInterest }
            else { return nil }
        }
        let table = SummedSaliency(map)
        guard table.total > 0 else { return nil }
        let primaryScore = score(primary, features: features, table: table, aesthetics: aesthetics)
        let base = baseSize(imageAspect: features.imageAspect, photoAspect: photoAspect)
        var best: CropPlan?
        // Unlike the first search, retain a spatially different crop even at the same zoom.
        for magnification in configuration.zoomSteps where magnification <= maximumMagnification + 1e-9 {
            let width = base.width / magnification
            let height = base.height / magnification
            for row in 0..<9 {
                for column in 0..<9 {
                    let rect = NormRect(x: (1 - width) * Double(column) / 8,
                                        y: (1 - height) * Double(row) / 8, width: width, height: height)
                    let overlap = rect.intersection(primary).area
                    let union = rect.area + primary.area - overlap
                    guard union > 0, overlap / union < 0.70 else { continue }
                    guard (features.faces + features.people).allSatisfy({ cutAmount($0.rect, by: rect) == 0 }),
                          features.objects.allSatisfy({ $0.confidence < 0.5 || cutAmount($0.rect, by: rect) == 0 }) else { continue }
                    let value = score(rect, features: features, table: table, aesthetics: aesthetics)
                    guard value >= primaryScore - 0.12, value > (best?.score ?? -.infinity) else { continue }
                    best = CropPlan(rect: rect, magnification: magnification, score: value)
                }
            }
        }
        return best
    }

    /// Ein kleines Motiv, das die Aufmerksamkeit am stärksten anzieht, aber außerhalb von `primary`
    /// oder ganz am Rand liegt: Ein großer Gegenstand gewinnt sonst allein durch seine Fläche.
    /// `nil`, wenn der stärkste Punkt schon gut im Rahmen liegt, nicht klar stärker oder nicht kompakt ist,
    /// oder wenn `primary` ein Gesicht oder eine Person zeigt.
    func focalDetail(missedBy primary: NormRect, features: SceneFeatures, photoAspect: Double,
                     maximumMagnification: Double) -> CropPlan? {
        let map = features.saliency
        // NaN, Unendlich und Werte außerhalb 0…1 schalten die Regel ab.
        guard (0...1).contains(configuration.focalDetailMaximumArea),
              map.values.count == map.columns * map.rows, map.values.count > 1,
              !(features.faces + features.people).contains(where: {
                  $0.rect.intersection(primary).area > 0.5 * $0.rect.area
              }) else { return nil }
        func center(_ index: Int) -> NormPoint {
            NormPoint(x: (Double(index % map.columns) + 0.5) / Double(map.columns),
                      y: (Double(index / map.columns) + 0.5) / Double(map.rows))
        }
        // Ein Motiv ganz am Rand des Rahmens gilt auch als verfehlt.
        let marginX = primary.width * 0.12
        let marginY = primary.height * 0.12
        var peakIndex = 0
        var insidePeak = 0.0
        for (index, value) in map.values.enumerated() {
            if value > map.values[peakIndex] { peakIndex = index }
            let point = center(index)
            if point.x >= primary.minX + marginX, point.x <= primary.maxX - marginX,
               point.y >= primary.minY + marginY, point.y <= primary.maxY - marginY {
                insidePeak = max(insidePeak, value)
            }
        }
        let peak = map.values[peakIndex]
        // Häufigster Fall zuerst: Der stärkste Punkt liegt schon gut im Rahmen.
        guard peak > insidePeak else { return nil }
        let floor = map.values.sorted()[map.values.count / 2]
        guard peak - floor > 0.15, peak - floor >= 1.15 * (insidePeak - floor) else { return nil }

        // Zusammenhängende Fläche über halber Höhe des Gipfels.
        let threshold = floor + (peak - floor) / 2
        var blob = [Double](repeating: 0, count: map.values.count)
        var pending = [peakIndex]
        blob[peakIndex] = peak - floor
        var cells = 0
        let maximumCells = Int(Double(map.values.count) * configuration.focalDetailMaximumArea)
        while let index = pending.popLast() {
            cells += 1
            guard cells <= maximumCells else { return nil }
            let column = index % map.columns
            var neighbours = [index - map.columns, index + map.columns]
            if column > 0 { neighbours.append(index - 1) }
            if column < map.columns - 1 { neighbours.append(index + 1) }
            for next in neighbours where blob.indices.contains(next) && blob[next] == 0 && map.values[next] >= threshold {
                blob[next] = map.values[next] - floor
                pending.append(next)
            }
        }
        var local = features
        local.saliency = SaliencyMap(columns: map.columns, rows: map.rows, values: blob)
        local.aestheticGrid = nil
        guard let detail = plan(local, photoAspect: photoAspect, maximumMagnification: maximumMagnification),
              detail.magnification > 1,
              (features.faces + features.people).allSatisfy({ cutAmount($0.rect, by: detail.rect) == 0 })
        else { return nil }
        return detail
    }

    /// Ein einzelner kompakter Gegenstand in einer Landschaft (Boot am Strand, Hütte am Hang), der im
    /// weiten Ausschnitt verloren ginge oder angeschnitten wäre. Er muss von Vision als Objekt gestützt sein und den stärksten
    /// Aufmerksamkeitspunkt tragen. Die hellste Lichtquelle (Sonne) zählt nicht. Der Ausschnitt lässt
    /// Umgebung stehen: Der Gegenstand füllt höchstens `landscapeDetailShare` des Rahmens.
    func landscapeDetail(tooSmallIn primary: NormRect, features: SceneFeatures, photoAspect: Double,
                         maximumMagnification: Double) -> CropPlan? {
        let map = features.saliency
        guard let grid = features.aestheticGrid, map.values.count == map.columns * map.rows,
              let peakIndex = map.values.indices.max(by: { map.values[$0] < map.values[$1] }) else { return nil }
        let peak = NormPoint(x: (Double(peakIndex % map.columns) + 0.5) / Double(map.columns),
                             y: (Double(peakIndex / map.columns) + 0.5) / Double(map.rows))
        // Die Karte ist grob: Die Spitze darf eine Zelle neben dem Gegenstand liegen.
        let cellX = 1 / Double(map.columns)
        let cellY = 1 / Double(map.rows)
        guard let object = features.objects.filter({ region in
            region.confidence >= 0.35 && region.rect.area > 0 && region.rect.area < 0.15
                && peak.x >= region.rect.minX - cellX && peak.x <= region.rect.maxX + cellX
                && peak.y >= region.rect.minY - cellY && peak.y <= region.rect.maxY + cellY
        }).min(by: { $0.rect.area < $1.rect.area })?.rect,
              max(object.width / primary.width, object.height / primary.height)
                  < configuration.landscapeDetailMinimumShare
                  || object.intersection(primary).area < 0.999 * object.area,
              !isLightSource(object, grid: grid) else { return nil }
        let base = baseSize(imageAspect: features.imageAspect, photoAspect: photoAspect)
        guard configuration.landscapeDetailShare > 0, configuration.landscapeDetailShare <= 1 else { return nil }
        let limit = configuration.landscapeDetailShare * min(base.width / object.width, base.height / object.height)
        let maximum = min(maximumMagnification, limit, configuration.zoomSteps.max() ?? 1)
        // Nur deutlich nähere Stufen, sonst bliebe der Gegenstand klein im Bild.
        var close = self
        close.configuration.zoomSteps.removeAll { $0 < maximum * 0.7 }
        guard !close.configuration.zoomSteps.isEmpty else { return nil }
        guard var detail = close.focalDetail(
            missedBy: NormRect(x: 0, y: 0, width: 0, height: 0), features: features,
            photoAspect: photoAspect, maximumMagnification: maximum) else { return nil }
        // Die Spitze kann am Ende eines länglichen Gegenstands liegen: Den Rahmen so weit
        // verschieben, dass der ganze Gegenstand mit etwas Rand hineinpasst.
        func shifted(_ start: Double, _ length: Double, _ low: Double, _ high: Double) -> Double {
            let margin = min(0.05 * length, (length - (high - low)) / 2)
            return min(max(min(max(start, high + margin - length), low - margin), 0), 1 - length)
        }
        detail.rect.x = shifted(detail.rect.x, detail.rect.width, object.minX, object.maxX)
        detail.rect.y = shifted(detail.rect.y, detail.rect.height, object.minY, object.maxY)
        guard object.intersection(detail.rect).area >= 0.999 * object.area,
              (features.faces + features.people).allSatisfy({ cutAmount($0.rect, by: detail.rect) == 0 })
        else { return nil }
        return detail
    }

    /// Zieht die Sonne (oder eine andere hellste Stelle) die Aufmerksamkeit am stärksten an?
    func attentionIsOnLightSource(_ features: SceneFeatures) -> Bool {
        let map = features.saliency
        guard let grid = features.aestheticGrid, map.values.count == map.columns * map.rows,
              let peak = map.values.indices.max(by: { map.values[$0] < map.values[$1] }) else { return false }
        return isLightSource(NormRect(x: Double(peak % map.columns) / Double(map.columns),
                                      y: Double(peak / map.columns) / Double(map.rows),
                                      width: 1 / Double(map.columns), height: 1 / Double(map.rows)), grid: grid)
    }

    /// Enthält das Rechteck eine helle Stelle, die zu den hellsten des Bildes gehört?
    private func isLightSource(_ rect: NormRect, grid: AestheticGrid) -> Bool {
        var brightest = 0.0
        var inside = 0.0
        for (index, color) in grid.colors.enumerated() {
            let luma = 0.2126 * color.x + 0.7152 * color.y + 0.0722 * color.z
            brightest = max(brightest, luma)
            let left = Double(index % grid.columns) / Double(grid.columns)
            let top = Double(index / grid.columns) / Double(grid.rows)
            let cell = NormRect(x: left, y: top, width: 1 / Double(grid.columns), height: 1 / Double(grid.rows))
            if cell.intersection(rect).area > 0 { inside = max(inside, luma) }
        }
        return inside > 0.7 && inside >= 0.95 * brightest
    }

    /// Vision's broad attention floor can dominate a small interesting detail.
    /// Suppress the common background only when a genuine localized peak exists.
    func focusedMap(_ original: SaliencyMap) -> SaliencyMap {
        let sorted = original.values.sorted()
        let floor = sorted[sorted.count / 2]
        let peak = original.maximum
        let range = peak - floor
        guard range > max(0.015, peak * 0.12) else { return original }
        let values = original.values.map { value -> Double in
            let foreground = max(0, (value - floor) / range)
            return foreground * foreground
        }
        return SaliencyMap(columns: original.columns, rows: original.rows, values: values)
    }

    /// A closer landscape crop can win when it retains most localized interest
    /// and makes the subject substantially more prominent.
    func hasFocusedGain(_ close: NormRect, over wide: NormRect, features: SceneFeatures) -> Bool {
        let map = focusedMap(features.saliency)
        let table = SummedSaliency(map)
        guard table.total > 0, table.peak > 0 else { return false }
        let coverage = table.sum(close) / table.total
        let gain = table.density(close) - table.density(wide)
        return coverage >= 0.65 && gain >= 0.12
    }

    // MARK: - Suche

    /// Größter Ausschnitt mit Seitenverhältnis `photoAspect` im Bild, in normierten Maßen.
    func baseSize(imageAspect: Double, photoAspect: Double) -> (width: Double, height: Double) {
        guard imageAspect > 0, photoAspect > 0 else { return (1, 1) }
        if imageAspect > photoAspect {
            return (photoAspect / imageAspect, 1)
        } else {
            return (1, imageAspect / photoAspect)
        }
    }

    private func bestPosition(
        width: Double, height: Double, magnification: Double,
        features: SceneFeatures, table: SummedSaliency, aesthetics: AestheticScoring?
    ) -> CropPlan {
        let rangeX = max(0, 1 - width)
        let rangeY = max(0, 1 - height)
        // Bei fotografischer Zusatzbewertung reicht ein etwas gröberes Raster.
        // Drei Feinsuchschritte bleiben erhalten; die Basislinie bleibt unverändert.
        let steps = max(2, aesthetics == nil ? configuration.positionSteps : min(configuration.positionSteps, 9))

        var bestRect = NormRect(x: rangeX / 2, y: rangeY / 2, width: width, height: height)
        var bestScore = -Double.infinity
        for i in 0..<steps {
            for j in 0..<steps {
                let rect = NormRect(
                    x: rangeX * Double(i) / Double(steps - 1),
                    y: rangeY * Double(j) / Double(steps - 1),
                    width: width, height: height)
                let value = score(rect, features: features, table: table, aesthetics: aesthetics)
                if value > bestScore {
                    bestScore = value
                    bestRect = rect
                }
            }
        }

        // Feinsuche um den besten Punkt mit halbierter Schrittweite.
        var stepX = rangeX / Double(steps - 1)
        var stepY = rangeY / Double(steps - 1)
        for _ in 0..<3 {
            stepX /= 2
            stepY /= 2
            for dx in [-stepX, 0, stepX] {
                for dy in [-stepY, 0, stepY] where dx != 0 || dy != 0 {
                    let rect = NormRect(
                        x: min(max(bestRect.x + dx, 0), rangeX),
                        y: min(max(bestRect.y + dy, 0), rangeY),
                        width: width, height: height)
                    let value = score(rect, features: features, table: table, aesthetics: aesthetics)
                    if value > bestScore {
                        bestScore = value
                        bestRect = rect
                    }
                }
            }
        }
        return CropPlan(rect: bestRect, magnification: magnification, score: bestScore)
    }

    // MARK: - Bewertung

    func score(_ rect: NormRect, features: SceneFeatures, table: SummedSaliency,
               aesthetics: AestheticScoring? = nil) -> Double {
        let inside = table.sum(rect)
        let coverage = inside / table.total
        var value = coverage - configuration.areaWeight * rect.area
        if let aesthetics {
            value += configuration.aestheticWeight * aesthetics.score(rect)
            value += 0.35 * table.density(rect)
        }

        if inside > 0 {
            let centroid = table.centroid(rect, mass: inside)
            let relative = NormPoint(
                x: (centroid.x - rect.x) / rect.width, y: (centroid.y - rect.y) / rect.height)
            value += configuration.compositionWeight * thirdsScore(relative)

            let bandX = rect.width * configuration.edgeBand
            let bandY = rect.height * configuration.edgeBand
            let inner = NormRect(
                x: rect.x + bandX, y: rect.y + bandY,
                width: rect.width - 2 * bandX, height: rect.height - 2 * bandY)
            let edgeFraction = 1 - table.sum(inner) / inside
            let expected = 1 - inner.area / rect.area
            value -= configuration.edgePenalty * max(0, edgeFraction - expected)
        }

        if let horizon = features.horizon, let y = horizon.y, abs(horizon.angleDegrees) < 10 {
            let relative = (y - rect.y) / rect.height
            if relative > 0, relative < 1 {
                let distance = min(abs(relative - 1.0 / 3), abs(relative - 2.0 / 3))
                value += configuration.horizonWeight * (1 - min(distance / 0.15, 1))
            }
        }

        for object in features.objects {
            value -= configuration.cutPenalty * object.confidence * cutAmount(object.rect, by: rect)
        }
        for face in features.faces {
            value -= configuration.faceCutPenalty * face.confidence * cutAmount(face.rect, by: rect)
        }
        // Preserve whole people, including distant people without a detectable face.
        for person in features.people {
            value -= configuration.faceCutPenalty * person.confidence * cutAmount(person.rect, by: rect)
        }
        // A small person in a landscape can provide scale and depth.
        if features.horizon?.y != nil || features.objects.count > 1 {
            let context = features.people.map { person -> Double in
                guard person.rect.area > 0, person.rect.intersection(rect).area / person.rect.area >= 0.98 else { return 0 }
                let size = person.rect.height / rect.height
                let scale = max(0, 1 - abs(size - 0.28) / 0.28)
                return person.confidence * scale
            }.max() ?? 0
            value += 0.30 * context
        }
        return value
    }

    /// 1 bei Schwerpunkt auf einem Drittelpunkt, 0 ab 0,3 Abstand.
    func thirdsScore(_ point: NormPoint) -> Double {
        var nearest = Double.infinity
        for x in [1.0 / 3, 2.0 / 3] {
            for y in [1.0 / 3, 2.0 / 3] {
                nearest = min(nearest, point.distance(to: NormPoint(x: x, y: y)))
            }
        }
        return 1 - min(nearest / 0.3, 1)
    }

    /// 0, wenn das Objekt ganz drin oder ganz draußen liegt; 1 bei halbem Anschnitt.
    func cutAmount(_ object: NormRect, by crop: NormRect) -> Double {
        guard object.area > 0 else { return 0 }
        let visible = object.intersection(crop).area / object.area
        guard visible > 0.02, visible < 0.98 else { return 0 }
        return 2 * min(visible, 1 - visible)
    }
}

/// Summierte Wichtigkeit für Rechteck-Summen in O(1). Bilineare Auswertung ist für
/// stückweise konstante Zellen exakt, deshalb auch für Bruchteile von Zellen genau.
struct SummedSaliency: Sendable {
    let columns: Int
    let rows: Int
    let peak: Double
    private let mass: [Double]
    private let massX: [Double]
    private let massY: [Double]

    init(_ map: SaliencyMap) {
        columns = map.columns
        rows = map.rows
        peak = map.maximum
        let stride = columns + 1
        var mass = [Double](repeating: 0, count: stride * (rows + 1))
        var massX = mass
        var massY = mass
        for row in 0..<rows {
            var rowSum = 0.0
            var rowSumX = 0.0
            var rowSumY = 0.0
            let centerY = (Double(row) + 0.5) / Double(rows)
            for column in 0..<columns {
                let value = map.value(column: column, row: row)
                let centerX = (Double(column) + 0.5) / Double(columns)
                rowSum += value
                rowSumX += value * centerX
                rowSumY += value * centerY
                let index = (row + 1) * stride + column + 1
                mass[index] = mass[index - stride] + rowSum
                massX[index] = massX[index - stride] + rowSumX
                massY[index] = massY[index - stride] + rowSumY
            }
        }
        self.mass = mass
        self.massX = massX
        self.massY = massY
    }

    var total: Double { mass[mass.count - 1] }

    func density(_ rect: NormRect, mass inside: Double? = nil) -> Double {
        guard rect.area > 0, peak > 0 else { return 0 }
        return min(1, max(0, (inside ?? sum(rect)) / (rect.area * Double(columns * rows) * peak)))
    }

    func sum(_ rect: NormRect) -> Double {
        area(rect, in: mass)
    }

    func centroid(_ rect: NormRect, mass inside: Double) -> NormPoint {
        NormPoint(x: area(rect, in: massX) / inside, y: area(rect, in: massY) / inside)
    }

    private func area(_ rect: NormRect, in table: [Double]) -> Double {
        let r = rect.clampedToUnit()
        guard !r.isEmpty else { return 0 }
        let x0 = r.minX * Double(columns)
        let x1 = r.maxX * Double(columns)
        let y0 = r.minY * Double(rows)
        let y1 = r.maxY * Double(rows)
        return value(x1, y1, table) - value(x0, y1, table) - value(x1, y0, table)
            + value(x0, y0, table)
    }

    /// Integral über [0, u] × [0, v] in Zellkoordinaten.
    private func value(_ u: Double, _ v: Double, _ table: [Double]) -> Double {
        let stride = columns + 1
        let c0 = min(Int(u.rounded(.down)), columns - 1)
        let r0 = min(Int(v.rounded(.down)), rows - 1)
        let fu = u - Double(c0)
        let fv = v - Double(r0)
        let a = table[r0 * stride + c0]
        let b = table[r0 * stride + c0 + 1]
        let c = table[(r0 + 1) * stride + c0]
        let d = table[(r0 + 1) * stride + c0 + 1]
        return a * (1 - fu) * (1 - fv) + b * fu * (1 - fv) + c * (1 - fu) * fv + d * fu * fv
    }
}
