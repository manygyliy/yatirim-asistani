// Cebim: test için sahte telefon (bir klasördeki dosyaları telefon gibi gösterir). Powered by Feridun Akgüngör
import Cocoa
import AVFoundation
import ImageIO

final class DemoTelefon: TelefonKaynagi {
    weak var delegate: TelefonKaynagiDelegate?
    private(set) var durum: TelefonDurumu = .araniyor
    private(set) var ogeler: [Oge] = []
    let klasor: URL
    let sabitDurum: String?
    let ad = "Feridun'un iPhone'u"
    var iCloudAcik: Bool? { ProcessInfo.processInfo.environment["CEBIM_DEMO_ICLOUD"] == "1" }

    init(klasor: URL) {
        self.klasor = klasor
        sabitDurum = ProcessInfo.processInfo.environment["CEBIM_DEMO_DURUM"]
    }

    private func ayarla(_ d: TelefonDurumu) { durum = d; delegate?.durumDegisti(d) }

    func basla() {
        switch sabitDurum {
        case "araniyor": ayarla(.araniyor); return
        case "kilitli": ayarla(.kilitli(ad)); return
        case "okunuyor": ayarla(.okunuyor(ad, 42)); return
        default: break
        }
        ayarla(.araniyor)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.ayarla(.kilitli(self.ad)) }
        for (i, p) in [0, 35, 70, 100].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + Double(i) * 0.3) { self.ayarla(.okunuyor(self.ad, p)) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            self.yukle()
            self.ayarla(.hazir(self.ad))
        }
    }

    private func yukle() {
        let fm = FileManager.default
        let dosyalar = (try? fm.contentsOfDirectory(at: klasor, includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey], options: .skipsHiddenFiles)) ?? []
        var liste: [Oge] = []
        for u in dosyalar {
            guard let tur = Oge.tur(adi: u.lastPathComponent, uti: nil) else { continue }
            let deg = try? u.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey])
            var w = 0, h = 0, sure = 0.0
            // Kopyalanınca oluşturma tarihi bozulabilir: ikisinden eskisi
            var tarih = [deg?.creationDate, deg?.contentModificationDate].compactMap { $0 }.min()
            if tur == .foto, let src = CGImageSourceCreateWithURL(u as CFURL, nil),
               let p = CGImageSourceCopyPropertiesAtIndex(src, CGImageSourceGetPrimaryImageIndex(src), nil) as? [CFString: Any] {
                w = (p[kCGImagePropertyPixelWidth] as? Int) ?? 0
                h = (p[kCGImagePropertyPixelHeight] as? Int) ?? 0
                if let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any],
                   let s = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
                    let f = DateFormatter(); f.dateFormat = "yyyy:MM:dd HH:mm:ss"; f.locale = Locale(identifier: "en_US_POSIX")
                    tarih = f.date(from: s) ?? tarih
                }
            } else if tur == .video {
                let a = AVURLAsset(url: u)
                sure = CMTimeGetSeconds(a.duration)
                if let t = a.tracks(withMediaType: .video).first {
                    let s = t.naturalSize.applying(t.preferredTransform)
                    w = Int(abs(s.width)); h = Int(abs(s.height))
                }
            }
            liste.append(Oge(ad: u.lastPathComponent, tarih: tarih, boyut: Int64(deg?.fileSize ?? 0),
                             genislik: w, yukseklik: h, tur: tur, sure: sure, kaynak: u as NSURL))
        }
        liste.sort { ($0.tarih ?? .distantPast) > ($1.tarih ?? .distantPast) }
        ogeler = liste
        delegate?.ogelerDegisti()
    }

    func kucukResimIste(_ oge: Oge, _ bitti: @escaping (NSImage?) -> Void) { resim(oge, 320, bekle: 0.05, bitti) }

    func onizlemeIste(_ oge: Oge, piksel: Int, _ bitti: @escaping (NSImage?) -> Void) {
        // Telefondan büyük önizleme daha yavaş gelir
        resim(oge, piksel, bekle: 0.15, bitti)
    }

    private func resim(_ oge: Oge, _ piksel: Int, bekle: Double, _ bitti: @escaping (NSImage?) -> Void) {
        let u = oge.kaynak as! URL
        let tur = oge.tur
        DispatchQueue.global().async {
            var cg: CGImage?
            if tur == .video {
                let g = AVAssetImageGenerator(asset: AVURLAsset(url: u))
                g.appliesPreferredTrackTransform = true
                g.maximumSize = CGSize(width: piksel, height: piksel)
                cg = try? g.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil)
            } else if let src = CGImageSourceCreateWithURL(u as CFURL, nil) {
                let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                          kCGImageSourceCreateThumbnailWithTransform: true,
                                          kCGImageSourceThumbnailMaxPixelSize: piksel]
                cg = CGImageSourceCreateThumbnailAtIndex(src, CGImageSourceGetPrimaryImageIndex(src), o as CFDictionary)
            }
            let resim = cg.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
            // Telefondaki gibi biraz gecikme
            Thread.sleep(forTimeInterval: bekle)
            DispatchQueue.main.async { bitti(resim) }
        }
    }

    func metadataIste(_ oge: Oge, _ bitti: @escaping ([AnyHashable: Any]?) -> Void) {
        let u = oge.kaynak as! URL
        DispatchQueue.global().async {
            var md: [AnyHashable: Any]?
            if let src = CGImageSourceCreateWithURL(u as CFURL, nil) {
                md = CGImageSourceCopyPropertiesAtIndex(src, CGImageSourceGetPrimaryImageIndex(src), nil) as? [AnyHashable: Any]
            }
            DispatchQueue.main.async { bitti(md) }
        }
    }

    func indir(_ oge: Oge, klasor hedef: URL, _ bitti: @escaping (URL?, String?) -> Void) {
        let u = oge.kaynak as! URL
        DispatchQueue.global().async {
            let h = hedef.appendingPathComponent(u.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: u, to: h)
                Thread.sleep(forTimeInterval: ProcessInfo.processInfo.environment["CEBIM_DEMO_YAVAS"] == "1" ? 0.8 : 0.15)
                DispatchQueue.main.async { bitti(h, nil) }
            } catch {
                DispatchQueue.main.async { bitti(nil, error.localizedDescription) }
            }
        }
    }

    func sil(_ secilen: [Oge], _ bitti: @escaping ([Oge], String?) -> Void) {
        var silinen: [Oge] = []
        // Testte telefonun silmeyi reddettiği dosyalar
        let silinemez = Set((ProcessInfo.processInfo.environment["CEBIM_DEMO_SILINEMEZ"] ?? "").split(separator: ",").map(String.init))
        for o in secilen where !silinemez.contains(o.ad) && (try? FileManager.default.removeItem(at: o.kaynak as! URL)) != nil { silinen.append(o) }
        let idler = Set(silinen.map { ObjectIdentifier($0) })
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.ogeler.removeAll { idler.contains(ObjectIdentifier($0)) }
            self.delegate?.ogelerDegisti()
            bitti(silinen, silinen.count < secilen.count ? "Bazı öğeler silinemedi." : nil)
        }
    }
}
