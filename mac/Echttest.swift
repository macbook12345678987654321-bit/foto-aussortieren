// Nur für den Wegwerf-Mac von GitHub: legt eigene Bilder in der echten Fotos-Mediathek an und löscht genau diese wieder.
import AppKit
import Photos

@main struct Echttest {
    @MainActor static func main() {
        guard ProcessInfo.processInfo.environment["CI"] == "true" else { print("Nur für GitHub gedacht."); exit(2) }
        NSApplication.shared.setActivationPolicy(.regular)
        Task { await lauf() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 150) { print("error: Echttest hängt"); fflush(stdout); exit(1) }
        NSApplication.shared.run()
    }
    static func pruefe(_ ok: Bool, _ t: String) { print(ok ? "ok   echt: \(t)" : "error: FEHLER echt: \(t)"); fflush(stdout); if !ok { exit(1) } }
    @MainActor static func lauf() async {
        let probe = ProbeFotos(runden: 1), foto = AppleFotos()
        let z = await foto.zugriff()
        print("Zugriff: \(z)"); fflush(stdout)
        pruefe(z == .ja, "Zugriff auf die Mediathek")
        let vorher = Set(await foto.laden().map(\.id))
        do {
            let dateien = try probe.fotos.enumerated().map { i, f -> (URL, Date?) in
                let u = FileManager.default.temporaryDirectory.appendingPathComponent("echt-\(i).jpg")
                guard let c = probe.zeichne(f.id, f.breite / 4), let j = NSBitmapImageRep(cgImage: c).representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { throw CocoaError(.fileWriteUnknown) }
                try j.write(to: u); return (u, f.datum)
            }
            try await PHPhotoLibrary.shared().performChanges { for (u, d) in dateien { let r = PHAssetCreationRequest.forAsset(); r.addResource(with: .photo, fileURL: u, options: nil); r.creationDate = d } }
            let m = Modell(foto, Ablage(FileManager.default.temporaryDirectory.appendingPathComponent("echt-\(UUID().uuidString)/stand.json")))
            await m.starten(); await m.warteAufAnalyse()
            pruefe(m.gesamt == vorher.count + probe.fotos.count, "Einlesen (\(m.gesamt))")
            print("     untersucht \(m.merkmale.count), Duplikate \(m.gruppen[.duplikate]?.count ?? 0), ähnliche \(m.gruppen[.aehnlich]?.count ?? 0), Größe \(m.merkmale.values.reduce(0) { $0 + $1.bytes })")
            pruefe(m.gruppen[.duplikate]?.count == 2 && m.gruppen[.aehnlich]?.count == 1, "Duplikate und ähnliche gefunden")
            let b = await foto.bild(m.stapel[0].id, seite: 1200); pruefe(b != nil, "Großes Bild laden")
            let ziel = (m.gruppen[.duplikate] ?? []).flatMap { m.vorschlag($0) }.filter { !vorher.contains($0) }
            m.markiere(ziel, .weg)
            print("LOESCHEN \(m.korb.count)"); fflush(stdout)
            await m.loeschen()
            print("     \(m.meldung ?? "")")
            let danach = Set(await foto.laden().map(\.id))
            pruefe(m.korb.isEmpty && ziel.count == 2 && danach.isDisjoint(with: ziel) && danach.count == vorher.count + probe.fotos.count - 2, "Genau die zwei markierten gelöscht")
            print("Echttest bestanden."); fflush(stdout); exit(0)
        } catch { print("error: Echttest: \(error)"); fflush(stdout); exit(1) }
    }
}
