// Zugriff auf die Fotos-Mediathek. Für Tests gibt es eine erfundene Mediathek.
import AVFoundation
import AppKit
import Photos

enum Zugriff { case unklar, ja, teilweise, nein }

protocol Mediathek: AnyObject {
    var beiAenderung: (() -> Void)? { get set }
    func zugriff() async -> Zugriff
    /// Neueste zuerst.
    func laden() async -> [Foto]
    func bild(_ id: String, seite: CGFloat) async -> NSImage?
    func film(_ id: String) async -> AVPlayerItem?
    /// Fingerabdruck fürs Vergleichen. Lädt nichts aus dem Internet.
    func merkmal(_ f: Foto) async -> Merkmal?
    /// Was ist zu sehen? Lädt nichts aus dem Internet. nil, wenn es kein Bild auf dem Mac gibt.
    func motive(_ f: Foto) async -> Motive?
    /// Setzt oder entfernt das Herz in Fotos.
    func favorit(_ id: String, _ an: Bool) async throws
    /// Liefert die Kennungen, die danach wirklich nicht mehr da sind. Leer, wenn abgelehnt wurde.
    func loeschen(_ ids: [String]) async throws -> Set<String>
}

final class AppleFotos: NSObject, Mediathek, PHPhotoLibraryChangeObserver {
    var beiAenderung: (() -> Void)?
    private var angemeldet = false
    private let bilder = PHCachingImageManager()

    func zugriff() async -> Zugriff {
        switch await PHPhotoLibrary.requestAuthorization(for: .readWrite) {
        case .authorized: anmelden(); return .ja
        case .limited: anmelden(); return .teilweise
        case .notDetermined: return .unklar
        default: return .nein
        }
    }
    private func anmelden() {
        guard !angemeldet else { return }
        angemeldet = true
        PHPhotoLibrary.shared().register(self)
    }
    func photoLibraryDidChange(_ changeInstance: PHChange) { DispatchQueue.main.async { self.beiAenderung?() } }

    func laden() async -> [Foto] {
        await Task.detached(priority: .userInitiated) {
            let o = PHFetchOptions()
            o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            var liste: [Foto] = [], selfies = Set<String>()
            PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumSelfPortraits, options: nil).enumerateObjects { k, _, _ in
                PHAsset.fetchAssets(in: k, options: nil).enumerateObjects { a, _, _ in selfies.insert(a.localIdentifier) }
            }
            PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in
                guard a.mediaType == .image || a.mediaType == .video, a.canPerform(.delete) else { return }
                var arten = Motive()
                if selfies.contains(a.localIdentifier) { arten.insert(Motive(.selfies)) }
                if a.mediaSubtypes.contains(.photoPanorama) { arten.insert(Motive(.panoramen)) }
                if a.burstIdentifier != nil { arten.insert(Motive(.serien)) }
                if a.mediaType == .video, a.mediaSubtypes.rawValue & 1 << 19 != 0 { arten.insert(Motive(.aufnahmen)) } // Bildschirmaufnahme, von Apple nicht benannt.
                liste.append(Foto(id: a.localIdentifier, datum: a.creationDate, video: a.mediaType == .video, dauer: a.mediaType == .video ? a.duration : 0, screenshot: a.mediaSubtypes.contains(.photoScreenshot),
                                  favorit: a.isFavorite, breite: a.pixelWidth, hoehe: a.pixelHeight, geaendert: a.modificationDate?.timeIntervalSince1970 ?? 0, arten: arten))
            }
            return liste
        }.value
    }
    private func asset(_ id: String) -> PHAsset? { PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject }

    func bild(_ id: String, seite: CGFloat) async -> NSImage? {
        guard let a = asset(id) else { return nil }
        return await holen(a, seite, .highQualityFormat, netz: true) // Originale können in iCloud liegen.
    }
    private func holen(_ a: PHAsset, _ seite: CGFloat, _ art: PHImageRequestOptionsDeliveryMode, netz: Bool) async -> NSImage? {
        let o = PHImageRequestOptions()
        o.deliveryMode = art
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = netz
        let einmal = Einmal()
        return await withCheckedContinuation { c in
            bilder.requestImage(for: a, targetSize: CGSize(width: seite, height: seite), contentMode: .aspectFit, options: o) { b, _ in
                if einmal.erstes() { c.resume(returning: b) }
            }
        }
    }
    private func lokal(_ a: PHAsset, _ seite: CGFloat) async -> NSImage? {
        if let b = await holen(a, seite, .highQualityFormat, netz: false) { return b }
        return await holen(a, seite, .fastFormat, netz: false)
    }
    func motive(_ f: Foto) async -> Motive? {
        guard let a = asset(f.id), let b = await lokal(a, 640) else { return nil }
        return await Task.detached(priority: .utility) {
            guard let c = b.cgImage(forProposedRect: nil, context: nil, hints: nil), var m = erkenne(c) else { return nil }
            // Ältere Bildschirmaufnahmen erkennt man nur am Dateinamen.
            if f.video, PHAssetResource.assetResources(for: a).contains(where: { r in ["RPReplay", "ScreenRecording", "Screen Recording", "Bildschirmaufnahme"].contains { r.originalFilename.hasPrefix($0) } }) { m.insert(Motive(.aufnahmen)) }
            return m
        }.value
    }
    func merkmal(_ f: Foto) async -> Merkmal? {
        guard let a = asset(f.id) else { return nil }
        guard let b = await lokal(a, 256) else { return nil }
        return await Task.detached(priority: .utility) {
            guard let c = b.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            return bildMerkmal(c, bytes: Self.bytes(a), stand: f.geaendert)
        }.value
    }
    /// Apple gibt die Dateigröße nur inoffiziell heraus. Fehlt sie, gilt sie als unbekannt.
    private static func bytes(_ a: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: a).reduce(0) { s, r in
            guard r.responds(to: NSSelectorFromString("fileSize")), let n = r.value(forKey: "fileSize") as? NSNumber else { return s }
            return s + max(0, n.int64Value)
        }
    }
    func film(_ id: String) async -> AVPlayerItem? {
        guard let a = asset(id) else { return nil }
        let o = PHVideoRequestOptions(), einmal = Einmal()
        o.isNetworkAccessAllowed = true
        return await withCheckedContinuation { c in
            bilder.requestPlayerItem(forVideo: a, options: o) { i, _ in if einmal.erstes() { c.resume(returning: i) } }
        }
    }
    func favorit(_ id: String, _ an: Bool) async throws {
        guard let a = asset(id) else { return }
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest(for: a).isFavorite = an }
    }
    func loeschen(_ ids: [String]) async throws -> Set<String> {
        let ziel = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        if ziel.count > 0 {
            do { try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(ziel) } } catch let f as PHPhotosError where f.code == .userCancelled { return [] }
        }
        // Nicht auf die Erfolgsmeldung verlassen, sondern nachsehen.
        var da = Set<String>()
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { a, _, _ in da.insert(a.localIdentifier) }
        return Set(ids).subtracting(da)
    }
}

