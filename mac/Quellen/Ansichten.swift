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
                    switch m.ort ?? .uebersicht {
                    case .uebersicht: Uebersicht()
                    case .korb: Loeschauswahl()
                    case .alle, .tag, .jahr, .monat: Sortieren()
                    case .duplikate, .aehnlich: Gruppen(ort: m.ort ?? .duplikate).id(m.ort)
                    case .motiv(let x): MotivSeite(motiv: x).id(m.ort)
                    default: Kategorie(ort: m.ort ?? .screenshots).id(m.ort)
                    }
                }
            }
        }
        .frame(minWidth: 820, minHeight: 580)
        .task { await m.starten() }
        .allowsHitTesting(!m.verdeckt).accessibilityHidden(m.verdeckt)
        .overlay { Davor() }
    }
}

/// Alles, was vor dem Fensterinhalt liegt: Vorschau, Nachfrage, Hinweis.
struct Davor: View {
    @EnvironmentObject var m: Modell
    var body: some View {
        ZStack {
            if m.verdeckt { Color.black.opacity(0.4).contentShape(Rectangle()) }
            if let t = m.meldung {
                tafel("Hinweis", t) { Button("OK") { m.meldung = nil }.keyboardShortcut(.defaultAction) }
            } else if let f = m.frage {
                tafel(f.titel, f.text) {
                    Button("Abbrechen") { m.frage = nil }.keyboardShortcut(.cancelAction)
                    Button(f.knopf) { m.frage = nil; f.tun() }.buttonStyle(.borderedProminent).tint(.red)
                }
            } else if let b = m.blick {
                VStack(spacing: 12) {
                    MitNachbarn(foto: b.foto, klickbar: false) { Karte(foto: b.foto, zug: .zero, zoombar: true) }
                    Vergleichszeile(foto: b.foto)
                    HStack {
                        Button(b.nein) { m.blick = nil }.keyboardShortcut(.cancelAction)
                        Button(b.ja) { m.blick = nil; b.tun() }.keyboardShortcut(.defaultAction)
                    }.controlSize(.large)
                }.padding(18).background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 16)).padding(40)
            }
        }.ignoresSafeArea()
    }
    private func tafel<K: View>(_ titel: String, _ text: String, @ViewBuilder _ knoepfe: () -> K) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titel).font(.headline)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack { Spacer(); knoepfe() }.controlSize(.large)
        }.padding(20).frame(width: 440, height: 210).background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 16)).shadow(radius: 20)
    }
}

