// Cebim: kabloyla bağlı iPhone'un adını, modelini, iOS sürümünü, depolamasını ve pilini okur.
// macOS'un kendi MobileDevice altyapısını (Finder'ın iPhone için kullandığı) çalışırken açar; ek kurulum gerekmez.
// Powered by Feridun Akgüngör
import Foundation

struct TelefonOzeti: Equatable {
    var ad: String?
    var model: String?          // "iPhone 15 Pro"
    var urunKodu: String?       // "iPhone16,1"
    var iosSurumu: String?      // "26.2"
    var toplamBayt: Int64?      // telefonun toplam alanı
    var bosBayt: Int64?         // kullanılabilir boş alan
    var pilYuzde: Int?
    var sarjOluyor: Bool?
    var pilSagligi: Int?        // tam kapasitenin yüzdesi
    var dongu: Int?
    var tasarimMah: Int?        // pilin yeniyken tuttuğu (mAh)
    var tamMah: Int?            // pilin bugün tam doluyken tuttuğu (mAh)
    var sicaklik: Double?       // pil sıcaklığı (°C)
    /// nil: parça bilgisi okunmadı
    var parcalar: [Parca]?

    /// Telefonun kutusundaki kapasite: 128, 256, 512 GB, 1 TB
    var etiketKapasite: Int64? {
        guard let t = toplamBayt, t > 0 else { return nil }
        let gb = Double(t) / 1e9
        for k in [16.0, 32, 64, 128, 256, 512, 1024, 2048] where gb <= k * 1.02 { return Int64(k) }
        return Int64(gb.rounded())
    }
}

protocol TelefonBilgisiKaynagi: AnyObject {
    var degisti: ((TelefonOzeti?) -> Void)? { get set }
    func basla()
    func yenile()
}

/// Test ve demo için sabit bilgi
final class DemoTelefonBilgisi: TelefonBilgisiKaynagi {
    var degisti: ((TelefonOzeti?) -> Void)?
    let ozet: TelefonOzeti?
    init(bos: Bool = false) {
        ozet = bos ? nil : TelefonOzeti(ad: "Feridun'un iPhone'u", model: "iPhone 15 Pro", urunKodu: "iPhone16,1", iosSurumu: "26.2",
                                        toplamBayt: 255_900_000_000, bosBayt: 69_000_000_000, pilYuzde: 82, sarjOluyor: true, pilSagligi: 89, dongu: 412,
                                        tasarimMah: 3274, tamMah: 2914, sicaklik: 31.4,
                                        parcalar: ParcaKontrolu.karsilastir(
                                            okunan: [.pil: "F5D3291AB12Q", .ekran: "DN0331502XKLM", .arkaKamera: "DN83310ZZ9A"],
                                            fabrika: [.pil: "F5D3291AB12Q", .ekran: "DN0331502XKLM", .arkaKamera: "DN8240A7731"]))
    }
    func basla() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.degisti?(self.ozet) } }
    func yenile() { degisti?(ozet) }
}

/// MobileDevice.framework (özel Apple altyapısı) ile gerçek okuma
final class GercekTelefonBilgisi: TelefonBilgisiKaynagi {
    var degisti: ((TelefonOzeti?) -> Void)?

