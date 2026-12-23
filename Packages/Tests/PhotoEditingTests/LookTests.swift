import Foundation
import XCTest

@testable import PhotoEditing

final class CubeLUTTests: XCTestCase {
    /// Tabelle der Größe 2, die jede Farbe unverändert lässt.
    private let identity2 = """
        TITLE "id"
        # Kommentar
        LUT_3D_SIZE 2
        DOMAIN_MIN 0.0 0.0 0.0
        DOMAIN_MAX 1.0 1.0 1.0
        0 0 0
        1 0 0
        0 1 0
        1 1 0
        0 0 1
        1 0 1
        0 1 1
        1 1 1
        """

    func testParsesRedFastestOrder() throws {
        let lut = try CubeLUT(parsing: identity2)
        XCTAssertEqual(lut.size, 2)
        XCTAssertEqual(lut.entry(r: 1, g: 0, b: 0), SIMD3(1, 0, 0))
        XCTAssertEqual(lut.entry(r: 0, g: 1, b: 0), SIMD3(0, 1, 0))
        XCTAssertEqual(lut.entry(r: 0, g: 0, b: 1), SIMD3(0, 0, 1))
    }

    func testTrilinearIdentityKeepsColor() throws {
        let lut = try CubeLUT(parsing: identity2)
        for color in [
            SIMD3<Float>(0.2, 0.5, 0.9), SIMD3(1, 1, 1), SIMD3(0, 0, 0), SIMD3(0.33, 0.66, 0.01),
        ] {
            let out = lut.apply(color)
            XCTAssertEqual(out.x, color.x, accuracy: 1e-5)
            XCTAssertEqual(out.y, color.y, accuracy: 1e-5)
            XCTAssertEqual(out.z, color.z, accuracy: 1e-5)
        }
    }

    func testApplyClampsInput() throws {
        let lut = try CubeLUT(parsing: identity2)
        XCTAssertEqual(lut.apply(SIMD3(-0.5, 1.5, 0.5)), SIMD3(0, 1, 0.5))
    }

    func testRejectsBrokenFiles() {
        XCTAssertThrowsError(try CubeLUT(parsing: "0 0 0")) {
            XCTAssertEqual($0 as? CubeLUTError, .missingSize)
        }
        XCTAssertThrowsError(try CubeLUT(parsing: "LUT_3D_SIZE 2\n0 0 0")) {
            XCTAssertEqual($0 as? CubeLUTError, .wrongEntryCount(expected: 8, found: 1))
        }
        XCTAssertThrowsError(try CubeLUT(parsing: "LUT_3D_SIZE 2\n0 x 0")) {
            XCTAssertEqual($0 as? CubeLUTError, .invalidLine(2))
        }
        XCTAssertThrowsError(try CubeLUT(parsing: "LUT_3D_SIZE 2\nDOMAIN_MAX 2 2 2")) {
            XCTAssertEqual($0 as? CubeLUTError, .unsupportedDomain)
        }
        XCTAssertThrowsError(try CubeLUT(parsing: "LUT_3D_SIZE 1\n0 0 0")) {
            XCTAssertEqual($0 as? CubeLUTError, .invalidSize(1))
        }
    }

    /// Ungültige Eingaben (Befund von Codex): kein Absturz, andere Kanäle unverändert.
    func testNaNAndInfinityInputDoNotCrash() throws {
        let lut = try CubeLUT(parsing: identity2)
        let nanRed = lut.apply(SIMD3(.nan, 0.5, 1))
        XCTAssertEqual(nanRed.x, 0)
        XCTAssertEqual(nanRed.y, 0.5, accuracy: 1e-6)
        XCTAssertEqual(nanRed.z, 1, accuracy: 1e-6)
        let mixed = lut.apply(SIMD3(0.25, .nan, .infinity))
        XCTAssertEqual(mixed.x, 0.25, accuracy: 1e-6)
        XCTAssertEqual(mixed.y, 0)
        XCTAssertEqual(mixed.z, 1, accuracy: 1e-6)
        XCTAssertEqual(lut.apply(SIMD3(-.infinity, 0.75, .nan)), SIMD3(0, 0.75, 0))
    }

