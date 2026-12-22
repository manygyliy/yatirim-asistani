// Cebim: tam yedek (Apple'ın Finder için kullandığı AppleMobileBackup aracıyla), yedek şifresi ve Yedek / Dışa Aktar sayfaları.
// Powered by Feridun Akgüngör
import Cocoa

/// macOS'taki AppleMobileBackup aracını çalıştırır
final class YedekAraci {
    static var yol: String? {
        if let p = ProcessInfo.processInfo.environment["CEBIM_YEDEK_ARACI"] { return p }
        let adaylar = ["/Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/Versions/A/AppleMobileDeviceHelper.app/Contents/Resources/AppleMobileBackup",
                       "/System/Library/PrivateFrameworks/MobileDevice.framework/Versions/A/AppleMobileDeviceHelper.app/Contents/Resources/AppleMobileBackup"]
        return adaylar.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private var surec: Process?
    var calisiyor: Bool { surec?.isRunning == true }

    /// satir: aracın yazdığı her satır (şifre içermez; şifre yalnız argümanda)
    func calistir(_ arg: [String], satir: @escaping (String) -> Void, bitti: @escaping (Int32, [String]) -> Void) {
        guard let yol = Self.yol else { bitti(-1, ["Yedekleme aracı bu Mac'te bulunamadı."]); return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: yol)
        p.arguments = arg
        let boru = Pipe()
        p.standardOutput = boru; p.standardError = boru
        var son: [String] = []
        let kilit = NSLock()
        boru.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            guard !d.isEmpty, let s = String(data: d, encoding: .utf8) else { return }
            for l in s.split(whereSeparator: \.isNewline).map(String.init) where !l.isEmpty {
                kilit.lock(); son.append(l); if son.count > 30 { son.removeFirst() }; kilit.unlock()
                DispatchQueue.main.async { satir(l) }
            }
        }
        p.terminationHandler = { [weak self] s in
            boru.fileHandleForReading.readabilityHandler = nil
            kilit.lock(); let k = son; kilit.unlock()
            DispatchQueue.main.async { self?.surec = nil; bitti(s.terminationStatus, k) }
        }
        do { try p.run(); surec = p } catch { bitti(-1, [error.localizedDescription]) }
    }

    func durdur() { surec?.interrupt(); DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.surec?.terminate() } }

    func yedekle(_ kimlik: String, satir: @escaping (String) -> Void, bitti: @escaping (Int32, [String]) -> Void) {
        calistir(["--backup", "--target", kimlik], satir: satir, bitti: bitti)
    }

    /// Yedek şifresi koy, değiştir ya da kaldır (yeni boşsa kaldırır). Şifreler hiçbir yere yazılmaz.
    func sifre(_ kimlik: String, eski: String, yeni: String, bitti: @escaping (Int32, [String]) -> Void) {
        var a = ["-C", eski]
        if !yeni.isEmpty { a += ["-P", yeni] }
        a += ["-t", kimlik, "-N"]
        calistir(a, satir: { _ in }, bitti: bitti)
    }
}

// MARK: - Ortak görünüm parçaları

/// Simge, başlık, açıklama ve sağda bir düğme ya da anahtar olan kart satırı
final class EylemSatiri: NSView {
    let simge = NSImageView()
    let baslik = NSTextField(labelWithString: "")
    let aciklama = NSTextField(labelWithString: "")
    var sag: NSView?