    // C işlev türleri
    typealias Geri = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void
    typealias FAbone = @convention(c) (Geri, UInt32, UInt32, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> Int32
    typealias FCihaz = @convention(c) (UnsafeMutableRawPointer) -> Int32
    typealias FDeger = @convention(c) (UnsafeMutableRawPointer, CFString?, CFString?) -> Unmanaged<CFTypeRef>?
    typealias FTutKopya = @convention(c) (UnsafeMutableRawPointer) -> Unmanaged<CFString>?
    typealias FServis = @convention(c) (UnsafeMutableRawPointer, CFString, CFDictionary?, UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int32
    typealias FGonder = @convention(c) (UnsafeMutableRawPointer, CFDictionary, Int) -> Int32
    typealias FAl = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<Unmanaged<CFTypeRef>?>, UnsafeMutablePointer<Int>?) -> Int32
    typealias FBagla = @convention(c) (UnsafeMutableRawPointer) -> Void

    private struct Islevler {
        let abone: FAbone, baglan: FCihaz, kopar: FCihaz, eslesmisMi: FCihaz, eslesmeDogrula: FCihaz, esles: FCihaz
        let oturumAc: FCihaz, oturumKapat: FCihaz, deger: FDeger, arayuzTuru: FCihaz, tut: FBagla, birak: FBagla
        let servis: FServis?, gonder: FGonder?, al: FAl?, servisKapat: FBagla?
    }

    private static let yollar = [
        "/Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice",
        "/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice",
    ]
    private static var islevler: Islevler? = {
        guard let h = yollar.lazy.compactMap({ dlopen($0, RTLD_NOW) }).first else { return nil }
        func s<T>(_ ad: String, _ t: T.Type) -> T? { dlsym(h, ad).map { unsafeBitCast($0, to: t) } }
        guard let abone = s("AMDeviceNotificationSubscribe", FAbone.self), let baglan = s("AMDeviceConnect", FCihaz.self),
              let kopar = s("AMDeviceDisconnect", FCihaz.self), let em = s("AMDeviceIsPaired", FCihaz.self),
              let ed = s("AMDeviceValidatePairing", FCihaz.self), let es = s("AMDevicePair", FCihaz.self),
              let oa = s("AMDeviceStartSession", FCihaz.self), let ok = s("AMDeviceStopSession", FCihaz.self),
              let d = s("AMDeviceCopyValue", FDeger.self), let at = s("AMDeviceGetInterfaceType", FCihaz.self),
              let tut = s("AMDeviceRetain", FBagla.self), let birak = s("AMDeviceRelease", FBagla.self) else { return nil }
        return Islevler(abone: abone, baglan: baglan, kopar: kopar, eslesmisMi: em, eslesmeDogrula: ed, esles: es,
                        oturumAc: oa, oturumKapat: ok, deger: d, arayuzTuru: at, tut: tut, birak: birak,
                        servis: s("AMDeviceSecureStartService", FServis.self), gonder: s("AMDServiceConnectionSendMessage", FGonder.self),
                        al: s("AMDServiceConnectionReceiveMessage", FAl.self), servisKapat: s("AMDServiceConnectionInvalidate", FBagla.self))
    }()

    /// Test için: altyapı açılıp gerekli işlevler bulundu mu
    static var kullanilabilir: Bool { islevler != nil }

    private static weak var etkin: GercekTelefonBilgisi?
    private var cihaz: UnsafeMutableRawPointer?
    private var abonelik: UnsafeMutableRawPointer?
    private let kuyruk = DispatchQueue(label: "cebim.telefonbilgisi")
    private var zamanlayici: Timer?
    private var okunuyor = false
    private var sonParcalar: [Parca]?   // bağlantı başına bir kez okunur

    func basla() {
        guard let f = Self.islevler else { degisti?(nil); return }
        Self.etkin = self
        let geri: Geri = { bilgi, _ in
            guard let b = bilgi else { return }
            // struct am_device_notification_callback_info { am_device *dev; unsigned int msg; ... }
            let dev = b.load(as: UnsafeMutableRawPointer?.self)
            let mesaj = b.load(fromByteOffset: MemoryLayout<UnsafeMutableRawPointer>.size, as: UInt32.self)
            DispatchQueue.main.async { GercekTelefonBilgisi.etkin?.bildirim(dev, mesaj) }
        }
        _ = f.abone(geri, 0, 0, nil, &abonelik)
        // Pil ve boş alan değişir: arada bir yeniden oku
        zamanlayici = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.yenile() }
    }

    private func bildirim(_ dev: UnsafeMutableRawPointer?, _ mesaj: UInt32) {
        guard let f = Self.islevler, let dev = dev else { return }
        switch mesaj {
        case 1: // bağlandı
            guard f.arayuzTuru(dev) == 1 else { return } // yalnız kablo (USB)
            if cihaz == nil { f.tut(dev); cihaz = dev; yenile() }
        case 2: // ayrıldı
            if cihaz == dev { f.birak(dev); cihaz = nil; sonParcalar = nil; degisti?(nil) }
        default: break
        }
    }

