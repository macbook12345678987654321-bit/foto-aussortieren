import SwiftUI

final class Helfer: NSObject, NSApplicationDelegate {
    var modell: Modell?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { MainActor.assumeIsolated { modell?.beenden() } }
}

@main struct FotosAussortieren: App {
    @NSApplicationDelegateAdaptor(Helfer.self) private var helfer
    @StateObject private var modell: Modell

    init() {
        // Mit --probe startet die App mit erfundenen Bildern und eigenem Stand.
        let probe = CommandLine.arguments.contains("--probe") || CommandLine.arguments.contains("--selbsttest")
        let ordner = probe ? FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString)") : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fotos aussortieren")
        let m = Modell(probe ? ProbeFotos(runden: 5) : AppleFotos(), Ablage(ordner.appendingPathComponent("stand.json")))
        _modell = StateObject(wrappedValue: m)
    }
    var body: some Scene {
        Window("Fotos aussortieren", id: "haupt") { Hauptfenster().environmentObject(modell).onAppear { helfer.modell = modell; Selbsttest.starten(modell) } }
            .commands {
                CommandGroup(replacing: .undoRedo) { Button("Rückgängig") { modell.zurueck() }.keyboardShortcut("z").disabled(modell.stand.verlauf.isEmpty) }
                CommandMenu("Fotos") { Button("Behaltene wieder zeigen") { modell.neuZeigen() } }
            }
    }
}

/// Öffnet mit erfundenen Bildern jede Seite, entscheidet, löscht und beendet sich. Aufruf: --selbsttest Ordner
@MainActor enum Selbsttest {
    static func starten(_ m: Modell) {
        guard let i = CommandLine.arguments.firstIndex(of: "--selbsttest"), CommandLine.arguments.count > i + 1, m.mediathek is ProbeFotos else { return }
        let ordner = CommandLine.arguments[i + 1]
        Task { @MainActor in
            @MainActor func pruefe(_ ok: Bool, _ t: String) { print(ok ? "ok   \(t)" : "FEHLER \(t)"); fflush(stdout); if !ok { exit(1) } }
            while m.laedt { try? await Task.sleep(nanoseconds: 50_000_000) }
            await m.warteAufAnalyse()
            NSApp.activate(ignoringOtherApps: true)
            @MainActor func zeige(_ o: Ort, _ name: String) async {
                m.ort = o
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "-o", "-l\(NSApp.windows.first { $0.isVisible }?.windowNumber ?? 0)", "\(ordner)/\(name).png"]
                try? p.run(); p.waitUntilExit()
                pruefe(NSApp.windows.contains { $0.isVisible }, "Seite \(name)")
            }
            for (o, n) in [(Ort.uebersicht, "1-uebersicht"), (.duplikate, "2-duplikate"), (.aehnlich, "3-aehnlich"), (.screenshots, "4-screenshots"), (.videos, "5-videos"), (.gross, "6-gross"), (.unscharf, "7-unscharf"), (.alle, "8-wischen")] { await zeige(o, n) }
            for i in 0..<30 { m.entscheide(i % 3 == 0 ? .weg : .behalten); if i % 5 == 0 { m.zurueck() }; try? await Task.sleep(nanoseconds: 15_000_000) }
            m.markiere((m.gruppen[.duplikate] ?? []).flatMap { m.vorschlag($0) }, .weg)
            await zeige(.korb, "9-papierkorb")
            let vorher = m.gesamt, n = m.korb.count
            pruefe(n > 0, "Papierkorb gefüllt")
            await m.loeschen(); m.meldung = nil
            pruefe(m.korb.isEmpty && m.gesamt == vorher - n, "Löschen")
            for x in m.monatsListe { m.ort = .monat(x.id); try? await Task.sleep(nanoseconds: 40_000_000) }
            await zeige(.uebersicht, "10-danach")
            print("Selbsttest bestanden."); fflush(stdout)
            NSApp.terminate(nil)
        }
    }
}
