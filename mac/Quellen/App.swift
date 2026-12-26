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
        let probe = CommandLine.arguments.contains("--probe")
        let ordner = probe ? FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString)") : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fotos aussortieren")
        let m = Modell(probe ? ProbeFotos(40) : AppleFotos(), Ablage(ordner.appendingPathComponent("stand.json")))
        _modell = StateObject(wrappedValue: m)
    }
    var body: some Scene {
        Window("Fotos aussortieren", id: "haupt") { Hauptfenster().environmentObject(modell).onAppear { helfer.modell = modell } }
            .commands {
                CommandGroup(replacing: .undoRedo) { Button("Rückgängig") { modell.zurueck() }.keyboardShortcut("z").disabled(modell.stand.verlauf.isEmpty) }
                CommandMenu("Fotos") { Button("Behaltene wieder zeigen") { modell.neuZeigen() } }
            }
    }
}