    func yenile() {
        guard let dev = cihaz, !okunuyor else { return }
        okunuyor = true
        let parcaOku = sonParcalar == nil
        kuyruk.async { [weak self] in
            var ozet = Self.oku(dev, parcaOku: parcaOku)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.okunuyor = false
                if parcaOku, let p = ozet?.parcalar { self.sonParcalar = p }
                if ozet != nil, ozet?.parcalar == nil { ozet?.parcalar = self.sonParcalar }
                if self.cihaz == dev, let o = ozet { self.degisti?(o) }
                else if self.cihaz == dev { // güven onayı bekliyor olabilir: biraz sonra yeniden dene
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.yenile() }
                }
            }
        }
    }

    private static func oku(_ dev: UnsafeMutableRawPointer, parcaOku: Bool) -> TelefonOzeti? {
        guard let f = islevler else { return nil }
        guard f.baglan(dev) == 0 else { return nil }
        defer { _ = f.kopar(dev) }
        if f.eslesmisMi(dev) == 0 { _ = f.esles(dev); return nil } // telefonda "Güven" sorusu çıkar
        guard f.eslesmeDogrula(dev) == 0, f.oturumAc(dev) == 0 else { return nil }
        func d(_ alan: String?, _ anahtar: String) -> Any? {
            f.deger(dev, alan as CFString?, anahtar as CFString)?.takeRetainedValue()
        }
        func sayi(_ v: Any?) -> Int64? { (v as? NSNumber)?.int64Value }
        var o = TelefonOzeti()
        o.ad = d(nil, "DeviceName") as? String
        o.urunKodu = d(nil, "ProductType") as? String
        o.model = o.urunKodu.map(Modeller.ad)
        o.iosSurumu = d(nil, "ProductVersion") as? String
        o.toplamBayt = sayi(d("com.apple.disk_usage", "TotalDiskCapacity"))
        o.bosBayt = sayi(d("com.apple.disk_usage", "TotalDataAvailable")) ?? sayi(d("com.apple.disk_usage", "AmountDataAvailable"))
        o.pilYuzde = sayi(d("com.apple.mobile.battery", "BatteryCurrentCapacity")).map { Int($0) }
        o.sarjOluyor = (d("com.apple.mobile.battery", "BatteryIsCharging") as? NSNumber)?.boolValue
        tanilama(dev, &o, parcaOku: parcaOku)
        _ = f.oturumKapat(dev)
        return o
    }

    /// Telefonun tanılama servisinden pil ayrıntıları ve parça seri numaraları (her iOS sürümünde hepsi gelmeyebilir)
    private static func tanilama(_ dev: UnsafeMutableRawPointer, _ o: inout TelefonOzeti, parcaOku: Bool) {
        guard let f = islevler, let servis = f.servis, let gonder = f.gonder, let al = f.al else { return }
        var baglanti: UnsafeMutableRawPointer?
        guard servis(dev, "com.apple.mobile.diagnostics_relay" as CFString, nil, &baglanti) == 0, let b = baglanti else { return }
        defer {
            _ = gonder(b, ["Request": "Goodbye"] as CFDictionary, 100)
            f.servisKapat?(b)
        }
        func istek(_ d: [String: Any]) -> [String: Any]? {
            guard gonder(b, d as CFDictionary, 100) == 0 else { return nil }
            var cevap: Unmanaged<CFTypeRef>?
            guard al(b, &cevap, nil) == 0, let c = cevap?.takeRetainedValue() as? [String: Any] else { return nil }
            return c
        }
        func io(_ alanlar: [String: Any]) -> [String: Any]? {
            var d = alanlar; d["Request"] = "IORegistry"
            guard let c = istek(d), let t = c["Diagnostics"] as? [String: Any] else { return nil }
            return t["IORegistry"] as? [String: Any]
        }
        // Pil: yeni iOS'larda bilgiler farklı kayıtlara dağılmış olabilir, hepsini birleştir (ilk bulunan geçerli)
        var pil: [String: Any] = [:]
        for sinif in ["IOPMPowerSource", "AppleSmartBattery", "AppleSmartBatteryPack", "AppleARMPMUCharger"] {
            guard let kayit = io(["EntryClass": sinif]) else { continue }
            for (k, v) in kayit {
                if let ic = v as? [String: Any], let eski = pil[k] as? [String: Any] { pil[k] = eski.merging(ic) { a, _ in a } }
                else if pil[k] == nil { pil[k] = v }
            }
        }
        let p = PilHesabi.detay(pil)
        o.pilSagligi = p.saglik; o.dongu = p.dongu; o.tasarimMah = p.tasarim; o.tamMah = p.tam; o.sicaklik = p.sicaklik

        guard parcaOku else { return }
        // Parçalar: okunan seri numaraları ile telefonun fabrikada yazılan kaydı (bulunabilirse)
        var okunan = ParcaKontrolu.pilSerisi(pil).map { [ParcaTuru.pil: $0] } ?? [:]
        if let c = istek(["Request": "MobileGestalt", "MobileGestaltKeys": ParcaKontrolu.gestaltAnahtarlari]),
           let t = c["Diagnostics"] as? [String: Any], let mg = t["MobileGestalt"] as? [String: Any],
           (mg["Status"] as? String) == "Success" {
            okunan.merge(ParcaKontrolu.gestaltOkunan(mg)) { eski, _ in eski }
        }
        var fabrika: [ParcaTuru: String] = [:]
        let adaylar: [[String: Any]] = [
            ["EntryClass": "AppleDiagnosticDataAccessReadOnly"],
            ["EntryName": "syscfg", "CurrentPlane": "IODeviceTree"],
            ["EntryName": "product", "CurrentPlane": "IODeviceTree"],
            ["EntryName": "chosen", "CurrentPlane": "IODeviceTree"],
        ]
        for a in adaylar {
            guard let kayit = io(a) else { continue }
            fabrika.merge(ParcaKontrolu.fabrikaAyikla(kayit)) { eski, _ in eski }
        }
        o.parcalar = ParcaKontrolu.karsilastir(okunan: okunan, fabrika: fabrika)
    }
}

