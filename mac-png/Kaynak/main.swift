// PNG Yap: Bırakılan görselleri (ve klasörlerdeki görselleri) yanlarına PNG olarak kaydeder.
// Powered by Feridun Akgüngör
import Cocoa
import ImageIO
import UniformTypeIdentifiers

// MARK: - Çevirici

enum Sonuc {
    case tamam(URL)
    case atlandi
    case hata(URL, String)
}

final class Cevirici {
    static let atlanacakUzantilar: Set<String> = ["png", "pdf", "svg", "ai", "eps", "icns", "ico"]

    /// Verilen dosya ve klasörlerden çevrilecek görselleri toplar (klasörlerde alt klasörler dahil).
    static func gorselleriTopla(_ urls: [URL]) -> [URL] {
        var liste: [URL] = []
        let fm = FileManager.default
        for url in urls {
            var klasor: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &klasor) else { continue }
            if klasor.boolValue && !paketMi(url) {
                if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                         options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                    for case let f as URL in e where adayMi(f) { liste.append(f) }
                }
            } else if adayMi(url) {
                liste.append(url)
            }
        }
        return liste
    }

    static func paketMi(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? false
    }

    static func adayMi(_ url: URL) -> Bool {
        let uz = url.pathExtension.lowercased()
        if uz.isEmpty || atlanacakUzantilar.contains(uz) { return false }
        if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) != true { return false }
        if uz == "psd" || uz == "psb" { return true }
        if let tip = UTType(filenameExtension: uz), tip.conforms(to: .image) { return true }
        // Tanınmayan uzantı: ImageIO açabiliyorsa yine de dene
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetType(src) != nil {
            return CGImageSourceGetCount(src) > 0
        }
        return false
    }

    /// Test için: PSD/PSB'yi macOS'un okuyucusuyla oku (normalde kendi okuyucumuz önce gelir)
    static let macosPSD = ProcessInfo.processInfo.environment["PNGYAP_MACOS_PSD"] == "1"

    static func cevir(_ url: URL, olcek: Double = 1.0) -> Sonuc {
        let secenek = [kCGImageSourceShouldCache: false] as CFDictionary
        let psdMi = PSDOkuyucu.imzaVarMi(url)
        var src = CGImageSourceCreateWithURL(url as CFURL, secenek)
        if let s = src, CGImageSourceGetCount(s) == 0 { src = nil }
        let ozellik = src.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] } ?? [:]
        let w = (ozellik[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let h = (ozellik[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let yon = (ozellik[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1

        var resimOpt: CGImage?
        // PSD/PSB: macOS'un okuyucusu ek kanallı (alfa/spot) ve 16 bit dosyalarda renkleri ve satırları bozuyor.
        // Önce Photoshop'un birleşik görüntüsünü kendimiz okuruz; okuyamazsak (Lab, 32 bit vb.) macOS'a bırakırız.
        if psdMi && !macosPSD {
            switch PSDOkuyucu.okuSonuc(url) {
            case .resim(let r): resimOpt = r
            case .birlesikYok:
                return .hata(url, "Photoshop'ta \"Uyumluluğu en üst düzeye çıkar\" açık olmadan kaydedilmiş; bu ayarla yeniden kaydet")
            case .okunamadi: break
            }
        }
        if resimOpt == nil, let src = src, yon != 1 && w > 0 && h > 0 {
            // Fotoğraftaki döndürme bilgisini görüntüye uygula
            let o: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(w, h),
                kCGImageSourceShouldCacheImmediately: true,
            ]
            resimOpt = CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary)
        }
        if resimOpt == nil, let src = src { resimOpt = CGImageSourceCreateImageAtIndex(src, 0, nil) }
        // Photoshop'un TIFF'e yazdığı spot/ek kanalları ("belirsiz" ek örnek) macOS saydamlık sanıyor: saydamlığı kaldır
        if !psdMi, let r = resimOpt, r.alphaInfo != .none, r.alphaInfo != .noneSkipLast, r.alphaInfo != .noneSkipFirst,
           TIFFBilgi.belirsizEkKanal(url), let duz = alfasiz(r) {
            resimOpt = duz
        }
        // Test kipinde macOS okuyamazsa (ör. PSB) yine kendi okuyucumuz
        if resimOpt == nil && psdMi && macosPSD { resimOpt = PSDOkuyucu.oku(url) }
        guard var resim = resimOpt else {
            return .hata(url, psdMi ? "okunamadı (dosya \"Uyumluluğu en üst düzeye çıkar\" ile kaydedilmemiş olabilir)" : "açılamadı")
        }

        // PNG yalnızca RGB ve gri tonlamayı destekler; CMYK, Lab vb. renk uzaylarını sRGB'ye çevir.
        // 32 bit (kayan noktalı, doğrusal) görüntüler de 16 bit sRGB'ye çevrilir.
        let model = resim.colorSpace?.model ?? .unknown
        if resim.bitmapInfo.contains(.floatComponents) || dogrusalMi(resim.colorSpace) {
            guard let yeni = sRGBye(resim, bit: 16) else { return .hata(url, "renk dönüştürülemedi") }
            resim = yeni
        } else if model != .rgb && model != .monochrome {
            guard let yeni = sRGBye(resim, bit: resim.bitsPerComponent > 8 ? 16 : 8) else { return .hata(url, "renk dönüştürülemedi") }
            resim = yeni
        }

        // Küçültme (yalnızca pencereden seçildiyse; 1.0 = orijinal boyut)
        if olcek < 1.0 {
            guard let kucuk = kucult(resim, olcek) else { return .hata(url, "küçültülemedi") }
            resim = kucuk
        }

        let hedef = benzersizAd(url.deletingPathExtension().appendingPathExtension("png"))
        // Önce gizli geçici adla yazılır; diske tamamen yazılınca tek hamlede asıl adıyla klasöre konur.
        // Böylece klasörde yarım dosya görünmez, "Bitti" de ancak dosya klasöre girince söylenir.
        let gecici = hedef.deletingLastPathComponent()
            .appendingPathComponent(".\(hedef.lastPathComponent).\(UUID().uuidString.prefix(8)).yapiliyor")
        guard let dst = CGImageDestinationCreateWithURL(gecici as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return .hata(url, "PNG oluşturulamadı (klasöre yazma izni olmayabilir)")
        }
        var cikis: [CFString: Any] = [:]
        if let dpi = ozellik[kCGImagePropertyDPIWidth] { cikis[kCGImagePropertyDPIWidth] = dpi }
        if let dpi = ozellik[kCGImagePropertyDPIHeight] { cikis[kCGImagePropertyDPIHeight] = dpi }
        CGImageDestinationAddImage(dst, resim, cikis as CFDictionary)
        guard CGImageDestinationFinalize(dst) else {
            try? FileManager.default.removeItem(at: gecici)
            return .hata(url, "PNG yazılamadı")
        }
        return klasoreKoy(gecici, hedef, url)
    }

    /// Geçici dosyayı diske tam yazdırır (fsync), boş değilse asıl adıyla klasöre taşır.
    static func klasoreKoy(_ gecici: URL, _ hedef: URL, _ kaynak: URL) -> Sonuc {
        let fm = FileManager.default
        let fd = open(gecici.path, O_RDONLY)
        if fd >= 0 { if fcntl(fd, F_FULLFSYNC) != 0 { fsync(fd) }; close(fd) }
        let nitelik = try? fm.attributesOfItem(atPath: gecici.path)
        let boy = (nitelik?[.size] as? NSNumber)?.intValue ?? 0
        guard boy > 0 else {
            try? fm.removeItem(at: gecici)
            return .hata(kaynak, "PNG yazılamadı (boş dosya)")
        }
        var son = hedef
        for _ in 0..<5 {
            do { try fm.moveItem(at: gecici, to: son); return fm.fileExists(atPath: son.path) ? .tamam(son) : .hata(kaynak, "klasöre konamadı") }
            catch { if fm.fileExists(atPath: son.path) { son = benzersizAd(son) } else { break } }   // bu arada aynı adla dosya oluştuysa yeni ad
        }
        try? fm.removeItem(at: gecici)
        return .hata(kaynak, "klasöre konamadı (yazma izni olmayabilir)")
    }

    static func kucult(_ resim: CGImage, _ olcek: Double) -> CGImage? {
        let w = max(1, Int((Double(resim.width) * olcek).rounded()))
        let h = max(1, Int((Double(resim.height) * olcek).rounded()))
        let gri = resim.colorSpace?.model == .monochrome && resim.alphaInfo == .none
        let derin = resim.bitsPerComponent > 8 && !gri
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let uzay = gri ? (resim.colorSpace ?? srgb) : (resim.colorSpace?.model == .rgb && !dogrusalMi(resim.colorSpace) ? resim.colorSpace! : srgb)
        let bilgi = gri ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: derin ? 16 : 8,
                                  bytesPerRow: 0, space: uzay, bitmapInfo: bilgi) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(resim, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    /// Doğrusal (linear) ya da genişletilmiş aralıklı renk uzayı mı? PNG/JPG'de bunlar yanlış görünür.
    static func dogrusalMi(_ cs: CGColorSpace?) -> Bool {
        guard let ad = cs?.name as String? else { return false }
        return ad.contains("Linear") || ad.contains("Extended")
    }

    static func sRGBye(_ resim: CGImage, bit: Int = 8) -> CGImage? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: resim.width, height: resim.height, bitsPerComponent: bit,
                                  bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(resim, in: CGRect(x: 0, y: 0, width: resim.width, height: resim.height))
        return ctx.makeImage()
    }

    /// Saydamlık kanalını yok sayan kopya (aynı piksel verisi)
    static func alfasiz(_ r: CGImage) -> CGImage? {
        let yeni: CGImageAlphaInfo
        switch r.alphaInfo {
        case .last, .premultipliedLast: yeni = .noneSkipLast
        case .first, .premultipliedFirst: yeni = .noneSkipFirst
        default: return nil
        }
        guard let cs = r.colorSpace, let veri = r.dataProvider else { return nil }
        let bilgi = (r.bitmapInfo.rawValue & ~CGBitmapInfo.alphaInfoMask.rawValue) | yeni.rawValue
        return CGImage(width: r.width, height: r.height, bitsPerComponent: r.bitsPerComponent, bitsPerPixel: r.bitsPerPixel,
                       bytesPerRow: r.bytesPerRow, space: cs, bitmapInfo: CGBitmapInfo(rawValue: bilgi), provider: veri,
                       decode: r.decode, shouldInterpolate: false, intent: r.renderingIntent)
    }

    /// "foto.png" varsa "foto 2.png", "foto 3.png" ... dener; var olan dosyanın üstüne yazmaz.
    private static let adKilidi = NSLock()
    private static var ayrilanlar = Set<String>()

    static func benzersizAd(_ url: URL) -> URL {
        adKilidi.lock(); defer { adKilidi.unlock() }
        let fm = FileManager.default
        func bos(_ u: URL) -> Bool { !fm.fileExists(atPath: u.path) && !ayrilanlar.contains(u.path) }
        var sonuc = url
        if !bos(url) {
            let klasor = url.deletingLastPathComponent()
            let ad = url.deletingPathExtension().lastPathComponent
            var i = 2
            repeat {
                sonuc = klasor.appendingPathComponent("\(ad) \(i).png")
                i += 1
            } while !bos(sonuc)
        }
        ayrilanlar.insert(sonuc.path)
        return sonuc
    }

    /// Hepsini paralel çevirir. ilerleme(bitti, toplam) ana iş parçacığında çağrılır.
    static func hepsiniCevir(_ dosyalar: [URL], olcek: Double = 1.0, ilerleme: ((Int, Int) -> Void)? = nil) -> [Sonuc] {
        var sonuclar = [Sonuc](repeating: .atlandi, count: dosyalar.count)
        let kilit = NSLock()
        var biten = 0
        DispatchQueue.concurrentPerform(iterations: dosyalar.count) { i in
            let s = autoreleasepool { cevir(dosyalar[i], olcek: olcek) }
            kilit.lock()
            sonuclar[i] = s
            biten += 1
            let b = biten
            kilit.unlock()
            if let ilerleme = ilerleme {
                DispatchQueue.main.async { ilerleme(b, dosyalar.count) }
            }
        }
        return sonuclar
    }
}

// MARK: - TIFF başlığı

enum TIFFBilgi {
    /// TIFF'teki ek kanalların hepsi "belirsiz" mi (ExtraSamples = 0)? Photoshop spot kanallarını böyle yazar.
    static func belirsizEkKanal(_ url: URL) -> Bool {
        guard let d = try? Data(contentsOf: url, options: .alwaysMapped), d.count > 16 else { return false }
        return d.withUnsafeBytes { ham -> Bool in
            let b = ham.bindMemory(to: UInt8.self)
            let le: Bool
            if b[0] == 0x49 && b[1] == 0x49 { le = true } else if b[0] == 0x4D && b[1] == 0x4D { le = false } else { return false }
            func u16(_ i: Int) -> Int? { guard i >= 0, i + 2 <= b.count else { return nil }
                return le ? Int(b[i]) | Int(b[i + 1]) << 8 : Int(b[i]) << 8 | Int(b[i + 1]) }
            func u32(_ i: Int) -> Int? { guard let a = u16(i), let c = u16(i + 2) else { return nil }
                return le ? a | c << 16 : a << 16 | c }
            guard u16(2) == 42, let ifd = u32(4), let n = u16(ifd) else { return false }
            for k in 0..<n {
                let e = ifd + 2 + k * 12
                guard let etiket = u16(e), let adet = u32(e + 4) else { return false }
                if etiket == 338 && adet > 0 {
                    let yer = adet <= 2 ? e + 8 : (u32(e + 8) ?? -1)
                    for j in 0..<adet { guard let v = u16(yer + j * 2), v == 0 else { return false } }
                    return true
                }
            }
            return false
        }
    }
}

// MARK: - Bırakma alanı

final class BirakmaAlani: NSView {
    var birakildi: (([URL]) -> Void)?
    private var ustunde = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 6, dy: 6)
        let yol = NSBezierPath(roundedRect: r, xRadius: 18, yRadius: 18)
        (ustunde ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.secondaryLabelColor.withAlphaComponent(0.05)).setFill()
        yol.fill()
        yol.lineWidth = 2.5
        yol.setLineDash([10, 7], count: 2, phase: 0)
        (ustunde ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor).setStroke()
        yol.stroke()
    }

    private func urller(_ s: NSDraggingInfo) -> [URL] {
        s.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                         options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation {
        guard !urller(s).isEmpty else { return [] }
        ustunde = true
        return .copy
    }
    override func draggingExited(_ s: NSDraggingInfo?) { ustunde = false }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        ustunde = false
        let u = urller(s)
        guard !u.isEmpty else { return false }
        birakildi?(u)
        return true
    }
}