    func testRejectsNaNAndInfinityEntries() {
        for bad in ["nan", "inf", "-inf", "NaN"] {
            let text = "LUT_3D_SIZE 2\n" + String(repeating: "0 0 0\n", count: 7) + "0 \(bad) 0"
            XCTAssertThrowsError(try CubeLUT(parsing: text), bad) {
                XCTAssertEqual($0 as? CubeLUTError, .invalidLine(9), bad)
            }
        }
        var values = [Float](repeating: 0, count: 24)
        values[5] = .nan
        XCTAssertThrowsError(try CubeLUT(size: 2, values: values)) {
            XCTAssertEqual($0 as? CubeLUTError, .invalidValue)
        }
    }

    func testRGBADataLayout() throws {
        let data = try CubeLUT(parsing: identity2).rgbaFloatData()
        XCTAssertEqual(data.count, 8 * 4 * MemoryLayout<Float>.size)
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        XCTAssertEqual(Array(floats[4..<8]), [1, 0, 0, 1])
        XCTAssertEqual(Array(floats[28..<32]), [1, 1, 1, 1])
    }
}

extension CubeLUTTests {
    /// Identität in Größe 33, wie Core Image sie erwartet. Eine asymmetrische Probe macht
    /// vertauschte Rot- und Blauachsen sichtbar.
    func testIdentity33LayoutAndAsymmetricProbe() throws {
        let n = 33
        var values: [Float] = []
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    values += [Float(r), Float(g), Float(b)].map { $0 / Float(n - 1) }
                }
            }
        }
        let lut = try CubeLUT(size: n, values: values)
        let data = lut.rgbaFloatData()
        XCTAssertEqual(data.count, 574_992)
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        // Eintrag 32 = (r 32, g 0, b 0) → reines Rot; Eintrag 32·33² = reines Blau.
        XCTAssertEqual(Array(floats[(32 * 4)..<(32 * 4 + 4)]), [1, 0, 0, 1])
        let blue = 32 * n * n * 4
        XCTAssertEqual(Array(floats[blue..<(blue + 4)]), [0, 0, 1, 1])

        let probe = SIMD3<Float>(0.9, 0.5, 0.1)
        let out = lut.apply(probe)
        XCTAssertEqual(out.x, 0.9, accuracy: 1e-5)
        XCTAssertEqual(out.z, 0.1, accuracy: 1e-5)
    }
}

final class LookCatalogTests: XCTestCase {
    private func luma(_ c: SIMD3<Float>) -> Float { 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z }

    func testCatalogHasOriginalPlusSevenOwnLooks() {
        XCTAssertEqual(LookCatalog.all.count, 8)
        XCTAssertEqual(LookCatalog.all.first, .original)
        XCTAssertEqual(Set(LookCatalog.all.map(\.id)).count, 8)
        for look in LookCatalog.all {
            XCTAssertEqual(look.displayNameKey, "look.\(look.id)")
            XCTAssertEqual(LookCatalog.look(id: look.id), look)
        }
        XCTAssertNil(LookCatalog.look(id: "unbekannt"))
        XCTAssertNil(try LookCatalog.lut(for: .original))
    }

    func testEveryLookHasGermanName() {
        XCTAssertEqual(
            LookCatalog.all.map(LookCatalog.displayName(of:)),
            ["Original", "Sommer", "Winter", "Frisch", "Matt", "Kühl", "Analog", "Grafit"])
        XCTAssertEqual(
            Set(LookCatalog.germanNames.keys), Set(LookCatalog.all.map(\.displayNameKey)))
    }

    func testEveryLookLoadsAndIsSane() throws {
        for look in LookCatalog.all.dropFirst() {
            let lut = try XCTUnwrap(try LookCatalog.lut(for: look), look.id)
            XCTAssertEqual(lut.size, 33, look.id)
            XCTAssertTrue(lut.values.allSatisfy { (0...1).contains($0) }, look.id)

            // Graustufen bleiben in der Reihenfolge (keine Umkehr, kein Banding durch Sprünge).
            var previous: Float = -1
            for step in 0...64 {
                let v = Float(step) / 64
                let y = luma(lut.apply(SIMD3(repeating: v)))
                XCTAssertGreaterThanOrEqual(y, previous - 1e-4, "\(look.id) bei \(v)")
                previous = y
            }
            XCTAssertLessThan(luma(lut.apply(SIMD3(repeating: 0))), 0.12, look.id)
            XCTAssertGreaterThan(luma(lut.apply(SIMD3(repeating: 1))), 0.85, look.id)

            // Ein Look muss sichtbar wirken.
            let samples: [SIMD3<Float>] = [
                SIMD3(0.8, 0.5, 0.3), SIMD3(0.2, 0.4, 0.7), SIMD3(0.3, 0.6, 0.2),
            ]
            let change =
                samples.map { s -> Float in
                    let d = lut.apply(s) - s
                    return abs(d.x) + abs(d.y) + abs(d.z)
                }.max() ?? 0
            XCTAssertGreaterThan(change, 0.04, look.id)
        }
    }

