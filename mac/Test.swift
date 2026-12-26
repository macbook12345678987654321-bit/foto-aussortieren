// Prüft Regeln und Ablauf mit erfundenen Fotos. Aufruf: mac/bauen.sh test
import Foundation

func pruefe(_ ok: Bool, _ was: String, zeile: Int = #line) { if ok { print("ok   \(was)") } else { print("::error::FEHLER \(was) (Zeile \(zeile))"); exit(1) } }

@main struct Test {
    @MainActor static func main() async throws {
        pruefe(richtung(120, 10) == .behalten && richtung(-120, 10) == .weg && richtung(50, 0) == nil && richtung(120, 200) == nil, "Wischrichtung")
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), datei = ordner.appendingPathComponent("stand.json")
        let p = ProbeFotos(10), m = Modell(p, Ablage(datei))
        await m.starten()
        pruefe(m.stapel.count == 10 && m.offenGesamt == 10 && m.monatsListe.count > 1, "Laden und Monate")
        let erstes = m.stapel[0].id
        m.entscheide(.weg); m.entscheide(.weg); m.entscheide(.behalten)
        pruefe(m.korb.count == 2 && m.stapel.count == 7, "Entscheiden")
        m.zurueck(); m.zurueck(); m.zurueck()
        pruefe(m.stapel.count == 10 && m.stapel[0].id == erstes && m.korb.isEmpty, "Rückgängig")
        for _ in 0..<4 { m.entscheide(.weg) }
        m.entscheide(.behalten)
        m.retten(m.korb[0].id)
        pruefe(m.korb.count == 3, "Retten")
        m.beenden()
        let m2 = Modell(p, Ablage(datei)); await m2.starten()
        pruefe(m2.korb == m.korb && m2.stapel.count == 5, "Neustart behält den Stand")
        p.ablehnen = true; await m2.loeschen()
        pruefe(m2.korb.count == 3 && p.fotos.count == 10, "Ablehnen ändert nichts")
        p.ablehnen = false
        let ziel = Set(m2.korb.map(\.id)); await m2.loeschen()
        pruefe(m2.korb.isEmpty && p.fotos.count == 7 && p.fotos.allSatisfy { !ziel.contains($0.id) }, "Nur der Papierkorb wird gelöscht")
        m2.ort = .monat(m2.monatsListe.last!.id)
        pruefe(m2.stapel.allSatisfy { $0.monat == m2.monatsListe.last!.id } && !m2.stapel.isEmpty, "Monat wählen")
        m2.neuZeigen(); m2.ort = .alle
        pruefe(m2.stapel.count == 7, "Behaltene wieder zeigen")
        m2.beenden()
        try Data("kaputt".utf8).write(to: datei)
        let m3 = Modell(p, Ablage(datei))
        pruefe(m3.meldung != nil && (try FileManager.default.contentsOfDirectory(atPath: ordner.path)).contains { $0.contains("kaputt") }, "Kaputter Stand wird aufgehoben")
        print("Alle Prüfungen bestanden.")
    }
}
