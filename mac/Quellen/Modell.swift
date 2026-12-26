import Foundation

enum Ort: Hashable { case alle, monat(String), korb }

@MainActor final class Modell: ObservableObject {
    @Published private(set) var zugriff = Zugriff.unklar
    @Published private(set) var laedt = true
    @Published private(set) var loescht = false
    @Published private(set) var stand: Stand
    @Published private(set) var monatsListe: [Monat] = []
    @Published private(set) var stapel: [Foto] = []
    @Published private(set) var korb: [Foto] = []
    @Published var ort: Ort? = .alle { didSet { if ort != oldValue { rechnen() } } }
    @Published var meldung: String?
    let mediathek: Mediathek
    private let ablage: Ablage
    private var fotos: [Foto] = []
    private var vorn: String?
    private var warten: Task<Void, Never>?

    init(_ m: Mediathek, _ a: Ablage) {
        mediathek = m; ablage = a
        let (s, kaputt) = a.laden()
        stand = s
        if kaputt { meldung = "Der gespeicherte Stand war nicht lesbar und wurde beiseitegelegt. Du fängst neu an, deine Fotos sind unverändert." }
        m.beiAenderung = { [weak self] in Task { @MainActor in self?.geaendert() } }
    }
    var offenGesamt: Int { monatsListe.reduce(0) { $0 + $1.offen } }

    func starten() async {
        zugriff = await mediathek.zugriff()
        if zugriff == .ja || zugriff == .teilweise { await neuLaden() }
        laedt = false
    }
    func neuLaden() async { fotos = await mediathek.laden(); rechnen() }
    /// Die Mediathek meldet oft viele Änderungen kurz hintereinander.
    private func geaendert() {
        warten?.cancel()
        warten = Task { try? await Task.sleep(nanoseconds: 800_000_000); if !Task.isCancelled { await neuLaden() } }
    }
    private func rechnen() {
        monatsListe = monate(fotos, stand)
        korb = fotos.filter { stand.eintraege[$0.id] == .weg }
        var s = fotos.filter { f in
            guard stand.eintraege[f.id] == nil else { return false }
            if case .monat(let m) = ort { return f.monat == m }
            return true
        }
        if let i = s.firstIndex(where: { $0.id == vorn }) { s.insert(s.remove(at: i), at: 0) }
        stapel = s
    }
    private func sichern() {
        rechnen()
        ablage.speichern(stand) { [weak self] in Task { @MainActor in self?.meldung = "Der Stand konnte nicht gespeichert werden. Ist die Festplatte voll?" } }
    }
    func entscheide(_ was: Entscheidung) {
        guard let f = stapel.first else { return }
        stand.entscheide(f.id, was); vorn = nil; sichern()
    }
    func zurueck() {
        guard !loescht else { return }
        // Verschwundene Fotos überspringen.
        while let id = stand.zurueck() {
            guard let f = fotos.first(where: { $0.id == id }) else { continue }
            vorn = id
            if case .monat(let m) = ort, m == f.monat {} else { ort = .alle }
            break
        }
        sichern()
    }
    func retten(_ id: String) { guard !loescht else { return }; stand.entscheide(id, .behalten); sichern() }
    func neuZeigen() { stand.vergiss(Set(stand.eintraege.filter { $0.value == .behalten }.keys)); sichern() }

    func loeschen() async {
        let ids = korb.map(\.id)
        guard !loescht, !ids.isEmpty else { return }
        loescht = true
        defer { loescht = false }
        do {
            let weg = try await mediathek.loeschen(ids)
            stand.vergiss(weg)
            fotos.removeAll { weg.contains($0.id) }
            sichern()
            meldung = weg.isEmpty ? "Es wurde nichts gelöscht." : "\(anzahl(weg.count)) gelöscht. In Fotos liegen sie noch unter „Zuletzt gelöscht“." + (weg.count < ids.count ? " \(anzahl(ids.count - weg.count)) nicht gelöscht, siehe Papierkorb." : "")
        } catch { meldung = "Löschen hat nicht geklappt: \(error.localizedDescription)" }
    }
    func beenden() { ablage.fertig() }
}
