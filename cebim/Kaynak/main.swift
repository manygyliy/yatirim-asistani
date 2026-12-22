// Cebim: Kabloyla bağlı iPhone'daki fotoğraf ve videoları gösterir, seçilenleri Mac'e JPG olarak alır, telefondan siler.
// Powered by Feridun Akgüngör
import Cocoa
import ImageIO

/// Otomatik testler için: CEBIM_TEST="sec:hepsi;aktar;cik" gibi adımları sırayla yürütür, CEBIM_TEST_LOG dosyasına yazar.
final class TestSurucusu {
    weak var ana: AnaPencere?
    private var adimlar: [String]
    private var basladi = false
    private var simdiki = ""
    private let logYolu: String?

    init?(_ env: [String: String]) {
        guard let t = env["CEBIM_TEST"] else { return nil }
        adimlar = t.split(separator: ";").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        logYolu = env["CEBIM_TEST_LOG"]
        if env["CEBIM_DEMO_DURUM"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.hazir() }
        }
    }

    func log(_ s: String) {
        guard let p = logYolu else { return }
        let satir = s.replacingOccurrences(of: "\n", with: " ") + "\n"
        if let h = FileHandle(forWritingAtPath: p) { h.seekToEndOfFile(); h.write(satir.data(using: .utf8)!); h.closeFile() }
        else { FileManager.default.createFile(atPath: p, contents: satir.data(using: .utf8)) }
    }

    func hazir() {
        guard !basladi else { return }
        basladi = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.sonraki() }
    }

    func otomatikBas(_ a: NSAlert) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { a.buttons.first?.performClick(nil) }
    }

    func adimBitti() {
        guard !simdiki.isEmpty else { return }
        log("adim-bitti:\(simdiki)")
        simdiki = ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.sonraki() }
    }

    private func sonra(_ s: Double) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { self.adimBitti() } }

    private func sonraki() {
        guard let ana = ana, !adimlar.isEmpty else { return }
        simdiki = adimlar.removeFirst()
        log("adim:\(simdiki)")
        let p = simdiki.split(separator: ":", maxSplits: 1).map(String.init)
        let arg = p.count > 1 ? p[1] : ""
        switch p[0] {
        case "sec":
            if arg == "hepsi" { ana.izgara.selectAll(nil) } else { ana.ilkleriSec(Int(arg) ?? 1) }
            ana.collectionView(ana.izgara, didSelectItemsAt: [])
            log("secili:\(ana.seciliOgeler.count)")
            sonra(0.8)
        case "gorunum":
            ana.bolumAyarla(arg == "ss" ? .ekran : .fotograflar)
            bekleTarama()
        case "silkutusu":
            ana.silKutusu.state = arg == "1" ? .on : .off
            ana.silKutusuDegisti()
            sonra(0.2)
        case "hedef":
            ana.hedefKlasor = URL(fileURLWithPath: arg)
            sonra(0.2)
        case "aktar": ana.aktarTiklandi()
        case "sil": ana.silTiklandi()
        case "koyu":
            NSApp.appearance = NSAppearance(named: arg == "0" ? .aqua : .darkAqua)
            sonra(1.0)
        case "bolum":
            let b: Bolum = ["foto": .fotograflar, "ss": .ekran, "yer": .yer, "pil": .pil, "parca": .parca][arg] ?? .telefon
            ana.bolumAyarla(b)
            if arg == "ss" { bekleTarama() } else if arg == "yer" { bekleYer() } else { sonra(2.2) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                switch b {
                case .telefon: self.log("panel-yerlesim:\(ana.panel.yerlesim())")
                case .pil: self.log("pil-yerlesim:\(ana.pilPaneli.yerlesim())")
                case .parca: self.log("parca-yerlesim:\(ana.parcaPaneli.yerlesim())")
                default: break
                }
            }
        case "yer":
            ana.yerTuruAyarla(["video": .videolar, "kopya": .kopyalar, "benzer": .benzerler, "bulanik": .bulanik][arg] ?? .videolar)
            bekleYer()
        case "seviye":
            // three.js sıvısının anlık seviyesini yaz (dolum animasyonu denetimi)
            ana.panel.telefon.webSeviye { s in self.log("seviye:\(s.map { String(format: "%.3f", $0) } ?? "yok")"); self.adimBitti() }
        case "bekle": sonra(Double(arg) ?? 1)
        case "cik": NSApp.terminate(nil)
        default: log("bilinmeyen-adim:\(simdiki)"); sonra(0.1)
        }
    }

    private func bekleYer() {
        if ana?.yerTarayici.calisiyor == true || ana?.taraniyor == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.bekleYer() } }
        else { sonra(1.0) }
    }

    private func bekleTarama() {
        if ana?.taraniyor == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.bekleTarama() } }
        else { sonra(1.0) }
    }
}

