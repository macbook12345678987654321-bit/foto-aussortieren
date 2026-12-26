import AVKit
import SwiftUI

struct Hauptfenster: View {
    @EnvironmentObject var m: Modell
    var body: some View {
        Group {
            if m.laedt { ProgressView("Mediathek wird gelesen …") }
            else if m.zugriff == .nein || m.zugriff == .unklar { KeinZugriff() }
            else {
                NavigationSplitView { Seitenleiste().navigationSplitViewColumnWidth(min: 210, ideal: 240) } detail: {
                    if m.ort == .korb { Papierkorb() } else { Sortieren() }
                }
            }
        }
        .frame(minWidth: 760, minHeight: 540)
        .task { await m.starten() }
        .alert("Hinweis", isPresented: Binding(get: { m.meldung != nil }, set: { if !$0 { m.meldung = nil } })) { Button("OK") {} } message: { Text(m.meldung ?? "") }
    }
}

struct KeinZugriff: View {
    var body: some View {
        VStack(spacing: 14) {
            Text("Kein Zugriff auf deine Fotos").font(.title2.bold())
            Text("Schalte „Fotos aussortieren“ in den Systemeinstellungen unter Datenschutz & Sicherheit → Fotos ein und starte die App neu.").multilineTextAlignment(.center)
            Button("Einstellungen öffnen") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!) }.buttonStyle(.borderedProminent)
        }.padding(40).frame(maxWidth: 480)
    }
}

struct Seitenleiste: View {
    @EnvironmentObject var m: Modell
    var body: some View {
        List(selection: $m.ort) {
            Label("Alle", systemImage: "photo.on.rectangle").badge(m.offenGesamt).tag(Ort.alle)
            Label("Papierkorb", systemImage: "trash").badge(m.korb.count).tag(Ort.korb)
            Section("Monate") {
                ForEach(m.monatsListe) { x in
                    Label(x.name, systemImage: x.offen == 0 ? "checkmark.circle.fill" : "circle").badge(x.offen).tag(Ort.monat(x.id))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if m.zugriff == .teilweise { Text("Die App sieht nur einen Teil deiner Fotos.").font(.caption).foregroundStyle(.secondary).padding(10) }
        }
    }
}

struct Bild: View {
    @EnvironmentObject var m: Modell
    let id: String
    let seite: CGFloat
    var fuellen = false
    @State private var bild: NSImage?
    @State private var fehlt = false
    var body: some View {
        ZStack {
            if let bild { Image(nsImage: bild).resizable().aspectRatio(contentMode: fuellen ? .fill : .fit) }
            else if fehlt { Label("Nicht ladbar. Vielleicht fehlt die Verbindung zu iCloud.", systemImage: "exclamationmark.icloud").foregroundStyle(.secondary).padding() }
            else { ProgressView().controlSize(.small) }
        }
        .task(id: id) { let b = await m.mediathek.bild(id, seite: seite); bild = b; fehlt = b == nil }
    }
}

struct Karte: View {
    @EnvironmentObject var m: Modell
    let foto: Foto
    let zug: CGSize
    @State private var film: AVPlayer?
    @State private var filmLaedt = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .controlBackgroundColor))
            if let film { VideoPlayer(player: film).padding(8) } else { Bild(id: foto.id, seite: 1800).padding(8) }
            if foto.video && film == nil {
                Button { filmLaedt = true; Task { if let i = await m.mediathek.film(foto.id) { let p = AVPlayer(playerItem: i); film = p; p.play() } else { m.meldung = "Das Video lässt sich nicht laden." }; filmLaedt = false } } label: {
                    Label(filmLaedt ? "Lädt …" : "Video, \(Duration.seconds(foto.dauer).formatted(.time(pattern: .minuteSecond)))", systemImage: "play.fill").padding(6)
                }.buttonStyle(.borderedProminent).disabled(filmLaedt)
            }
        }
        .overlay(alignment: .topLeading) { stempel("Behalten", .green, zug.width) }
        .overlay(alignment: .topTrailing) { stempel("Weg", .red, -zug.width) }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        .onDisappear { film?.pause() }
    }
    private func stempel(_ t: String, _ f: Color, _ x: CGFloat) -> some View {
        Text(t).font(.title.bold()).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 6).background(f, in: RoundedRectangle(cornerRadius: 10)).padding(24).opacity(min(1, max(0, x / 110)))
    }
}

