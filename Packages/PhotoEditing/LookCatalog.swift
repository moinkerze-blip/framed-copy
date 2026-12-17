import Foundation

/// Die eigenen Looks der App (D2). Reihenfolge = Reihenfolge der Looks-Leiste.
/// Anzeigenamen stehen als Schlüssel `look.<id>` in SCREENS.md und im String Catalog (E3).
public enum LookCatalog {
    public static let sommer = Look(
        id: "sommer", displayNameKey: "look.sommer", lutResource: "sommer")
    public static let frisch = Look(
        id: "frisch", displayNameKey: "look.frisch", lutResource: "frisch")
    public static let matt = Look(id: "matt", displayNameKey: "look.matt", lutResource: "matt")
    public static let kuehl = Look(id: "kuehl", displayNameKey: "look.kuehl", lutResource: "kuehl")
    public static let analog = Look(
        id: "analog", displayNameKey: "look.analog", lutResource: "analog")
    public static let grafit = Look(
        id: "grafit", displayNameKey: "look.grafit", lutResource: "grafit")

    public static let all: [Look] = [.original, sommer, frisch, matt, kuehl, analog, grafit]

    public static func look(id: String) -> Look? {
        all.first { $0.id == id }
    }

    /// Lädt die Farbtabelle eines Looks aus dem Paket; `nil` für „Original“.
    public static func lut(for look: Look) throws -> CubeLUT? {
        guard let resource = look.lutResource else { return nil }
        guard
            let url = Bundle.module.url(
                forResource: resource, withExtension: "cube", subdirectory: "Looks")
        else {
            throw CubeLUTError.resourceMissing(resource)
        }
        return try CubeLUT(parsing: String(contentsOf: url, encoding: .utf8))
    }
}
