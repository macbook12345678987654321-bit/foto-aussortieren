// Prüft Regeln und Ablauf mit erfundenen Fotos. Aufruf: mac/bauen.sh test
import CoreGraphics
import Foundation
import ImageIO
import Vision

func pruefe(_ ok: Bool, _ was: String, zeile: Int = #line) { if ok { print("ok   \(was)") } else { print("error: FEHLER \(was) (Zeile \(zeile))"); exit(1) } }

@main struct Test {
    /// Echte Fotos, der Dateiname beginnt mit dem erwarteten Motiv: „tiere_katze.jpg“. Mehrere mit „+“, „nichts“ heißt: darf nirgends landen.
    static func motiveTesten(_ ordner: String) throws {
        var falsch = 0, dauer = 0.0
        let dateien = try FileManager.default.contentsOfDirectory(atPath: ordner).sorted()
        for d in dateien {
            guard let q = CGImageSourceCreateWithURL(URL(fileURLWithPath: ordner + "/" + d) as CFURL, nil), let b = CGImageSourceCreateThumbnailAtIndex(q, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 640] as CFDictionary) else { print("     nicht lesbar: \(d)"); falsch += 1; continue }
            let t = Date(), m = erkenne(b) { print("     \(d): \($0)") }; dauer += Date().timeIntervalSince(t)
            let hat = Motiv.allCases.filter { m?.hat($0) == true }.map { "\($0)" }, soll = d.split(separator: "_")[0].split(separator: "+").map(String.init)
            let ok = m != nil && (soll == ["nichts"] ? hat.isEmpty : soll.allSatisfy(hat.contains))
            print(ok ? "ok   Motiv \(d): \(hat)" : "FEHLER Motiv \(d): \(hat)"); if !ok { falsch += 1 }
        }
        print("     \(dateien.count) Bilder, je \(Int(dauer / Double(max(1, dateien.count)) * 1000)) ms")
        let alle = Set((try? VNClassifyImageRequest().supportedIdentifiers()) ?? [])
        print("     unbekannte Begriffe: \(begriffe.flatMap { $0.1 }.filter { !alle.contains($0) }.sorted())")
        pruefe(falsch == 0 && !dateien.isEmpty, "Motive auf echten Fotos erkannt")
    }
    @MainActor static func main() async throws {
        if let i = CommandLine.arguments.firstIndex(of: "--motive") { return try motiveTesten(CommandLine.arguments[i + 1]) }
        pruefe(richtung(120, 10) == .behalten && richtung(-120, 10) == .weg && richtung(50, 0) == nil && richtung(120, 200) == nil, "Wischrichtung")
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), datei = ordner.appendingPathComponent("stand.json")
        let p = ProbeFotos(runden: 8), n = p.fotos.count, m = Modell(p, Ablage(datei))
        await m.starten(); await m.warteAufAnalyse()
        pruefe(m.stapel.count == n && m.offenGesamt == n && m.monatsListe.count > 1 && m.merkmale.count == n, "Laden und Untersuchen")
        let d = m.gruppen[.duplikate] ?? [], a = m.gruppen[.aehnlich] ?? []
        for g in d where g.count != 2 || g[0].breite == g[1].breite { print("     unerwartet: \(g.map { "\((Int($0.id.dropFirst(6)) ?? 0) % 17)/\($0.breite)" })") }
        pruefe(d.count == 16 && d.allSatisfy { $0.count == 2 }, "Alle Duplikate gefunden, keine falschen (\(d.count))")
        pruefe(a.count == 8 && a.allSatisfy { $0.count == 3 }, "Alle ähnlichen gefunden, keine falschen (\(a.map(\.count)))")
        pruefe(d.allSatisfy { g in m.vorschlag(g).count == 1 && !g.contains { $0.favorit && m.vorschlag(g).contains($0.id) } }, "Bestes bleibt, Favorit nie vorgeschlagen")
        pruefe(d.filter { !$0.contains { $0.favorit } }.allSatisfy { g in g.first { $0.id == m.bestesFoto(g) }?.breite == 4000 }, "Höhere Auflösung bleibt")
        pruefe(m.listen[.screenshots]?.count == 16 && m.listen[.videos]?.count == 8 && m.listen[.unscharf]?.count == 8 && m.listen[.gross]?.count == 8, "Kategorien \(m.listen.mapValues(\.count))")
        pruefe(Motiv.allCases.allSatisfy { m.listen[.motiv($0)]?.count == 8 * ProbeFotos.anzahl($0) }, "Motive verteilt")
        m.ort = .motiv(.tiere); let tier = m.stapel[0].id
        pruefe(m.stapel.count == 8 && m.stapel.allSatisfy { m.motiveVon($0) == [.tiere] }, "Motiv durchwischen")
        m.entscheide(.behalten); pruefe(m.stapel.count == 7 && m.listen[.motiv(.tiere)]?.count == 7, "Motiv: Entschiedenes fehlt")
        m.ort = .motiv(.essen); m.zurueck(); pruefe(m.ort == .alle && m.stapel.first?.id == tier, "Motiv: rückgängig aus anderer Gruppe")
        m.ort = .uebersicht; m.markiere([tier], .weg); m.zurueck(); m.markiere([p.fotos[0].id], .weg); m.zurueck()

        let erstes = m.stapel[0].id
        m.entscheide(.weg); m.entscheide(.weg); m.entscheide(.behalten)
        pruefe(m.korb.count == 2 && m.stapel.count == n - 3, "Entscheiden")
        m.zurueck(); m.zurueck(); m.zurueck()
        pruefe(m.stapel.count == n && m.stapel[0].id == erstes && m.korb.isEmpty, "Rückgängig")
        m.markiere([erstes], .behalten); m.markiere([erstes, m.stapel[3].id], .weg); m.zurueck()
        pruefe(m.stand.eintraege == [erstes: .behalten], "Sammelschritt stellt den alten Stand her")
        m.zurueck(); m.zurueck()
        // Vergleichsbilder: davor ist älter, danach ist neuer.
        let v0 = m.nachbarn(p.fotos[5])
        pruefe(v0.davor == p.fotos[6] && v0.danach == p.fotos[4] && m.nachbarn(p.fotos[0]).danach == nil && m.nachbarn(p.fotos[n - 1]).davor == nil, "Vergleichsbilder davor und danach")
        let trio = a[0]
        pruefe(m.vergleich(trio[0]).text.contains("2 ähnliche") && m.gehoertZu(trio[0], trio[1]) && !m.gehoertZu(trio[0], p.fotos[0]), "Weitere ähnliche gezählt")
        m.markiere([trio[1].id, trio[2].id], .weg)
        pruefe(m.vergleich(trio[0]).letztes, "Warnung beim letzten ähnlichen"); m.zurueck()
        pruefe(m.vergleich(p.fotos[0]).text == "Keine ähnlichen gefunden.", "Einzelnes Foto erkannt")
        let t = Date(timeIntervalSince1970: 0)
        pruefe(abstand(t, t + 4) == "4 Sekunden" && abstand(t + 60, t) == "1 Minute" && abstand(t, t + 7300) == "2 Stunden" && abstand(t, t + 200_000) == "2 Tage" && abstand(nil, t) == nil, "Zeitlicher Abstand")
        // Zufall: gleiche Fotos, andere Reihenfolge, Behaltenes kommt auch nach dem Neustart nicht wieder.
        let reihe = p.fotos.map(\.id); m.zufall = true // m.stapel zeigt nach dem Rückgängig das zurückgeholte Foto zuerst.
        let misch = m.stapel.map(\.id)
        pruefe(misch != reihe && Set(misch) == Set(reihe), "Zufällige Reihenfolge")
        for _ in 0..<10 { m.entscheide(.behalten) }
        pruefe(m.stapel.map(\.id) == Array(misch.dropFirst(10)), "Zufall springt beim Wischen nicht"); m.beenden()
        let mz = Modell(p, Ablage(datei)); await mz.starten(); await mz.warteAufAnalyse()
        pruefe(mz.zufall && Set(mz.stapel.map(\.id)) == Set(misch.dropFirst(10)), "Behaltenes kommt nach Neustart nicht wieder")
        mz.zufall = false; pruefe(mz.stapel.map(\.id) == reihe.filter { !misch.prefix(10).contains($0) }, "Behaltenes fehlt auch der Reihe nach"); mz.beenden()
        m.zufall = false; for _ in 0..<10 { m.zurueck() }
        pruefe(m.stapel.count == n && m.stand.eintraege.isEmpty, "Alles zurückgenommen")
        let weg = d.flatMap { m.vorschlag($0) }
        m.markiere(weg, .weg)
        pruefe(m.korb.count == 16 && m.gruppen[.duplikate]?.isEmpty == true, "Vorschläge übernehmen")
        m.markiere([weg[0]], .behalten)
        pruefe(m.korb.count == 15, "Retten")
        m.markiere(["gibt-es-nicht"], .weg); pruefe(m.korb.count == 15, "Unbekanntes wird ignoriert")
        m.beenden()

        let m2 = Modell(p, Ablage(datei)); await m2.starten(); await m2.warteAufAnalyse()
        pruefe(m2.korb == m.korb && m2.merkmale == m.merkmale && m2.motive == m.motive && !m.motive.isEmpty, "Neustart behält alles")
        p.ablehnen = true; await m2.loeschen()
        pruefe(m2.korb.count == 15 && p.fotos.count == n, "Ablehnen ändert nichts")
        p.ablehnen = false
        let ziel = Set(m2.korb.map(\.id)); await m2.loeschen()
        pruefe(m2.korb.isEmpty && p.fotos.count == n - 15 && p.fotos.allSatisfy { !ziel.contains($0.id) }, "Nur der Papierkorb wird gelöscht")
        while !m2.stand.verlauf.isEmpty { m2.zurueck() }
        pruefe(m2.korb.isEmpty && m2.stand.eintraege.isEmpty, "Rückgängig nach dem Löschen ist harmlos")
        if let letzter = m2.monatsListe.last { m2.ort = .monat(letzter.id); pruefe(!m2.stapel.isEmpty && m2.stapel.allSatisfy { $0.monat == letzter.id }, "Monat wählen") }
        m2.strenge = .locker; await m2.warteAufAnalyse(); m2.strenge = .streng; await m2.warteAufAnalyse()
        // Fotos verschwinden von außen, etwa in der Fotos-App.
        p.fotos.removeFirst(20); await m2.neuLaden(); await m2.warteAufAnalyse()
        pruefe(m2.gesamt == p.fotos.count, "Änderung von außen")
        p.fotos.removeAll(); await m2.neuLaden(); await m2.warteAufAnalyse(); m2.entscheide(.weg); m2.zurueck(); await m2.loeschen()
        pruefe(m2.gesamt == 0 && m2.stapel.isEmpty, "Leere Mediathek")
        m2.beenden()
        try Data("kaputt".utf8).write(to: datei); try Data("kaputt".utf8).write(to: ordner.appendingPathComponent("analyse.plist")); try Data("kaputt".utf8).write(to: ordner.appendingPathComponent("motive.plist"))
        let m3 = Modell(p, Ablage(datei)); await m3.starten()
        let inhalt = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        pruefe(m3.meldung != nil && inhalt.contains { $0.contains("kaputt") }, "Kaputte Dateien stören nicht")
        pruefe(merkmal(rgba: [], breite: 0, hoehe: 0, bytes: 0, stand: 0) == nil && merkmal(rgba: [1, 2], breite: 100, hoehe: 100, bytes: 0, stand: 0) == nil, "Kaputtes Bild")

        // Reihenfolge, Jahr, Tag, Herz.
        let q = ProbeFotos(runden: 30), od = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), qd = od.appendingPathComponent("stand.json")
        try FileManager.default.createDirectory(at: od, withIntermediateDirectories: true); try Data().write(to: od.appendingPathComponent("zufall"))
        let mq = Modell(q, Ablage(qd)); pruefe(mq.folge == .zufall, "Alte Einstellung „Zufällig“ übernommen")
        await mq.starten(); await mq.warteAufAnalyse()
        mq.folge = .gross; let gr = mq.stapel.map { mq.merkmale[$0.id]?.bytes ?? 0 }
        pruefe(gr.count == q.fotos.count && gr == gr.sorted(by: >), "Größte zuerst")
        mq.folge = .alt; pruefe(mq.stapel.map(\.id) == q.fotos.map(\.id).reversed(), "Älteste zuerst"); mq.beenden()
        let mr = Modell(q, Ablage(qd)); pruefe(mr.folge == .alt, "Reihenfolge gemerkt"); await mr.starten(); await mr.warteAufAnalyse(); mr.folge = .neu
        pruefe(mr.jahre.count == 2 && mr.jahre.reduce(0) { $0 + $1.alle } == q.fotos.count, "Jahre gezählt \(mr.jahre)")
        if let j = mr.jahre.last { mr.ort = .jahr(j.id); pruefe(mr.stapel.count == j.alle && mr.stapel.allSatisfy { $0.monat.hasPrefix(j.id) }, "Jahr durchwischen") }
        mr.entscheide(.behalten); if let j = mr.jahre.first { mr.ort = .jahr(j.id) }; mr.zurueck(); pruefe(mr.ort == .alle, "Jahr: rückgängig aus anderem Jahr")
        let vorbild = q.fotos[20]
        mr.jetzt = { (vorbild.datum ?? Date()) }; mr.ort = .tag
        pruefe(!mr.stapel.contains(vorbild), "An diesem Tag: nicht aus diesem Jahr")
        mr.jetzt = { Calendar.current.date(byAdding: .year, value: 3, to: vorbild.datum ?? Date()) ?? Date() }; mr.ort = .alle; mr.ort = .tag
        pruefe(mr.stapel.contains(vorbild) && mr.stapel.allSatisfy { $0.tag == vorbild.tag } && mr.heuteOffen == mr.stapel.count, "An diesem Tag")
        mr.ort = .screenshots; let schirm = mr.listen[.screenshots]?.count ?? 0; mr.ort = .alle
        while let f = mr.stapel.first, !f.screenshot { mr.entscheide(.behalten) }
        let hid = mr.stapel.first?.id; await mr.favorisiere()
        pruefe(mr.stapel.first?.id == hid && mr.stapel.first?.favorit == true && q.fotos.first { $0.id == hid }?.favorit == true && mr.listen[.screenshots]?.count == schirm - 1, "Herz gesetzt, fehlt beim Sammellöschen")
        q.ablehnen = true; await mr.favorisiere(); pruefe(mr.meldung != nil && mr.stapel.first?.favorit == true, "Herz abgelehnt: Hinweis, nichts geändert")
        mr.beenden()

        // 50.000 Aufnahmen: zufällige Muster, dazu 500 gleiche Paare und 3.000 fast weiße Bilder.
        var z = SystemRandomNumberGenerator(), v: [Vergleichsbild] = [], gross: [Foto] = []
        for i in 0..<50_000 {
            let hell = i % 17 == 0
            var g = Data(count: 576)
            if i % 100 == 1, let l = v.last { g = Data(l.grau) } else { let mu = (0..<64).map { _ in hell ? UInt8.random(in: 235...255, using: &z) : UInt8.random(in: 0...255, using: &z) }; for k in 0..<576 { g[k] = mu[k / 72 * 8 + k % 24 / 3] } }
            let f = Foto(id: "\(i)", datum: Date(timeIntervalSince1970: Double(i) * 1000)), x = Merkmal(grau: g, farbe: Data(count: 48), kontrast: 900, schaerfe: 1, bytes: 1, stand: 0)
            gross.append(f); if let b = Vergleichsbild(f, x) { v.append(b) }
        }
        let t0 = Date(), dd = duplikate(v), t1 = Date(); _ = aehnliche(v, .normal); let t2 = Date()
        print("     50.000 vergleichen: Duplikate \(t1.timeIntervalSince(t0)) s, ähnliche \(t2.timeIntervalSince(t1)) s, \(dd.count) Gruppen")
        pruefe(dd.count >= 495 && t2.timeIntervalSince(t0) < 60, "Große Mediathek vergleichen")
        p.fotos = gross
        let m4 = Modell(p, Ablage(ordner.appendingPathComponent("gross/stand.json"))); await m4.starten(); await m4.warteAufAnalyse()
        let t3 = Date(); for _ in 0..<20 { m4.entscheide(.weg) }; let je = Date().timeIntervalSince(t3) / 20
        print("     Wischen bei 50.000: \(je * 1000) ms"); pruefe(m4.korb.count == 20 && je < 0.3, "Große Mediathek wischen")
        m4.zufall = true
        let t4 = Date(); for _ in 0..<20 { m4.entscheide(.behalten) }; let jz = Date().timeIntervalSince(t4) / 20
        print("     Zufällig wischen bei 50.000: \(jz * 1000) ms"); pruefe(jz < 0.3, "Große Mediathek zufällig wischen")
        m4.folge = .gross
        let t5 = Date(); for _ in 0..<20 { m4.entscheide(.behalten) }; let jg = Date().timeIntervalSince(t5) / 20
        print("     Größte zuerst bei 50.000: \(jg * 1000) ms"); pruefe(jg < 0.3, "Große Mediathek nach Größe wischen")
        m4.beenden()
        print("Alle Prüfungen bestanden.")
    }
}
