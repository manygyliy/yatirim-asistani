// Cebim: kabloyla bağlı iPhone'a ImageCaptureCore ile erişim. Powered by Feridun Akgüngör
import Cocoa
import ImageCaptureCore
import ImageIO

final class GercekTelefon: NSObject, TelefonKaynagi, ICDeviceBrowserDelegate, ICCameraDeviceDelegate {
    weak var delegate: TelefonKaynagiDelegate?
    private(set) var durum: TelefonDurumu = .araniyor
    private(set) var ogeler: [Oge] = []
    private let tarayici = ICDeviceBrowser()
    private var kamera: ICCameraDevice?
    private var katalogTamam = false
    private var harita: [ObjectIdentifier: Oge] = [:]
    private var yenilemeBekliyor = false
    private var zamanlayici: Timer?

    var iCloudAcik: Bool? { kamera.map { $0.iCloudPhotosEnabled } }

    func basla() {
        tarayici.delegate = self
        let maske = ICDeviceTypeMask.camera.rawValue | ICDeviceLocationTypeMask.local.rawValue
        if let m = ICDeviceTypeMask(rawValue: maske) as ICDeviceTypeMask? { tarayici.browsedDeviceTypeMask = m }
        tarayici.start()
        durumGuncelle()
        zamanlayici = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, self.kamera != nil, !self.katalogTamam else { return }
            self.durumGuncelle()
        }
    }

    private func adi(_ k: ICCameraDevice) -> String { k.name ?? "iPhone" }

    private func durumGuncelle() {
        let yeni: TelefonDurumu
        if let k = kamera {
            if k.isAccessRestrictedAppleDevice { yeni = .kilitli(adi(k)) }
            else if !katalogTamam { yeni = .okunuyor(adi(k), k.contentCatalogPercentCompleted) }
            else { yeni = .hazir(adi(k)) }
        } else { yeni = .araniyor }
        if yeni != durum { durum = yeni; delegate?.durumDegisti(yeni) }
    }

    private func birak() {
        kamera?.delegate = nil
        kamera = nil; katalogTamam = false
        harita = [:]; ogeler = []
        delegate?.ogelerDegisti()
        durumGuncelle()
    }

    private func ana(_ blok: @escaping () -> Void) {
        if Thread.isMainThread { blok() } else { DispatchQueue.main.async(execute: blok) }
    }

    // MARK: Liste

    private func yenilemeIste() {
        guard !yenilemeBekliyor else { return }
        yenilemeBekliyor = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.yenilemeBekliyor = false
            self?.listeyiYenile()
        }
    }

    private func listeyiYenile() {
        guard let k = kamera else { return }
        var yeni: [Oge] = []
        var yeniHarita: [ObjectIdentifier: Oge] = [:]
        for case let f as ICCameraFile in (k.mediaFiles ?? []) {
            let anahtar = ObjectIdentifier(f)
            if let o = harita[anahtar] { yeni.append(o); yeniHarita[anahtar] = o; continue }
            let ad = f.name ?? "Adsız"
            guard let tur = Oge.tur(adi: ad, uti: f.uti) else { continue }
            let o = Oge(ad: ad, tarih: f.creationDate ?? f.exifCreationDate ?? f.fileCreationDate,
                        boyut: Int64(f.fileSize), genislik: f.width, yukseklik: f.height,
                        tur: tur, sure: f.duration, kaynak: f)
            yeni.append(o); yeniHarita[anahtar] = o
        }
        yeni.sort { ($0.tarih ?? .distantPast) > ($1.tarih ?? .distantPast) }
        harita = yeniHarita
        ogeler = yeni
        delegate?.ogelerDegisti()
    }

    // MARK: İstekler

    func kucukResimIste(_ oge: Oge, _ bitti: @escaping (NSImage?) -> Void) {
        guard let f = oge.kaynak as? ICCameraFile else { return bitti(nil) }
        f.requestThumbnailData(options: nil) { [weak self] veri, _ in
            let resim = veri.flatMap { NSImage(data: $0) }
            self?.ana { bitti(resim) }
        }
    }

    /// ImageCaptureCore'a istenen boyutu söyle (ICImageSourceThumbnailMaxPixelSize). Sabiti çalışırken bul: Swift adı SDK'ya göre değişiyor.
    private static let boyutSecenegi: ICCameraItemThumbnailOption = {
        if let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "ICImageSourceThumbnailMaxPixelSize") {
            let s = p.assumingMemoryBound(to: NSString?.self).pointee
            if let s = s { return ICCameraItemThumbnailOption(rawValue: s as String) }
        }
        return ICCameraItemThumbnailOption(rawValue: kCGImageSourceThumbnailMaxPixelSize as String)
    }()

    func onizlemeIste(_ oge: Oge, piksel: Int, _ bitti: @escaping (NSImage?) -> Void) {
        guard let f = oge.kaynak as? ICCameraFile else { return bitti(nil) }
        f.requestThumbnailData(options: [GercekTelefon.boyutSecenegi: NSNumber(value: piksel)]) { [weak self] veri, _ in
            let resim = veri.flatMap { NSImage(data: $0) }
            self?.ana { bitti(resim) }
        }
    }

    func metadataIste(_ oge: Oge, _ bitti: @escaping ([AnyHashable: Any]?) -> Void) {
        guard let f = oge.kaynak as? ICCameraFile else { return bitti(nil) }
        f.requestMetadataDictionary(options: nil) { [weak self] md, _ in
            self?.ana { bitti(md) }
        }
    }

    func indir(_ oge: Oge, klasor: URL, _ bitti: @escaping (URL?, String?) -> Void) {
        guard let f = oge.kaynak as? ICCameraFile else { return bitti(nil, "dosya bulunamadı") }
        let secenek: [ICDownloadOption: Any] = [.downloadsDirectoryURL: klasor, .overwrite: true]
        _ = f.requestDownload(options: secenek) { [weak self] ad, hata in
            self?.ana {
                // Dönen ad ne olursa olsun, klasöre inen dosyayı bul
                var url: URL?
                if let ad = ad {
                    let aday = ad.hasPrefix("/") ? URL(fileURLWithPath: ad) : klasor.appendingPathComponent(ad)
                    if FileManager.default.fileExists(atPath: aday.path) { url = aday }
                }
                if url == nil {
                    url = (try? FileManager.default.contentsOfDirectory(at: klasor, includingPropertiesForKeys: nil, options: .skipsHiddenFiles))?.first
                }
                if let u = url, hata == nil { bitti(u, nil) }
                else { bitti(nil, hata?.localizedDescription ?? "telefondan alınamadı") }
            }
        }
    }

    func sil(_ secilen: [Oge], _ bitti: @escaping ([Oge], String?) -> Void) {
        guard let k = kamera else { return bitti([], "Telefon bağlı değil.") }
        let dosyalar = secilen.compactMap { $0.kaynak as? ICCameraItem }
        _ = k.requestDeleteFiles(dosyalar, deleteFailed: { _ in }, completion: { [weak self] sonuc, hata in
            self?.ana {
                guard let self = self else { return }
                let silinenler = Set((sonuc[.successful] ?? []).map { ObjectIdentifier($0) })
                let silinen = secilen.filter { silinenler.contains(ObjectIdentifier($0.kaynak)) }
                let idler = Set(silinen.map { ObjectIdentifier($0) })
                self.ogeler.removeAll { idler.contains(ObjectIdentifier($0)) }
                self.delegate?.ogelerDegisti()
                var metin: String?
                if silinen.count < secilen.count {
                    metin = hata?.localizedDescription ?? "Telefon bazı öğelerin silinmesine izin vermedi."
                }
                bitti(silinen, metin)
            }
        })
    }

    // MARK: ICDeviceBrowserDelegate

    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        ana {
            guard self.kamera == nil, let k = device as? ICCameraDevice else { return }
            self.kamera = k
            k.delegate = self
            self.durumGuncelle()
            k.requestOpenSession()
        }
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        ana { if device === self.kamera { self.birak() } }
    }

    // MARK: ICDeviceDelegate

    func didRemove(_ device: ICDevice) { ana { if device === self.kamera { self.birak() } } }
    func device(_ device: ICDevice, didOpenSessionWithError error: Error?) { ana { self.durumGuncelle() } }
    func device(_ device: ICDevice, didCloseSessionWithError error: Error?) { ana { self.durumGuncelle() } }

    // MARK: ICCameraDeviceDelegate

    func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {
        ana { self.katalogTamam = true; self.listeyiYenile(); self.durumGuncelle() }
    }
    func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) { ana { self.yenilemeIste() } }
    func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) { ana { self.yenilemeIste() } }
    func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) { ana { self.yenilemeIste() } }
    func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?, for item: ICCameraItem, error: Error?) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?, for item: ICCameraItem, error: Error?) {}
    func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {}
    func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) {
        ana {
            if let k = self.kamera, !k.hasOpenSession { k.requestOpenSession() }
            self.durumGuncelle()
        }
    }
    func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) { ana { self.durumGuncelle() } }
}