struct KeinZugriff: View {
    var body: some View {
        VStack(spacing: 14) {
            Text("Kein Zugriff auf deine Fotos").font(.title2.bold())
            Text("Schalte „Fotos aussortieren“ in den Systemeinstellungen unter Datenschutz & Sicherheit → Fotos ein und starte die App neu.").multilineTextAlignment(.center)
            Button("Einstellungen öffnen") { if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") { NSWorkspace.shared.open(u) } }.buttonStyle(.borderedProminent)
        }.padding(40).frame(maxWidth: 480)
    }
}

struct Seitenleiste: View {
    @EnvironmentObject var m: Modell
    var body: some View {
        List(selection: $m.ort) {
            Label("Übersicht", systemImage: "square.grid.2x2").tag(Ort.uebersicht)
            Label("Alle durchwischen", systemImage: "hand.draw").badge(m.offenGesamt).tag(Ort.alle)
            Label("An diesem Tag", systemImage: "calendar").badge(m.heuteOffen).tag(Ort.tag)
            Label("Löschauswahl", systemImage: "trash").badge(m.korb.count).tag(Ort.korb)
            Section("Aufräumen") {
                ForEach(kategorien) { k in Label(k.name, systemImage: k.bild).badge(m.gruppen[k.ort]?.count ?? m.listen[k.ort]?.count ?? 0).tag(k.ort) }
            }
            Section("Motive") {
                ForEach(Motiv.allCases, id: \.self) { x in Label(x.name, systemImage: x.bild).badge(m.listen[.motiv(x)]?.count ?? 0).tag(Ort.motiv(x)) }
            }
            Section("Jahre") {
                ForEach(m.jahre) { x in
                    Label(x.id == "ohne" ? "Ohne Datum" : x.id, systemImage: x.offen == 0 ? "checkmark.circle.fill" : "circle").badge(x.offen).tag(Ort.jahr(x.id))
                }
            }
            Section("Monate") {
                ForEach(m.monatsListe) { x in
                    Label(x.name, systemImage: x.offen == 0 ? "checkmark.circle.fill" : "circle").badge(x.offen).tag(Ort.monat(x.id))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let f = m.fortschritt { VStack(alignment: .leading, spacing: 4) { Text("Fotos werden untersucht: \(f.fertig) von \(f.von)").font(.caption); ProgressView(value: Double(f.fertig), total: Double(max(1, f.von))) }.padding(10).background(.bar) }
            else if let f = m.motivFortschritt { VStack(alignment: .leading, spacing: 4) { Text("Motive werden erkannt: \(f.fertig) von \(f.von)").font(.caption); ProgressView(value: Double(f.fertig), total: Double(max(1, f.von))) }.padding(10).background(.bar) }
            else if m.zugriff == .teilweise { Text("Die App sieht nur einen Teil deiner Fotos.").font(.caption).foregroundStyle(.secondary).padding(10) }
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
    @State private var geladen: String?
    var body: some View {
        ZStack {
            if let bild { Image(nsImage: bild).resizable().aspectRatio(contentMode: fuellen ? .fill : .fit) }
            else if fehlt { Label("Nicht ladbar. Vielleicht fehlt die Verbindung zu iCloud.", systemImage: "exclamationmark.icloud").foregroundStyle(.secondary).padding() }
            else { ProgressView().controlSize(.small) }
        }
        // Beim Vergrößern bleibt das alte Bild stehen, bis das schärfere da ist.
        .task(id: "\(id) \(Int(seite))") {
            let b = await m.mediathek.bild(id, seite: seite)
            guard !Task.isCancelled, b != nil || geladen != id else { return }
            bild = b; fehlt = b == nil; geladen = id
        }
    }
}

/// Bild zum Hineinzoomen: Tasten + und −, spreizen, doppelklicken. Ziehen verschiebt den Ausschnitt.
struct Zoombild: View {
    @EnvironmentObject var m: Modell
    let id: String
    @State private var lage = CGSize.zero
    @State private var anfang: CGSize?
    @State private var start: Double?
    var body: some View {
        GeometryReader { g in
            Bild(id: id, seite: m.zoom > 1.2 ? 4000 : 1800).frame(width: g.size.width, height: g.size.height)
                .scaleEffect(m.zoom).offset(grenze(lage, g.size))
                .frame(width: g.size.width, height: g.size.height).clipped().contentShape(Rectangle())
                .onTapGesture(count: 2) { m.zoom = m.zoom > 1 ? 1 : 2.5 }
                .gesture(DragGesture(minimumDistance: 2).onChanged { z in
                    let a = anfang ?? grenze(lage, g.size); anfang = a
                    lage = grenze(CGSize(width: a.width + z.translation.width, height: a.height + z.translation.height), g.size)
                }.onEnded { _ in anfang = nil })
                .simultaneousGesture(MagnificationGesture().onChanged { v in let s = start ?? m.zoom; start = s; m.zoom = s * v }.onEnded { _ in start = nil })
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 10) {
                Button { m.zoom /= 1.5 } label: { Image(systemName: "minus.magnifyingglass") }.keyboardShortcut("-", modifiers: []).disabled(m.zoom <= 1).help("Kleiner (−)")
                Text("\(Int((m.zoom * 100).rounded())) %").font(.caption).monospacedDigit().frame(width: 48)
                Button { m.zoom *= 1.5 } label: { Image(systemName: "plus.magnifyingglass") }.keyboardShortcut("+", modifiers: []).disabled(m.zoom >= 8).help("Größer (+)")
            }.buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 6).background(.regularMaterial, in: Capsule()).padding(8)
        }
        .onChange(of: id) { _ in lage = .zero }
    }
    private func grenze(_ l: CGSize, _ s: CGSize) -> CGSize {
        let x = (m.zoom - 1) * s.width / 2, y = (m.zoom - 1) * s.height / 2
        return CGSize(width: min(x, max(-x, l.width)), height: min(y, max(-y, l.height)))
    }
}

/// Apples Videofenster direkt eingebunden. SwiftUIs `VideoPlayer` beendet die App beim Öffnen, wenn sie ohne Xcode gebaut ist: Dann fehlt der Verweis auf AVKit.
struct Filmfenster: NSViewRepresentable {
    let film: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.controlsStyle = .inline; v.videoGravity = .resizeAspect; v.player = film
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) { if v.player !== film { v.player = film } }
    static func dismantleNSView(_ v: AVPlayerView, coordinator: ()) { v.player?.pause(); v.player = nil }
}

struct Karte: View {
    @EnvironmentObject var m: Modell
    let foto: Foto
    let zug: CGSize
    var zoombar = false
    @State private var film: AVPlayer?
    @State private var filmLaedt = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .controlBackgroundColor))
            if let film { Filmfenster(film: film).padding(8) } else if zoombar && !foto.video { Zoombild(id: foto.id).padding(8) } else { Bild(id: foto.id, seite: 1800).padding(8) }
            if foto.video && film == nil {
                Button { filmLaedt = true } label: {
                    Label(filmLaedt ? "Lädt …" : "Video, \(Duration.seconds(foto.dauer).formatted(.time(pattern: .minuteSecond)))", systemImage: "play.fill").padding(6)
                }.buttonStyle(.borderedProminent).disabled(filmLaedt)
            }
        }
        .overlay(alignment: .topLeading) { stempel("Behalten", .green, zug.width) }
        .overlay(alignment: .topTrailing) { stempel("Weg", .red, -zug.width) }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        // Endet von selbst, wenn die Karte vorher verschwindet: Sonst liefe ein spät geladenes Video unsichtbar weiter.
        .task(id: filmLaedt) {
            guard filmLaedt else { return }
            let i = await m.mediathek.film(foto.id)
            guard !Task.isCancelled else { return }
            if let i { let p = AVPlayer(playerItem: i); film = p; p.play() } else { m.meldung = "Das Video lässt sich nicht laden. Liegt es in iCloud, braucht dein Mac Internet." }
            filmLaedt = false
        }
        .onDisappear { film?.pause() }
    }
    private func stempel(_ t: String, _ f: Color, _ x: CGFloat) -> some View {
        Text(t).font(.title.bold()).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 6).background(f, in: RoundedRectangle(cornerRadius: 10)).padding(24).opacity(min(1, max(0, x / 110)))
    }
}

