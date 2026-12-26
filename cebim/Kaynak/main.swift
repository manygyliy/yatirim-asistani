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

    private var vazgec = false

    func otomatikBas(_ a: NSAlert) {
        if vazgec {
            vazgec = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { self.log("vazgecildi"); a.buttons.last?.performClick(nil); self.sonra(1.0) }
            return
        }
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
            let b: Bolum = ["foto": .fotograflar, "ss": .ekran, "yer": .yer, "pil": .pil, "yedek": .yedek, "disaaktar": .aktar][arg] ?? .telefon
            ana.bolumAyarla(b)
            if arg == "ss" { bekleTarama() } else if arg == "yer" { bekleYer() } else { sonra(2.2) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                switch b {
                case .telefon: self.log("panel-yerlesim:\(ana.panel.yerlesim())")
                case .pil: self.log("pil-yerlesim:\(ana.pilPaneli.yerlesim())")
                case .yedek: self.log("yedek-yerlesim:\(ana.yedekPaneli.yerlesim())")
                case .aktar: self.log("disaaktar-yerlesim:\(ana.aktarPaneli.yerlesim())")
                default: break
                }
            }
        case "git":
            // Bölüme hızlı geçiş (sıvının yeniden dolmasını ölçmek için)
            ana.bolumAyarla(["foto": .fotograflar, "ss": .ekran, "yer": .yer, "pil": .pil][arg] ?? .telefon)
            if arg == "pil" { DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { self.log("pil-yerlesim:\(ana.pilPaneli.yerlesim())") } }
            sonra(0.2)
        case "yedekle": ana.yedekleTiklandi()
        case "sifre": ana.sifreTiklandi()
        case "secim":
            // Yedeklenecekleri işaretle: secim:rehber,arama (hepsi, hicbiri de olur)
            let istenen = Set(arg.split(separator: ",").map(String.init))
            for (s, g) in ana.yedekPaneli.secimler { g.isaretle(arg == "hepsi" || istenen.contains(s.rawValue)) }
            log("secim:\(ana.yedekPaneli.secili.map { $0.rawValue }.joined(separator: ","))")
            sonra(0.6)
        case "secerek": ana.secerekTiklandi()
        case "pencere":
            // pencere:1190x628
            let b = arg.split(separator: "x").compactMap { Double($0) }
            if b.count == 2 { ana.pencere.setContentSize(NSSize(width: b[0], height: b[1])) }
            sonra(0.6)
        case "disaaktar": ana.aktarBaslat(AktarimTuru(rawValue: arg) ?? .rehber)
        case "tikla":
            // Gerçek fare tıklaması: örten bir katman varsa tıklama yutulur (yerTuruAyarla'yı doğrudan çağırmak bunu göstermez)
            let turler: [String: YerTuru] = ["video": .videolar, "kopya": .kopyalar, "benzer": .benzerler, "bulanik": .bulanik]
            if let t = turler[arg] {
                tikla(ana.yerSecici, x: dilimOrtasi(ana.yerSecici, t.rawValue))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    self.log("tik:\(arg)=\(ana.yerTuru == t ? "acildi" : "ACILMADI") liste=\(ana.gosterilen.count) secili=\(ana.seciliOgeler.count)")
                    self.bekleYer()
                }
            } else if arg.hasPrefix("satir-"), let s = YedekSecimi(rawValue: String(arg.dropFirst(6))), let g = ana.yedekPaneli.secimler.first(where: { $0.0 == s })?.1 {
                tikla(g)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.log("tik:satir secili=\(ana.yedekPaneli.secili.map { $0.rawValue }.joined(separator: ","))"); self.adimBitti() }
            } else if arg == "hepsi" {
                tikla(ana.tumunuSecButon)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.log("tik:hepsi secili=\(ana.seciliOgeler.count)"); self.adimBitti() }
            } else if arg == "sil" || arg == "sil-vazgec" {
                vazgec = arg == "sil-vazgec"
                tikla(ana.silButon)
                // Soru açıldıysa adımı bilgi penceresi (ya da vazgeçme) bitirir
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if ana.pencere.attachedSheet == nil { self.vazgec = false; self.log("tik:sil=ACILMADI"); self.adimBitti() }
                }
            } else { log("bilinmeyen-adim:\(simdiki)"); sonra(0.1) }
        case "yer":
            ana.yerTuruAyarla(["video": .videolar, "kopya": .kopyalar, "benzer": .benzerler, "bulanik": .bulanik][arg] ?? .videolar)
            bekleYer()
        case "seviye":
            // three.js sıvısının anlık seviyesini yaz (dolum animasyonu denetimi)
            let sivi = arg == "pil" ? ana.pilPaneli.pil : ana.panel.telefon
            sivi.webSeviye { s in self.log("seviye:\(arg.isEmpty ? "" : arg + "=")\(s.map { String(format: "%.3f", $0) } ?? "yok")"); self.adimBitti() }
        case "boyut":
            // Izgara büyüt/küçült çubuğunu kaydır, net önizlemelerin gelmesini bekle
            ana.boyutCubugu.doubleValue = Double(arg) ?? 150
            ana.boyutDegisti()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { self.log("onizleme:\(ana.onizlemeOzeti())"); self.adimBitti() }
        case "bekle": sonra(Double(arg) ?? 1)
        case "cik": NSApp.terminate(nil)
        default: log("bilinmeyen-adim:\(simdiki)"); sonra(0.1)
        }
    }

    /// Görünümün ortasına (ya da verilen x'e) uygulamanın olay kuyruğundan tıklar
    private func tikla(_ v: NSView, x: CGFloat? = nil) {
        guard let w = v.window else { log("tik:pencere yok"); return }
        w.makeKeyAndOrderFront(nil)
        let p = v.convert(NSPoint(x: x ?? v.bounds.midX, y: v.bounds.midY), to: nil)
        for tur in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let e = NSEvent.mouseEvent(with: tur, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: tur == .leftMouseDown ? 1 : 0) {
                NSApp.postEvent(e, atStart: false)
            }
        }
    }

    /// Bölmeli düğmede bir dilimin ortası (dilimler yazı genişliğine göre)
    private func dilimOrtasi(_ s: NSSegmentedControl, _ n: Int) -> CGFloat {
        let yazi = (0..<s.segmentCount).map { ((s.label(forSegment: $0) ?? "") as NSString).size(withAttributes: [.font: s.font ?? .systemFont(ofSize: 13)]).width }
        let pay = (s.bounds.width - yazi.reduce(0, +)) / CGFloat(s.segmentCount)
        return yazi.prefix(n).reduce(0, +) + CGFloat(n) * pay + (yazi[n] + pay) / 2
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
        case "yedekyap":
            // Test için sahte yedek: yedekyap <kok> <kimlik> [sifre]
            guard a.count >= 3 else { return 2 }
            do { try SahteYedek.yap(kok: URL(fileURLWithPath: a[1]), kimlik: a[2], sifre: a.count > 3 ? a[3] : nil); print("tamam"); return 0 }
            catch { print("HATA: \(error.localizedDescription)"); return 1 }
        case "yedekliste":
            // yedekliste <kok>: her yedek için kimlik|ad|ios|sifreli|tamam|tarih var mı
            guard a.count >= 2 else { return 2 }
            setenv("CEBIM_YEDEK_KLASOR", a[1], 1)
            for y in (try? Yedekler.liste()) ?? [] {
                print("\(y.kimlik)|\(y.cihazAdi)|\(y.iosSurumu ?? "-")|\(y.sifreli)|\(y.tamam)|\(y.tarih != nil)")
            }
            return 0
        case "aktar":
            // aktar <kok> <kimlik> <tur> <hedef> [sifre]
            guard a.count >= 5, let t = AktarimTuru(rawValue: a[3]) else { return 2 }
            setenv("CEBIM_YEDEK_KLASOR", a[1], 1)
            do {
                guard let y = try Yedekler.liste().first(where: { $0.kimlik == a[2] }) else { print("HATA: yedek yok"); return 1 }
                let o = try YedekOkuyucu(y, sifre: a.count > 5 ? a[5] : nil)
                print(try Aktarici.calistir(t, o, hedef: URL(fileURLWithPath: a[4]), ilerleme: { _ in })); return 0
            } catch { print("HATA: \(error.localizedDescription)"); return 1 }
        case "yerhiz":
            // Çok fotoğraflı telefonda gruplama süresi ve doğruluğu: yerhiz <adet>
            let n = a.count > 1 ? Int(a[1]) ?? 10000 : 10000
            var t: UInt64 = 42
            func r() -> UInt64 { t = t &* 6364136223846793005 &+ 1442695040888963407; return t ^ (t >> 33) }
            func uret(_ n: Int) -> [Oge] {
                var liste: [Oge] = []
                for i in 0..<n {
                    // Onda biri öncekine yakın kopya; kimi 0-3 sn arayla, kimi tarihsiz
                    let once: Oge? = i % 10 == 9 ? liste[i - 1 - Int(r() % 3)] : nil
                    let tarih: Date? = r() % 50 == 0 ? nil : (once?.tarih ?? Date(timeIntervalSince1970: 1_700_000_000 + Double(i) * 1800)).addingTimeInterval(once == nil ? 0 : Double(r() % 4))
                    let o = Oge(ad: "IMG_\(i).HEIC", tarih: tarih, boyut: Int64(2_000_000 + i), genislik: 4032, yukseklik: 3024, tur: .foto, sure: 0, kaynak: NSObject())
                    let bit: UInt64 = 1 << (r() % 64)
                    o.iz = once.map { $0.iz! ^ bit } ?? r(); o.renk = once?.renk ?? UInt32(r() & 0xffffff); o.netlik = 100; o.incelendi = true
                    liste.append(o)
                }
                return liste
            }
            func adlar(_ g: [[Oge]]) -> Set<Set<String>> { Set(g.map { Set($0.map { $0.ad }) }) }
            // Küçük listede, hepsini hepsiyle karşılaştıran yalın hesapla aynı sonuç mu
            let az = uret(1500)
            var etiket = Array(az.indices)
            for i in az.indices { for j in (i + 1)..<az.count {
                let x = az[i], y = az[j]
                let an = x.tarih == nil || y.tarih == nil || abs(x.tarih!.timeIntervalSince(y.tarih!)) <= 1
                if an && Gorsel.fark(x.iz!, y.iz!) <= Gorsel.kopyaFarki && Gorsel.renkFarki(x.renk, y.renk) <= 14 {
                    let eski = etiket[j], yeni = etiket[i]
                    for k in etiket.indices where etiket[k] == eski { etiket[k] = yeni }
                }
            } }
            let yalin = Dictionary(grouping: az.indices, by: { etiket[$0] }).values.filter { $0.count > 1 }.map { $0.map { az[$0] } }
            let ayni = adlar(yalin) == adlar(YerAnalizi.kopyalar(az).map { $0.ogeler })
            let cok = uret(n)
            let b = Date()
            let g = YerAnalizi.kopyalar(cok)
            let s = Date().timeIntervalSince(b)
            print(String(format: "ayni=%@ kucuk=%d adet=%d grup=%d saniye=%.2f", ayni ? "evet" : "hayir", yalin.count, n, g.count, s))
            return ayni && yalin.count > 20 && s < 1.5 ? 0 : 1
        case "pildetay":
            // Yeni iOS: değerler IOPMPowerSource ve BatteryData'ya dağılmış, MaxCapacity yüzde
            let io: [String: Any] = ["CycleCount": 233, "MaxCapacity": 100, "Temperature": 3050, "AppleRawMaxCapacity": 3301,
                                     "BatteryData": ["DesignCapacity": 3561, "Serial": "F5D3291AB12QWERTY"]]
            let d = PilHesabi.detay(io)
            let y = { (s: Int?, dg: Int?, c: Double?, o: Int) in PilYorumu.yorum(saglik: s, dongu: dg, sicaklik: c, ongorulen: o).baslik }
            print("\(d.saglik ?? -1)|\(d.dongu ?? -1)|\(d.tasarim ?? -1)|\(d.tam ?? -1)|\(d.sicaklik.map { String($0) } ?? "-")|\(PilHesabi.ongorulenDongu("iPhone16,1"))|\(PilHesabi.ongorulenDongu("iPhone15,2"))|\(PilHesabi.ongorulenDongu("iPhone15,4"))|\(y(93, 100, 30, 1000))|\(y(82, 300, nil, 500))|\(y(76, 900, nil, 500))|\(y(nil, nil, nil, 500))")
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
