// Cebim: doluluğu kadar suyla dolan, dalgalanan telefon çizimi. Powered by Feridun Akgüngör
import Cocoa
import QuartzCore

enum Renk {
    static func dinamik(_ acik: NSColor, _ koyu: NSColor) -> NSColor {
        NSColor(name: nil) { g in g.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? koyu : acik }
    }
    static func hex(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((h >> 16) & 0xff) / 255, green: CGFloat((h >> 8) & 0xff) / 255, blue: CGFloat(h & 0xff) / 255, alpha: a)
    }
    static let su = hex(0x1BA88C)
    static let suAcik = hex(0x7FD8C4)
    static let suKoyu = hex(0x11806B)
    static let foto = hex(0x0D6A59)
    static let vurgu = dinamik(hex(0x0F7A65), hex(0x3FD0AE))
    static let cerceve = dinamik(hex(0x15202B), hex(0xC9D3D8))
    static let ekranIci = dinamik(.white, hex(0x1B2024))
    static let zemin = dinamik(hex(0xF4F7F8), hex(0x16191C))
    static let kenar = dinamik(hex(0xE9EFF1), hex(0x1E2226))
    static let kenarCizgi = dinamik(hex(0xD9E2E5), hex(0x2B3035))
    static let kart = dinamik(.white, hex(0x1F2428))
    static let kartCizgi = dinamik(hex(0xDDE5E8), hex(0x2E3439))
    static let ikincil = dinamik(hex(0x4B5B63), hex(0xA7B4BA))
    static let ucuncul = dinamik(hex(0x5D6D75), hex(0x8D9AA0))
}

var hareketAzalt: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

final class SiviTelefon: NSView {
    /// 0...1 telefonun dolu kısmı
    private(set) var doluluk: CGFloat = 0
    /// 0...1 dolu kısmın fotoğraf ve video olan payı
    private(set) var fotoPay: CGFloat = 0

    private let govde = CAShapeLayer()      // ekran içi
    private let cerceve = CAShapeLayer()    // kalın kenar
    private let ada = CALayer()             // Dynamic Island
    private let maske = CAShapeLayer()
    private let icKap = CALayer()           // maskeli iç alan
    private let sivi = CALayer()            // yükselen su
    private let dalgaArka = CAShapeLayer()
    private let dalgaOn = CAShapeLayer()
    private let suGovde = CAGradientLayer()
    private let fotoKat = CALayer()
    private let parilti = CAGradientLayer()
    private var kabarciklar: [CALayer] = []
    private let kenarKalinlik: CGFloat = 9
    private var ilkCizim = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        let l = layer!
        l.addSublayer(govde)
        icKap.mask = maske
        l.addSublayer(icKap)
        icKap.addSublayer(sivi)
        sivi.addSublayer(dalgaArka)
        sivi.addSublayer(dalgaOn)
        sivi.addSublayer(suGovde)
        sivi.addSublayer(fotoKat)
        for i in 0..<3 {
            let k = CALayer()
            let r: CGFloat = [6, 4, 5][i]
            k.bounds = CGRect(x: 0, y: 0, width: r, height: r)
            k.cornerRadius = r / 2
            k.backgroundColor = NSColor.white.withAlphaComponent(0.6).cgColor
            k.opacity = 0
            sivi.addSublayer(k)
            kabarciklar.append(k)
        }
        parilti.colors = [NSColor.white.withAlphaComponent(0).cgColor, NSColor.white.withAlphaComponent(0.2).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        parilti.startPoint = CGPoint(x: 0, y: 0.5); parilti.endPoint = CGPoint(x: 1, y: 0.5)
        icKap.addSublayer(parilti)
        l.addSublayer(cerceve)
        l.addSublayer(ada)
        suGovde.colors = [Renk.su.cgColor, Renk.suKoyu.cgColor]
        suGovde.startPoint = CGPoint(x: 0.5, y: 1); suGovde.endPoint = CGPoint(x: 0.5, y: 0)
        fotoKat.backgroundColor = Renk.foto.cgColor
        dalgaArka.fillColor = Renk.suAcik.cgColor
        dalgaOn.fillColor = Renk.su.cgColor
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override var intrinsicContentSize: NSSize { NSSize(width: 200, height: 400) }

    override func viewDidChangeEffectiveAppearance() { renkler() }

    private func renkler() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            govde.fillColor = Renk.ekranIci.cgColor
            cerceve.strokeColor = Renk.cerceve.cgColor
            ada.backgroundColor = Renk.cerceve.cgColor
            cerceve.shadowColor = Renk.suKoyu.cgColor
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let b = bounds
        let yaricap = b.width * 0.22
        let dis = CGPath(roundedRect: b.insetBy(dx: kenarKalinlik / 2, dy: kenarKalinlik / 2), cornerWidth: yaricap - kenarKalinlik / 2,
                         cornerHeight: yaricap - kenarKalinlik / 2, transform: nil)
        govde.path = dis
        cerceve.path = dis
        cerceve.fillColor = nil
        cerceve.lineWidth = kenarKalinlik
        cerceve.shadowOpacity = 0.12; cerceve.shadowRadius = 14; cerceve.shadowOffset = CGSize(width: 0, height: -10)
        let ic = b.insetBy(dx: kenarKalinlik, dy: kenarKalinlik)
        icKap.frame = ic
        maske.path = CGPath(roundedRect: CGRect(origin: .zero, size: ic.size), cornerWidth: yaricap - kenarKalinlik,
                            cornerHeight: yaricap - kenarKalinlik, transform: nil)
        let adaG = min(64, b.width * 0.32)
        ada.frame = CGRect(x: b.midX - adaG / 2, y: b.maxY - kenarKalinlik - 10 - 20, width: adaG, height: 20)
        ada.cornerRadius = 10
        parilti.frame = CGRect(x: ic.width * 0.12, y: -20, width: ic.width * 0.2, height: ic.height + 40)
        parilti.setAffineTransform(CGAffineTransform(a: 1, b: 0, c: -0.2, d: 1, tx: 0, ty: 0))
        renkler()
        siviyiYerlestir(animasyon: false)
        CATransaction.commit()
        if ilkCizim && doluluk > 0 { ilkCizim = false; dalgalariBaslat() }
    }