/// Ein Foto in der Mitte, links die Aufnahme davor, rechts die danach.
struct MitNachbarn<Mitte: View>: View {
    @EnvironmentObject var m: Modell
    let foto: Foto
    let klickbar: Bool
    @ViewBuilder let mitte: () -> Mitte
    var body: some View {
        GeometryReader { g in
            let s = min(260, max(110, g.size.width * 0.22)).rounded(.down), n = m.nachbarn(foto)
            HStack(spacing: 12) {
                Nachbar(titel: "Davor", foto: n.davor, zu: foto, klickbar: klickbar).frame(width: s, height: g.size.height)
                mitte().frame(width: max(100, g.size.width - 2 * s - 24), height: g.size.height).zIndex(1)
                Nachbar(titel: "Danach", foto: n.danach, zu: foto, klickbar: klickbar).frame(width: s, height: g.size.height)
            }
        }
    }
}

struct Nachbar: View {
    @EnvironmentObject var m: Modell
    let titel: String
    let foto: Foto?
    let zu: Foto
    let klickbar: Bool
    var body: some View {
        VStack(spacing: 6) {
            Text(titel).font(.headline)
            if let f = foto {
                Text(abstand(f.datum, zu.datum) ?? "Ohne Datum").font(.caption).foregroundStyle(.secondary)
                Button { zeigen(f) } label: {
                    Bild(id: f.id, seite: 600).id(f.id).frame(maxWidth: .infinity, maxHeight: 260).contentShape(Rectangle())
                        .overlay(alignment: .topLeading) { if m.gehoertZu(f, zu) { Text("Ähnlich").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2).background(.orange, in: Capsule()).padding(4) } }
                }.buttonStyle(.plain).allowsHitTesting(klickbar).help(klickbar ? "Groß ansehen" : "")
                switch m.stand.eintraege[f.id] {
                case .behalten: Label("Behalten", systemImage: "checkmark").font(.caption).foregroundStyle(.green)
                case .weg: Label("Löschauswahl", systemImage: "trash").font(.caption).foregroundStyle(.red)
                case nil: Text("Noch offen").font(.caption).foregroundStyle(.secondary)
                }
            } else { Text("Kein weiteres Foto").font(.caption).foregroundStyle(.secondary) }
        }.lineLimit(1).frame(maxHeight: .infinity)
    }
    private func zeigen(_ f: Foto) {
        let weg = m.stand.eintraege[f.id] == .weg
        m.blick = Blick(foto: f, nein: "Schließen", ja: weg ? "Doch behalten" : "In die Löschauswahl") { m.markiere([f.id], weg ? .behalten : .weg) }
    }
}