/// Komut satırı testleri (CI'da): --test donustur <dosya> <klasor> | --test ss <dosya>
enum KomutSatiri {
    static func calistir(_ a: [String]) -> Int32 {
        guard let komut = a.first else { return 2 }
        switch komut {
        case "donustur":
            guard a.count >= 3 else { return 2 }
            let gecici = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try? FileManager.default.createDirectory(at: gecici, withIntermediateDirectories: true)
            let kaynak = URL(fileURLWithPath: a[1])
            let kopya = gecici.appendingPathComponent(kaynak.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: kaynak, to: kopya)
                let tarih = a.count > 3 ? Date(timeIntervalSince1970: Double(a[3]) ?? 0) : nil
                let son = try Donusturucu.yerlestir(kopya, hedefKlasor: URL(fileURLWithPath: a[2]), tarih: tarih)
                print(son.path)
                return 0
            } catch { print("HATA: \(error.localizedDescription)"); return 1 }
        case "ss":
            guard a.count >= 2 else { return 2 }
            let u = URL(fileURLWithPath: a[1])
            var md: [AnyHashable: Any]?
            if let src = CGImageSourceCreateWithURL(u as CFURL, nil) {
                md = CGImageSourceCopyPropertiesAtIndex(src, CGImageSourceGetPrimaryImageIndex(src), nil) as? [AnyHashable: Any]
            }
            let w = md?["PixelWidth"] as? Int ?? 0, h = md?["PixelHeight"] as? Int ?? 0
            let uz = u.pathExtension.lowercased()
            let aday = EkranFotografi.aday(uzanti: uz, genislik: w, yukseklik: h)
            let karar = aday && EkranFotografi.karar(metadata: md, uzanti: uz, genislik: w, yukseklik: h)
            print(karar ? "evet" : "hayir")
            return 0
        case "md":
            // MobileDevice altyapısı açılıyor mu
            print(GercekTelefonBilgisi.kullanilabilir ? "var" : "yok")
            return 0
        case "pil":
            let io: [String: Any] = ["CycleCount": 412, "DesignCapacity": 3274, "NominalChargeCapacity": 2914]
            let yeni: [String: Any] = ["BatteryData": ["CycleCount": 88, "DesignCapacity": 3561, "MaxCapacity": 3490]]
            let a = PilHesabi.hesapla(io), b = PilHesabi.hesapla(yeni), c = PilHesabi.hesapla([:])
            print("a=\(a.saglik ?? -1)/\(a.dongu ?? -1) b=\(b.saglik ?? -1)/\(b.dongu ?? -1) c=\(c.saglik ?? -1)/\(c.dongu ?? -1)")
            return 0
        case "pildetay":
            // Yeni iOS: değerler IOPMPowerSource ve BatteryData'ya dağılmış, MaxCapacity yüzde
            let io: [String: Any] = ["CycleCount": 233, "MaxCapacity": 100, "Temperature": 3050, "AppleRawMaxCapacity": 3301,
                                     "BatteryData": ["DesignCapacity": 3561, "Serial": "F5D3291AB12QWERTY"]]
            let d = PilHesabi.detay(io)
            let y = { (s: Int?, dg: Int?, c: Double?, o: Int) in PilYorumu.yorum(saglik: s, dongu: dg, sicaklik: c, ongorulen: o).baslik }
            print("\(d.saglik ?? -1)|\(d.dongu ?? -1)|\(d.tasarim ?? -1)|\(d.tam ?? -1)|\(d.sicaklik.map { String($0) } ?? "-")|\(PilHesabi.ongorulenDongu("iPhone16,1"))|\(PilHesabi.ongorulenDongu("iPhone15,2"))|\(PilHesabi.ongorulenDongu("iPhone15,4"))|\(y(93, 100, 30, 1000))|\(y(82, 300, nil, 500))|\(y(76, 900, nil, 500))|\(y(nil, nil, nil, 500))")
            return 0
        case "parca":
            let fab = ParcaKontrolu.fabrikaAyikla(["IORegistry": ["Batt": "F5D3291AB12Q".data(using: .utf8)! + Data([0, 0]), "BCMS": "DN8240A7731+ABC", "LCM#": "C0X11"]])
            let ok: [ParcaTuru: String] = [.pil: "f5d3291ab12q", .arkaKamera: "DN83310ZZ9A", .ekran: "C0X11XYZ"]
            let p = ParcaKontrolu.karsilastir(okunan: ok, fabrika: fab)
            print(p.map { "\($0.tur.rawValue)=\($0.durum.rawValue)" }.joined(separator: ",") + "|" + ParcaYorumu.yorum(p).baslik + "|" + (ParcaKontrolu.pilSerisi(["BatteryData": ["Serial": "ABCDEF123"]]) ?? "-"))
            return 0
        case "model":
            let o = TelefonOzeti(toplamBayt: 255_900_000_000)
            print("\(Modeller.ad("iPhone16,1"))|\(Modeller.ad("iPhone18,2"))|\(Modeller.ad("iPhone99,9"))|\(o.etiketKapasite ?? 0)|\(Boyut.yaz(69_000_000_000))|\(Boyut.yaz(850_000_000))")
            return 0
        case "bilgi":
            // Test için görsel bilgisi: bicim gen yuk yon marka gps tarih saydam kose
            guard a.count >= 2, let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil),
                  let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { print("acilamadi"); return 1 }
            let tip = (CGImageSourceGetType(src) as String?) ?? "?"
            let tiff = p[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
            let gps = p[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
            var kose = "-"
            if let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
               let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.draw(img, in: CGRect(x: 0, y: -(img.height - 1), width: img.width, height: img.height))
                let b = ctx.data!.assumingMemoryBound(to: UInt8.self)
                kose = "\(b[0]),\(b[1]),\(b[2]),\(b[3])"
            }
            print("bicim=\(tip) gen=\(p[kCGImagePropertyPixelWidth] ?? 0) yuk=\(p[kCGImagePropertyPixelHeight] ?? 0) yon=\(p[kCGImagePropertyOrientation] ?? 1) marka=\(tiff[kCGImagePropertyTIFFMake] ?? "-") gps=\(gps[kCGImagePropertyGPSLatitude] ?? "-") tarih=\(exif[kCGImagePropertyExifDateTimeOriginal] ?? "-") saydam=\(p[kCGImagePropertyHasAlpha] ?? false) kose=\(kose)")
            return 0
        default: return 2
        }
    }
}

