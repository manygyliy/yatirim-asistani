// Cebim: telefon paneli (B3 · Zanaat). Sol: dolan telefon, sağ: depolama ve pil. Powered by Feridun Akgüngör
import Cocoa
import QuartzCore

struct MedyaOzeti {
    var hazir = false
    var foto = 0
    var video = 0
    var bayt: Int64 = 0
    var ekran: Int?    // nil: henüz bakılmadı
}

/// Etiket, değer ve altında dolan ince çubuk
final class CubukSatir: NSView {
    let sol = NSTextField(labelWithString: "")
    let sag = NSTextField(labelWithString: "")
    private let iz = CALayer()
    private let dolgu = CALayer()
    private let cubukAlani = NSView()
    private(set) var oran: CGFloat = 0
    private var renk: NSColor = Renk.su
    private var cubuklu: NSLayoutConstraint!
    private var cubuksuz: NSLayoutConstraint!
    /// Çubuk yoksa satır yazıya göre ortalanır
    var cubukVar = true {
        didSet {
            cubukAlani.isHidden = !cubukVar
            cubuklu.isActive = cubukVar; cubuksuz.isActive = !cubukVar
        }
    }

    init(_ etiket: String) {
        super.init(frame: .zero)
        sol.stringValue = etiket
        sol.font = .systemFont(ofSize: 13)
        sol.textColor = Renk.ikincil
        sag.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        sag.alignment = .right
        sag.lineBreakMode = .byTruncatingTail
        cubukAlani.wantsLayer = true
        cubukAlani.layer?.addSublayer(iz)
        cubukAlani.layer?.addSublayer(dolgu)
        iz.cornerRadius = 1.5; dolgu.cornerRadius = 1.5
        dolgu.anchorPoint = CGPoint(x: 0, y: 0.5)
        for v in [sol, sag, cubukAlani] as [NSView] { addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            sol.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            sol.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            sag.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            sag.firstBaselineAnchor.constraint(equalTo: sol.firstBaselineAnchor),
            sag.leadingAnchor.constraint(greaterThanOrEqualTo: sol.trailingAnchor, constant: 12),
            cubukAlani.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            cubukAlani.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            cubukAlani.topAnchor.constraint(equalTo: sol.bottomAnchor, constant: 8),
            cubukAlani.heightAnchor.constraint(equalToConstant: 3),
        ])
        cubuklu = bottomAnchor.constraint(equalTo: cubukAlani.bottomAnchor, constant: 11)
        cubuksuz = bottomAnchor.constraint(equalTo: sol.bottomAnchor, constant: 11)
        cubuklu.isActive = true
        sag.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        sol.setContentCompressionResistancePriority(.defaultHigh + 1, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() { renkler() }
    private func renkler() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            iz.backgroundColor = Renk.dinamik(Renk.hex(0xE6ECED), Renk.hex(0x2D3337)).cgColor
            dolgu.backgroundColor = renk.cgColor
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let b = cubukAlani.bounds
        iz.frame = b
        dolgu.bounds = CGRect(x: 0, y: 0, width: b.width * oran, height: b.height)
        dolgu.position = CGPoint(x: 0, y: b.midY)
        CATransaction.commit()
    }

    func ayarla(_ deger: NSAttributedString, oran yeni: CGFloat?, renk r: NSColor, gecikme: Double) {
        sag.attributedStringValue = deger
        renk = r
        renkler()
        cubukVar = yeni != nil
        let eski = oran
        oran = max(0, min(1, yeni ?? 0))
        needsLayout = true
        layoutSubtreeIfNeeded()
        guard !hareketAzalt, eski != oran, cubukAlani.bounds.width > 0 else { return }
        let a = CABasicAnimation(keyPath: "bounds.size.width")
        a.fromValue = cubukAlani.bounds.width * eski
        a.toValue = cubukAlani.bounds.width * oran
        a.duration = 1.2
        a.beginTime = CACurrentMediaTime() + gecikme
        a.fillMode = .backwards
        a.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        dolgu.add(a, forKey: "doldur")
    }
}