struct Vergleichszeile: View {
    @EnvironmentObject var m: Modell
    let foto: Foto
    var body: some View {
        let v = m.vergleich(foto)
        Text(v.text).font(.callout.weight(v.letztes ? .bold : .regular)).foregroundStyle(v.letztes ? Color.red : Color.secondary)
    }
}

struct Sortieren: View {
    @EnvironmentObject var m: Modell
    @State private var zug = CGSize.zero
    @State private var eingabe = Eingabe()
    var body: some View {
        VStack(spacing: 12) {
            if let f = m.stapel.first {
                HStack {
                    Text(f.datum.map { $0.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_DE"))) } ?? "Ohne Datum").font(.headline)
                    if let b = m.merkmale[f.id]?.bytes, b > 0 { Text(groesse(b)).foregroundStyle(.secondary) }
                    Button { Task { await m.favorisiere() } } label: { Image(systemName: f.favorit ? "heart.fill" : "heart").foregroundStyle(f.favorit ? Color.pink : Color.secondary) }
                        .buttonStyle(.plain).help(f.favorit ? "Kein Favorit mehr (F)" : "Als Favorit in Fotos markieren (F)").accessibilityLabel("Favorit")
                    Spacer()
                    Picker("Reihenfolge", selection: $m.folge) { ForEach(Folge.allCases) { Text($0.name).tag($0) } }.pickerStyle(.menu).labelsHidden().fixedSize()
                    Spacer()
                    Text("noch \(m.stapel.count)").monospacedDigit().foregroundStyle(.secondary)
                }
                MitNachbarn(foto: f, klickbar: true) { ZStack {
                    ForEach(Array(m.stapel.prefix(3).enumerated()).reversed(), id: \.element.id) { i, x in
                        Karte(foto: x, zug: i == 0 ? zug : .zero)
                            .offset(x: i == 0 ? zug.width : 0, y: i == 0 ? zug.height * 0.3 : 0)
                            .rotationEffect(.degrees(i == 0 ? zug.width / 40 : 0))
                            .opacity(i < 2 ? 1 : 0)
                            .zIndex(Double(3 - i))
                            .allowsHitTesting(i == 0)
                    }
                }
                .gesture(DragGesture(minimumDistance: 8).onChanged { zug = $0.translation }.onEnded { losgelassen($0.translation) }) }
                Vergleichszeile(foto: f)
                HStack(spacing: 24) {
                    Button { werfen(.weg) } label: { Label("Löschen vormerken", systemImage: "arrow.left").frame(width: 170) }.tint(.red)
                    Button { m.zurueck() } label: { Label("Rückgängig", systemImage: "arrow.uturn.backward") }.disabled(m.stand.verlauf.isEmpty)
                    Button { werfen(.behalten) } label: { Label("Behalten", systemImage: "arrow.right").frame(width: 170) }.tint(.green)
                }.controlSize(.large).buttonStyle(.bordered)
                Text("Pfeiltasten ← →, ziehen oder mit zwei Fingern wischen. F setzt ein Herz, ⌘Z macht rückgängig.").font(.caption).foregroundStyle(.secondary)
            } else {
                Image(systemName: "checkmark.circle").font(.system(size: 48)).foregroundStyle(.green)
                Text("Hier ist alles durchgesehen.").font(.title2.bold())
                if !m.korb.isEmpty { Button("Löschauswahl prüfen (\(m.korb.count))") { m.ort = .korb }.buttonStyle(.borderedProminent).controlSize(.large) }
                if m.offenGesamt > 0 { Button("Weiter mit allen offenen (\(m.offenGesamt))") { m.ort = .alle } }
                if !m.stand.verlauf.isEmpty { Button("Letzte Entscheidung rückgängig") { m.zurueck() } }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear { eingabe.an(gesperrt: { m.verdeckt }, ziehen: { zug = CGSize(width: $0, height: 0) }, ende: { losgelassen(CGSize(width: $0, height: 0)) }, herz: { Task { await m.favorisiere() } }, taste: werfen) }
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
    func an(gesperrt: @escaping () -> Bool, ziehen: @escaping (Double) -> Void, ende: @escaping (Double) -> Void, herz: @escaping () -> Void, taste: @escaping (Entscheidung) -> Void) {
        aus()
        horcher = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { [self] e in
            guard let w = e.window, w.attachedSheet == nil, w.isKeyWindow, !gesperrt() else { return e }
            if e.type == .keyDown {
                guard e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty, !e.isARepeat else { return e }
                if e.keyCode == 123 { taste(.weg); return nil }
                if e.keyCode == 124 { taste(.behalten); return nil }
                if e.charactersIgnoringModifiers?.lowercased() == "f" { herz(); return nil }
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

struct Loeschauswahl: View {
    @EnvironmentObject var m: Modell
    @AppStorage("bildgroesse") private var kachelgroesse = 150.0
    var body: some View {
        if m.korb.isEmpty { Text("Die Löschauswahl ist leer. Markierte Bilder landen hier, gelöscht wird erst danach.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) } else {
            Rollfeld { b in
                let r = Raster(b, mindestens: kachelgroesse - 20, abstand: 6)
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("Löschauswahl").font(.largeTitle.bold()); Spacer(); Groessenregler() }
                    Text("\(anzahl(m.korb.count))\(m.bytes(m.korb) > 0 ? ", etwa \(groesse(m.bytes(m.korb)))" : ""). Noch ist nichts gelöscht, das passiert erst mit dem roten Knopf unten. Klick eine an, um sie anzusehen oder zu behalten.")
                    LazyVGrid(columns: r.spalten, alignment: .leading, spacing: 6) {
                        ForEach(m.korb) { f in
                            Button { m.blick = Blick(foto: f, nein: "In der Löschauswahl lassen", ja: "Doch behalten") { m.markiere([f.id], .behalten) } } label: { Kachel(foto: f, seite: r.seite) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Spacer()
                    Button {
                        m.frage = Frage(titel: "\(anzahl(m.korb.count)) wirklich löschen?", text: "Mit iCloud-Fotos verschwinden sie auf allen deinen Geräten. Danach liegen sie normalerweise noch 30 Tage in Fotos unter „Zuletzt gelöscht“.", knopf: "Löschen") { Task { await m.loeschen() } }
                    } label: { Label(m.loescht ? "Wird gelöscht …" : "\(anzahl(m.korb.count)) jetzt löschen", systemImage: "trash").padding(.horizontal, 8) }.buttonStyle(.borderedProminent).tint(.red).controlSize(.large).disabled(m.loescht)
                    Spacer()
                }.padding(12).background(.bar)
            }
        }
    }
}
