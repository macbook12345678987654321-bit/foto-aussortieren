// Regeln und gespeicherter Stand, ohne Bezug zu Oberfläche oder Fotos-Mediathek.
import Foundation

struct Foto: Identifiable, Equatable {
    let id: String
    let datum: Date?
    var video = false
    var dauer: TimeInterval = 0
    var screenshot = false
    var favorit = false
    var breite = 0
    var hoehe = 0
    var geaendert = 0.0
    /// Was schon die Mediathek weiß: Selfie, Panorama, Serie, Bildschirmaufnahme.
    var arten = Motive()
    let monat: String
    /// Monat × 100 + Tag, 0 ohne Datum. Für „An diesem Tag“.
    let tag: Int

    init(id: String, datum: Date?, video: Bool = false, dauer: TimeInterval = 0, screenshot: Bool = false, favorit: Bool = false, breite: Int = 0, hoehe: Int = 0, geaendert: Double = 0, arten: Motive = Motive()) {
        self.id = id; self.datum = datum; self.video = video; self.dauer = dauer; self.screenshot = screenshot; self.favorit = favorit
        self.breite = breite; self.hoehe = hoehe; self.geaendert = geaendert; self.arten = arten
        if let datum {
            let t = Calendar.current.dateComponents([.year, .month, .day], from: datum)
            monat = String(format: "%04d-%02d", t.year ?? 0, t.month ?? 0)
            tag = (t.month ?? 0) * 100 + (t.day ?? 0)
        } else { monat = "ohne"; tag = 0 }
    }
}

/// Reihenfolge beim Durchwischen.
enum Folge: String, CaseIterable, Identifiable {
    case neu, alt, gross, zufall
    var id: String { rawValue }
    var name: String { switch self { case .neu: "Der Reihe nach"; case .alt: "Älteste zuerst"; case .gross: "Größte zuerst"; case .zufall: "Zufällig" } }
}

enum Entscheidung: String, Codable { case behalten, weg }

/// Ein Schritt kann viele Fotos betreffen. Gemerkt wird, was vorher galt.
struct Schritt: Codable, Equatable { var ids: [String]; var vorher: [String: Entscheidung] }

/// Alle Entscheidungen. Schlüssel ist die eindeutige Kennung aus der Mediathek, nie der Dateiname.
struct Stand: Codable, Equatable {
    var eintraege: [String: Entscheidung] = [:]
    var verlauf: [Schritt] = []
    var geloescht = 0

    mutating func entscheide(_ ids: [String], _ was: Entscheidung) {
        guard !ids.isEmpty else { return }
        var vorher: [String: Entscheidung] = [:]
        for id in ids { if let e = eintraege[id] { vorher[id] = e } }
        for id in ids { eintraege[id] = was }
        verlauf.append(Schritt(ids: ids, vorher: vorher))
        if verlauf.count > 300 { verlauf.removeFirst(verlauf.count - 300) }
    }
    mutating func zurueck() -> [String]? {
        guard let s = verlauf.popLast() else { return nil }
        for id in s.ids { eintraege[id] = s.vorher[id] }
        return s.ids
    }
    mutating func vergiss(_ ids: Set<String>) {
        ids.forEach { eintraege[$0] = nil }
        verlauf = verlauf.compactMap { s in
            let rest = s.ids.filter { !ids.contains($0) }
            return rest.isEmpty ? nil : Schritt(ids: rest, vorher: s.vorher)
        }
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

func richtung(_ dx: Double, _ dy: Double) -> Entscheidung? {
    guard abs(dx) > abs(dy), abs(dx) > 110 else { return nil }
    return dx > 0 ? .behalten : .weg
}

func groesse(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }
/// Zeitlicher Abstand in einem Wort, etwa „4 Sekunden“.
func abstand(_ a: Date?, _ b: Date?) -> String? {
    guard let a, let b else { return nil }
    let s = Int(abs(a.timeIntervalSince(b)).rounded())
    func t(_ n: Int, _ eins: String, _ viele: String) -> String { n == 1 ? "1 \(eins)" : "\(n) \(viele)" }
    if s < 1 { return "gleichzeitig" }
    if s < 60 { return t(s, "Sekunde", "Sekunden") }
    if s < 3600 { return t(s / 60, "Minute", "Minuten") }
    if s < 86_400 { return t(s / 3600, "Stunde", "Stunden") }
    return t(s / 86_400, "Tag", "Tage")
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
    /// Gewählte Reihenfolge, bewusst in eigener Datei: So bleibt der gespeicherte Stand älterer Fassungen lesbar.
    var folge: Folge {
        get {
            if let d = try? Data(contentsOf: folgeDatei), let f = Folge(rawValue: String(decoding: d, as: UTF8.self)) { return f }
            return FileManager.default.fileExists(atPath: zufallDatei.path) ? .zufall : .neu // Bis Fassung 1.2 gab es nur diese zwei.
        }
        set {
            try? FileManager.default.createDirectory(at: folgeDatei.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(newValue.rawValue.utf8).write(to: folgeDatei, options: .atomic)
        }
    }
    private var folgeDatei: URL { datei.deletingLastPathComponent().appendingPathComponent("folge") }
    private var zufallDatei: URL { datei.deletingLastPathComponent().appendingPathComponent("zufall") }
    // Die Fingerabdrücke lassen sich jederzeit neu berechnen. Ist die Datei kaputt, wird sie ersetzt.
    private var merkDatei: URL { datei.deletingLastPathComponent().appendingPathComponent("analyse.plist") }
    func merkmaleLaden() async -> [String: Merkmal] {
        let d = merkDatei
        return await Task.detached { (try? Data(contentsOf: d)).flatMap { try? PropertyListDecoder().decode([String: Merkmal].self, from: $0) } ?? [:] }.value
    }
    func merkmaleSpeichern(_ m: [String: Merkmal]) {
        reihe.async { [merkDatei] in
            let k = PropertyListEncoder(); k.outputFormat = .binary
            try? FileManager.default.createDirectory(at: merkDatei.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? k.encode(m).write(to: merkDatei, options: .atomic)
        }
    }
    // Motive liegen in eigener Datei, damit die Fingerabdrücke nicht neu berechnet werden müssen.
    private var motivDatei: URL { datei.deletingLastPathComponent().appendingPathComponent("motive.plist") }
    func motiveLaden() async -> [String: MotivEintrag] {
        let d = motivDatei
        return await Task.detached { (try? Data(contentsOf: d)).flatMap { try? PropertyListDecoder().decode([String: MotivEintrag].self, from: $0) } ?? [:] }.value
    }
    func motiveSpeichern(_ m: [String: MotivEintrag]) {
        reihe.async { [motivDatei] in
            let k = PropertyListEncoder(); k.outputFormat = .binary
            try? FileManager.default.createDirectory(at: motivDatei.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? k.encode(m).write(to: motivDatei, options: .atomic)
        }
    }
    func fertig() { reihe.sync {} }
}
