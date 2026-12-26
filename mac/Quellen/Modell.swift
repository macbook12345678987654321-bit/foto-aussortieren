import Foundation

enum Ort: Hashable { case uebersicht, alle, monat(String), duplikate, aehnlich, screenshots, videos, gross, unscharf, korb }

/// Nachfrage und große Ansicht. Beides liegt im Hauptfenster: Apples eigene Dialogfenster ließen die App beim Öffnen manchmal einfrieren.
struct Frage { let titel: String, text: String, knopf: String, tun: @MainActor () -> Void }
struct Blick { let foto: Foto, nein: String, ja: String, tun: @MainActor () -> Void }

@MainActor final class Modell: ObservableObject {
    @Published private(set) var zugriff = Zugriff.unklar
    @Published private(set) var laedt = true
    @Published private(set) var loescht = false
    @Published private(set) var stand: Stand
    @Published private(set) var monatsListe: [Monat] = []
    /// Noch nicht entschiedene Aufnahmen des gewählten Monats.
    @Published private(set) var stapel: [Foto] = []
    @Published private(set) var korb: [Foto] = []
    @Published private(set) var listen: [Ort: [Foto]] = [:]
    @Published private(set) var gruppen: [Ort: [[Foto]]] = [:]
    @Published private(set) var fortschritt: (fertig: Int, von: Int)?
    @Published private(set) var nichtLesbar = 0
    @Published private(set) var gesamt = 0
    @Published var ort: Ort? = .uebersicht { didSet { if ort != oldValue { rechnen() } } }
    @Published var strenge = Strenge.normal { didSet { if strenge != oldValue { gruppieren() } } }
    /// Durchwischen in zufälliger Reihenfolge statt nach Datum.
    @Published var zufall: Bool { didSet { if zufall != oldValue { ablage.zufall = zufall; vorn = nil; rechnen() } } }
    @Published var meldung: String?
    @Published var frage: Frage?
    @Published var blick: Blick?
    var verdeckt: Bool { meldung != nil || frage != nil || blick != nil }
    let mediathek: Mediathek
    private let ablage: Ablage
    /// Neueste zuerst.
    private var fotos: [Foto] = [] { didSet { ordnen() } }
    /// Stellen in `fotos`, zufällig gemischt.
    private var gemischt: [Int] = []
    private var platz: [String: Int] = [:]
    private var los: [String: UInt32] = [:]
    private var nachId: [String: Foto] = [:]
    private(set) var merkmale: [String: Merkmal] = [:]
    private var uebersprungen: [String: Double] = [:]
    private var rohGruppen: [Ort: [[String]]] = [:] { didSet {
        verwandt = [:]
        for g in rohGruppen.values.joined() { for id in g { verwandt[id, default: []].formUnion(g) } }
    } }
    private var verwandt: [String: Set<String>] = [:]
    private var vorn: String?
    private var warten: Task<Void, Never>?
    private var analyse: Task<Void, Never>?
    private var gruppierung: Task<Void, Never>?

    init(_ m: Mediathek, _ a: Ablage) {
        mediathek = m; ablage = a
        let (s, kaputt) = a.laden()
        stand = s; zufall = a.zufall
        if kaputt { meldung = "Der gespeicherte Stand war nicht lesbar und wurde beiseitegelegt. Du fängst neu an, deine Fotos sind unverändert." }
        m.beiAenderung = { [weak self] in Task { @MainActor in self?.geaendert() } }
    }
    var offenGesamt: Int { monatsListe.reduce(0) { $0 + $1.offen } }
    func bytes(_ f: [Foto]) -> Int64 { f.reduce(0) { $0 + (merkmale[$1.id]?.bytes ?? 0) } }
    func bestesFoto(_ g: [Foto]) -> String? { bestes(g, merkmale) }
    /// Vorschlag für eine Gruppe: alles außer dem besten Foto. Favoriten werden nie vorgeschlagen.
    func vorschlag(_ g: [Foto]) -> Set<String> { let b = bestesFoto(g); return Set(g.filter { $0.id != b && !$0.favorit }.map(\.id)) }