    private func dalgaYolu(genislik: CGFloat, yukseklik: CGFloat, faz: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let dalgaBoyu: CGFloat = 60
        p.move(to: CGPoint(x: 0, y: 0))
        var x: CGFloat = 0
        p.addLine(to: CGPoint(x: 0, y: yukseklik / 2))
        while x < genislik {
            let tepe = (Int(x / dalgaBoyu) % 2 == 0) ? (faz > 0 ? yukseklik : 0) : (faz > 0 ? 0 : yukseklik)
            p.addQuadCurve(to: CGPoint(x: x + dalgaBoyu, y: yukseklik / 2), control: CGPoint(x: x + dalgaBoyu / 2, y: tepe))
            x += dalgaBoyu
        }
        p.addLine(to: CGPoint(x: x, y: 0))
        p.closeSubpath()
        return p
    }

    private func siviyiYerlestir(animasyon: Bool) {
        let ic = icKap.bounds
        let h = ic.height * doluluk
        sivi.frame = CGRect(x: 0, y: 0, width: ic.width, height: max(h, 0))
        let gen = ic.width + 240
        dalgaArka.path = dalgaYolu(genislik: gen, yukseklik: 12, faz: 1)
        dalgaArka.frame = CGRect(x: 0, y: h - 6, width: gen, height: 12)
        dalgaOn.path = dalgaYolu(genislik: gen, yukseklik: 10, faz: -1)
        dalgaOn.frame = CGRect(x: 0, y: h - 4, width: gen, height: 10)
        suGovde.frame = CGRect(x: 0, y: 0, width: ic.width, height: max(h - 2, 0))
        fotoKat.frame = CGRect(x: 0, y: 0, width: ic.width, height: max(h - 2, 0) * fotoPay)
        let xler: [CGFloat] = [0.22, 0.62, 0.45]
        for (i, k) in kabarciklar.enumerated() { k.position = CGPoint(x: ic.width * xler[i], y: 14 + CGFloat(i) * 12) }
        dalgaArka.isHidden = doluluk <= 0; dalgaOn.isHidden = doluluk <= 0
        setAccessibilityLabel(String(format: "Telefonun yüzde %d'si dolu", Int((doluluk * 100).rounded())))
    }

    /// Doluluğu ayarlar; ilk seferde su alttan yükselir
    func ayarla(doluluk d: CGFloat, fotoPay f: CGFloat, animasyonlu: Bool = true) {
        let eski = doluluk
        doluluk = max(0, min(1, d)); fotoPay = max(0, min(1, f))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        siviyiYerlestir(animasyon: false)
        CATransaction.commit()
        guard animasyonlu, !hareketAzalt, eski != doluluk else { if !hareketAzalt { dalgalariBaslat() }; return }
        let yuk = CABasicAnimation(keyPath: "position.y")
        let hedef = sivi.position.y
        let ic = icKap.bounds
        yuk.fromValue = eski == 0 ? hedef - ic.height * doluluk : hedef - ic.height * (doluluk - eski)
        yuk.toValue = hedef
        yuk.duration = 1.8
        yuk.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        sivi.add(yuk, forKey: "yuksel")
        dalgalariBaslat()
    }

    private func dalgalariBaslat() {
        guard !hareketAzalt, doluluk > 0 else { return }
        for (katman, sure) in [(dalgaArka, 4.6), (dalgaOn, 3.0)] where katman.animation(forKey: "dalga") == nil {
            let a = CABasicAnimation(keyPath: "transform.translation.x")
            a.fromValue = 0; a.toValue = -120; a.duration = sure; a.repeatCount = .infinity
            katman.add(a, forKey: "dalga")
        }
        for (i, k) in kabarciklar.enumerated() where k.animation(forKey: "kabarcik") == nil {
            let yuk = CABasicAnimation(keyPath: "transform.translation.y")
            yuk.fromValue = 0; yuk.toValue = 180
            let op = CAKeyframeAnimation(keyPath: "opacity")
            op.values = [0, 0.7, 0]; op.keyTimes = [0, 0.2, 1]
            let g = CAAnimationGroup()
            g.animations = [yuk, op]; g.duration = 4; g.repeatCount = .infinity
            g.timingFunction = CAMediaTimingFunction(name: .easeIn)
            g.beginTime = CACurrentMediaTime() + [0, 1.4, 2.6][i]
            g.fillMode = .backwards
            k.add(g, forKey: "kabarcik")
        }
    }
}