// MARK: - Uygulama

final class Uygulama: NSObject, NSApplicationDelegate {
    var pencere: NSWindow?
    /// İkona bırakılarak açıldıysa: pencere yok, Dock'ta görünmez, iş bitince kapanır
    var arkaPlan = false
    var sonOlcek = 1.0
    let baslik = NSTextField(labelWithString: "Görselleri ya da klasörleri buraya bırak")
    let altYazi = NSTextField(labelWithString: "JPG, PSD, TIFF, HEIC, WebP… yanlarına PNG olarak kaydedilir")
    let durum = NSTextField(labelWithString: "")
    let cubuk = NSProgressIndicator()
    let secButonu = NSButton(title: "Görsel Seç…", target: nil, action: nil)
    var bekleyen: [(urls: [URL], olcek: Double)] = []
    let boyutSecici = NSSegmentedControl(labels: ["Orijinal", "%80", "%50", "%20"], trackingMode: .selectOne, target: nil, action: nil)
    let oranlar: [Double] = [1.0, 0.8, 0.5, 0.2]
    var seciliOlcek: Double { oranlar[max(0, boyutSecici.selectedSegment)] }
    var calisiyor = false
    var yazilanKlasorler = Set<String>()
    var hazir = false

    func applicationDidFinishLaunching(_ n: Notification) {
        hazir = true
        if !bekleyen.isEmpty {
            arkaPlan = true
            isleSiradaki()
        } else {
            normalAc()
        }
    }

