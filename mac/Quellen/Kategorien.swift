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
func info(_ o: Ort) -> KategorieInfo { kategorien.first { $0.ort == o } ?? kategorien[0] }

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

struct Uebersicht: View {
    @EnvironmentObject var m: Modell
    var body: some View {
        Rollfeld { b in
            VStack(alignment: .leading, spacing: 16) {
                Text("Fotos aussortieren").font(.largeTitle.bold())
                Text("\(anzahl(m.gesamt)) in deiner Mediathek, \(m.offenGesamt) noch nicht durchgesehen." + (m.stand.geloescht > 0 ? " Bisher gelöscht: \(m.stand.geloescht)." : "")).foregroundStyle(.secondary)
                HStack {
                    Button { m.ort = .alle } label: { Label("Alle durchwischen", systemImage: "hand.draw") }.buttonStyle(.borderedProminent)
                    if !m.korb.isEmpty { Button { m.ort = .korb } label: { Label("Löschauswahl prüfen (\(m.korb.count))", systemImage: "trash") } }
                }.controlSize(.large)
                LazyVGrid(columns: Raster(b, mindestens: 230, abstand: 12).spalten, alignment: .leading, spacing: 12) {
                    ForEach(kategorien) { k in Button { m.ort = k.ort } label: { karte(k) }.buttonStyle(.plain) }
                }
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
        Color.gray.opacity(0.2).frame(width: seite, height: seite).overlay { Bild(id: foto.id, seite: 320, fuellen: true).allowsHitTesting(false) }.clipped()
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

struct Vorschau: View {
    let foto: Foto
    let nein: String, ja: String
    let tun: () -> Void
    @Environment(\.dismiss) private var zu
    var body: some View {
        VStack(spacing: 12) {
            Karte(foto: foto, zug: .zero).frame(width: 720, height: 500)
            HStack {
                Button(nein) { zu() }.keyboardShortcut(.cancelAction)
                Button(ja) { tun(); zu() }.keyboardShortcut(.defaultAction)
            }
        }.padding(18)
    }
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
    var body: some View {
        VStack(spacing: 10) {
            if m.fortschritt != nil { ProgressView(); Text("Deine Fotos werden noch untersucht.").font(.title3) } else { Image(systemName: "checkmark.circle").font(.system(size: 44)).foregroundStyle(.green); Text("Hier gibt es nichts aufzuräumen.").font(.title3) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Kategorie: View {
    @EnvironmentObject var m: Modell
    let ort: Ort
    @State private var wahl = Set<String>()
    @State private var letzte: String?
    @State private var gross: Foto?
    var body: some View {
        let l = m.listen[ort] ?? [], aktiv = l.filter { wahl.contains($0.id) }
        if l.isEmpty { Leer() } else {
            Rollfeld { b in
                let r = Raster(b, mindestens: 150)
                VStack(alignment: .leading, spacing: 10) {
                    Text(info(ort).name).font(.largeTitle.bold())
                    Text("\(info(ort).text) Klicken wählt aus, mit ⇧ einen ganzen Bereich. Favoriten fehlen hier absichtlich.").foregroundStyle(.secondary)
                    LazyVGrid(columns: r.spalten, alignment: .leading, spacing: 8) {
                        ForEach(l) { f in Wahlkachel(foto: f, seite: r.seite, gewaehlt: wahl.contains(f.id), klick: { klick(f.id, l) }, lupe: { gross = f }) }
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
            .sheet(item: $gross) { f in Vorschau(foto: f, nein: "Schließen", ja: "In die Löschauswahl") { m.markiere([f.id], .weg) } }
        }
    }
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
    @State private var gross: Foto?
    @State private var fragen = false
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
                if ort == .aehnlich { Picker("Vergleich", selection: $m.strenge) { ForEach(Strenge.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented).frame(width: 260) }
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
                        Button { fragen = true } label: { Label("Alle markierten in die Löschauswahl", systemImage: "trash") }.buttonStyle(.borderedProminent).tint(.red).disabled(alle.isEmpty)
                    }.controlSize(.large).padding(12).background(.bar)
                        .confirmationDialog("\(anzahl(alle.count)) in die Löschauswahl legen?", isPresented: $fragen) {
                            Button("In die Löschauswahl") { m.markiere(alle, .weg); anders = [:] }
                            Button("Abbrechen", role: .cancel) {}
                        } message: { Text("Gelöscht wird noch nichts. Du kannst alles in der Löschauswahl prüfen.") }
                }
            }
        }
        .sheet(item: $gross) { f in Vorschau(foto: f, nein: "Schließen", ja: "Dieses behalten") { anders[f.id] = false } }
    }
    private func gruppe(_ g: [Foto], _ breite: CGFloat) -> some View {
        let w = gewaehlt(g), best = m.bestesFoto(g), r = Raster(breite - 28, mindestens: 150, hoechstens: 220)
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
                    Wahlkachel(foto: f, seite: r.seite, gewaehlt: an, bestes: f.id == best, klick: { anders[f.id] = !an }, lupe: { gross = f })
                }
            }
            if w.count == g.count { Label("Du hast alle Bilder dieser Gruppe markiert.", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
        }.padding(14).frame(width: breite, alignment: .leading).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }
}