final class Uygulama: NSObject, NSApplicationDelegate {
    var ana: AnaPencere?

    func applicationDidFinishLaunching(_ n: Notification) {
        let env = ProcessInfo.processInfo.environment
        let kaynak: TelefonKaynagi
        if let demo = env["CEBIM_DEMO"] { kaynak = DemoTelefon(klasor: URL(fileURLWithPath: demo)) } else { kaynak = GercekTelefon() }
        menuKur()
        let bilgi: TelefonBilgisiKaynagi
        if env["CEBIM_DEMO"] != nil { bilgi = DemoTelefonBilgisi(bos: env["CEBIM_DEMO_BILGI"] == "yok") } else { bilgi = GercekTelefonBilgisi() }
        let a = AnaPencere(kaynak: kaynak, bilgi: bilgi)
        if let t = TestSurucusu(env) { a.test = t; t.ana = a }
        ana = a
        a.goster()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    func menuKur() {
        let ana = NSMenu()
        let uygOge = NSMenuItem(); ana.addItem(uygOge)
        let uyg = NSMenu()
        uyg.addItem(withTitle: "Cebim Hakkında", action: #selector(hakkinda), keyEquivalent: "").target = self
        uyg.addItem(.separator())
        uyg.addItem(withTitle: "Cebim'i Gizle", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        uyg.addItem(.separator())
        uyg.addItem(withTitle: "Cebim'den Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        uygOge.submenu = uyg
        let duzenOge = NSMenuItem(); ana.addItem(duzenOge)
        let duzen = NSMenu(title: "Düzen")
        duzen.addItem(withTitle: "Tümünü Seç", action: #selector(NSCollectionView.selectAll(_:)), keyEquivalent: "a")
        duzenOge.submenu = duzen
        let pencereOge = NSMenuItem(); ana.addItem(pencereOge)
        let pen = NSMenu(title: "Pencere")
        pen.addItem(withTitle: "Küçült", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        pen.addItem(withTitle: "Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        pencereOge.submenu = pen
        NSApp.mainMenu = ana
        NSApp.windowsMenu = pen
    }

    @objc func hakkinda() { NSApp.orderFrontStandardAboutPanel(nil) }
}

let argumanlar = CommandLine.arguments
if argumanlar.count > 1 && argumanlar[1] == "--test" {
    exit(KomutSatiri.calistir(Array(argumanlar.dropFirst(2))))
}
let app = NSApplication.shared
let temsilci = Uygulama()
app.delegate = temsilci
app.setActivationPolicy(.regular)
app.run()