    /// Uygulamaya tıklanarak açıldığında: Dock simgesi, menü ve pencere
    func normalAc() {
        arkaPlan = false
        NSApp.setActivationPolicy(.regular)
        if pencere == nil { menuKur(); pencereKur() } else { pencere?.makeKeyAndOrderFront(nil) }
        NSApp.activate(ignoringOtherApps: true)
    }

    // Arka planda çevirirken simgeye tıklanırsa pencereyi aç
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        normalAc()
        return false
    }

    // Uygulama ikonuna ya da Dock'a bırakılan dosyalar
    func application(_ application: NSApplication, open urls: [URL]) {
        // Uygulama ikonuna bırakılanlar her zaman orijinal boyutta çevrilir
        if hazir { isle(urls, olcek: 1.0) } else { bekleyen.append((urls, 1.0)) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    func menuKur() {
        let ana = NSMenu()
        let uygOge = NSMenuItem()
        ana.addItem(uygOge)
        let uyg = NSMenu()
        uyg.addItem(withTitle: "PNG Yap Hakkında", action: #selector(hakkinda), keyEquivalent: "").target = self
        uyg.addItem(.separator())
        uyg.addItem(withTitle: "PNG Yap'ı Gizle", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        uyg.addItem(.separator())
        uyg.addItem(withTitle: "PNG Yap'tan Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        uygOge.submenu = uyg

        let dosyaOge = NSMenuItem()
        ana.addItem(dosyaOge)
        let dosya = NSMenu(title: "Dosya")
        dosya.addItem(withTitle: "Görsel Seç…", action: #selector(sec), keyEquivalent: "o").target = self
        dosya.addItem(withTitle: "Pencereyi Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        dosyaOge.submenu = dosya
        NSApp.mainMenu = ana
    }

    func pencereKur() {
        let pencere = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 384),
                           styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        pencere.title = "PNG Yap"
        pencere.isReleasedWhenClosed = false
        let icerik = NSView(frame: pencere.contentRect(forFrameRect: pencere.frame))
        pencere.contentView = icerik

        let boyutYazi = NSTextField(labelWithString: "Küçült:")
        boyutYazi.font = .systemFont(ofSize: 13)
        boyutYazi.textColor = .secondaryLabelColor
        boyutYazi.sizeToFit()
        boyutSecici.selectedSegment = 0
        boyutSecici.segmentStyle = .rounded
        boyutSecici.sizeToFit()
        let toplamG = boyutYazi.frame.width + 8 + boyutSecici.frame.width
        let bx = (440 - toplamG) / 2
        boyutSecici.frame.origin = NSPoint(x: bx + boyutYazi.frame.width + 8, y: 338)
        boyutYazi.frame.origin = NSPoint(x: bx, y: 338 + (boyutSecici.frame.height - boyutYazi.frame.height) / 2)
        icerik.addSubview(boyutYazi)
        icerik.addSubview(boyutSecici)

        let alan = BirakmaAlani(frame: NSRect(x: 18, y: 92, width: 404, height: 230))
        alan.birakildi = { [weak self] u in guard let self = self else { return }; self.isle(u, olcek: self.seciliOlcek) }
        icerik.addSubview(alan)

        let ikon = NSImageView(frame: NSRect(x: (404 - 96) / 2, y: 120, width: 96, height: 96))
        ikon.image = NSApp.applicationIconImage
        ikon.unregisterDraggedTypes()
        alan.addSubview(ikon)

        baslik.font = .systemFont(ofSize: 15, weight: .semibold)
        baslik.alignment = .center
        baslik.frame = NSRect(x: 10, y: 74, width: 384, height: 22)
        alan.addSubview(baslik)
        altYazi.font = .systemFont(ofSize: 11.5)
        altYazi.textColor = .secondaryLabelColor
        altYazi.alignment = .center
        altYazi.frame = NSRect(x: 10, y: 50, width: 384, height: 18)
        alan.addSubview(altYazi)

        cubuk.frame = NSRect(x: 40, y: 22, width: 324, height: 12)
        cubuk.style = .bar
        cubuk.isIndeterminate = false
        cubuk.isHidden = true
        alan.addSubview(cubuk)

        durum.font = .systemFont(ofSize: 12.5, weight: .medium)
        durum.alignment = .center
        durum.frame = NSRect(x: 18, y: 58, width: 404, height: 20)
        durum.lineBreakMode = .byTruncatingMiddle
        icerik.addSubview(durum)

        secButonu.target = self
        secButonu.action = #selector(sec)
        secButonu.bezelStyle = .rounded
        secButonu.frame = NSRect(x: 160, y: 26, width: 120, height: 30)
        icerik.addSubview(secButonu)

        let imza = NSTextField(labelWithString: "Powered by Feridun Akgüngör")
        imza.font = .systemFont(ofSize: 9.5)
        imza.textColor = .tertiaryLabelColor
        imza.alignment = .center
        imza.frame = NSRect(x: 0, y: 6, width: 440, height: 14)
        icerik.addSubview(imza)

        pencere.center()
        pencere.makeKeyAndOrderFront(nil)
        self.pencere = pencere
    }

    @objc func hakkinda() {
        let yazi = NSMutableAttributedString(string: "Bırakılan görselleri PNG'ye çevirir.",
                                             attributes: [.font: NSFont.systemFont(ofSize: 11),
                                                          .foregroundColor: NSColor.labelColor])
        let p = NSMutableParagraphStyle(); p.alignment = .center
        yazi.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: yazi.length))
        let surum = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        NSApp.orderFrontStandardAboutPanel(options: [.credits: yazi, .applicationVersion: surum, .version: ""])
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func sec() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "PNG Yap"
        let tamamla: (NSApplication.ModalResponse) -> Void = { [weak self] r in
            if r == .OK, let self = self { self.isle(panel.urls, olcek: self.seciliOlcek) }
        }
        if let pencere = pencere { panel.beginSheetModal(for: pencere, completionHandler: tamamla) }
        else { tamamla(panel.runModal()) }
    }

    func isleSiradaki() {
        guard !bekleyen.isEmpty else { return }
        let is_ = bekleyen.removeFirst()
        isle(is_.urls, olcek: is_.olcek)
    }

    func isle(_ urls: [URL], olcek: Double) {
        if !arkaPlan, let p = pencere, !p.isVisible { p.makeKeyAndOrderFront(nil) }
        if calisiyor { bekleyen.append((urls, olcek)); return }
        calisiyor = true
        sonOlcek = olcek
        secButonu.isEnabled = false
        durum.textColor = .secondaryLabelColor
        durum.stringValue = "Görseller aranıyor…"
        DispatchQueue.global(qos: .userInitiated).async {
            let dosyalar = Cevirici.gorselleriTopla(urls)
            DispatchQueue.main.async {
                if dosyalar.isEmpty {
                    self.bitir(tamam: 0, hatalar: [], bos: true)
                    return
                }
                self.cubuk.isHidden = false
                self.cubuk.maxValue = Double(dosyalar.count) + 1   // son adım: Finder'a haber
                self.yazilanKlasorler = Set(dosyalar.map { $0.deletingLastPathComponent().path })
                self.cubuk.doubleValue = 0
                self.durum.stringValue = "Çevriliyor… 0 / \(dosyalar.count)"
                DispatchQueue.global(qos: .userInitiated).async {
                    let s = Cevirici.hepsiniCevir(dosyalar, olcek: olcek) { b, t in
                        self.cubuk.doubleValue = max(self.cubuk.doubleValue, Double(b))
                        self.durum.stringValue = "Çevriliyor… \(Int(self.cubuk.doubleValue)) / \(t)"
                    }
                    var tamam = 0
                    var hatalar: [String] = []
                    for r in s {
                        switch r {
                        case .tamam: tamam += 1
                        case .hata(let u, let neden): hatalar.append("\(u.lastPathComponent): \(neden)")
                        case .atlandi: break
                        }
                    }
                    DispatchQueue.main.async { self.bitir(tamam: tamam, hatalar: hatalar, bos: false) }
                }
            }
        }
    }

    func bitir(tamam: Int, hatalar: [String], bos: Bool) {
        // Dosyalar klasörde: Finder'ın klasörü hemen yenilemesi için haber ver, sonra çubuğu doldur
        for k in yazilanKlasorler { NSWorkspace.shared.noteFileSystemChanged(k) }
        yazilanKlasorler = []
        if bos { cubuk.isHidden = true } else { cubuk.doubleValue = cubuk.maxValue }
        secButonu.isEnabled = true
        calisiyor = false
        if bos {
            durum.textColor = .secondaryLabelColor
            durum.stringValue = "Çevrilecek görsel bulunamadı (PNG'ler atlanır)."
        } else if hatalar.isEmpty {
            durum.textColor = .systemGreen
            durum.stringValue = sonOlcek < 1.0
                ? "✓ Bitti: \(tamam) görsel %\(Int((sonOlcek * 100).rounded())) boyutunda PNG yapıldı"
                : "✓ Bitti: \(tamam) görsel PNG yapıldı"
            NSSound(named: "Glass")?.play()
        } else {
            durum.textColor = .systemOrange
            durum.stringValue = "\(tamam) görsel PNG yapıldı, \(hatalar.count) tanesi yapılamadı"
            let a = NSAlert()
            a.messageText = "\(hatalar.count) görsel çevrilemedi"
            a.informativeText = (tamam > 0 ? "\(tamam) görsel PNG yapıldı.\n\n" : "")
                + hatalar.prefix(12).joined(separator: "\n") + (hatalar.count > 12 ? "\n…" : "")
            if !arkaPlan, let p = pencere {
                a.beginSheetModal(for: p)
            } else {
                NSApp.activate(ignoringOtherApps: true)
                a.runModal()
            }
        }
        if !bekleyen.isEmpty { isleSiradaki(); return }
        if arkaPlan {
            // Ses bitsin, sonra kapan (bu arada yeni görsel bırakılırsa onları da çevir)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if self.arkaPlan && !self.calisiyor && self.bekleyen.isEmpty { NSApp.terminate(nil) }
            }
        }
    }
}

// MARK: - Başlangıç

let argumanlar = Array(CommandLine.arguments.dropFirst())
if argumanlar.first == "--cli" {
    // Komut satırı modu (test için): PNGYap --cli dosya/klasör...
    var yollar = Array(argumanlar.dropFirst())
    var olcek = 1.0
    if yollar.first == "--olcek", yollar.count > 1 { olcek = Double(yollar[1]) ?? 1.0; yollar.removeFirst(2) }
    let urls = yollar.map { URL(fileURLWithPath: $0) }
    let dosyalar = Cevirici.gorselleriTopla(urls)
    let s = Cevirici.hepsiniCevir(dosyalar, olcek: olcek)
    var hataVar = false
    for (i, r) in s.enumerated() {
        switch r {
        case .tamam(let h): print("OK   \(dosyalar[i].path) -> \(h.lastPathComponent)")
        case .hata(let u, let n): print("HATA \(u.path): \(n)"); hataVar = true
        case .atlandi: print("ATLA \(dosyalar[i].path)")
        }
    }
    print("TOPLAM \(dosyalar.count)")
    exit(hataVar ? 1 : 0)
}

let app = NSApplication.shared
let temsilci = Uygulama()
app.delegate = temsilci
app.run()
