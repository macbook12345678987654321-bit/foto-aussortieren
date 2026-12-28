import AVFoundation
import SwiftUI

final class Helfer: NSObject, NSApplicationDelegate {
    var modell: Modell?
    private var horcher: Any?
    /// ⌘Z selbst abfangen: Der Menüpunkt allein reagiert nicht, solange SwiftUI das Menü noch nicht aufgefrischt hat.
    func applicationDidFinishLaunching(_ notification: Notification) {
        horcher = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard e.modifierFlags.intersection([.command, .option, .control, .shift]) == .command, e.charactersIgnoringModifiers?.lowercased() == "z",
                  let m = self?.modell, NSApp.windows.allSatisfy({ $0.attachedSheet == nil }), MainActor.assumeIsolated({ !m.verdeckt }) else { return e }
            MainActor.assumeIsolated { m.zurueck() }
            return nil
        }
    }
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

/// Öffnet mit erfundenen Bildern jede Seite, entscheidet, löscht und beendet sich. Aufruf: --selbsttest Ordner, mit „-“ ohne Bildschirmfotos
@MainActor enum Selbsttest {
    static func starten(_ m: Modell) {
        guard let i = CommandLine.arguments.firstIndex(of: "--selbsttest"), CommandLine.arguments.count > i + 1, m.mediathek is ProbeFotos else { return }
        let ordner = CommandLine.arguments[i + 1]
        Task { @MainActor in
            @MainActor func pruefe(_ ok: Bool, _ t: String) { print(ok ? "ok   \(t)" : "FEHLER \(t)"); fflush(stdout); if !ok { exit(1) } }
            while m.laedt { try? await Task.sleep(nanoseconds: 50_000_000) }
            await m.warteAufAnalyse()
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.isVisible }?.setFrame(NSRect(x: 60, y: 90, width: 900, height: 630), display: true)
            @MainActor func zeige(_ o: Ort, _ name: String) async {
                m.ort = o
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "-o", "-l\(NSApp.windows.first { $0.isVisible }?.windowNumber ?? 0)", "\(ordner)/\(name).png"]
                if ordner != "-" { try? p.run(); p.waitUntilExit() }
                pruefe(NSApp.windows.contains { $0.isVisible }, "Seite \(name)")
            }
            @MainActor func knips(_ name: String) {
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "\(ordner)/\(name).png"]; if ordner != "-" { try? p.run(); p.waitUntilExit() }
            }
            // Echte Tasten- und Mausereignisse. Orte als Anteil des Fensters, von links oben.
            @MainActor func taste(_ code: UInt16, _ zeichen: String, _ mods: NSEvent.ModifierFlags = []) async {
                guard let w = NSApp.windows.first(where: { $0.isVisible }) else { return }
                w.makeKeyAndOrderFront(nil)
                for art in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: art, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: zeichen, charactersIgnoringModifiers: zeichen, isARepeat: false, keyCode: code) { NSApp.postEvent(e, atStart: false) } }
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
            @MainActor func maus(_ art: NSEvent.EventType, _ x: Double, _ y: Double) async {
                guard let w = NSApp.windows.first(where: { $0.isVisible }) else { return }
                let o = NSPoint(x: w.frame.width * x, y: w.frame.height * (1 - y))
                if let e = NSEvent.mouseEvent(with: art, location: o, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: art == .leftMouseUp ? 0 : 1) { NSApp.postEvent(e, atStart: false) }
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            @MainActor func klick(_ x: Double, _ y: Double) async { await maus(.leftMouseDown, x, y); await maus(.leftMouseUp, x, y); try? await Task.sleep(nanoseconds: 500_000_000) }
            UserDefaults.standard.set(150.0, forKey: "bildgroesse")
            for (o, n) in [(Ort.uebersicht, "01-uebersicht"), (.duplikate, "02-duplikate"), (.aehnlich, "03-aehnlich"), (.videos, "05-videos"), (.gross, "06-gross"), (.unscharf, "07-unscharf"), (.alle, "08-wischen")] { await zeige(o, n) }

            let links = String(UnicodeScalar(NSLeftArrowFunctionKey) ?? " "), rechts = String(UnicodeScalar(NSRightArrowFunctionKey) ?? " "), offen = m.stapel.count
            await taste(123, links); pruefe(m.korb.count == 1 && m.stapel.count == offen - 1, "Taste ← legt in die Löschauswahl")
            await taste(124, rechts); pruefe(m.korb.count == 1 && m.stapel.count == offen - 2, "Taste → behält")
            await taste(6, "z", .command); await taste(6, "z", .command); print("     nach ⌘Z: Auswahl \(m.korb.count), offen \(m.stapel.count) von \(offen)"); pruefe(m.korb.isEmpty && m.stapel.count == offen, "⌘Z macht beides rückgängig")
            await maus(.leftMouseDown, 0.65, 0.5); for i in 1...8 { await maus(.leftMouseDragged, 0.65 - Double(i) * 0.03, 0.5) }
            try? await Task.sleep(nanoseconds: 300_000_000); knips("09-ziehen-links")
            await maus(.leftMouseUp, 0.41, 0.5); try? await Task.sleep(nanoseconds: 400_000_000)
            pruefe(m.korb.count == 1, "Mit der Maus nach links ziehen legt in die Löschauswahl")
            await maus(.leftMouseDown, 0.5, 0.5); for i in 1...8 { await maus(.leftMouseDragged, 0.5 + Double(i) * 0.03, 0.5) }; await maus(.leftMouseUp, 0.74, 0.5); try? await Task.sleep(nanoseconds: 400_000_000)
            pruefe(m.korb.count == 1 && m.stapel.count == offen - 2, "Mit der Maus nach rechts ziehen behält")
            m.zurueck(); m.zurueck()

            // Vergleichsbilder und Zufall.
            m.ort = .alle; try? await Task.sleep(nanoseconds: 500_000_000)
            await taste(124, rechts)
            if let f = m.stapel.first { let n = m.nachbarn(f); pruefe(n.davor != nil && n.danach.map { m.stand.eintraege[$0.id] } == .behalten, "Vergleichsbilder davor und danach") }
            await zeige(.alle, "08b-vergleich")
            await klick(0.36, 0.5); knips("08c-nachbar-gross"); pruefe(m.blick != nil, "Vergleichsbild anklicken öffnet große Ansicht")
            await taste(53, "\u{1b}"); pruefe(m.blick == nil, "Vergleichsbild geschlossen")
            m.zurueck()
            let reihe = m.stapel.map(\.id)
            m.zufall = true; await zeige(.alle, "08d-zufall")
            pruefe(m.stapel.map(\.id) != reihe && Set(m.stapel.map(\.id)) == Set(reihe), "Zufällige Reihenfolge")
            if let f = m.stapel.first { await taste(124, rechts); pruefe(!m.stapel.contains { $0.id == f.id }, "Zufällig: Behaltenes kommt nicht wieder"); m.zurueck(); pruefe(m.stapel.first?.id == f.id, "Zufällig: rückgängig zeigt es wieder") }
            m.zufall = false; pruefe(m.stapel.dropFirst().map(\.id).count == reihe.count - 1 && m.stapel.map(\.id) == reihe, "Wieder der Reihe nach")

            // Videos abspielen. Der Spieler wird nur über seinen Namen gesucht: Ein direkter Verweis auf AVKit würde hier einen fehlenden Verweis in der App verdecken.
            @MainActor func spieler() -> AVPlayer? {
                guard let art = NSClassFromString("AVPlayerView") else { return nil }
                var offen = NSApp.windows.filter(\.isVisible).compactMap(\.contentView)
                while let v = offen.popLast() { if v.isKind(of: art) { return v.value(forKey: "player") as? AVPlayer }; offen += v.subviews }
                return nil
            }
            @MainActor func starte(_ x: Double) async -> AVPlayer? {
                for y in [0.44, 0.47, 0.50, 0.53] {
                    await klick(x, y)
                    for _ in 0..<30 { if let p = spieler() { return p }; try? await Task.sleep(nanoseconds: 100_000_000) }
                }
                return nil
            }
            @MainActor func laeuft(_ p: AVPlayer?) async -> Bool {
                for _ in 0..<60 { if let p, p.currentTime().seconds > 0.3 { return true }; try? await Task.sleep(nanoseconds: 100_000_000) }
                print("     Video: Stand \(p?.status.rawValue ?? -1), Zeit \(p?.currentTime().seconds ?? -1), \(String(describing: p?.currentItem?.error))"); return false
            }
            m.ort = .videos
            if let f = m.listen[.videos]?.first {
                for i in 1...5 {
                    m.blick = Blick(foto: f, nein: "Schließen", ja: "Ja") {}
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    let p = await starte(0.5); pruefe(await laeuft(p), "Video in der großen Ansicht spielt, Lauf \(i)")
                    if i == 1 { knips("15-video-gross") }
                    await taste(53, "\u{1b}"); try? await Task.sleep(nanoseconds: 200_000_000)
                    pruefe(m.blick == nil && spieler() == nil && p?.rate == 0, "Große Ansicht geschlossen, Video gestoppt")
                }
            }
            m.ort = .alle
            var schritte = 0
            while let f = m.stapel.first, !f.video { m.entscheide(.behalten); schritte += 1 }
            try? await Task.sleep(nanoseconds: 800_000_000)
            for t in [(UInt16(123), links, "←"), (124, rechts, "→")] {
                let id = m.stapel.first?.id
                let p = await starte(0.64); pruefe(await laeuft(p), "Video beim Durchwischen spielt")
                knips("16-video-wischen")
                await taste(t.0, t.1); try? await Task.sleep(nanoseconds: 300_000_000)
                pruefe(m.stapel.first?.id != id && spieler() == nil && p?.rate == 0, "Taste \(t.2) bei laufendem Video entscheidet und stoppt es")
                m.zurueck(); try? await Task.sleep(nanoseconds: 500_000_000); pruefe(m.stapel.first?.id == id, "Video zurückgeholt")
            }
            for _ in 0..<schritte { m.zurueck() }
            pruefe(m.korb.isEmpty, "Videos: alles zurückgenommen")

            // Bildgröße und Zoom.
            UserDefaults.standard.set(150.0, forKey: "bildgroesse")
            m.ort = .aehnlich; try? await Task.sleep(nanoseconds: 800_000_000)
            for _ in 0..<3 { await taste(24, "+", .command) }
            pruefe(UserDefaults.standard.double(forKey: "bildgroesse") > 300, "⌘+ macht die Bilder größer (\(Int(UserDefaults.standard.double(forKey: "bildgroesse"))))")
            await zeige(.aehnlich, "23-aehnlich-gross")
            for _ in 0..<9 { await taste(27, "-", .command) }
            pruefe(UserDefaults.standard.double(forKey: "bildgroesse") == 100, "⌘− macht die Bilder kleiner"); await zeige(.aehnlich, "23b-aehnlich-klein")
            for o in [Ort.aehnlich, .duplikate, .screenshots] {
                m.ort = o
                for g in stride(from: 100.0, through: 700, by: 25) { UserDefaults.standard.set(g, forKey: "bildgroesse"); try? await Task.sleep(nanoseconds: 40_000_000) }
                pruefe(NSApp.windows.contains { $0.isVisible }, "Alle Bildgrößen auf Seite \(o)")
            }
            UserDefaults.standard.set(150.0, forKey: "bildgroesse")
            m.ort = .aehnlich
            if let f = m.gruppen[.aehnlich]?.first?.first {
                m.blick = Blick(foto: f, nein: "Schließen", ja: "Dieses behalten") {}; try? await Task.sleep(nanoseconds: 500_000_000)
                await taste(24, "+"); await taste(24, "+"); pruefe(m.zoom > 2.2 && m.zoom < 2.3, "Taste + zoomt (\(m.zoom))")
                await maus(.leftMouseDown, 0.5, 0.4); for i in 1...6 { await maus(.leftMouseDragged, 0.5 + Double(i) * 0.02, 0.4) }; await maus(.leftMouseUp, 0.62, 0.4)
                try? await Task.sleep(nanoseconds: 500_000_000); knips("24-zoom"); pruefe(m.blick != nil && m.zoom > 2.2, "Ausschnitt verschieben")
                await taste(27, "-"); await taste(27, "-"); await taste(27, "-"); pruefe(m.zoom == 1, "Taste − zoomt zurück")
                m.zoom = 99; pruefe(m.zoom == 8, "Zoom begrenzt"); await taste(53, "\u{1b}"); pruefe(m.blick == nil && m.zoom == 1, "Große Ansicht geschlossen, Zoom zurückgesetzt")
            }

            // Reihenfolgen, Jahr, An diesem Tag, Herz.
            m.folge = .gross; await zeige(.alle, "19-groesste-zuerst"); pruefe(m.stapel.first?.video == true, "Größte zuerst")
            m.folge = .alt; await zeige(.alle, "19b-aelteste"); pruefe(m.stapel.map(\.id) == reihe.reversed(), "Älteste zuerst"); m.folge = .neu
            if let j = m.jahre.first { await zeige(.jahr(j.id), "20-jahr"); pruefe(m.stapel.count == j.offen && j.offen > 0, "Jahr durchwischen") }
            m.ort = .alle; let herz = m.stapel.first?.id
            await taste(3, "f"); try? await Task.sleep(nanoseconds: 300_000_000); knips("21-herz"); pruefe(m.stapel.first?.id == herz && m.stapel.first?.favorit == true, "Taste F setzt das Herz")
            await taste(3, "f"); try? await Task.sleep(nanoseconds: 300_000_000); pruefe(m.stapel.first?.favorit == false, "Taste F nimmt das Herz weg")
            m.jetzt = { Date(timeIntervalSince1970: 1_764_000_000 - 90_000 + 365 * 86_400) }
            await zeige(.tag, "22-an-diesem-tag"); pruefe(m.heuteOffen > 0 && m.stapel.count == m.heuteOffen, "An diesem Tag")
            await taste(124, rechts); m.zurueck(); pruefe(m.ort == .tag && m.stapel.count == m.heuteOffen, "An diesem Tag: rückgängig")

            // Motive: ansehen, sammeln, durchwischen.
            pruefe(Motiv.allCases.allSatisfy { (m.listen[.motiv($0)]?.count ?? 0) == 5 * ProbeFotos.anzahl($0) }, "Alle Motivgruppen richtig gefüllt")
            UserDefaults.standard.set(false, forKey: "motivWischen")
            await zeige(.motiv(.essen), "17-motiv-essen")
            await klick(0.40, 0.45); await klick(0.90, 0.955); pruefe(m.korb.count == 1 && m.listen[.motiv(.essen)]?.count == 4, "Motiv: Bild anklicken und in die Löschauswahl legen"); m.zurueck()
            UserDefaults.standard.set(true, forKey: "motivWischen")
            await zeige(.motiv(.gebaeude), "18-motiv-wischen")
            pruefe(m.stapel.count == 10 && m.stapel.allSatisfy { m.motiveVon($0).contains(.gebaeude) }, "Motiv: nur passende Bilder im Stapel")
            await taste(123, links); await taste(124, rechts)
            pruefe(m.korb.count == 1 && m.stapel.count == 8, "Motiv: Pfeiltasten entscheiden"); m.zurueck(); m.zurueck()
            pruefe(m.stapel.count == 10 && m.korb.isEmpty && m.ort == .motiv(.gebaeude), "Motiv: rückgängig")
            for x in Motiv.allCases { for w in [true, false] { UserDefaults.standard.set(w, forKey: "motivWischen"); m.ort = .motiv(x); try? await Task.sleep(nanoseconds: 80_000_000) } }
            pruefe(NSApp.windows.contains { $0.isVisible }, "Alle Motivseiten in beiden Ansichten")

            await zeige(.screenshots, "04-screenshots")
            let schirm = m.listen[.screenshots]?.count ?? 0
            await klick(0.312, 0.53); knips("10a-lupe"); pruefe(m.blick != nil, "Lupe öffnet große Ansicht")
            await taste(53, "\u{1b}"); pruefe(m.blick == nil && m.korb.isEmpty, "Große Ansicht geschlossen, nichts verändert")
            await klick(0.40, 0.38); knips("10-ausgewaehlt")
            await klick(0.90, 0.955); pruefe(m.korb.count == 1 && m.listen[.screenshots]?.count == schirm - 1, "Bild anklicken und in die Löschauswahl legen")
            await klick(0.35, 0.955); knips("11-alle-ausgewaehlt")
            await klick(0.90, 0.955); pruefe(m.korb.count == schirm && m.listen[.screenshots]?.isEmpty == true, "Alle auswählen und in die Löschauswahl legen")
            m.zurueck(); m.zurueck(); pruefe(m.korb.isEmpty, "Sammelschritt rückgängig")

            for i in 0..<30 { m.entscheide(i % 3 == 0 ? .weg : .behalten); if i % 5 == 0 { m.zurueck() }; try? await Task.sleep(nanoseconds: 15_000_000) }
            m.markiere((m.gruppen[.duplikate] ?? []).flatMap { m.vorschlag($0) }, .weg)
            await zeige(.korb, "12-loeschauswahl")
            // Nachfrage, Hinweis und Vorschau oft öffnen und schließen.
            for i in 0..<30 {
                if i % 3 == 0 { m.frage = Frage(titel: "Probe", text: "Probe", knopf: "Probe") {} } else if i % 3 == 1 { m.meldung = "Probe" } else if let f = m.korb.first { m.blick = Blick(foto: f, nein: "Zu", ja: "Ja") {} }
                try? await Task.sleep(nanoseconds: 60_000_000); m.frage = nil; m.meldung = nil; m.blick = nil; try? await Task.sleep(nanoseconds: 30_000_000)
            }
            pruefe(!m.verdeckt, "30-mal Fenster davor auf und zu")
            // Härtetest: jede Seite durch viele Fenstergrößen ziehen.
            if let w = NSApp.windows.first(where: { $0.isVisible }) {
                let alt = w.frame
                for o in [Ort.uebersicht, .duplikate, .aehnlich, .screenshots, .videos, .motiv(.landschaft), .tag, .alle, .korb] {
                    m.ort = o
                    for i in 0..<45 { w.setFrame(NSRect(x: 10, y: 10, width: 820 + Double(i * 13), height: 600 + Double(i * 37 % 300)), display: true); try? await Task.sleep(nanoseconds: 25_000_000) }
                    pruefe(true, "Fenstergrößen auf Seite \(o)")
                }
                w.setFrame(alt, display: true); m.ort = .korb; try? await Task.sleep(nanoseconds: 800_000_000)
            }
            await klick(0.64, 0.955); knips("13-nachfrage"); pruefe(m.frage != nil && !m.korb.isEmpty, "Knopf Löschen fragt erst nach")
            await taste(53, "\u{1b}"); pruefe(m.frage == nil && m.korb.count > 0, "Abbrechen löscht nichts")
            let vorher = m.gesamt, n = m.korb.count
            pruefe(n > 0, "Löschauswahl gefüllt")
            await klick(0.64, 0.955)
            await klick(0.5 + 160 / 900, 0.5 + 72 / 630) // „Löschen“ in der Nachfrage
            for _ in 0..<40 where m.meldung == nil { try? await Task.sleep(nanoseconds: 100_000_000) }
            knips("13b-geloescht"); pruefe(m.meldung != nil, "Löschen angeklickt, Hinweis erscheint")
            await taste(36, "\r"); pruefe(m.meldung == nil, "Hinweis mit Eingabetaste geschlossen")
            pruefe(m.korb.isEmpty && m.gesamt == vorher - n, "Löschen")
            for x in m.monatsListe { m.ort = .monat(x.id); try? await Task.sleep(nanoseconds: 40_000_000) }
            await zeige(.uebersicht, "14-danach")
            print("Selbsttest bestanden."); fflush(stdout)
            NSApp.terminate(nil)
        }
    }
}