/// Innerhalb der Klassen verdeckt deren Methode die freie Funktion gleichen Namens.
private func bildMerkmal(_ b: CGImage, bytes: Int64, stand: Double) -> Merkmal? { merkmal(b, bytes: bytes, stand: stand) }

/// Eine Antwort darf nur einmal weitergegeben werden, sonst stürzt Swift ab.
private final class Einmal: @unchecked Sendable {
    private let schloss = NSLock()
    private var frei = true
    func erstes() -> Bool { schloss.lock(); defer { schloss.unlock() }; defer { frei = false }; return frei }
}

/// Erfundene Bilder. Damit lässt sich die App ausprobieren und testen, ohne echte Fotos zu berühren.
final class ProbeFotos: Mediathek {
    struct Bauplan { var motiv: Int; var versatz = 0.0; var weich = false; var text = false }
    var beiAenderung: (() -> Void)?
    var fotos: [Foto] = []
    var ablehnen = false
    private var plan: [String: Bauplan] = [:]

    /// Je Runde: 6 einzelne, 3 ähnliche, 2 gleiche (eins kleiner), 2 Screenshots, 1 Video, 1 unscharfes, 1 Favorit mit Kopie.
    init(runden: Int) {
        var zeit = 1_764_000_000.0
        func neu(_ b: Bauplan, abstand: Double = 90_000, video: Bool = false, screenshot: Bool = false, favorit: Bool = false, breite: Int = 4000) {
            zeit -= abstand
            let id = "probe-\(fotos.count)"
            plan[id] = b
            fotos.append(Foto(id: id, datum: Date(timeIntervalSince1970: zeit), video: video, dauer: video ? 75 : 0, screenshot: screenshot, favorit: favorit, breite: breite, hoehe: breite * 3 / 4))
        }
        for r in 0..<runden {
            let m = r * 100
            for i in 0..<6 { neu(Bauplan(motiv: m + i)) }
            for i in 0..<3 { neu(Bauplan(motiv: m + 10, versatz: Double(i) * 0.012), abstand: i == 0 ? 90_000 : 4) }
            neu(Bauplan(motiv: m + 20)); neu(Bauplan(motiv: m + 20), breite: 2000)
            for i in 0..<2 { neu(Bauplan(motiv: m + 30 + i, text: true), screenshot: true) }
            neu(Bauplan(motiv: m + 40), video: true)
            neu(Bauplan(motiv: m + 50, weich: true))
            neu(Bauplan(motiv: m + 60), breite: 4000); neu(Bauplan(motiv: m + 60), favorit: true, breite: 2000)
        }
        for i in fotos.indices { fotos[i].arten = [6: Motive(.selfies), 7: Motive(.serien), 13: Motive(.aufnahmen), 15: Motive(.panoramen)][i % 17] ?? Motive() }
    }
    /// Welche Motive Bild Nummer n einer Runde haben soll. Erkannt wird hier nichts, das prüft ein eigener Test mit echten Fotos.
    static let vorgabe: [Int: Motive] = [0: Motive(.gebaeude), 1: Motive(.landschaft, .gebaeude), 2: Motive(.tiere), 3: Motive(.essen), 4: Motive(.pflanzen), 5: Motive(.fahrzeuge), 6: Motive(.person), 7: Motive(.person), 8: Motive(.person), 9: Motive(.gruppe), 10: Motive(.gruppe), 14: Motive(.dokumente), 15: Motive(.landschaft)]
    static func anzahl(_ m: Motiv) -> Int { m.bekannt ? 1 : vorgabe.values.filter { $0.hat(m) }.count }
    private func nummer(_ id: String) -> Int { (Int(id.split(separator: "-").last ?? "") ?? 0) % 17 }
    func motive(_ f: Foto) async -> Motive? { Self.vorgabe[nummer(f.id)] ?? Motive() }
    func zugriff() async -> Zugriff { .ja }
    func laden() async -> [Foto] { fotos }
    /// Ein echter kleiner Film: 8 Sekunden, das Bild wandert.
    func film(_ id: String) async -> AVPlayerItem? {
        let datei = FileManager.default.temporaryDirectory.appendingPathComponent("\(id)-\(UUID().uuidString).mov"), w = 640, h = 480
        guard let bild = zeichne(id, w), let s = try? AVAssetWriter(outputURL: datei, fileType: .mov) else { return nil }
        let ein = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        let puffer = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: ein, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        s.add(ein)
        guard s.startWriting() else { return nil }
        s.startSession(atSourceTime: .zero)
        for i in 0..<80 {
            while !ein.isReadyForMoreMediaData && s.status == .writing { try? await Task.sleep(nanoseconds: 5_000_000) }
            var b: CVPixelBuffer?
            guard s.status == .writing, let vorrat = puffer.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, vorrat, &b) == kCVReturnSuccess, let b else { return nil }
            CVPixelBufferLockBaseAddress(b, [])
            let c = CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)
            for x in [0, w] { c?.draw(bild, in: CGRect(x: x - i * w / 80, y: 0, width: w, height: h)) }
            CVPixelBufferUnlockBaseAddress(b, [])
            guard puffer.append(b, withPresentationTime: CMTime(value: Int64(i), timescale: 10)) else { return nil }
        }
        ein.markAsFinished()
        await s.finishWriting()
        return s.status == .completed ? AVPlayerItem(url: datei) : nil
    }
    func bild(_ id: String, seite: CGFloat) async -> NSImage? { zeichne(id, Int(min(1200, seite))).map { NSImage(cgImage: $0, size: .zero) } }
    func merkmal(_ f: Foto) async -> Merkmal? { zeichne(f.id, 256).flatMap { bildMerkmal($0, bytes: Int64(f.breite) * 900 * (f.video ? 20 : 1), stand: f.geaendert) } }
    func favorit(_ id: String, _ an: Bool) async throws {
        if ablehnen { throw CocoaError(.fileWriteNoPermission) }
        if let i = fotos.firstIndex(where: { $0.id == id }) { fotos[i].favorit = an }
    }
    func loeschen(_ ids: [String]) async throws -> Set<String> {
        if ablehnen { return [] }
        fotos.removeAll { ids.contains($0.id) }
        return Set(ids)
    }
    func zeichne(_ id: String, _ w: Int) -> CGImage? {
        guard let b = plan[id] else { return nil }
        let h = w * 3 / 4, W = Double(w), H = Double(h)
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var zufall = UInt64(b.motiv + 1) &* 0x9E37_79B9_7F4A_7C15
        func z() -> Double { zufall ^= zufall << 13; zufall ^= zufall >> 7; zufall ^= zufall << 17; return Double(zufall % 10_000) / 10_000 }
        func farbe(_ a: Double = 1) -> CGColor { CGColor(red: z(), green: z(), blue: z(), alpha: a) }
        if b.weich {
            let v = CGGradient(colorsSpace: nil, colors: [farbe(), CGColor(gray: 0.95, alpha: 1), CGColor(gray: 0.05, alpha: 1)] as CFArray, locations: nil)
            if let v { c.drawLinearGradient(v, start: .zero, end: CGPoint(x: W, y: H), options: []) }
            return c.makeImage()
        }
        c.setFillColor(b.text ? CGColor(gray: 1, alpha: 1) : farbe()); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for _ in 0..<(b.text ? 14 : 26) {
            c.setFillColor(b.text ? CGColor(gray: z() * 0.5, alpha: 1) : farbe())
            let r = CGRect(x: (z() * 1.1 - 0.1 + b.versatz) * W, y: (z() * 1.1 - 0.1) * H, width: (0.08 + z() * (b.text ? 0.6 : 0.25)) * W, height: (b.text ? 0.03 : 0.08 + z() * 0.25) * H)
            if b.text || z() > 0.5 { c.fill(r) } else { c.fillEllipse(in: r) }
        }
        return c.makeImage()
    }
}