struct Sortieren: View {
    @EnvironmentObject var m: Modell
    @State private var zug = CGSize.zero
    @State private var eingabe = Eingabe()
    @State private var breite: CGFloat = 900
    var body: some View {
        VStack(spacing: 12) {
            if let f = m.stapel.first {
                HStack {
                    Text(f.datum.map { $0.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_DE"))) } ?? "Ohne Datum").font(.headline)
                    Spacer()
                    Text("noch \(m.stapel.count)").monospacedDigit().foregroundStyle(.secondary)
                }
                ZStack {
                    ForEach(Array(m.stapel.prefix(3).enumerated()).reversed(), id: \.element.id) { i, x in
                        Karte(foto: x, zug: i == 0 ? zug : .zero)
                            .offset(x: i == 0 ? zug.width : 0, y: i == 0 ? zug.height * 0.3 : 0)
                            .rotationEffect(.degrees(i == 0 ? zug.width / 40 : 0))
                            .opacity(i < 2 ? 1 : 0)
                            .zIndex(Double(3 - i))
                            .allowsHitTesting(i == 0)
                    }
                }
                .background(GeometryReader { g in Color.clear.onAppear { breite = g.size.width }.onChange(of: g.size.width) { breite = $0 } })
                .gesture(DragGesture(minimumDistance: 8).onChanged { zug = $0.translation }.onEnded { losgelassen($0.translation) })
                HStack(spacing: 24) {
                    Button { werfen(.weg) } label: { Label("Papierkorb", systemImage: "arrow.left").frame(width: 120) }.tint(.red)
                    Button { m.zurueck() } label: { Label("Rückgängig", systemImage: "arrow.uturn.backward") }.disabled(m.stand.verlauf.isEmpty)
                    Button { werfen(.behalten) } label: { Label("Behalten", systemImage: "arrow.right").frame(width: 120) }.tint(.green)
                }.controlSize(.large).buttonStyle(.bordered)
                Text("Pfeiltasten ← →, ziehen oder mit zwei Fingern wischen. ⌘Z macht rückgängig.").font(.caption).foregroundStyle(.secondary)
            } else {
                Image(systemName: "checkmark.circle").font(.system(size: 48)).foregroundStyle(.green)
                Text("Hier ist alles durchgesehen.").font(.title2.bold())
                if !m.korb.isEmpty { Button("Papierkorb prüfen (\(m.korb.count))") { m.ort = .korb }.buttonStyle(.borderedProminent).controlSize(.large) }
                if m.offenGesamt > 0 { Button("Weiter mit allen offenen (\(m.offenGesamt))") { m.ort = .alle } }
                if !m.stand.verlauf.isEmpty { Button("Letzte Entscheidung rückgängig") { m.zurueck() } }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear { eingabe.an(ziehen: { zug = CGSize(width: $0, height: 0) }, ende: { losgelassen(CGSize(width: $0, height: 0)) }, taste: werfen) }
        .onDisappear { eingabe.aus() }
    }
    private func losgelassen(_ z: CGSize) {
        if let r = richtung(z.width, z.height) { werfen(r) } else { withAnimation(.easeOut(duration: 0.2)) { zug = .zero } }
    }
    /// Entscheidet sofort, damit schnelles Tippen nichts verschluckt.
    private func werfen(_ was: Entscheidung) { zug = .zero; withAnimation(.easeOut(duration: 0.12)) { m.entscheide(was) } }
}

/// Pfeiltasten und Zwei-Finger-Wischen auf dem Trackpad.
final class Eingabe {
    private var horcher: Any?
    private var x = 0.0, y = 0.0
    func an(ziehen: @escaping (Double) -> Void, ende: @escaping (Double) -> Void, taste: @escaping (Entscheidung) -> Void) {
        aus()
        horcher = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { [self] e in
            guard let w = e.window, w.attachedSheet == nil, w.isKeyWindow else { return e }
            if e.type == .keyDown {
                guard e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty, !e.isARepeat else { return e }
                if e.keyCode == 123 { taste(.weg); return nil }
                if e.keyCode == 124 { taste(.behalten); return nil }
                return e
            }
            // Nur Trackpad, nur über dem Foto, nicht über der Seitenleiste. Nachlauf zählt nicht.
            guard e.phase != [] else { return e }
            if e.phase == .began { x = 0; y = 0; aktiv = e.locationInWindow.x > 250 }
            guard aktiv else { return e }
            let s = e.isDirectionInvertedFromDevice ? 1.0 : -1.0
            x += e.scrollingDeltaX * s; y += e.scrollingDeltaY * s
            if e.phase == .ended || e.phase == .cancelled { aktiv = false; ende(e.phase == .ended && abs(x) > abs(y) ? x : 0) } else if abs(x) > abs(y) { ziehen(x) }
            return nil
        }
    }
    private var aktiv = false
    func aus() { if let horcher { NSEvent.removeMonitor(horcher) }; horcher = nil }
    deinit { aus() }
}

struct Papierkorb: View {
    @EnvironmentObject var m: Modell
    @State private var gross: Foto?
    @State private var fragen = false
    var body: some View {
        if m.korb.isEmpty { Text("Der Papierkorb ist leer.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Papierkorb").font(.largeTitle.bold())
                    Text("\(anzahl(m.korb.count)). Noch ist nichts gelöscht. Klick eine an, um sie anzusehen oder zu behalten.")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 6)], spacing: 6) {
                        ForEach(m.korb) { f in
                            Button { gross = f } label: {
                                Color.gray.opacity(0.2).aspectRatio(1, contentMode: .fit).overlay { Bild(id: f.id, seite: 300, fuellen: true) }.clipped()
                                    .overlay(alignment: .bottomTrailing) { if f.video { Image(systemName: "video.fill").foregroundStyle(.white).padding(5).background(.black.opacity(0.6)).padding(4) } }
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(18)
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Spacer()
                    Button(role: .destructive) { fragen = true } label: { Label(m.loescht ? "Wird gelöscht …" : "\(anzahl(m.korb.count)) löschen", systemImage: "trash").padding(.horizontal, 8) }.buttonStyle(.borderedProminent).tint(.red).controlSize(.large).disabled(m.loescht)
                    Spacer()
                }.padding(12).background(.bar)
            }
            .confirmationDialog("\(anzahl(m.korb.count)) wirklich löschen?", isPresented: $fragen) {
                Button("Löschen", role: .destructive) { Task { await m.loeschen() } }
                Button("Abbrechen", role: .cancel) {}
            } message: { Text("Mit iCloud-Fotos verschwinden sie auf allen deinen Geräten. Danach liegen sie normalerweise noch 30 Tage in Fotos unter „Zuletzt gelöscht“.") }
            .sheet(item: $gross) { f in
                VStack(spacing: 12) {
                    Karte(foto: f, zug: .zero).frame(width: 640, height: 480)
                    HStack {
                        Button("Im Papierkorb lassen") { gross = nil }.keyboardShortcut(.cancelAction)
                        Button("Doch behalten") { m.retten(f.id); gross = nil }.keyboardShortcut(.defaultAction)
                    }
                }.padding(18)
            }
        }
    }
}
