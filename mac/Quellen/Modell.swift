import Foundation

enum Ort: Hashable { case uebersicht, alle, tag, jahr(String), monat(String), duplikate, aehnlich, screenshots, videos, gross, unscharf, motiv(Motiv), korb }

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
    @Published private(set) var motivFortschritt: (fertig: Int, von: Int)?
    @Published private(set) var nichtLesbar = 0
    @Published private(set) var gesamt = 0
    @Published var ort: Ort? = .uebersicht { didSet { if ort != oldValue { rechnen() } } }
    @Published var strenge = Strenge.normal { didSet { if strenge != oldValue { gruppieren() } } }
    @Published var folge: Folge { didSet { if folge != oldValue { ablage.folge = folge; vorn = nil; reihen(); rechnen() } } }
    var zufall: Bool { get { folge == .zufall } set { folge = newValue ? .zufall : .neu } }
    @Published private(set) var jahre: [Monat] = []
    /// Offene Aufnahmen von heute aus früheren Jahren.
    @Published private(set) var heuteOffen = 0
    var jetzt: () -> Date = { Date() }
    @Published var meldung: String?
    @Published var frage: Frage?
    @Published var blick: Blick? { didSet { zoom = 1 } }
    /// Vergrößerung in der großen Ansicht.
    @Published var zoom = 1.0 { didSet { let g = min(8, max(1, zoom)); if zoom != g { zoom = g } } }
    var verdeckt: Bool { meldung != nil || frage != nil || blick != nil }
    let mediathek: Mediathek
    private let ablage: Ablage
    /// Neueste zuerst.
    private var fotos: [Foto] = [] { didSet { ordnen() } }
    /// Stellen in `fotos` in der gewählten Reihenfolge. Leer heißt: neueste zuerst.
    private var gereiht: [Int] = []
    private var platz: [String: Int] = [:]
    private var los: [String: UInt32] = [:]
    private var nachId: [String: Foto] = [:]
    private(set) var merkmale: [String: Merkmal] = [:]
    private(set) var motive: [String: MotivEintrag] = [:]
    private var motivFehlt: [String: Double] = [:]
    /// Passend zu `fotos`, damit das Wischen auch bei großen Mediatheken schnell bleibt.
    private var motivStelle: [Int] = []
    private var motivLauf: Task<Void, Never>?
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
        stand = s; folge = a.folge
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
        motivStelle = fotos.map(motivBits)
        reihen()
    }
    private func reihen() {
        switch folge {
        case .neu: gereiht = []
        case .alt: gereiht = Array(fotos.indices.reversed())
        case .gross: gereiht = fotos.enumerated().map { (-(merkmale[$1.id]?.bytes ?? 0), $0) }.sorted { $0 < $1 }.map(\.1)
        case .zufall: gereiht = fotos.enumerated().map { (los[$1.id] ?? 0, $0) }.sorted { $0 < $1 }.map(\.1)
        }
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
            motive = await ablage.motiveLaden()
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
            self.gruppieren(); self.motiveSuchen()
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
        if folge == .gross { vorn = stapel.first?.id; reihen() } // Das Bild vorn bleibt liegen.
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

    // MARK: Motive
    private func motivBits(_ f: Foto) -> Int { f.arten.union(motive[f.id]?.motive ?? Motive()).rawValue }
    func motiveVon(_ f: Foto) -> [Motiv] { let b = Motive(rawValue: motivBits(f)); return Motiv.allCases.filter(b.hat) }
    /// Bildschirmfotos haben ihre eigene Gruppe, sonst wären „Dokumente“ voll davon.
    private func motivOffen() -> [Foto]? {
        let l = fotos.filter { f in
            if f.screenshot || motivFehlt[f.id] == f.geaendert { return false }
            guard let e = motive[f.id] else { return true }
            return e.stand != f.geaendert || e.fassung != MotivEintrag.aktuell
        }
        return l.isEmpty ? nil : l
    }
    /// Läuft erst nach dem Vergleichen, damit Duplikate nicht darauf warten.
    private func motiveSuchen() {
        guard motivLauf == nil else { return }
        motivLauf = Task { [weak self] in
            while let self, let offen = self.motivOffen(), !Task.isCancelled { await self.motivDurchgang(offen) }
            self?.motivFortschritt = nil; self?.motivLauf = nil
        }
    }
    private func motivDurchgang(_ liste: [Foto]) async {
        motivFortschritt = (0, liste.count)
        let mediathek = self.mediathek, schritt = max(100, liste.count / 40)
        await withTaskGroup(of: (Foto, Motive?).self) { g in
            var naechste = liste.makeIterator(), fertig = 0
            for _ in 0..<3 { if let f = naechste.next() { g.addTask { (f, await mediathek.motive(f)) } } }
            for await (f, m) in g {
                if let m { motive[f.id] = MotivEintrag(motive: m, stand: f.geaendert); motivFehlt[f.id] = nil } else { motivFehlt[f.id] = f.geaendert }
                fertig += 1
                if fertig % 20 == 0 { motivFortschritt = (fertig, liste.count) }
                if fertig % schritt == 0 { motiveZeigen() }
                if fertig % 2000 == 0 { motiveSichern() }
                if Task.isCancelled { continue }
                if let n = naechste.next() { g.addTask { (n, await mediathek.motive(n)) } }
            }
        }
        motiveZeigen(); motiveSichern()
    }
    /// Neue Treffer einsortieren, ohne das Bild auszutauschen, das gerade vorn liegt.
    private func motiveZeigen() {
        motivStelle = fotos.map(motivBits)
        let alt = vorn
        if case .motiv = ort { vorn = stapel.first?.id }
        rechnen(); vorn = alt
    }
    private func motiveSichern() { ablage.motiveSpeichern(motive.filter { nachId[$0.key] != nil }) }
    func warteAufAnalyse() async { while analyse != nil { await analyse?.value }; while motivLauf != nil { await motivLauf?.value }; await gruppierung?.value }

    // MARK: Ansichten rechnen
    private func rechnen() {
        // Einmal holen: Jeder Zugriff auf eine @Published-Eigenschaft kostet, und die Schleife läuft über die ganze Mediathek.
        let eintraege = stand.eintraege, anders = folge != .neu, gereiht = self.gereiht, fotos = self.fotos, motivStelle = self.motivStelle, merkmale = self.merkmale
        let h = Calendar.current.dateComponents([.year, .month, .day], from: jetzt()), heute = (h.month ?? 0) * 100 + (h.day ?? 0), diesesJahr = String(format: "%04d", h.year ?? 0)
        var letzterMonat = "", letzteStelle = -1, monatPasst = true, frueher = false, nurHeute = false, heuteZahl = 0
        if case .tag = ort { nurHeute = true }
        var ms: [Monat] = [], wo: [String: Int] = [:], k: [Foto] = [], s: [Foto] = []
        var l: [Ort: [Foto]] = [.screenshots: [], .videos: [], .gross: [], .unscharf: []]
        var monat: String?, jahr: String?, nurMotiv = 0
        if case .motiv(let x) = ort { nurMotiv = 1 << x.rawValue }
        var ml = [[Foto]](repeating: [], count: Motiv.allCases.count)
        if case .monat(let m) = ort { monat = m }
        if case .jahr(let j) = ort { jahr = j }
        var passt = [Bool](repeating: false, count: anders ? fotos.count : 0)
        for (stelle, f) in fotos.enumerated() {
            let e = eintraege[f.id], i = letzteStelle >= 0 && f.monat == letzterMonat ? letzteStelle : wo[f.monat] ?? ms.count
            if i == ms.count { ms.append(Monat(id: f.monat)); wo[f.monat] = i }
            if i != letzteStelle {
                monatPasst = (monat == nil || monat == f.monat) && (jahr == nil || f.monat.hasPrefix(jahr ?? ""))
                frueher = !f.monat.hasPrefix(diesesJahr)
            }
            letzterMonat = f.monat; letzteStelle = i
            ms[i].alle += 1
            if e == .weg { k.append(f) }
            guard e == nil else { continue }
            ms[i].offen += 1
            let bits = motivStelle[stelle]
            let vonHeute = frueher && f.tag == heute
            if vonHeute { heuteZahl += 1 }
            if monatPasst, !nurHeute || vonHeute, nurMotiv == 0 || bits & nurMotiv != 0 { if anders { passt[stelle] = true } else { s.append(f) } }
            guard !f.favorit else { continue } // Favoriten nie zum Sammellöschen anbieten.
            var rest = bits
            while rest != 0 { ml[rest.trailingZeroBitCount].append(f); rest &= rest - 1 }
            if f.screenshot { l[.screenshots]?.append(f) }
            if f.video { l[.videos]?.append(f) }
            if let m = merkmale[f.id] {
                if m.bytes >= 20_000_000 { l[.gross]?.append(f) }
                if m.unscharf, !f.video, !f.screenshot { l[.unscharf]?.append(f) }
            }
        }
        for x in Motiv.allCases { l[.motiv(x)] = ml[x.rawValue] }
        if anders { s = gereiht.compactMap { passt[$0] ? fotos[$0] : nil } }
        for o in [Ort.gross, .videos] { l[o]?.sort { (merkmale[$0.id]?.bytes ?? 0) > (merkmale[$1.id]?.bytes ?? 0) } }
        if let i = s.firstIndex(where: { $0.id == vorn }) { s.insert(s.remove(at: i), at: 0) }
        var js: [Monat] = []
        for x in ms {
            let j = String(x.id.prefix(4))
            if js.last?.id != j { js.append(Monat(id: j)) }
            js[js.count - 1].alle += x.alle; js[js.count - 1].offen += x.offen
        }
        jahre = js; heuteOffen = heuteZahl
        monatsListe = ms; korb = k; stapel = s; listen = l
        gruppen = rohGruppen.mapValues { $0.compactMap { ids in
            let g = ids.compactMap { nachId[$0] }.filter { eintraege[$0.id] != .weg }
            // Fertig ist eine Gruppe, wenn nur noch eins übrig oder alles bewusst behalten ist.
            return g.count > 1 && g.contains { eintraege[$0.id] == nil } ? g : nil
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
            if case .jahr(let j) = ort, !f.monat.hasPrefix(j) { ort = .alle }
            if case .tag = ort, !stapelPasst(f) { ort = .alle }
            if case .motiv(let x) = ort, !motiveVon(f).contains(x) { ort = .alle }
            break
        }
        sichern()
    }
    private func stapelPasst(_ f: Foto) -> Bool {
        let h = Calendar.current.dateComponents([.year, .month, .day], from: jetzt())
        return f.tag == (h.month ?? 0) * 100 + (h.day ?? 0) && !f.monat.hasPrefix(String(format: "%04d", h.year ?? 0))
    }
    /// Herz in Fotos an oder aus. Entscheidet nichts, das Bild bleibt vorn.
    func favorisiere() async {
        guard !loescht, let f = stapel.first else { return }
        do {
            try await mediathek.favorit(f.id, !f.favorit)
            guard let i = platz[f.id], fotos[i].id == f.id else { return }
            fotos[i].favorit = !f.favorit; nachId[f.id] = fotos[i]
            if stapel.first?.id == f.id { vorn = f.id }
            rechnen()
        } catch { meldung = "Das Herz ließ sich nicht setzen: \(error.localizedDescription)" }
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
    func beenden() { analyse?.cancel(); motivLauf?.cancel(); if analyse != nil { merkmaleSichern() }; if motivLauf != nil { motiveSichern() }; ablage.fertig() }
}