/// Beyaz, ince kenarlı yuvarlak kart
final class Kart: NSView {
    let yigin = NSStackView()
    init(_ satirlar: [NSView]) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        yigin.orientation = .vertical; yigin.alignment = .width; yigin.spacing = 0
        for (i, s) in satirlar.enumerated() {
            yigin.addArrangedSubview(s)
            if i < satirlar.count - 1 {
                let c = AyiriciCizgi()
                yigin.addArrangedSubview(c)
            }
        }
        addSubview(yigin); yigin.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            yigin.leadingAnchor.constraint(equalTo: leadingAnchor), yigin.trailingAnchor.constraint(equalTo: trailingAnchor),
            yigin.topAnchor.constraint(equalTo: topAnchor), yigin.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Renk.kart.cgColor
        layer?.borderColor = Renk.dinamik(Renk.hex(0xE1E8E6), Renk.hex(0x2E3439)).cgColor
        layer?.borderWidth = 1
    }
}

final class AyiriciCizgi: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame); wantsLayer = true
        heightAnchor.constraint(equalToConstant: 1).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Renk.dinamik(Renk.hex(0xEEF2F3), Renk.hex(0x2A2F33)).cgColor }
}

/// Düz renkli yuvarlak düğme
final class PanelDugmesi: NSButton {
    let birincil: Bool
    private(set) var metin: String
    init(_ baslik: String, birincil: Bool) {
        self.birincil = birincil
        metin = baslik
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 9
        font = .systemFont(ofSize: 13, weight: .semibold)
        heightAnchor.constraint(equalToConstant: 38).isActive = true
        renkler()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: NSSize {
        let g = (metin as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width
        return NSSize(width: ceil(g) + 34, height: 38)
    }
    func metinAyarla(_ m: String) { metin = m; renkler(); invalidateIntrinsicContentSize() }
    override var isEnabled: Bool { didSet { alphaValue = isEnabled ? 1 : 0.55; if isEnabled != oldValue { renkler() } } }
    override func viewDidChangeEffectiveAppearance() { renkler() }
    func renkler() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            // Kapalıyken koyu zeminde yazı okunmaz: ikincil renkler
            let birincil = self.birincil && isEnabled
            let zemin = birincil ? Renk.dinamik(Renk.hex(0x14201D), Renk.hex(0xE9EFEC)) : Renk.dinamik(Renk.hex(0xE4EBE8), Renk.hex(0x2A3034))
            let yazi = birincil ? Renk.dinamik(.white, Renk.hex(0x14201D)) : NSColor.labelColor
            layer?.backgroundColor = zemin.cgColor
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let renk = yazi.usingColorSpace(.sRGB) ?? yazi
            attributedTitle = NSAttributedString(string: metin, attributes: [.foregroundColor: renk, .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .paragraphStyle: p])
        }
        setAccessibilityLabel(metin)
    }
}

final class TelefonPaneli: NSView {
    var fotograflaraGit: (() -> Void)?
    var ekranaGit: (() -> Void)?

    let telefon = SiviTelefon(sekil: .telefon)
    private let yuzde = NSTextField(labelWithString: "")
    private let doluYazi = NSTextField(labelWithString: "DOLU")
    private let altYazi = NSTextField(labelWithString: "")
    let adEtiket = NSTextField(labelWithString: "")
    private let modelEtiket = NSTextField(labelWithString: "")
    private let bosSatir = CubukSatir("Boş alan")
    private let fotoSatir = CubukSatir("Fotoğraf ve video")
    private let digerSatir = CubukSatir("Diğer")
    private let sarjSatir = CubukSatir("Şarj")
    private let saglikSatir = CubukSatir("Sağlık")
    private let fotoDugme = PanelDugmesi("Fotoğrafları aç", birincil: true)
    private let ekranDugme = PanelDugmesi("Ekran fotoğrafları", birincil: false)
    private let not = NSTextField(wrappingLabelWithString: "")
    private var gosterildi = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Telefonun içindeki yüzde
        yuzde.font = .monospacedDigitSystemFont(ofSize: 32, weight: .bold)
        yuzde.textColor = .white
        yuzde.alignment = .center
        doluYazi.font = .systemFont(ofSize: 11, weight: .medium)
        doluYazi.textColor = NSColor.white.withAlphaComponent(0.85)
        doluYazi.alignment = .center
        let doluAttr = NSMutableAttributedString(string: "DOLU", attributes: [.kern: 0.6, .font: doluYazi.font!, .foregroundColor: doluYazi.textColor!])
        doluYazi.attributedStringValue = doluAttr
        altYazi.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        altYazi.textColor = Renk.ucuncul
        altYazi.alignment = .center

