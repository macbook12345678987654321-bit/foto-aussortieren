// Findet Duplikate, ähnliche und unscharfe Bilder. Rechnet nur mit kleinen Vorschaubildern auf diesem Mac.
import CoreGraphics
import Foundation

/// Kleiner Fingerabdruck eines Bildes.
struct Merkmal: Codable, Equatable {
    var grau: Data    // 24 × 24 Helligkeiten
    var farbe: Data   // 4 × 4 × RGB
    var kontrast: Float
    var schaerfe: Float
    var bytes: Int64
    var stand: Double // Änderungsdatum des Fotos, für das der Fingerabdruck gilt

    var unscharf: Bool { kontrast > 150 && schaerfe < 0.015 }
    /// Einfarbige Bilder sehen alle gleich aus und taugen nicht zum Vergleichen.
    var flach: Bool { kontrast < 20 }
}

/// rgba: 4 Byte je Bildpunkt, ohne Lücken zwischen den Zeilen.
func merkmal(rgba p: [UInt8], breite w: Int, hoehe h: Int, bytes: Int64, stand: Double) -> Merkmal? {
    guard w >= 24, h >= 24, p.count >= w * h * 4 else { return nil }
    var hell = [Float](repeating: 0, count: w * h)
    var grauSumme = [Float](repeating: 0, count: 576), grauZahl = grauSumme
    var farbSumme = [Float](repeating: 0, count: 48), farbZahl = [Float](repeating: 0, count: 16)
    var summe: Float = 0
    for y in 0..<h {
        let gy = y * 24 / h, fy = y * 4 / h
        for x in 0..<w {
            let i = (y * w + x) * 4, r = Float(p[i]), g = Float(p[i + 1]), b = Float(p[i + 2]), l = 0.299 * r + 0.587 * g + 0.114 * b
            hell[y * w + x] = l; summe += l
            let k = gy * 24 + x * 24 / w; grauSumme[k] += l; grauZahl[k] += 1
            let f = fy * 4 + x * 4 / w; farbSumme[f * 3] += r; farbSumme[f * 3 + 1] += g; farbSumme[f * 3 + 2] += b; farbZahl[f] += 1
        }
    }
    let n = Float(w * h), mittel = summe / n
    var streuung: Float = 0
    for l in hell { streuung += (l - mittel) * (l - mittel) }
    streuung /= n
    var ls: Float = 0, lq: Float = 0
    for y in 1..<(h - 1) { for x in 1..<(w - 1) {
        let i = y * w + x, d = 4 * hell[i] - hell[i - 1] - hell[i + 1] - hell[i - w] - hell[i + w]
        ls += d; lq += d * d
    } }
    let m = Float((w - 2) * (h - 2)), kanten = max(0, lq / m - (ls / m) * (ls / m))
    func byte(_ f: Float) -> UInt8 { UInt8(min(255, max(0, f.rounded()))) }
    return Merkmal(grau: Data((0..<576).map { byte(grauSumme[$0] / max(1, grauZahl[$0])) }), farbe: Data((0..<48).map { byte(farbSumme[$0] / max(1, farbZahl[$0 / 3])) }),
                   kontrast: streuung, schaerfe: kanten / (streuung + 20), bytes: bytes, stand: stand)
}

