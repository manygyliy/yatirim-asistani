// Cebim: doluluğu kadar suyla dolan, dalgalanan telefon çizimi. Powered by Feridun Akgüngör
import Cocoa
import WebKit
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

var hareketAzalt: Bool {
    // Testte hareket denetimi için zorlanabilir (CEBIM_HAREKET=1)
    if ProcessInfo.processInfo.environment["CEBIM_HAREKET"] == "1" { return false }
    return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}

final class SiviTelefon: NSView {
    enum Sekil { case telefon, pil }
    let sekil: Sekil
    private let uc = CAShapeLayer()         // pilin üstündeki çıkıntı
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

    // three.js ile çizilen gerçekçi sıvı (WebGL). Açılamazsa yukarıdaki katmanlarla çizilen sıvı kalır.
    private var web: WKWebView?
    private let ustGorunum = UstKatman()     // çerçeve, Dynamic Island ve cam parıltısı sıvının üstünde
    private let parilKap = CALayer()
    private let parilMaske = CAShapeLayer()
    private(set) var webHazir = false
    private var bekleyen: (CGFloat, CGFloat, Bool)?
    /// Test için: three.js sıvısının durumu ("webgl" | "yok:<neden>")
    var webDurum: ((String) -> Void)?


    init(sekil: Sekil) {
        self.sekil = sekil
        super.init(frame: .zero)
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
        webKur()
        ustGorunum.wantsLayer = true
        addSubview(ustGorunum)
        let ul = ustGorunum.layer!
        ul.masksToBounds = false
        parilKap.mask = parilMaske
        parilKap.addSublayer(parilti)
        ul.addSublayer(parilKap)
        ul.addSublayer(cerceve)
        ul.addSublayer(ada)
        ul.addSublayer(uc)
        ada.isHidden = sekil == .pil
        uc.isHidden = sekil != .pil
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
            uc.fillColor = Renk.cerceve.cgColor
            cerceve.shadowColor = Renk.suKoyu.cgColor
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let tum = bounds
        let ucYuk: CGFloat = sekil == .pil ? 16 : 0
        let b = CGRect(x: tum.minX, y: tum.minY, width: tum.width, height: tum.height - ucYuk)
        let yaricap = b.width * (sekil == .pil ? 0.16 : 0.22)
        if sekil == .pil {
            let ug = b.width * 0.34
            uc.path = CGPath(roundedRect: CGRect(x: b.midX - ug / 2, y: b.maxY - 2, width: ug, height: ucYuk + 2), cornerWidth: 5, cornerHeight: 5, transform: nil)
        }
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
        ustGorunum.frame = tum
        parilKap.frame = ic
        parilMaske.path = maske.path
        if let w = web {
            w.frame = ic
            w.layer?.cornerRadius = yaricap - kenarKalinlik
            w.layer?.masksToBounds = true
        }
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
        setAccessibilityLabel(String(format: sekil == .pil ? "Pil sağlığı yüzde %d" : "Telefonun yüzde %d'si dolu", Int((doluluk * 100).rounded())))
    }

