import SwiftUI

struct KategorieInfo: Identifiable { let ort: Ort; let name: String; let bild: String; let text: String; var id: Ort { ort } }
let kategorien = [
    KategorieInfo(ort: .duplikate, name: "Duplikate", bild: "square.on.square", text: "Gleiche Bilder, auch verkleinerte oder neu gespeicherte Kopien. Das beste bleibt."),
    KategorieInfo(ort: .aehnlich, name: "Ähnliche", bild: "photo.stack", text: "Fast gleiche Fotos, kurz nacheinander aufgenommen. Such dir das schönste aus."),
    KategorieInfo(ort: .screenshots, name: "Screenshots", bild: "iphone", text: "Bildschirmfotos, neueste zuerst."),
    KategorieInfo(ort: .videos, name: "Videos", bild: "video", text: "Alle Videos, größte zuerst."),
    KategorieInfo(ort: .gross, name: "Große Dateien", bild: "externaldrive", text: "Fotos und Videos ab 20 MB, größte zuerst."),
    KategorieInfo(ort: .unscharf, name: "Vielleicht unscharf", bild: "camera.metering.unknown", text: "Nur ein Hinweis: Auch Himmel oder weicher Hintergrund kann hier landen."),
]
func info(_ o: Ort) -> KategorieInfo {
    if case .motiv(let x) = o { return KategorieInfo(ort: o, name: x.name, bild: x.bild, text: x.text) }
    return kategorien.first { $0.ort == o } ?? kategorien[0]
}