struct PilDetay {
    var saglik: Int?
    var dongu: Int?
    var tasarim: Int?
    var tam: Int?
    var sicaklik: Double?
}

enum PilHesabi {
    /// IORegistry pil kaydından sağlık yüzdesi ve döngü sayısı
    static func hesapla(_ io: [String: Any]) -> PilDetay { detay(io) }

    static func detay(_ io: [String: Any]) -> PilDetay {
        let veri = io["BatteryData"] as? [String: Any] ?? [:]
        func n(_ k: String, _ d: [String: Any]? = nil) -> Double? { ((d ?? io)[k] as? NSNumber)?.doubleValue }
        func iki(_ k: String) -> Double? { n(k) ?? n(k, veri) }
        let dongu = iki("CycleCount")
        let tasarim = iki("DesignCapacity").flatMap { $0 > 500 ? $0 : nil }
        // "MaxCapacity" bazı kayıtlarda yüzdedir (100): mAh olmayanları ele
        let tam = [n("NominalChargeCapacity"), n("AppleRawMaxCapacity"), n("NominalChargeCapacity", veri),
                   n("FullChargeCapacity"), n("FullChargeCapacity", veri), n("MaxCapacity", veri)]
            .compactMap { $0 }.first { $0 > 300 }
        var saglik: Int?
        if let t = tasarim, let m = tam, t > 0 { saglik = min(100, Int((m / t * 100).rounded())) }
        // Sıcaklık: yüzde bir derece biriminde (3050 = 30,5 °C)
        var sicaklik: Double?
        for ham in [n("Temperature"), n("Temperature", veri), n("VirtualTemperature"), n("VirtualTemperature", veri)].compactMap({ $0 }) {
            let c = abs(ham) > 200 ? ham / 100 : ham
            if c > -20 && c < 80 { sicaklik = c; break }
        }
        return PilDetay(saglik: saglik, dongu: dongu.map { Int($0) }, tasarim: tasarim.map { Int($0) }, tam: tam.map { Int($0) }, sicaklik: sicaklik)
    }

    /// Apple'ın öngördüğü döngü: iPhone 15 ve sonrası 1000, öncekiler 500
    static func ongorulenDongu(_ urunKodu: String?) -> Int {
        guard let k = urunKodu, k.hasPrefix("iPhone") else { return 500 }
        if k == "iPhone15,4" || k == "iPhone15,5" { return 1000 }
        let ana = Int(k.dropFirst(6).split(separator: ",").first ?? "") ?? 0
        return ana >= 16 ? 1000 : 500
    }
}

enum Modeller {
    static let tablo: [String: String] = [
        "iPhone10,1": "iPhone 8", "iPhone10,4": "iPhone 8", "iPhone10,2": "iPhone 8 Plus", "iPhone10,5": "iPhone 8 Plus",
        "iPhone10,3": "iPhone X", "iPhone10,6": "iPhone X", "iPhone11,2": "iPhone XS", "iPhone11,4": "iPhone XS Max",
        "iPhone11,6": "iPhone XS Max", "iPhone11,8": "iPhone XR", "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro",
        "iPhone12,5": "iPhone 11 Pro Max", "iPhone12,8": "iPhone SE (2. nesil)", "iPhone13,1": "iPhone 12 mini",
        "iPhone13,2": "iPhone 12", "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13", "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,6": "iPhone SE (3. nesil)", "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max", "iPhone15,4": "iPhone 15", "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max", "iPhone17,3": "iPhone 16", "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max", "iPhone17,5": "iPhone 16e",
        "iPhone18,3": "iPhone 17", "iPhone18,4": "iPhone Air", "iPhone18,1": "iPhone 17 Pro", "iPhone18,2": "iPhone 17 Pro Max",
    ]
    static func ad(_ kod: String) -> String {
        if let a = tablo[kod] { return a }
        if kod.hasPrefix("iPad") { return "iPad" }
        return "iPhone"
    }
}

enum Boyut {
    /// Telefonun Ayarlar'daki gibi 1000 tabanlı: "69 GB", "1,2 TB", "850 MB"
    static func yaz(_ b: Int64) -> String {
        let f = ByteCountFormatter(); f.countStyle = .decimal; f.allowedUnits = [.useMB, .useGB, .useTB]
        f.isAdaptive = true
        let s = f.string(fromByteCount: b)
        return s.replacingOccurrences(of: ".", with: ",")
    }
    static func gb(_ b: Int64) -> String {
        let g = Double(b) / 1e9
        return g >= 10 ? "\(Int(g.rounded())) GB" : String(format: "%.1f GB", g).replacingOccurrences(of: ".", with: ",")
    }
}