    init(_ b: String, _ a: String, simgeler: [String], sag: NSView?) {
        super.init(frame: .zero)
        simge.image = simgeler.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }.first
        simge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        simge.contentTintColor = Renk.vurgu
        baslik.stringValue = b
        baslik.font = .systemFont(ofSize: 13, weight: .semibold)
        aciklama.stringValue = a
        aciklama.font = .systemFont(ofSize: 11.5)
        aciklama.textColor = Renk.ucuncul
        aciklama.lineBreakMode = .byTruncatingTail
        let yazi = NSStackView(views: [baslik, aciklama])
        yazi.orientation = .vertical; yazi.alignment = .leading; yazi.spacing = 2
        self.sag = sag
        for v in ([simge, yazi] as [NSView]) + (sag.map { [$0] } ?? []) { addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        var k = [
            heightAnchor.constraint(greaterThanOrEqualToConstant: 58),
            simge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            simge.centerYAnchor.constraint(equalTo: centerYAnchor),
            simge.widthAnchor.constraint(equalToConstant: 22),
            yazi.leadingAnchor.constraint(equalTo: simge.trailingAnchor, constant: 12),
            yazi.centerYAnchor.constraint(equalTo: centerYAnchor),
            yazi.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 10),
        ]
        if let s = sag {
            k += [s.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14), s.centerYAnchor.constraint(equalTo: centerYAnchor),
                  yazi.trailingAnchor.constraint(lessThanOrEqualTo: s.leadingAnchor, constant: -12)]
            s.setContentCompressionResistancePriority(.required, for: .horizontal)
        } else { k.append(yazi.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14)) }
        NSLayoutConstraint.activate(k)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Uyarı kutusu ve altında bir düğme (Tam Disk Erişimi, yedek yok…)