func merkmal(_ bild: CGImage, bytes: Int64, stand: Double) -> Merkmal? {
    guard bild.width > 0, bild.height > 0 else { return nil }
    let f = min(1, 256 / Double(max(bild.width, bild.height))), w = max(24, Int(Double(bild.width) * f)), h = max(24, Int(Double(bild.height) * f))
    var p = [UInt8](repeating: 0, count: w * h * 4)
    let ok = p.withUnsafeMutableBytes { z -> Bool in
        guard let c = CGContext(data: z.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.interpolationQuality = .medium
        c.draw(bild, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    return ok ? merkmal(rgba: p, breite: w, hoehe: h, bytes: bytes, stand: stand) : nil
}

enum Strenge: Int, CaseIterable, Identifiable {
    case streng = 18, normal = 28, locker = 38
    var id: Int { rawValue }
    var name: String { switch self { case .streng: "Streng"; case .normal: "Normal"; case .locker: "Locker" } }
}

/// Ein Foto mit fertig gerechnetem Vergleichsmuster aus 112 Ja/Nein-Werten.
struct Vergleichsbild {
    let foto: Foto
    let grau: [UInt8], farbe: [UInt8]
    let a: UInt64, b: UInt64

    init?(_ f: Foto, _ m: Merkmal) {
        guard m.grau.count == 576, m.farbe.count == 48, !m.flach else { return nil }
        foto = f; grau = [UInt8](m.grau); farbe = [UInt8](m.farbe)
        var g = [Int](repeating: 0, count: 64)
        for y in 0..<24 { for x in 0..<24 { g[y / 3 * 8 + x / 3] += Int(grau[y * 24 + x]) } }
        var a: UInt64 = 0, b: UInt64 = 0
        for y in 0..<8 { for x in 0..<7 { a = a << 1 | (g[y * 8 + x] > g[y * 8 + x + 1] + 27 ? 1 : 0) } }
        for y in 0..<7 { for x in 0..<8 { b = b << 1 | (g[y * 8 + x] > g[y * 8 + 8 + x] + 27 ? 1 : 0) } }
        self.a = a; self.b = b
    }
    func abstand(_ o: Vergleichsbild) -> Int { (a ^ o.a).nonzeroBitCount + (b ^ o.b).nonzeroBitCount }
    func farbAbstand(_ o: Vergleichsbild) -> Double { Double(zip(farbe, o.farbe).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / 48 }
    func gleich(_ o: Vergleichsbild) -> Bool {
        guard foto.video == o.foto.video, abs(foto.dauer - o.foto.dauer) < 0.2, abstand(o) <= 4 else { return false }
        if foto.breite > 0, foto.hoehe > 0, o.foto.breite > 0, o.foto.hoehe > 0 {
            let p = Double(foto.breite) / Double(foto.hoehe), q = Double(o.foto.breite) / Double(o.foto.hoehe)
            if abs(p - q) / max(p, q) > 0.02 { return false }
        }
        guard farbAbstand(o) <= 1.5 else { return false }
        var summe = 0
        for i in 0..<576 { let d = abs(Int(grau[i]) - Int(o.grau[i])); if d > 12 { return false }; summe += d }
        return Double(summe) / 576 <= 1.2
    }
    func aehnlich(_ o: Vergleichsbild, _ s: Strenge) -> Bool { abstand(o) <= s.rawValue && farbAbstand(o) <= Double(s.rawValue) }
}

/// Fasst Paare zu Gruppen zusammen.
private struct Verbund {
    var oben: [Int]
    init(_ n: Int) { oben = Array(0..<n) }
    mutating func wurzel(_ i: Int) -> Int { var i = i; while oben[i] != i { oben[i] = oben[oben[i]]; i = oben[i] }; return i }
    mutating func verbinde(_ i: Int, _ j: Int) { let a = wurzel(i), b = wurzel(j); if a != b { oben[max(a, b)] = min(a, b) } }
    mutating func gruppen() -> [[Int]] {
        var g: [Int: [Int]] = [:]
        for i in oben.indices { g[wurzel(i), default: []].append(i) }
        return g.values.filter { $0.count > 1 }.sorted { $0[0] < $1[0] }
    }
}

/// Gleiche Bilder in der ganzen Mediathek, auch verkleinerte oder neu gespeicherte Kopien.
func duplikate(_ v: [Vergleichsbild]) -> [[String]] {
    var u = Verbund(v.count)
    // Bei höchstens 4 abweichenden Stellen ist von 7 Teilstücken immer mindestens eins gleich.
    for teil in 0..<7 {
        if Task.isCancelled { return [] }
        var eimer: [UInt64: [Int]] = [:]
        for i in v.indices { let s = teil < 3 ? v[i].a >> UInt64(teil * 16) : teil < 6 ? v[i].b >> UInt64((teil - 3) * 16) : (v[i].a >> 48) << 8 | v[i].b >> 48; eimer[s & 0xffff, default: []].append(i) }
        for (_, e) in eimer where e.count > 1 {
            // In übervollen Eimern liegen gleiche Bilder nach dem Sortieren nebeneinander.
            let voll = e.count > 300, l = voll ? e.sorted { (v[$0].a, v[$0].b, v[$0].grau.lexikalisch) < (v[$1].a, v[$1].b, v[$1].grau.lexikalisch) } : e
            for i in l.indices { for j in (i + 1)..<max(i + 1, min(l.count, voll ? i + 40 : l.count)) where v[l[i]].gleich(v[l[j]]) { u.verbinde(l[i], l[j]) } }
        }
    }
    return u.gruppen().map { $0.map { v[$0].foto.id } }
}
private extension Array where Element == UInt8 { var lexikalisch: Int { reduce(0) { $0 + Int($1) } } }

/// Ähnliche Fotos, die kurz nacheinander entstanden sind.
func aehnliche(_ v: [Vergleichsbild], _ s: Strenge, fenster: TimeInterval = 600) -> [[String]] {
    let l = v.filter { !$0.foto.video && !$0.foto.screenshot && $0.foto.datum != nil }.sorted { ($0.foto.datum ?? .distantPast) > ($1.foto.datum ?? .distantPast) }
    var u = Verbund(l.count)
    for i in l.indices {
        if i % 1000 == 0, Task.isCancelled { return [] }
        for j in (i + 1)..<max(i + 1, min(l.count, i + 9)) {
            guard let a = l[i].foto.datum, let b = l[j].foto.datum, a.timeIntervalSince(b) <= fenster else { break }
            if l[i].aehnlich(l[j], s) { u.verbinde(i, j) }
        }
    }
    return u.gruppen().map { $0.map { l[$0].foto.id } }
}

/// Welches Foto einer Gruppe soll bleiben? Favorit, dann Auflösung, dann Schärfe, dann Dateigröße.
func bestes(_ fotos: [Foto], _ m: [String: Merkmal]) -> String? {
    fotos.max { a, b in
        if a.favorit != b.favorit { return b.favorit }
        let pa = a.breite * a.hoehe, pb = b.breite * b.hoehe
        if pa != pb { return pa < pb }
        let sa = m[a.id]?.schaerfe ?? 0, sb = m[b.id]?.schaerfe ?? 0
        if abs(sa - sb) > 0.1 * max(sa, sb) { return sa < sb }
        let ba = m[a.id]?.bytes ?? 0, bb = m[b.id]?.bytes ?? 0
        return ba != bb ? ba < bb : a.id > b.id
    }?.id
}
