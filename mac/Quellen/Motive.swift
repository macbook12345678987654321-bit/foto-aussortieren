// Erkennt, was auf einem Bild zu sehen ist. Rechnet mit Apples Bilderkennung auf diesem Mac, nichts wird hochgeladen.
import CoreGraphics
import Foundation
import Vision

/// Die Reihenfolge steht in gespeicherten Dateien: Neues nur hinten anfügen.
enum Motiv: Int, CaseIterable, Codable {
    case selfies, person, gruppe, gebaeude, landschaft, tiere, essen, pflanzen, fahrzeuge, dokumente, panoramen, serien, aufnahmen
    var name: String {
        switch self {
        case .selfies: "Selfies"; case .person: "Eine Person"; case .gruppe: "Mehrere Personen"; case .gebaeude: "Gebäude und Stadt"; case .landschaft: "Landschaft"
        case .tiere: "Tiere"; case .essen: "Essen"; case .pflanzen: "Pflanzen"; case .fahrzeuge: "Fahrzeuge"; case .dokumente: "Dokumente"
        case .panoramen: "Panoramen"; case .serien: "Serienaufnahmen"; case .aufnahmen: "Bildschirmaufnahmen"
        }
    }
    var bild: String {
        switch self {
        case .selfies: "person.crop.square"; case .person: "person"; case .gruppe: "person.2"; case .gebaeude: "building.2"; case .landschaft: "mountain.2"
        case .tiere: "pawprint"; case .essen: "fork.knife"; case .pflanzen: "leaf"; case .fahrzeuge: "car"; case .dokumente: "doc.text"
        case .panoramen: "pano"; case .serien: "square.stack.3d.down.right"; case .aufnahmen: "record.circle"
        }
    }
    /// Steht schon in der Mediathek und muss nicht geschätzt werden.
    var bekannt: Bool { [.selfies, .panoramen, .serien, .aufnahmen].contains(self) }
    var text: String { self == .serien ? "Von jeder Serie siehst du nur das Titelbild." : bekannt ? "So in Fotos vermerkt." : "Vom Mac geschätzt, einzelne Bilder können falsch einsortiert sein." }
}

/// Mehrere Motive auf einmal, etwa Person und Landschaft.
struct Motive: OptionSet, Codable, Hashable {
    let rawValue: Int
    init(rawValue: Int) { self.rawValue = rawValue }
    init() { rawValue = 0 }
    init(_ m: Motiv...) { rawValue = m.reduce(0) { $0 | 1 << $1.rawValue } }
    func hat(_ m: Motiv) -> Bool { rawValue & 1 << m.rawValue != 0 }
}

struct MotivEintrag: Codable, Equatable {
    /// Hochzählen, wenn sich die Erkennung ändert. Dann wird neu untersucht.
    static let aktuell = 1
    var motive: Motive
    var stand: Double
    var fassung = MotivEintrag.aktuell
}

/// Apples Begriffe für den Bildinhalt, zusammengefasst zu unseren Gruppen.
let begriffe: [(Motiv, Set<String>)] = [
    (.gebaeude, ["building", "skyscraper", "cityscape", "castle", "tower", "belltower", "clock_tower", "bridge", "monument", "ruins", "lighthouse", "barn", "arch", "street", "alley", "dome", "stadium", "windmill", "house_single", "apartment", "domicile", "storefront", "pyramid", "obelisk", "fountain", "crosswalk"]),
    (.landschaft, ["mountain", "hill", "cliff", "canyon", "desert", "volcano", "sand_dune", "island", "beach", "shore", "ocean", "lake", "river", "creek", "waterfall", "waterways", "wetland", "glacier", "iceberg", "forest", "jungle", "sunset_sunrise", "farm", "rice_field", "vineyard", "aurora"]),
    (.tiere, ["animal"]),
    (.essen, ["food", "drink", "fruit", "vegetable", "dessert"]),
    (.pflanzen, ["flower", "blossom", "bouquet", "flower_arrangement", "decorative_plant", "cactus", "mushroom", "ferns", "bonsai", "garden"]),
    (.fahrzeuge, ["vehicle"]),
    (.dokumente, ["document", "receipt", "printed_page", "handwriting", "newspaper", "sticky_note", "envelope"]),
]

/// Fragt Apples Bilderkennung. nil heißt: hat nicht geklappt, später noch einmal.
func erkenne(_ bild: CGImage, melde: ((String) -> Void)? = nil) -> Motive? {
    autoreleasepool {
        let inhalt = VNClassifyImageRequest(), gesichter = VNDetectFaceRectanglesRequest(), menschen = VNDetectHumanRectanglesRequest()
        do { try VNImageRequestHandler(cgImage: bild, options: [:]).perform([inhalt, gesichter, menschen]) } catch { melde?("Bilderkennung: \(error)"); return nil }
        guard let b = inhalt.results, !b.isEmpty else { return nil }
        let sicher = b.filter { $0.confidence >= 0.4 }
        melde?("Begriffe: " + b.filter { $0.confidence >= 0.1 }.sorted { $0.confidence > $1.confidence }.prefix(12).map { "\($0.identifier) \(String(format: "%.2f", $0.confidence))" }.joined(separator: ", "))
        var m = Motive()
        for (motiv, woerter) in begriffe where sicher.contains(where: { woerter.contains($0.identifier) }) { m.insert(Motive(motiv)) }
        melde?("Gesichter: \((gesichter.results ?? []).map { String(format: "%.3f/%.2f", $0.boundingBox.height, $0.confidence) }), Menschen: \((menschen.results ?? []).map { String(format: "%.3f/%.2f", $0.boundingBox.height, $0.confidence) })")
        let n = max(zahl((gesichter.results ?? []).map(\.boundingBox.height), 0.04), zahl((menschen.results ?? []).filter { $0.confidence > 0.6 }.map(\.boundingBox.height), 0.2))
        melde?("Personen: \(n)")
        if n == 1 { m.insert(Motive(.person)) } else if n > 1 { m.insert(Motive(.gruppe)) }
        return m
    }
}
/// Passanten im Hintergrund zählen nicht: Wer viel kleiner ist als die größte Person, fällt weg.
private func zahl(_ hoehen: [CGFloat], _ mindestens: CGFloat) -> Int {
    guard let g = hoehen.max(), g >= mindestens else { return 0 }
    return hoehen.filter { $0 >= max(mindestens, g * 0.4) }.count
}