    func testMonochromeLookHasNoColor() throws {
        let lut = try XCTUnwrap(try LookCatalog.lut(for: LookCatalog.grafit))
        let out = lut.apply(SIMD3(0.9, 0.2, 0.4))
        XCTAssertEqual(out.x, out.y, accuracy: 1e-4)
        XCTAssertEqual(out.y, out.z, accuracy: 1e-4)
    }

    /// „Winter“: Schnee verliert den Blaustich, Himmel bleibt blau, Haut bleibt warm.
    func testWinterCleansSnowButKeepsSkyAndSkin() throws {
        let lut = try XCTUnwrap(try LookCatalog.lut(for: LookCatalog.winter))
        for snow in [SIMD3<Float>(0.89, 0.91, 0.95), SIMD3(0.69, 0.74, 0.82)] {
            let out = lut.apply(snow)
            XCTAssertLessThan(out.z - out.x, 0.7 * (snow.z - snow.x))
            XCTAssertGreaterThan(luma(out), luma(snow), "Schnee wird nicht grau")
        }
        // Heller Schnee behält Zeichnung statt auszufressen.
        let bright = lut.apply(SIMD3(0.93, 0.94, 0.96))
        XCTAssertLessThan(max(bright.x, bright.y, bright.z), 1)
        XCTAssertGreaterThan(luma(lut.apply(SIMD3(repeating: 1))), luma(bright) + 0.01)

        let sky = SIMD3<Float>(0.23, 0.41, 0.69)
        let skyOut = lut.apply(sky)
        XCTAssertGreaterThan(skyOut.z - skyOut.x, sky.z - sky.x)
        // Der Himmel wird satter, aber nicht deutlich heller (Abstimmung an echten Schneefotos).
        XCTAssertLessThan(luma(skyOut), luma(sky) + 0.02)
        // Spuren im Schnee: Der Abstand zweier heller Töne bleibt weitgehend erhalten.
        let track = luma(lut.apply(SIMD3(repeating: 0.94))) - luma(lut.apply(SIMD3(repeating: 0.84)))
        XCTAssertGreaterThan(track, 0.09)
        for skin in [SIMD3<Float>(0.87, 0.67, 0.56), SIMD3(0.55, 0.33, 0.14)] {
            let out = lut.apply(skin)
            XCTAssertTrue(out.x > out.y && out.y > out.z)
        }
    }

    /// Gemeinsamer Stil: Der Himmel wird ruhiger, Haut bleibt warm und wird nicht dunkler.
    func testColorLooksCalmSkyAndKeepSkinWarm() throws {
        func spread(_ c: SIMD3<Float>) -> Float { max(c.x, c.y, c.z) - min(c.x, c.y, c.z) }
        let sky = SIMD3<Float>(0.18, 0.38, 0.80)
        for look in [LookCatalog.sommer, LookCatalog.matt, LookCatalog.kuehl, LookCatalog.analog] {
            let out = try XCTUnwrap(try LookCatalog.lut(for: look)).apply(sky)
            XCTAssertLessThan(spread(out), spread(sky), look.id)
            XCTAssertGreaterThan(out.z, out.x, "\(look.id): Himmel bleibt blau")
        }
        for look in LookCatalog.all.dropFirst() where look != LookCatalog.grafit {
            let lut = try XCTUnwrap(try LookCatalog.lut(for: look))
            for skin in [SIMD3<Float>(0.87, 0.67, 0.56), SIMD3(0.55, 0.33, 0.14)] {
                let out = lut.apply(skin)
                XCTAssertTrue(out.x > out.y && out.y > out.z, look.id)
                XCTAssertGreaterThanOrEqual(luma(out), luma(skin), look.id)
            }
        }
    }

    func testWarmAndCoolLooksShiftTheRightWay() throws {
        let gray = SIMD3<Float>(repeating: 0.6)
        let warm = try XCTUnwrap(try LookCatalog.lut(for: LookCatalog.sommer)).apply(gray)
        let cool = try XCTUnwrap(try LookCatalog.lut(for: LookCatalog.kuehl)).apply(gray)
        XCTAssertGreaterThan(warm.x - warm.z, 0.03)
        XCTAssertGreaterThan(cool.z - cool.x, 0.01)
    }
}