final class UyariAlani: NSView {
    let kutu = YorumKutusu()
    let dugme: PanelDugmesi
    init(dugme d: String) {
        dugme = PanelDugmesi(d, birincil: false)
        super.init(frame: .zero)
        let y = NSStackView(views: [kutu, dugme])
        y.orientation = .vertical; y.alignment = .leading; y.spacing = 8
        addSubview(y); y.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            y.leadingAnchor.constraint(equalTo: leadingAnchor), y.trailingAnchor.constraint(equalTo: trailingAnchor),
            y.topAnchor.constraint(equalTo: topAnchor), y.bottomAnchor.constraint(equalTo: bottomAnchor),
            kutu.widthAnchor.constraint(equalTo: y.widthAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Ortada sabit genişlikte dikey sayfa
class SayfaPaneli: NSView {
    let baslik = NSTextField(labelWithString: "")
    let alt = NSTextField(labelWithString: "")
    let yigin = NSStackView()
    private var grup: NSView { yigin }

    init(_ b: String) {
        super.init(frame: .zero)
        wantsLayer = true
        baslik.stringValue = b
        baslik.font = .systemFont(ofSize: 26, weight: .bold)
        alt.font = .systemFont(ofSize: 13)
        alt.textColor = Renk.ikincil
        alt.lineBreakMode = .byTruncatingTail
        let ust = NSStackView(views: [baslik, alt])
        ust.orientation = .vertical; ust.alignment = .leading; ust.spacing = 4
        yigin.orientation = .vertical; yigin.alignment = .leading; yigin.spacing = 14
        yigin.addArrangedSubview(ust)
        yigin.setCustomSpacing(20, after: ust)
        addSubview(yigin); yigin.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            yigin.widthAnchor.constraint(equalToConstant: 560),
            yigin.centerXAnchor.constraint(equalTo: centerXAnchor),
            yigin.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 8),
            yigin.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 36),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func ekle(_ v: NSView, tamGenislik: Bool = true, sonrakiBosluk: CGFloat? = nil) {
        yigin.addArrangedSubview(v)
        if tamGenislik { v.widthAnchor.constraint(equalTo: yigin.widthAnchor).isActive = true }
        if let s = sonrakiBosluk { yigin.setCustomSpacing(s, after: v) }
    }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Renk.zemin.cgColor }

    func yerlesim() -> String {
        let f = grup.frame, b = bounds
        return String(format: "sol=%.1f sag=%.1f alt=%.1f ust=%.1f", f.minX, b.maxX - f.maxX, f.minY, b.maxY - f.maxY)
    }
}

func tamDiskErisiminiAc() {
    let adresler = ["x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"]
    for a in adresler { if let u = URL(string: a), NSWorkspace.shared.open(u) { return } }
}

// MARK: - Yedek sayfası

final class YedekPaneli: SayfaPaneli {
    let erisim = UyariAlani(dugme: "Tam Disk Erişimi'ni aç")
    let yedekleDugme = PanelDugmesi("Şimdi yedekle", birincil: true)
    let sifreDugme = PanelDugmesi("Şifre koy", birincil: false)
    let durdurDugme = PanelDugmesi("Durdur", birincil: false)
    private let sonSatir = CubukSatir("Son yedek")
    private let sifreSatir = CubukSatir("Şifreleme")
    private let ilerleme = NSProgressIndicator()
    private let ilerlemeYazi = NSTextField(labelWithString: "")
    private let ilerlemeAlani = NSView()
    private let not = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init("Yedek")
        alt.stringValue = "Telefonun tamamı bu Mac'e, Finder'ın yedeği gibi"
        erisim.kutu.ayarla(Yorum(ton: .orta, baslik: "Cebim'in yedek klasörünü okuması için izin gerekiyor",
                                 aciklama: "Sistem Ayarları › Gizlilik ve Güvenlik › Tam Disk Erişimi'nde Cebim'i aç. Yedek almak buna gerek duymaz; yedekleri listelemek ve dışa aktarmak için gerekir."))
        erisim.dugme.target = self; erisim.dugme.action = #selector(erisimTik)
        ilerleme.style = .bar; ilerleme.isIndeterminate = true
        ilerlemeYazi.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        ilerlemeYazi.textColor = Renk.ikincil
        for v in [ilerleme, ilerlemeYazi] as [NSView] { ilerlemeAlani.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            ilerleme.leadingAnchor.constraint(equalTo: ilerlemeAlani.leadingAnchor), ilerleme.trailingAnchor.constraint(equalTo: ilerlemeAlani.trailingAnchor),
            ilerleme.topAnchor.constraint(equalTo: ilerlemeAlani.topAnchor),
            ilerlemeYazi.topAnchor.constraint(equalTo: ilerleme.bottomAnchor, constant: 4),
            ilerlemeYazi.leadingAnchor.constraint(equalTo: ilerlemeAlani.leadingAnchor),
            ilerlemeYazi.trailingAnchor.constraint(lessThanOrEqualTo: ilerlemeAlani.trailingAnchor),
            ilerlemeYazi.bottomAnchor.constraint(equalTo: ilerlemeAlani.bottomAnchor),
        ])
        ilerlemeAlani.isHidden = true
        durdurDugme.isHidden = true
        let dugmeler = NSStackView(views: [yedekleDugme, sifreDugme, durdurDugme])
        dugmeler.orientation = .horizontal; dugmeler.spacing = 10
        not.font = .systemFont(ofSize: 11); not.textColor = Renk.ucuncul
        not.stringValue = "Yedek, telefondaki dolu alan kadar yer kaplar. Şifreli yedekte arama geçmişi, Sağlık ve kayıtlı parolalar da bulunur. Şifreyi unutursan yedek açılamaz."
        ekle(erisim, sonrakiBosluk: 18)
        ekle(bolumBasligi("TAM YEDEK"), tamGenislik: false)
        ekle(Kart([sonSatir, sifreSatir]))
        ekle(ilerlemeAlani)
        ekle(dugmeler, tamGenislik: false, sonrakiBosluk: 8)
        ekle(not)
    }
    required init?(coder: NSCoder) { fatalError() }

    var erisimAc: (() -> Void)?
    @objc private func erisimTik() { tamDiskErisiminiAc(); erisimAc?() }

    func goster(yedek: YedekBilgisi?, erisimVar: Bool, telefonVar: Bool, aracVar: Bool) {
        erisim.isHidden = erisimVar
        if let y = yedek {
            var p: [String] = []
            if let t = y.tarih { p.append(Html.tamFormat.string(from: t)) }
            if let b = y.boyut { p.append(Boyut.yaz(b)) }
            sonSatir.ayarla(degerYazi(p.joined(separator: "  ·  ")), oran: nil, renk: Renk.su, gecikme: 0)
            sifreSatir.ayarla(degerYazi(y.sifreli ? "Açık" : "Kapalı", renk: y.sifreli ? Renk.vurgu : .labelColor, ek: y.sifreli ? "  ·  şifreli yedek" : "  ·  şifresiz yedek"),
                              oran: nil, renk: Renk.su, gecikme: 0)
            sifreDugme.metinAyarla(y.sifreli ? "Şifreyi kaldır" : "Şifre koy")
        } else {
            sonSatir.ayarla(solukYazi(erisimVar ? "Bu telefonun yedeği yok" : "İzin verilince görünür"), oran: nil, renk: Renk.su, gecikme: 0)
            sifreSatir.ayarla(solukYazi("Bilinmiyor"), oran: nil, renk: Renk.su, gecikme: 0)
            sifreDugme.metinAyarla("Şifre koy")
        }
        sifreSatir.isHidden = false
        let mesgul = !durdurDugme.isHidden
        yedekleDugme.isEnabled = telefonVar && aracVar && !mesgul
        sifreDugme.isEnabled = telefonVar && aracVar && !mesgul
        if !aracVar { not.stringValue = "Bu Mac'te Apple'ın yedekleme aracı bulunamadı." }
    }

    func ilerlemeGoster(_ metin: String?, oran: Double? = nil) {
        let acik = metin != nil
        ilerlemeAlani.isHidden = !acik
        durdurDugme.isHidden = !acik
        yedekleDugme.isEnabled = !acik
        sifreDugme.isEnabled = !acik
        if let o = oran { ilerleme.isIndeterminate = false; ilerleme.doubleValue = o * 100 } else { ilerleme.isIndeterminate = true }
        if acik { ilerleme.startAnimation(nil) } else { ilerleme.stopAnimation(nil) }
        ilerlemeYazi.stringValue = metin ?? ""
    }
}

