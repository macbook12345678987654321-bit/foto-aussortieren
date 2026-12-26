// Regeln und gespeicherter Stand, ohne Bezug zu Oberfläche oder Fotos-Mediathek.
import Foundation

struct Foto: Identifiable, Equatable {
    let id: String
    let datum: Date?
    var video = false
    var dauer: TimeInterval = 0
    let monat: String

    init(id: String, datum: Date?, video: Bool = false, dauer: TimeInterval = 0) {
        self.id = id; self.datum = datum; self.video = video; self.dauer = dauer
        if let datum {
            let t = Calendar.current.dateComponents([.year, .month], from: datum)
            monat = String(format: "%04d-%02d", t.year ?? 0, t.month ?? 0)
        } else { monat = "ohne" }
    }
}

enum Entscheidung: String, Codable { case behalten, weg }

/// Alle Entscheidungen. Schlüssel ist die eindeutige Kennung aus der Mediathek, nie der Dateiname.
struct Stand: Codable, Equatable {
    var eintraege: [String: Entscheidung] = [:]
    var verlauf: [String] = []

    mutating func entscheide(_ id: String, _ was: Entscheidung) {
        eintraege[id] = was
        verlauf.removeAll { $0 == id }
        verlauf.append(id)
        if verlauf.count > 500 { verlauf.removeFirst(verlauf.count - 500) }
    }
    mutating func zurueck() -> String? {
        guard let id = verlauf.popLast() else { return nil }
        eintraege[id] = nil
        return id
    }
    mutating func vergiss(_ ids: Set<String>) {
        ids.forEach { eintraege[$0] = nil }
        verlauf.removeAll { ids.contains($0) }
    }
}

struct Monat: Identifiable, Equatable {
    let id: String
    var alle = 0
    var offen = 0
    var name: String {
        let t = id.split(separator: "-").compactMap { Int($0) }
        guard t.count == 2, let d = Calendar.current.date(from: DateComponents(year: t[0], month: t[1], day: 15)) else { return "Ohne Datum" }
        return d.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "de_DE")))
    }
}

/// Erwartet nach Datum sortierte Fotos und behält diese Reihenfolge.
func monate(_ fotos: [Foto], _ stand: Stand) -> [Monat] {
    var liste: [Monat] = [], ort: [String: Int] = [:]
    for f in fotos {
        let i = ort[f.monat] ?? liste.count
        if i == liste.count { liste.append(Monat(id: f.monat)); ort[f.monat] = i }
        liste[i].alle += 1
        if stand.eintraege[f.id] == nil { liste[i].offen += 1 }
    }
    return liste
}

func richtung(_ dx: Double, _ dy: Double) -> Entscheidung? {
    guard abs(dx) > abs(dy), abs(dx) > 110 else { return nil }
    return dx > 0 ? .behalten : .weg
}

func anzahl(_ n: Int) -> String { n == 1 ? "1 Aufnahme" : "\(n) Aufnahmen" }

/// Speichert jeden Schritt sofort, aber neben der Oberfläche.
final class Ablage {
    private let datei: URL
    private let reihe = DispatchQueue(label: "ablage")
    init(_ datei: URL) { self.datei = datei }

    /// Eine kaputte Datei wird beiseitegelegt und nie überschrieben.
    func laden() -> (stand: Stand, kaputt: Bool) {
        guard FileManager.default.fileExists(atPath: datei.path) else { return (Stand(), false) }
        if let d = try? Data(contentsOf: datei), let s = try? JSONDecoder().decode(Stand.self, from: d) { return (s, false) }
        let weg = datei.deletingPathExtension().appendingPathExtension("kaputt-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: datei, to: weg)
        return (Stand(), true)
    }
    func speichern(_ s: Stand, fehler: @escaping () -> Void) {
        reihe.async { [datei] in
            do {
                try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(s).write(to: datei, options: .atomic)
            } catch { DispatchQueue.main.async(execute: fehler) }
        }
    }
    func fertig() { reihe.sync {} }
}