        adEtiket.font = .systemFont(ofSize: 26, weight: .bold)
        adEtiket.lineBreakMode = .byTruncatingTail
        modelEtiket.font = .systemFont(ofSize: 13)
        modelEtiket.textColor = Renk.ikincil

        let depoBaslik = Self.bolumBasligi("DEPOLAMA")
        let pilBaslik = Self.bolumBasligi("PİL")
        let depoKart = Kart([bosSatir, fotoSatir, digerSatir])
        let pilKart = Kart([sarjSatir, saglikSatir])
        fotoDugme.target = self; fotoDugme.action = #selector(fotoTik)
        ekranDugme.target = self; ekranDugme.action = #selector(ekranTik)
        let dugmeler = NSStackView(views: [fotoDugme, ekranDugme])
        dugmeler.orientation = .horizontal; dugmeler.spacing = 10
        not.font = .systemFont(ofSize: 11)
        not.textColor = Renk.ucuncul
        not.isHidden = true

        let baslikYigin = NSStackView(views: [adEtiket, modelEtiket])
        baslikYigin.orientation = .vertical; baslikYigin.alignment = .leading; baslikYigin.spacing = 4
        let sag = NSStackView(views: [baslikYigin, depoBaslik, depoKart, pilBaslik, pilKart, not, dugmeler])
        sag.orientation = .vertical; sag.alignment = .leading; sag.spacing = 14
        sag.setCustomSpacing(18, after: baslikYigin)
        sag.setCustomSpacing(18, after: depoKart)
        sag.setCustomSpacing(18, after: pilKart)
        for k in [depoKart, pilKart] { k.widthAnchor.constraint(equalTo: sag.widthAnchor).isActive = true }
        not.widthAnchor.constraint(equalTo: sag.widthAnchor).isActive = true