    // MARK: Vergleichen
    /// Jedes Foto behält sein Los, damit die Reihenfolge beim Wischen nicht springt.
    private func ordnen() {
        platz = Dictionary(fotos.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        for f in fotos where los[f.id] == nil { los[f.id] = .random(in: 0 ... .max) }
        gemischt = fotos.enumerated().map { (los[$1.id] ?? 0, $0) }.sorted { $0 < $1 }.map(\.1)
    }
    /// Die Aufnahmen direkt davor und danach in der ganzen Mediathek, auch schon entschiedene.
    func nachbarn(_ f: Foto) -> (davor: Foto?, danach: Foto?) {
        guard let i = platz[f.id] else { return (nil, nil) }
        return (i + 1 < fotos.count ? fotos[i + 1] : nil, i > 0 ? fotos[i - 1] : nil)
    }
    func gehoertZu(_ a: Foto, _ b: Foto) -> Bool { verwandt[a.id]?.contains(b.id) == true }
    /// Gibt es noch andere, oder ist das hier das letzte?
    func vergleich(_ f: Foto) -> (text: String, letztes: Bool) {
        let andere = (verwandt[f.id] ?? []).filter { $0 != f.id && nachId[$0] != nil }
        let da = andere.filter { stand.eintraege[$0] != .weg }.count
        if da > 0 { return (da == 1 ? "Es gibt noch 1 ähnliches Foto." : "Es gibt noch \(da) ähnliche Fotos.", false) }
        if !andere.isEmpty { return ("Achtung, das ist das letzte: Alle ähnlichen sind schon in der Löschauswahl.", true) }
        return (fortschritt != nil || gruppierung == nil ? "Ähnliche werden noch gesucht." : "Keine ähnlichen gefunden.", false)
    }

    // MARK: Laden
    func starten() async {
        guard laedt else { return }
        zugriff = await mediathek.zugriff()
        if zugriff == .ja || zugriff == .teilweise {
            merkmale = await ablage.merkmaleLaden()
            await neuLaden()
        }
        laedt = false
    }
    func neuLaden() async {
        fotos = await mediathek.laden()
        nachId = Dictionary(fotos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        gesamt = fotos.count
        rechnen(); analysieren()
    }
    /// Die Mediathek meldet oft viele Änderungen kurz hintereinander.
    private func geaendert() {
        warten?.cancel()
        warten = Task { try? await Task.sleep(nanoseconds: 800_000_000); if !Task.isCancelled { await neuLaden() } }
    }

    // MARK: Untersuchen
    private func analysieren() {
        guard analyse == nil else { return } // Der laufende Durchgang holt Neues am Ende selbst nach.
        analyse = Task { [weak self] in
            while let self, let offen = self.nochOffen(), !Task.isCancelled { await self.durchgang(offen) }
            guard let self else { return }
            self.fortschritt = nil; self.analyse = nil
            self.gruppieren()
        }
    }
    private func nochOffen() -> [Foto]? {
        let l = fotos.filter { merkmale[$0.id]?.stand != $0.geaendert && uebersprungen[$0.id] != $0.geaendert }
        return l.isEmpty ? nil : l
    }
    private func durchgang(_ liste: [Foto]) async {
        fortschritt = (0, liste.count)
        let mediathek = self.mediathek
        await withTaskGroup(of: (Foto, Merkmal?).self) { g in
            var naechste = liste.makeIterator(), fertig = 0
            for _ in 0..<4 { if let f = naechste.next() { g.addTask { (f, await mediathek.merkmal(f)) } } }
            for await (f, m) in g {
                if let m { merkmale[f.id] = m; uebersprungen[f.id] = nil } else { uebersprungen[f.id] = f.geaendert }
                fertig += 1
                if fertig % 20 == 0 { fortschritt = (fertig, liste.count) }
                if fertig % 2000 == 0 { gruppieren() }
                if Task.isCancelled { continue }
                if let n = naechste.next() { g.addTask { (n, await mediathek.merkmal(n)) } }
            }
        }
        nichtLesbar = uebersprungen.count
        merkmaleSichern()
    }
    private func merkmaleSichern() { ablage.merkmaleSpeichern(merkmale.filter { nachId[$0.key] != nil }) }
    private func gruppieren() {
        gruppierung?.cancel()
        let f = fotos, m = merkmale, s = strenge
        gruppierung = Task { [weak self] in
            let rechnung = Task.detached(priority: .utility) { () -> ([[String]], [[String]]) in
                let v = f.compactMap { x in m[x.id].flatMap { Vergleichsbild(x, $0) } }
                return (duplikate(v), aehnliche(v, s))
            }
            let (d, a) = await withTaskCancellationHandler { await rechnung.value } onCancel: { rechnung.cancel() }
            guard let self, !Task.isCancelled else { return }
            self.rohGruppen = [.duplikate: d, .aehnlich: a]
            self.rechnen()
        }
    }
    func warteAufAnalyse() async { while analyse != nil { await analyse?.value }; await gruppierung?.value }

    // MARK: Ansichten rechnen
    private func rechnen() {
        var ms: [Monat] = [], wo: [String: Int] = [:], k: [Foto] = [], s: [Foto] = []
        var l: [Ort: [Foto]] = [.screenshots: [], .videos: [], .gross: [], .unscharf: []]
        var monat: String?
        if case .monat(let m) = ort { monat = m }
        var passt = [Bool](repeating: false, count: zufall ? fotos.count : 0)
        for (stelle, f) in fotos.enumerated() {
            let e = stand.eintraege[f.id], i = wo[f.monat] ?? ms.count
            if i == ms.count { ms.append(Monat(id: f.monat)); wo[f.monat] = i }
            ms[i].alle += 1
            if e == .weg { k.append(f) }
            guard e == nil else { continue }
            ms[i].offen += 1
            if monat == nil || monat == f.monat { if zufall { passt[stelle] = true } else { s.append(f) } }
            guard !f.favorit else { continue } // Favoriten nie zum Sammellöschen anbieten.
            if f.screenshot { l[.screenshots]?.append(f) }
            if f.video { l[.videos]?.append(f) }
            if let m = merkmale[f.id] {
                if m.bytes >= 20_000_000 { l[.gross]?.append(f) }
                if m.unscharf, !f.video, !f.screenshot { l[.unscharf]?.append(f) }
            }
        }
        if zufall { s = gemischt.compactMap { passt[$0] ? fotos[$0] : nil } }
        for o in [Ort.gross, .videos] { l[o]?.sort { (merkmale[$0.id]?.bytes ?? 0) > (merkmale[$1.id]?.bytes ?? 0) } }
        if let i = s.firstIndex(where: { $0.id == vorn }) { s.insert(s.remove(at: i), at: 0) }
        monatsListe = ms; korb = k; stapel = s; listen = l
        gruppen = rohGruppen.mapValues { $0.compactMap { ids in
            let g = ids.compactMap { nachId[$0] }.filter { stand.eintraege[$0.id] != .weg }
            // Fertig ist eine Gruppe, wenn nur noch eins übrig oder alles bewusst behalten ist.
            return g.count > 1 && g.contains { stand.eintraege[$0.id] == nil } ? g : nil
        } }
    }

    // MARK: Entscheiden
    private func sichern() {
        rechnen()
        ablage.speichern(stand) { [weak self] in Task { @MainActor in self?.meldung = "Der Stand konnte nicht gespeichert werden. Ist die Festplatte voll?" } }
    }
    func entscheide(_ was: Entscheidung) { if let f = stapel.first { markiere([f.id], was) } }
    func markiere(_ ids: [String], _ was: Entscheidung) {
        let da = ids.filter { nachId[$0] != nil }
        guard !loescht, !da.isEmpty else { return }
        stand.entscheide(da, was); vorn = nil; sichern()
    }
    func zurueck() {
        guard !loescht else { return }
        // Inzwischen verschwundene Fotos überspringen.
        while let ids = stand.zurueck() {
            let da = ids.compactMap { nachId[$0] }
            guard let f = da.first else { continue }
            vorn = f.id
            if case .monat(let m) = ort, m != f.monat { ort = .alle }
            break
        }
        sichern()
    }
    func neuZeigen() { guard !loescht else { return }; stand.vergiss(Set(stand.eintraege.filter { $0.value == .behalten }.keys)); sichern() }

    func loeschen() async {
        let ids = korb.map(\.id)
        guard !loescht, !ids.isEmpty else { return }
        loescht = true
        defer { loescht = false }
        do {
            let weg = try await mediathek.loeschen(ids)
            stand.vergiss(weg); stand.geloescht += weg.count
            fotos.removeAll { weg.contains($0.id) }
            weg.forEach { nachId[$0] = nil }
            gesamt = fotos.count
            sichern()
            meldung = weg.isEmpty ? "Es wurde nichts gelöscht." : "\(anzahl(weg.count)) gelöscht. In Fotos liegen sie noch unter „Zuletzt gelöscht“. Der Speicherplatz wird erst frei, wenn dieses Album geleert ist." + (weg.count < ids.count ? " \(anzahl(ids.count - weg.count)) nicht gelöscht, siehe Löschauswahl." : "")
        } catch { meldung = "Löschen hat nicht geklappt: \(error.localizedDescription)" }
    }
    func beenden() { analyse?.cancel(); if analyse != nil { merkmaleSichern() }; ablage.fertig() }
}