    /// Doluluğu ayarlar; ilk seferde su alttan yükselir
    func ayarla(doluluk d: CGFloat, fotoPay f: CGFloat, animasyonlu: Bool = true) {
        let eski = doluluk
        doluluk = max(0, min(1, d)); fotoPay = max(0, min(1, f))
        webeGonder(doluluk, fotoPay, animasyonlu)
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

    // MARK: three.js sıvısı

    private func webKur() {
        guard ProcessInfo.processInfo.environment["CEBIM_SIVI"] != "eski",
              let url = Bundle.main.url(forResource: "sivi", withExtension: "html") else { webDurum?("yok:dosya"); return }
        let ayar = WKWebViewConfiguration()
        let kopru = Kopru()
        kopru.sahip = self
        ayar.userContentController.add(kopru, name: "cebim")
        ayar.suppressesIncrementalRendering = true
        let w = WKWebView(frame: .zero, configuration: ayar)
        w.setValue(false, forKey: "drawsBackground")
        w.allowsMagnification = false
        w.allowsBackForwardNavigationGestures = false
        w.wantsLayer = true
        w.alphaValue = 0 // hazır olunca görünür; o zamana kadar eski sıvı
        w.setAccessibilityElement(false)
        addSubview(w)
        w.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        web = w
    }

    fileprivate func webMesaji(_ m: [String: Any]) {
        switch m["olay"] as? String {
        case "hazir":
            webHazir = true
            web?.evaluateJavaScript("cebim.hareketAzalt(\(hareketAzalt))", completionHandler: nil)
            // Su katmanlarını gizle, aynı seviyeyi three.js'e ver (bekleyen dolum varsa onu)
            let (d, f, a) = bekleyen ?? (doluluk, fotoPay, false)
            bekleyen = nil
            webeGonder(d, f, a)
            NSAnimationContext.runAnimationGroup { c in c.duration = 0.25; web?.animator().alphaValue = 1 }
            icKap.isHidden = true
            webDurum?("webgl")
        case "yok":
            web?.removeFromSuperview(); web = nil; webHazir = false
            icKap.isHidden = false
            webDurum?("yok:\(m["neden"] as? String ?? "?")")
        default: break
        }
    }

    private func webeGonder(_ d: CGFloat, _ f: CGFloat, _ a: Bool) {
        guard web != nil else { return }
        guard webHazir else { bekleyen = (d, f, a); return }
        let js = String(format: "cebim.ayarla(%.4f, %.4f, %@)", Double(d), Double(f), a && !hareketAzalt ? "true" : "false")
        web?.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Sıvıyı hemen boşaltır (bölüme her gelişte yeniden dolsun diye; ardından ayarla çağrılır)
    func bosalt() {
        doluluk = 0
        CATransaction.begin(); CATransaction.setDisableActions(true)
        siviyiYerlestir(animasyon: false)
        CATransaction.commit()
        if webHazir { web?.evaluateJavaScript(String(format: "cebim.ayarla(0, %.4f, false)", Double(fotoPay)), completionHandler: nil) }
        else if web != nil { bekleyen = nil }
    }

    /// Boştan dolarken yazılar su gelince belirsin: üstteki yazıyı dolum bitince göster
    static func yaziyiDolumdanSonraGoster(_ yazilar: [NSView], dolum: Bool) {
        guard dolum, !hareketAzalt else { return }   // dolum sürüyorsa başlamış belirme bozulmasın
        for y in yazilar {
            y.wantsLayer = true
            y.layer?.removeAnimation(forKey: "belir")
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0; a.toValue = 1; a.duration = 0.5
            a.beginTime = CACurrentMediaTime() + 1.9; a.fillMode = .backwards
            y.layer?.opacity = 1
            y.layer?.add(a, forKey: "belir")
        }
    }

    /// Pencere sürüklenince su hafifçe çalkalansın
    func sars(_ g: CGFloat) {
        guard webHazir, !hareketAzalt else { return }
        web?.evaluateJavaScript(String(format: "cebim.sars(%.3f)", Double(g)), completionHandler: nil)
    }

    /// Test için: three.js tarafındaki anlık seviye
    func webSeviye(_ bitti: @escaping (Double?) -> Void) {
        guard webHazir, let w = web else { bitti(nil); return }
        w.evaluateJavaScript("cebim.seviye()") { r, _ in bitti((r as? NSNumber)?.doubleValue) }
    }
}

/// Fare olaylarını alttaki görünümlere bırakan üst katman
final class UstKatman: NSView {
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
}

/// WKWebView mesajlarını zayıf bağla iletir (döngüsel tutmayı önler)
private final class Kopru: NSObject, WKScriptMessageHandler {
    weak var sahip: SiviTelefon?
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let d = m.body as? [String: Any] else { return }
        DispatchQueue.main.async { self.sahip?.webMesaji(d) }
    }
}