        let solYigin = NSView()
        for v in [telefon, altYazi] as [NSView] { solYigin.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        for v in [yuzde, doluYazi] as [NSView] { telefon.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }

        let grup = NSView()
        for v in [solYigin, sag] as [NSView] { grup.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(grup); grup.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            telefon.widthAnchor.constraint(equalToConstant: 204),
            telefon.heightAnchor.constraint(equalToConstant: 418),
            telefon.topAnchor.constraint(equalTo: solYigin.topAnchor),
            telefon.leadingAnchor.constraint(equalTo: solYigin.leadingAnchor),
            telefon.trailingAnchor.constraint(equalTo: solYigin.trailingAnchor),
            altYazi.topAnchor.constraint(equalTo: telefon.bottomAnchor, constant: 16),
            altYazi.centerXAnchor.constraint(equalTo: telefon.centerXAnchor),
            altYazi.bottomAnchor.constraint(equalTo: solYigin.bottomAnchor),
            yuzde.centerXAnchor.constraint(equalTo: telefon.centerXAnchor),
            yuzde.topAnchor.constraint(equalTo: telefon.topAnchor, constant: 172),
            doluYazi.centerXAnchor.constraint(equalTo: telefon.centerXAnchor),
            doluYazi.topAnchor.constraint(equalTo: yuzde.bottomAnchor, constant: 0),

            solYigin.leadingAnchor.constraint(equalTo: grup.leadingAnchor),
            solYigin.centerYAnchor.constraint(equalTo: grup.centerYAnchor),
            solYigin.topAnchor.constraint(greaterThanOrEqualTo: grup.topAnchor),
            sag.leadingAnchor.constraint(equalTo: solYigin.trailingAnchor, constant: 48),
            sag.trailingAnchor.constraint(equalTo: grup.trailingAnchor),
            sag.widthAnchor.constraint(equalToConstant: 400),
            sag.centerYAnchor.constraint(equalTo: grup.centerYAnchor),
            sag.topAnchor.constraint(greaterThanOrEqualTo: grup.topAnchor),
            grup.heightAnchor.constraint(greaterThanOrEqualTo: solYigin.heightAnchor),
            grup.heightAnchor.constraint(greaterThanOrEqualTo: sag.heightAnchor),

            grup.centerXAnchor.constraint(equalTo: centerXAnchor),
            grup.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 8),
            grup.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            grup.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 36),
        ])
        let h = grup.heightAnchor.constraint(equalToConstant: 0); h.priority = .defaultLow; h.isActive = true
        self.grup = grup
    }
    private var grup: NSView?

    /// Test için: grubun panel içinde ortalanıp ortalanmadığı (sol, sağ, üst, alt boşluklar)
    func yerlesim() -> String {
        guard let g = grup else { return "-" }
        let f = g.frame, b = bounds
        let y = yuzde.convert(yuzde.bounds, to: telefon), t = telefon.bounds
        return String(format: "sol=%.1f sag=%.1f alt=%.1f ust=%.1f yuzdeSol=%.1f yuzdeSag=%.1f", f.minX, b.maxX - f.maxX, f.minY, b.maxY - f.maxY, y.minX, t.maxX - y.maxX)
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func bolumBasligi(_ s: String) -> NSTextField {
        let t = NSTextField(labelWithString: s)
        t.attributedStringValue = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .kern: 0.8, .foregroundColor: Renk.ucuncul])
        return t
    }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Renk.zemin.cgColor }

    @objc private func fotoTik() { fotograflaraGit?() }
    @objc private func ekranTik() { ekranaGit?() }

    private func deger(_ s: String, vurgu: Bool = false, ek: String? = nil) -> NSAttributedString {
        let f = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let m = NSMutableAttributedString(string: s, attributes: [.font: f, .foregroundColor: vurgu ? Renk.vurgu : NSColor.labelColor])
        if let e = ek { m.append(NSAttributedString(string: e, attributes: [.font: f, .foregroundColor: Renk.vurgu])) }
        return m
    }
    private func soluk(_ s: String) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: Renk.ucuncul])
    }

    /// Paneli bilgilerle doldurur. ozet nil: alan ve pil okunamadı (yalnızca fotoğraf bilgisi var)
    /// gorunur: panel şu an ekranda. Değilse sıvı boş bekler; ilk görünüşte boştan dolar.
    func goster(ozet: TelefonOzeti?, medya: MedyaOzeti, yedekAd: String?, gorunur: Bool = true) {
        adEtiket.stringValue = ozet?.ad ?? yedekAd ?? "iPhone"
        var model: [String] = []
        if let m = ozet?.model { model.append(m) }
        if let v = ozet?.iosSurumu { model.append("iOS \(v)") }
        modelEtiket.stringValue = model.isEmpty ? "Kabloyla bağlı" : model.joined(separator: "  ·  ")

        let ilk = gorunur && !gosterildi
        if gorunur { gosterildi = true }
        let toplam = ozet?.toplamBayt ?? 0
        let bos = ozet?.bosBayt ?? 0
        let alanVar = toplam > 0
        let dolu = max(0, toplam - bos)
        let fotoB = medya.hazir ? medya.bayt : 0
        let diger = max(0, dolu - fotoB)
        let doluluk = alanVar ? CGFloat(dolu) / CGFloat(toplam) : 0
        if gorunur {
            let bostan = telefon.doluluk == 0 && doluluk > 0
            telefon.ayarla(doluluk: doluluk, fotoPay: dolu > 0 ? CGFloat(min(fotoB, dolu)) / CGFloat(dolu) : 0, animasyonlu: true)
            SiviTelefon.yaziyiDolumdanSonraGoster([yuzde, doluYazi], dolum: bostan)
        }
        // Yazı suyun üstünde kalıyorsa (telefon az doluysa) koyu yaz
        let suda = doluluk >= 0.58
        yuzde.textColor = suda ? .white : Renk.cerceve
        doluYazi.attributedStringValue = NSAttributedString(string: "DOLU", attributes: [.kern: 0.6, .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                                                                                        .foregroundColor: suda ? NSColor.white.withAlphaComponent(0.85) : Renk.ikincil])
        yuzde.stringValue = alanVar ? "%\(Int((doluluk * 100).rounded()))" : ""
        doluYazi.isHidden = !alanVar
        if alanVar, let k = ozet?.etiketKapasite {
            altYazi.stringValue = "\(Boyut.gb(dolu)) / \(k >= 1024 ? "\(k / 1024) TB" : "\(k) GB")"
        } else { altYazi.stringValue = "" }

        if alanVar {
            bosSatir.ayarla(deger(Boyut.yaz(bos), vurgu: true), oran: CGFloat(bos) / CGFloat(toplam), renk: Renk.hex(0x9FB3AE), gecikme: 0.3)
            digerSatir.ayarla(deger(Boyut.yaz(diger)), oran: CGFloat(diger) / CGFloat(toplam), renk: Renk.su, gecikme: 0.42)
        } else {
            bosSatir.ayarla(soluk("Okunamadı"), oran: nil, renk: Renk.su, gecikme: 0)
            digerSatir.ayarla(soluk("Okunamadı"), oran: nil, renk: Renk.su, gecikme: 0)
        }
        if medya.hazir {
            let ogeSayisi = "\(Boyut.yaz(fotoB))  ·  \(Bicim.sayi(medya.foto + medya.video)) öğe"
            fotoSatir.ayarla(deger(ogeSayisi), oran: alanVar ? CGFloat(fotoB) / CGFloat(toplam) : nil, renk: Renk.foto, gecikme: 0.36)
        } else {
            fotoSatir.ayarla(soluk("Okunuyor…"), oran: nil, renk: Renk.foto, gecikme: 0)
        }
        if let p = ozet?.pilYuzde {
            sarjSatir.ayarla(deger("%\(p)", ek: ozet?.sarjOluyor == true ? "  ·  şarjda" : nil), oran: CGFloat(p) / 100, renk: Renk.su, gecikme: 0.48)
        } else {
            sarjSatir.ayarla(soluk("Okunamadı"), oran: nil, renk: Renk.su, gecikme: 0)
        }
        if let s = ozet?.pilSagligi {
            let dongu = ozet?.dongu.map { "  ·  \(Bicim.sayi($0)) döngü" } ?? ""
            saglikSatir.ayarla(deger("%\(s)\(dongu)"), oran: CGFloat(s) / 100, renk: Renk.foto, gecikme: 0.54)
        } else if let d = ozet?.dongu {
            saglikSatir.ayarla(deger("\(Bicim.sayi(d)) döngü"), oran: nil, renk: Renk.foto, gecikme: 0)
        } else {
            saglikSatir.ayarla(soluk(ozet == nil ? "Okunamadı" : "Bu iPhone göstermiyor"), oran: nil, renk: Renk.foto, gecikme: 0)
        }
        if ozet == nil && medya.hazir {
            not.stringValue = "Telefonun alan ve pil bilgisi okunamadı. Kabloyu çıkarıp yeniden takmayı ya da telefonda \"Güven\"e dokunmayı dene."
            not.isHidden = false
        } else { not.isHidden = true }
        if let e = medya.ekran { ekranDugme.metinAyarla(e > 0 ? "\(Bicim.sayi(e)) ekran fotoğrafı" : "Ekran fotoğrafı yok") }
        else { ekranDugme.metinAyarla("Ekran fotoğrafları") }
        fotoDugme.isEnabled = medya.hazir
        ekranDugme.isEnabled = medya.hazir
        if ilk && !hareketAzalt { girisAnimasyonu() }
    }

    private func girisAnimasyonu() {
        for (i, v) in [bosSatir, fotoSatir, digerSatir, sarjSatir, saglikSatir].enumerated() {
            v.wantsLayer = true
            let op = CABasicAnimation(keyPath: "opacity"); op.fromValue = 0; op.toValue = 1
            let x = CABasicAnimation(keyPath: "transform.translation.x"); x.fromValue = 12; x.toValue = 0
            let g = CAAnimationGroup(); g.animations = [op, x]; g.duration = 0.6
            g.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
            g.beginTime = CACurrentMediaTime() + Double(i) * 0.06; g.fillMode = .backwards
            v.layer?.add(g, forKey: "giris")
        }
    }
}
