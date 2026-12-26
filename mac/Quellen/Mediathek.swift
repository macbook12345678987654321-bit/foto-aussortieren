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
            var liste: [Foto] = []
            PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in
                guard a.mediaType == .image || a.mediaType == .video, a.canPerform(.delete) else { return }
                liste.append(Foto(id: a.localIdentifier, datum: a.creationDate, video: a.mediaType == .video, dauer: a.duration))
            }
            return liste
        }.value
    }
    private func asset(_ id: String) -> PHAsset? { PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject }

    func bild(_ id: String, seite: CGFloat) async -> NSImage? {
        guard let a = asset(id) else { return nil }
        let o = PHImageRequestOptions()
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = true // Originale können in iCloud liegen.
        return await withCheckedContinuation { c in
            var offen = true
            bilder.requestImage(for: a, targetSize: CGSize(width: seite, height: seite), contentMode: .aspectFit, options: o) { b, _ in
                if offen { offen = false; c.resume(returning: b) }
            }
        }
    }
    func film(_ id: String) async -> AVPlayerItem? {
        guard let a = asset(id) else { return nil }
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = true
        return await withCheckedContinuation { c in
            bilder.requestPlayerItem(forVideo: a, options: o) { i, _ in c.resume(returning: i) }
        }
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

/// Erfundene Bilder. Damit lässt sich die App ausprobieren und testen, ohne echte Fotos zu berühren.
final class ProbeFotos: Mediathek {
    var beiAenderung: (() -> Void)?
    var fotos: [Foto]
    var ablehnen = false
    init(_ n: Int) { fotos = (0..<n).map { Foto(id: "probe-\($0)", datum: Date(timeIntervalSince1970: 1_764_000_000 - Double($0) * 500_000), video: false) } }
    func zugriff() async -> Zugriff { .ja }
    func laden() async -> [Foto] { fotos }
    func film(_ id: String) async -> AVPlayerItem? { nil }
    func bild(_ id: String, seite: CGFloat) async -> NSImage? {
        let n = Int(id.dropFirst(6)) ?? 0, g = n % 2 == 0 ? NSSize(width: 900, height: 1200) : NSSize(width: 1200, height: 900)
        return NSImage(size: g, flipped: false) { r in
            NSColor(hue: CGFloat(n * 47 % 360) / 360, saturation: 0.55, brightness: 0.8, alpha: 1).setFill(); r.fill()
            ("Probe \(n + 1)" as NSString).draw(at: NSPoint(x: 80, y: r.midY), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 130), .foregroundColor: NSColor.white])
            return true
        }
    }
    func loeschen(_ ids: [String]) async throws -> Set<String> {
        if ablehnen { return [] }
        fotos.removeAll { ids.contains($0.id) }
        return Set(ids)
    }
}