/// Rollbereich mit fester Inhaltsbreite. Der Rollbalken darf die Breite nie ändern: Sonst kann SwiftUI endlos
/// zwischen „Balken da“ und „Balken weg“ hin und her rechnen, und die App friert ein.
struct Rollfeld<Inhalt: View>: View {
    @ViewBuilder let inhalt: (CGFloat) -> Inhalt
    var body: some View {
        GeometryReader { g in
            let b = max(200, (g.size.width - 52).rounded(.down))
            ScrollView { inhalt(b).frame(width: b, alignment: .leading).padding(18).frame(width: b + 36, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}
struct Raster {
    let spalten: [GridItem], seite: CGFloat
    init(_ breite: CGFloat, mindestens: CGFloat, hoechstens: CGFloat = .infinity, abstand: CGFloat = 8) {
        let n = max(1, Int((breite + abstand) / (mindestens + abstand)))
        seite = min(hoechstens, ((breite - abstand * CGFloat(n - 1)) / CGFloat(n)).rounded(.down))
        spalten = Array(repeating: GridItem(.fixed(seite), spacing: abstand, alignment: .topLeading), count: n)
    }
}

/// Bildgröße in allen Bilderlisten: Schieber, ⌘+ und ⌘−.
struct Groessenregler: View {
    @AppStorage("bildgroesse") private var kachelgroesse = 150.0
    static let bereich = 100.0...700.0
    var body: some View {
        HStack(spacing: 6) {
            Button { setze(kachelgroesse / 1.3) } label: { Image(systemName: "photo").font(.caption) }.keyboardShortcut("-", modifiers: .command).help("Bilder kleiner (⌘−)").accessibilityLabel("Bilder kleiner")
            Slider(value: $kachelgroesse, in: Self.bereich).frame(width: 130).accessibilityLabel("Bildgröße")
            Button { setze(kachelgroesse * 1.3) } label: { Image(systemName: "photo").font(.title3) }.keyboardShortcut("+", modifiers: .command).help("Bilder größer (⌘+)").accessibilityLabel("Bilder größer")
        }.buttonStyle(.plain).foregroundStyle(.secondary).fixedSize()
    }
    private func setze(_ g: Double) { kachelgroesse = min(Self.bereich.upperBound, max(Self.bereich.lowerBound, g)) }
}

struct Uebersicht: View {
    @EnvironmentObject var m: Modell
    var body: some View {
        Rollfeld { b in
            VStack(alignment: .leading, spacing: 16) {
                Text("Fotos aussortieren").font(.largeTitle.bold())
                Text("\(anzahl(m.gesamt)) in deiner Mediathek, \(m.offenGesamt) noch nicht durchgesehen." + (m.stand.geloescht > 0 ? " Bisher gelöscht: \(m.stand.geloescht)." : "")).foregroundStyle(.secondary)
                if m.gesamt > 0 {
                    let fertig = m.gesamt - m.offenGesamt
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: Double(fertig), total: Double(m.gesamt))
                        Text("\(fertig * 100 / m.gesamt) % geschafft: \(fertig - m.korb.count) behalten, \(m.korb.count) in der Löschauswahl" + (m.bytes(m.korb) > 0 ? ", dort liegen etwa \(groesse(m.bytes(m.korb)))." : ".")).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }.frame(maxWidth: 480)
                }
                HStack {
                    Button { m.ort = .alle } label: { Label("Alle durchwischen", systemImage: "hand.draw") }.buttonStyle(.borderedProminent)
                    if m.heuteOffen > 0 { Button { m.ort = .tag } label: { Label("An diesem Tag (\(m.heuteOffen))", systemImage: "calendar") } }
                    if !m.korb.isEmpty { Button { m.ort = .korb } label: { Label("Löschauswahl prüfen (\(m.korb.count))", systemImage: "trash") } }
                }.controlSize(.large)
                LazyVGrid(columns: Raster(b, mindestens: 230, abstand: 12).spalten, alignment: .leading, spacing: 12) {
                    ForEach(kategorien) { k in Button { m.ort = k.ort } label: { karte(k) }.buttonStyle(.plain) }
                }
                Text("Motive").font(.title2.bold())
                LazyVGrid(columns: Raster(b, mindestens: 180, abstand: 10).spalten, alignment: .leading, spacing: 10) {
                    ForEach(Motiv.allCases, id: \.self) { x in
                        Button { m.ort = .motiv(x) } label: {
                            HStack { Label(x.name, systemImage: x.bild); Spacer(minLength: 4); Text("\(m.listen[.motiv(x)]?.count ?? 0)").monospacedDigit().foregroundStyle(.secondary) }
                                .lineLimit(1).padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                if let f = m.motivFortschritt { Text("Motive werden erkannt: \(f.fertig) von \(f.von)").font(.caption).monospacedDigit().foregroundStyle(.secondary) }
                if m.nichtLesbar > 0 { Text("\(anzahl(m.nichtLesbar)) konnten nicht untersucht werden, meist weil sie nur in iCloud liegen. Durchwischen geht trotzdem.").font(.caption).foregroundStyle(.secondary) }
                Text("Alles bleibt auf diesem Mac. Gelöscht wird nur über die Löschauswahl und nach deiner Bestätigung.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private func karte(_ k: KategorieInfo) -> some View {
        let g = m.gruppen[k.ort], l = g.map { $0.flatMap { x in let w = m.vorschlag(x); return x.filter { w.contains($0.id) } } } ?? m.listen[k.ort] ?? [], b = m.bytes(l)
        let wartet = m.fortschritt != nil && l.isEmpty && k.ort != .screenshots && k.ort != .videos
        return VStack(alignment: .leading, spacing: 6) {
            Label(k.name, systemImage: k.bild).font(.headline)
            Text(wartet ? "wird gesucht …" : g.map { "\($0.count) \($0.count == 1 ? "Gruppe" : "Gruppen")" } ?? "\(l.count)").font(.title2.bold()).monospacedDigit()
            Text(b > 0 ? "etwa \(groesse(b)) zu sparen" : " ").font(.caption).foregroundStyle(.secondary)
            Text(k.text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(14).frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12)).contentShape(Rectangle())
    }
}

struct Kachel: View {
    @EnvironmentObject var m: Modell
    let foto: Foto
    let seite: CGFloat
    var gewaehlt: Bool?
    var bestes = false
    var body: some View {
        Color.gray.opacity(0.2).frame(width: seite, height: seite).overlay { Bild(id: foto.id, seite: seite <= 220 ? 320 : seite <= 440 ? 900 : 1600, fuellen: seite < 260).allowsHitTesting(false) }.clipped()
            .overlay { if gewaehlt == true { Color.red.opacity(0.18) } }
            .overlay(alignment: .topTrailing) {
                if let gewaehlt { Image(systemName: gewaehlt ? "trash.circle.fill" : "circle").font(.title2).foregroundStyle(.white, gewaehlt ? Color.red : Color.black.opacity(0.4)).shadow(radius: 2).padding(6) }
            }
            .overlay(alignment: .topLeading) { if bestes { marke("Beste", .green) } else if foto.favorit { marke("Favorit", .pink) } }
            .overlay(alignment: .bottomTrailing) {
                let b = m.merkmale[foto.id]?.bytes ?? 0
                if foto.video || b > 0 { marke((foto.video ? "▶ \(Duration.seconds(foto.dauer).formatted(.time(pattern: .minuteSecond)))  " : "") + (b > 0 ? groesse(b) : ""), .black.opacity(0.65)) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay { if gewaehlt == true { RoundedRectangle(cornerRadius: 8).strokeBorder(.red, lineWidth: 3) } }
            .contentShape(Rectangle())
    }
    private func marke(_ t: String, _ f: Color) -> some View { Text(t).font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2).background(f, in: Capsule()).padding(6) }
}

/// Kachel zum Auswählen, mit Lupe für die große Ansicht.
struct Wahlkachel: View {
    let foto: Foto
    let seite: CGFloat
    let gewaehlt: Bool
    var bestes = false
    let klick: () -> Void, lupe: () -> Void
    var body: some View {
        Button(action: klick) { Kachel(foto: foto, seite: seite, gewaehlt: gewaehlt, bestes: bestes) }.buttonStyle(.plain)
            .accessibilityLabel(gewaehlt ? "Zum Löschen markiert" : "Nicht ausgewählt")
            .overlay(alignment: .bottomLeading) {
                Button(action: lupe) { Image(systemName: "magnifyingglass").foregroundStyle(.white).padding(6).background(.black.opacity(0.6), in: Circle()) }.buttonStyle(.plain).padding(6).help("Groß ansehen")
            }
    }
}

struct Leer: View {
    @EnvironmentObject var m: Modell
    var motiv = false
    var body: some View {
        VStack(spacing: 10) {
            if m.fortschritt != nil || motiv && m.motivFortschritt != nil { ProgressView(); Text("Deine Fotos werden noch untersucht.").font(.title3) } else { Image(systemName: "checkmark.circle").font(.system(size: 44)).foregroundStyle(.green); Text(motiv ? "Hier ist nichts offen." : "Hier gibt es nichts aufzuräumen.").font(.title3) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Ein Motiv: viele auf einmal auswählen oder einzeln durchwischen.
struct MotivSeite: View {
    @EnvironmentObject var m: Modell
    let motiv: Motiv
    @AppStorage("motivWischen") private var wischen = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("\(motiv.name)", systemImage: motiv.bild).font(.headline)
                Spacer()
                Picker("Ansicht", selection: $wischen) { Text("Auswählen").tag(false); Text("Durchwischen").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }.padding(.horizontal, 18).padding(.vertical, 10)
            Divider()
            if wischen { Sortieren() } else { Kategorie(ort: .motiv(motiv)) }
        }
    }
}

struct Kategorie: View {
    @EnvironmentObject var m: Modell
    let ort: Ort
    @State private var wahl = Set<String>()
    @State private var letzte: String?
    @AppStorage("bildgroesse") private var kachelgroesse = 150.0
    var body: some View {
        let l = m.listen[ort] ?? [], aktiv = l.filter { wahl.contains($0.id) }
        if l.isEmpty { Leer(motiv: istMotiv) } else {
            Rollfeld { b in
                let r = Raster(b, mindestens: kachelgroesse)
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text(info(ort).name).font(.largeTitle.bold()); Spacer(); Groessenregler() }
                    Text("\(info(ort).text) Klicken wählt aus, mit ⇧ einen ganzen Bereich. Favoriten fehlen hier absichtlich.").foregroundStyle(.secondary)
                    LazyVGrid(columns: r.spalten, alignment: .leading, spacing: 8) {
                        ForEach(l) { f in Wahlkachel(foto: f, seite: r.seite, gewaehlt: wahl.contains(f.id), klick: { klick(f.id, l) }, lupe: { m.blick = Blick(foto: f, nein: "Schließen", ja: "In die Löschauswahl") { m.markiere([f.id], .weg) } }) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button(aktiv.count == l.count ? "Auswahl aufheben" : "Alle \(l.count) auswählen") { wahl = aktiv.count == l.count ? [] : Set(l.map(\.id)) }
                    Spacer()
                    if !aktiv.isEmpty { Text("\(aktiv.count) ausgewählt" + (m.bytes(aktiv) > 0 ? ", etwa \(groesse(m.bytes(aktiv)))" : "")).monospacedDigit() }
                    Button("Behalten") { m.markiere(aktiv.map(\.id), .behalten); wahl = [] }.disabled(aktiv.isEmpty).help("Nicht mehr zum Aufräumen vorschlagen")
                    Button { m.markiere(aktiv.map(\.id), .weg); wahl = [] } label: { Label("In die Löschauswahl", systemImage: "trash") }.buttonStyle(.borderedProminent).tint(.red).disabled(aktiv.isEmpty)
                }.controlSize(.large).padding(12).background(.bar)
            }
        }
    }
    private var istMotiv: Bool { if case .motiv = ort { return true }; return false }
    private func klick(_ id: String, _ l: [Foto]) {
        let neu = !wahl.contains(id)
        if NSEvent.modifierFlags.contains(.shift), let a = l.firstIndex(where: { $0.id == letzte }), let b = l.firstIndex(where: { $0.id == id }) {
            for f in l[min(a, b)...max(a, b)] { if neu { wahl.insert(f.id) } else { wahl.remove(f.id) } }
        } else if neu { wahl.insert(id) } else { wahl.remove(id) }
        letzte = id
    }
}

struct Gruppen: View {
    @EnvironmentObject var m: Modell
    let ort: Ort
    /// Nur was vom Vorschlag abweicht.
    @State private var anders: [String: Bool] = [:]
    @AppStorage("bildgroesse") private var kachelgroesse = 150.0
    private func gewaehlt(_ g: [Foto]) -> [String] { let v = m.vorschlag(g); return g.map(\.id).filter { anders[$0] ?? v.contains($0) } }
    var body: some View {
        let gs = m.gruppen[ort] ?? []
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(info(ort).name).font(.largeTitle.bold())
                    Text("\(info(ort).text) Rot markierte kommen in die Löschauswahl, klicken ändert die Auswahl.").foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 10) {
                    Groessenregler()
                    if ort == .aehnlich { Picker("Vergleich", selection: $m.strenge) { ForEach(Strenge.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented).frame(width: 260) }
                }
            }.padding(18)
            if gs.isEmpty { Leer() } else {
                Rollfeld { b in
                    LazyVStack(alignment: .leading, spacing: 14) { ForEach(gs, id: \.first?.id) { gruppe($0, b) } }
                }
                .safeAreaInset(edge: .bottom) {
                    let alle = gs.flatMap(gewaehlt)
                    HStack {
                        Text("\(gs.count) \(gs.count == 1 ? "Gruppe" : "Gruppen"), \(alle.count) rot markiert").monospacedDigit()
                        Spacer()
                        Button { m.frage = Frage(titel: "\(anzahl(alle.count)) in die Löschauswahl legen?", text: "Gelöscht wird noch nichts. Du kannst alles in der Löschauswahl prüfen.", knopf: "In die Löschauswahl") { m.markiere(alle, .weg); anders = [:] } } label: { Label("Alle markierten in die Löschauswahl", systemImage: "trash") }.buttonStyle(.borderedProminent).tint(.red).disabled(alle.isEmpty)
                    }.controlSize(.large).padding(12).background(.bar)
                }
            }
        }
    }
    private func gruppe(_ g: [Foto], _ breite: CGFloat) -> some View {
        let w = gewaehlt(g), best = m.bestesFoto(g), r = Raster(breite - 28, mindestens: kachelgroesse, hoechstens: kachelgroesse * 1.45)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(g.first?.datum.map { $0.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_DE"))) } ?? "Ohne Datum").font(.headline)
                Text("\(g.count) Bilder").foregroundStyle(.secondary)
                Spacer()
                Button("Alle behalten") { m.markiere(g.map(\.id), .behalten) }
                Button("\(w.count) in die Löschauswahl") { m.markiere(w, .weg) }.disabled(w.isEmpty)
            }
            LazyVGrid(columns: r.spalten, alignment: .leading, spacing: 8) {
                ForEach(g) { f in
                    let an = w.contains(f.id)
                    Wahlkachel(foto: f, seite: r.seite, gewaehlt: an, bestes: f.id == best, klick: { anders[f.id] = !an }, lupe: { m.blick = Blick(foto: f, nein: "Schließen", ja: "Dieses behalten") { anders[f.id] = false } })
                }
            }
            if w.count == g.count { Label("Du hast alle Bilder dieser Gruppe markiert.", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
        }.padding(14).frame(width: breite, alignment: .leading).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }
}