// MARK: - Dışa aktar sayfası

final class AktarPaneli: SayfaPaneli {
    let erisim = UyariAlani(dugme: "Tam Disk Erişimi'ni aç")
    let yedekYok = YorumKutusu()
    private(set) var satirlar: [AktarimTuru: (EylemSatiri, PanelDugmesi)] = [:]
    var aktar: ((AktarimTuru) -> Void)?

    init() {
        super.init("Dışa Aktar")
        alt.stringValue = "Yedekten Mac'e"
        erisim.kutu.ayarla(Yorum(ton: .orta, baslik: "Yedekleri okumak için izin gerekiyor",
                                 aciklama: "Sistem Ayarları › Gizlilik ve Güvenlik › Tam Disk Erişimi'nde Cebim'i aç, sonra Cebim'i kapatıp yeniden aç."))
        erisim.dugme.target = self; erisim.dugme.action = #selector(erisimTik)
        yedekYok.ayarla(Yorum(ton: .bilinmiyor, baslik: "Önce bu telefonun yedeğini al", aciklama: "Aktarılanlar son yedekten okunur. Yedek sayfasından \"Şimdi yedekle\"ye bas."))
        var gorunumler: [NSView] = []
        for t in AktarimTuru.allCases {
            let d = PanelDugmesi("Aktar", birincil: false)
            d.target = self; d.action = #selector(tik(_:)); d.identifier = NSUserInterfaceItemIdentifier(t.rawValue)
            let s = EylemSatiri(t.ad, t.aciklama, simgeler: t.simgeler, sag: d)
            satirlar[t] = (s, d)
            gorunumler.append(s)
        }
        ekle(erisim, sonrakiBosluk: 18)
        ekle(yedekYok, sonrakiBosluk: 18)
        ekle(bolumBasligi("NELER AKTARILSIN"), tamGenislik: false)
        ekle(Kart(gorunumler))
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func erisimTik() { tamDiskErisiminiAc() }
    @objc private func tik(_ d: NSButton) { if let r = d.identifier?.rawValue, let t = AktarimTuru(rawValue: r) { aktar?(t) } }

    func goster(yedek: YedekBilgisi?, erisimVar: Bool) {
        erisim.isHidden = erisimVar
        yedekYok.isHidden = !erisimVar || yedek != nil
        if let y = yedek {
            alt.stringValue = "Son yedekten: \(y.tarih.map { Html.tamFormat.string(from: $0) } ?? "?")  ·  \(y.sifreli ? "şifreli" : "şifresiz")"
        } else { alt.stringValue = "Yedekten Mac'e" }
        for (t, (s, d)) in satirlar {
            let olur = yedek != nil && (!t.sifreliGerekir || yedek?.sifreli == true)
            d.isEnabled = olur
            s.aciklama.stringValue = t.sifreliGerekir && yedek != nil && yedek?.sifreli != true ? "Yalnız şifreli yedekte olur: Yedek sayfasından şifre koyup yeniden yedekle" : t.aciklama
        }
    }
}
