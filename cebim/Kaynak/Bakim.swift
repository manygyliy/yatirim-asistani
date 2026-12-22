// Cebim: pil sağlığı ve parça kontrolü (hesaplar ve sayfalar). Powered by Feridun Akgüngör
import Cocoa
import QuartzCore

// MARK: - Parçalar

enum ParcaTuru: String, CaseIterable {
    case ekran, pil, arkaKamera, onKamera
    var ad: String {
        switch self {
        case .ekran: return "Ekran"
        case .pil: return "Pil"
        case .arkaKamera: return "Arka kamera"
        case .onKamera: return "Ön kamera"
        }
    }
    var simgeler: [String] {
        switch self {
        case .ekran: return ["iphone", "iphone.gen3"]
        case .pil: return ["battery.75percent", "battery.75"]
        case .arkaKamera: return ["camera", "camera.fill"]
        case .onKamera: return ["person.crop.square", "camera.metering.center.weighted"]
        }
    }
}

enum ParcaDurumu: String { case orijinal, degismis, bilinmiyor }

struct Parca: Equatable {
    let tur: ParcaTuru
    let durum: ParcaDurumu
}

enum ParcaKontrolu {
    /// iOS 17.4 öncesinde telefonun verdiği okunan seri numaraları
    static let gestaltAnahtarlari = ["BatterySerialNumber", "PanelSerialNumber", "RawPanelSerialNumber",
                                     "RearFacingCameraModuleSerialNumber", "FrontFacingCameraModuleSerialNumber"]

    static func gestaltOkunan(_ mg: [String: Any]) -> [ParcaTuru: String] {
        var o: [ParcaTuru: String] = [:]
        let eslem: [(String, ParcaTuru)] = [("BatterySerialNumber", .pil), ("PanelSerialNumber", .ekran), ("RawPanelSerialNumber", .ekran),
                                            ("RearFacingCameraModuleSerialNumber", .arkaKamera), ("FrontFacingCameraModuleSerialNumber", .onKamera)]
        for (k, t) in eslem where o[t] == nil { if let s = metin(mg[k]) { o[t] = s } }
        return o
    }

    /// Pil kaydındaki seri numarası
    static func pilSerisi(_ io: [String: Any]) -> String? {
        let veri = io["BatteryData"] as? [String: Any] ?? [:]
        for k in ["Serial", "BatterySerialNumber"] { if let s = metin(io[k]) ?? metin(veri[k]) { return s } }
        return nil
    }

    /// Fabrika kaydı (syscfg) anahtarları: Batt pil, BCMS arka kamera, FCMS ön kamera, LCM# ekran
    static func fabrikaAyikla(_ kayit: [String: Any]) -> [ParcaTuru: String] {
        var o: [ParcaTuru: String] = [:]
        let eslem: [String: ParcaTuru] = ["batt": .pil, "bcms": .arkaKamera, "fcms": .onKamera, "lcm#": .ekran]
        func gez(_ d: [String: Any], _ derinlik: Int) {
            guard derinlik < 6 else { return }
            for (k, v) in d {
                if let t = eslem[k.lowercased()], o[t] == nil, let s = metin(v) { o[t] = s }
                if let ic = v as? [String: Any] { gez(ic, derinlik + 1) }
                if let dizi = v as? [Any] { for e in dizi.prefix(64) { if let ic = e as? [String: Any] { gez(ic, derinlik + 1) } } }
            }
        }
        gez(kayit, 0)
        return o
    }

    /// Metin ya da bayt dizisi olarak gelen seri numarasını okunur yapar
    static func metin(_ v: Any?) -> String? {
        var s: String?
        if let t = v as? String { s = t }
        else if let d = v as? Data { s = String(decoding: d.filter { $0 >= 0x20 && $0 < 0x7f }, as: UTF8.self) }
        guard let h = s?.trimmingCharacters(in: .whitespacesAndNewlines), h.count >= 6 else { return nil }
        return h
    }

    static func sade(_ s: String) -> String { String(s.uppercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init)) }

    /// İki seri numarası aynı parçayı mı gösteriyor (biri diğerinin içinde olabilir: fabrika kaydına ek kod yazılır)
    static func ayniMi(_ a: String, _ b: String) -> Bool {
        let x = sade(a), y = sade(b)
        guard min(x.count, y.count) >= 6 else { return false }
        return x == y || x.contains(y) || y.contains(x)
    }

    static func karsilastir(okunan: [ParcaTuru: String], fabrika: [ParcaTuru: String]) -> [Parca] {
        ParcaTuru.allCases.map { t in
            guard let o = okunan[t], let f = fabrika[t] else { return Parca(tur: t, durum: .bilinmiyor) }
            return Parca(tur: t, durum: ayniMi(o, f) ? .orijinal : .degismis)
        }
    }
}

// MARK: - Yorumlar

enum Ton { case iyi, orta, kotu, bilinmiyor
    var renk: NSColor {
        switch self {
        case .iyi: return Renk.vurgu
        case .orta: return Renk.dinamik(Renk.hex(0xB7791F), Renk.hex(0xF0B54A))
        case .kotu: return Renk.dinamik(Renk.hex(0xC2410C), Renk.hex(0xFB8B5B))
        case .bilinmiyor: return Renk.ucuncul
        }
    }
    var simge: [String] {
        switch self {
        case .iyi: return ["checkmark.circle.fill"]
        case .orta: return ["exclamationmark.circle.fill"]
        case .kotu: return ["exclamationmark.triangle.fill"]
        case .bilinmiyor: return ["questionmark.circle.fill", "questionmark.circle"]
        }
    }
}

struct Yorum: Equatable { let ton: Ton; let baslik: String; let aciklama: String }

enum PilYorumu {
    static func yorum(saglik: Int?, dongu: Int?, sicaklik: Double?, ongorulen: Int) -> Yorum {
        var ek = ""
        if let d = dongu, d > ongorulen, (saglik ?? 0) >= 80 { ek += " Döngü sayısı Apple'ın öngördüğü \(Bicim.sayi(ongorulen))'i geçti; düşüş hızlanabilir." }
        if let c = sicaklik, c >= 40 { ek += " Pil şu an sıcak (\(Bicim.derece(c))). Telefonu serin bir yerde şarj et." }
        guard let s = saglik else {
            return Yorum(ton: .bilinmiyor, baslik: "Bu iPhone pil sağlığını göstermiyor",
                         aciklama: "Telefonda Ayarlar › Pil › Pil Sağlığı'ndan bakabilirsin." + ek)
        }
        switch s {
        case 90...: return Yorum(ton: .iyi, baslik: "Pil çok iyi durumda", aciklama: "Değiştirmen gerekmez." + ek)
        case 85..<90: return Yorum(ton: .iyi, baslik: "Pil iyi durumda", aciklama: "Biraz yıpranmış ama değiştirmen gerekmez." + ek)
        case 80..<85: return Yorum(ton: .orta, baslik: "Pil yıpranmaya başladı",
                                   aciklama: "Henüz değiştirme zamanı değil. %80'in altına inince değiştirmeyi düşünebilirsin." + ek)
        default: return Yorum(ton: .kotu, baslik: "Pili değiştirme zamanı geldi",
                              aciklama: "Apple %80'in altını yıpranmış sayar: pil eskisi kadar dayanmaz, telefon yavaşlayabilir." + ek)
        }
    }
}

enum ParcaYorumu {
    static func yorum(_ p: [Parca]?) -> Yorum {
        guard let p = p else { return Yorum(ton: .bilinmiyor, baslik: "Parça bilgisi okunamadı", aciklama: "Kabloyu çıkarıp yeniden takmayı dene.") }
        let degisen = p.filter { $0.durum == .degismis }.map { $0.tur.ad }
        let bilinmeyen = p.filter { $0.durum == .bilinmiyor }.map { $0.tur.ad }
        if !degisen.isEmpty {
            return Yorum(ton: .kotu, baslik: "Değiştirilmiş parça olabilir",
                         aciklama: "\(liste(degisen)) telefonun fabrika kaydıyla eşleşmiyor. Ayarlar'daki Parça ve Servis Geçmişi'ne de bak.")
        }
        if bilinmeyen.isEmpty { return Yorum(ton: .iyi, baslik: "Parçalar orijinal", aciklama: "Kontrol edilen dört parça da fabrika kaydıyla eşleşiyor.") }
        if bilinmeyen.count < p.count {
            return Yorum(ton: .iyi, baslik: "Okunabilen parçalar orijinal", aciklama: "\(liste(bilinmeyen)) kabloyla kontrol edilemedi.")
        }
        return Yorum(ton: .bilinmiyor, baslik: "Bu iPhone parça bilgisini kabloyla vermiyor",
                     aciklama: "Yeni iOS sürümleri bu bilgiyi bilgisayarla paylaşmıyor. Aşağıdaki yoldan telefonun kendisinde bakabilirsin.")
    }
    static func liste(_ a: [String]) -> String {
        guard a.count > 1 else { return a.first ?? "" }
        return a.dropLast().joined(separator: ", ") + " ve " + a.last!
    }
}

extension Bicim {
    static func derece(_ c: Double) -> String { String(format: "%.1f °C", c).replacingOccurrences(of: ".", with: ",") }
}

// MARK: - Ortak parçalar

/// Renkli simge, başlık ve açıklamalı yorum kutusu
final class YorumKutusu: NSView {
    private let simge = NSImageView()
    private let baslik = NSTextField(labelWithString: "")
    private let aciklama = NSTextField(wrappingLabelWithString: "")
    private var ton: Ton = .bilinmiyor

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        simge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        baslik.font = .systemFont(ofSize: 14, weight: .semibold)
        baslik.lineBreakMode = .byWordWrapping
        baslik.maximumNumberOfLines = 2
        aciklama.font = .systemFont(ofSize: 12.5)
        aciklama.textColor = Renk.ikincil
        for v in [simge, baslik, aciklama] as [NSView] { addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            simge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            simge.centerYAnchor.constraint(equalTo: baslik.centerYAnchor),
            simge.widthAnchor.constraint(equalToConstant: 22),
            baslik.leadingAnchor.constraint(equalTo: simge.trailingAnchor, constant: 10),
            baslik.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            baslik.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            aciklama.leadingAnchor.constraint(equalTo: baslik.leadingAnchor),
            aciklama.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            aciklama.topAnchor.constraint(equalTo: baslik.bottomAnchor, constant: 3),
            aciklama.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func ayarla(_ y: Yorum) {
        ton = y.ton
        simge.image = y.ton.simge.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }.first
        baslik.stringValue = y.baslik
        aciklama.stringValue = y.aciklama
        aciklama.isHidden = y.aciklama.isEmpty
        needsDisplay = true
        renkler()
    }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { renkler() }
    override func viewDidChangeEffectiveAppearance() { renkler() }
    private func renkler() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let r = ton.renk.usingColorSpace(.sRGB) ?? ton.renk
            layer?.backgroundColor = r.withAlphaComponent(0.09).cgColor
            layer?.borderColor = r.withAlphaComponent(0.22).cgColor
            layer?.borderWidth = 1
            simge.contentTintColor = ton.renk
        }
    }
}

func bolumBasligi(_ s: String) -> NSTextField {
    let t = NSTextField(labelWithString: s)
    t.attributedStringValue = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .kern: 0.8, .foregroundColor: Renk.ucuncul])
    return t
}

func degerYazi(_ s: String, renk: NSColor = .labelColor, ek: String? = nil, ekRenk: NSColor = Renk.ucuncul) -> NSAttributedString {
    let f = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
    let m = NSMutableAttributedString(string: s, attributes: [.font: f, .foregroundColor: renk])
    if let e = ek { m.append(NSAttributedString(string: e, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), .foregroundColor: ekRenk])) }
    return m
}

func solukYazi(_ s: String) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: Renk.ucuncul])
}

// MARK: - Pil sayfası

final class PilPaneli: NSView {
    let pil = SiviTelefon(sekil: .pil)
    private let yuzde = NSTextField(labelWithString: "")
    private let saglikYazi = NSTextField(labelWithString: "SAĞLIK")
    private let altYazi = NSTextField(labelWithString: "")
    private let baslik = NSTextField(labelWithString: "Pil")
    private let alt = NSTextField(labelWithString: "")
    private let yorum = YorumKutusu()
    private let saglikSatir = CubukSatir("Sağlık")
    private let kapasiteSatir = CubukSatir("Gerçek kapasite")
    private let donguSatir = CubukSatir("Şarj döngüsü")
    private let sicaklikSatir = CubukSatir("Sıcaklık")
    private let sarjSatir = CubukSatir("Şarj")
    private let not = NSTextField(wrappingLabelWithString: "Sağlık, pilin bugün tuttuğu enerjinin yeniyken tuttuğuna oranıdır. Telefonun Ayarlar'da gösterdiğinden birkaç puan farklı olabilir.")
    private var grup: NSView?
    private var gosterildi = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        yuzde.font = .monospacedDigitSystemFont(ofSize: 30, weight: .bold)
        yuzde.textColor = .white
        yuzde.alignment = .center
        saglikYazi.attributedStringValue = NSAttributedString(string: "SAĞLIK", attributes: [.kern: 0.6, .font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.88)])
        altYazi.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        altYazi.textColor = Renk.ucuncul
        altYazi.alignment = .center
        baslik.font = .systemFont(ofSize: 26, weight: .bold)
        alt.font = .systemFont(ofSize: 13)
        alt.textColor = Renk.ikincil
        not.font = .systemFont(ofSize: 11)
        not.textColor = Renk.ucuncul

        let baslikYigin = NSStackView(views: [baslik, alt])
        baslikYigin.orientation = .vertical; baslikYigin.alignment = .leading; baslikYigin.spacing = 4
        let kart = Kart([saglikSatir, kapasiteSatir, donguSatir, sicaklikSatir, sarjSatir])
        let sag = NSStackView(views: [baslikYigin, yorum, bolumBasligi("AYRINTILAR"), kart, not])
        sag.orientation = .vertical; sag.alignment = .leading; sag.spacing = 14
        sag.setCustomSpacing(18, after: baslikYigin)
        sag.setCustomSpacing(20, after: yorum)
        for v in [kart, yorum, not] as [NSView] { v.widthAnchor.constraint(equalTo: sag.widthAnchor).isActive = true }

        let solYigin = NSView()
        for v in [pil, altYazi] as [NSView] { solYigin.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        for v in [yuzde, saglikYazi] as [NSView] { pil.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        let g = NSView()
        for v in [solYigin, sag] as [NSView] { g.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(g); g.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            pil.widthAnchor.constraint(equalToConstant: 168),
            pil.heightAnchor.constraint(equalToConstant: 330),
            pil.topAnchor.constraint(equalTo: solYigin.topAnchor),
            pil.leadingAnchor.constraint(equalTo: solYigin.leadingAnchor, constant: 18),
            pil.trailingAnchor.constraint(equalTo: solYigin.trailingAnchor, constant: -18),
            altYazi.topAnchor.constraint(equalTo: pil.bottomAnchor, constant: 16),
            altYazi.centerXAnchor.constraint(equalTo: pil.centerXAnchor),
            altYazi.bottomAnchor.constraint(equalTo: solYigin.bottomAnchor),
            yuzde.centerXAnchor.constraint(equalTo: pil.centerXAnchor),
            yuzde.topAnchor.constraint(equalTo: pil.topAnchor, constant: 132),
            saglikYazi.centerXAnchor.constraint(equalTo: pil.centerXAnchor),
            saglikYazi.topAnchor.constraint(equalTo: yuzde.bottomAnchor),

            solYigin.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            solYigin.centerYAnchor.constraint(equalTo: g.centerYAnchor),
            solYigin.topAnchor.constraint(greaterThanOrEqualTo: g.topAnchor),
            sag.leadingAnchor.constraint(equalTo: solYigin.trailingAnchor, constant: 48),
            sag.trailingAnchor.constraint(equalTo: g.trailingAnchor),
            sag.widthAnchor.constraint(equalToConstant: 400),
            sag.centerYAnchor.constraint(equalTo: g.centerYAnchor),
            sag.topAnchor.constraint(greaterThanOrEqualTo: g.topAnchor),
            g.heightAnchor.constraint(greaterThanOrEqualTo: solYigin.heightAnchor),
            g.heightAnchor.constraint(greaterThanOrEqualTo: sag.heightAnchor),
            g.centerXAnchor.constraint(equalTo: centerXAnchor),
            g.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 8),
            g.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            g.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 36),
        ])
        let h = g.heightAnchor.constraint(equalToConstant: 0); h.priority = .defaultLow; h.isActive = true
        grup = g
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Renk.zemin.cgColor }

    func yerlesim() -> String {
        guard let g = grup else { return "-" }
        let f = g.frame, b = bounds
        let y = yuzde.convert(yuzde.bounds, to: pil), t = pil.bounds
        return String(format: "sol=%.1f sag=%.1f alt=%.1f ust=%.1f yuzdeSol=%.1f yuzdeSag=%.1f", f.minX, b.maxX - f.maxX, f.minY, b.maxY - f.maxY, y.minX, t.maxX - y.maxX)
    }

    /// gorunur: sayfa ekranda; değilse sıvı boş bekler (ilk görünüşte dolsun)
    func goster(_ o: TelefonOzeti?, gorunur: Bool) {
        alt.stringValue = [o?.model, o?.ad].compactMap { $0 }.joined(separator: "  ·  ")
        let ongorulen = PilHesabi.ongorulenDongu(o?.urunKodu)
        yorum.ayarla(o == nil ? Yorum(ton: .bilinmiyor, baslik: "Pil bilgisi okunamadı", aciklama: "Kabloyu çıkarıp yeniden takmayı ya da telefonda \"Güven\"e dokunmayı dene.")
                              : PilYorumu.yorum(saglik: o?.pilSagligi, dongu: o?.dongu, sicaklik: o?.sicaklik, ongorulen: ongorulen))
        let s = o?.pilSagligi
        if gorunur { pil.ayarla(doluluk: CGFloat(s ?? 0) / 100, fotoPay: 0, animasyonlu: true) }
        yuzde.stringValue = s.map { "%\($0)" } ?? "?"
        saglikYazi.isHidden = s == nil
        yuzde.textColor = s == nil ? Renk.ucuncul : .white
        altYazi.stringValue = o?.dongu.map { "\(Bicim.sayi($0)) döngü" } ?? ""
        let ilk = gorunur && !gosterildi
        if gorunur { gosterildi = true }

        let tonRenk = PilYorumu.yorum(saglik: s, dongu: nil, sicaklik: nil, ongorulen: ongorulen).ton
        if let s = s {
            saglikSatir.ayarla(degerYazi("%\(s)"), oran: CGFloat(s) / 100, renk: tonRenk == .iyi ? Renk.su : tonRenk.renk, gecikme: 0.3)
        } else { saglikSatir.ayarla(solukYazi("Bu iPhone göstermiyor"), oran: nil, renk: Renk.su, gecikme: 0) }
        if let t = o?.tamMah, let d = o?.tasarimMah {
            kapasiteSatir.ayarla(degerYazi("\(Bicim.sayi(t)) mAh", ek: " / \(Bicim.sayi(d))"), oran: min(1, CGFloat(t) / CGFloat(d)), renk: Renk.foto, gecikme: 0.36)
        } else if let t = o?.tamMah {
            kapasiteSatir.ayarla(degerYazi("\(Bicim.sayi(t)) mAh"), oran: nil, renk: Renk.foto, gecikme: 0)
        } else { kapasiteSatir.ayarla(solukYazi("Bu iPhone göstermiyor"), oran: nil, renk: Renk.foto, gecikme: 0) }
        if let d = o?.dongu {
            donguSatir.ayarla(degerYazi(Bicim.sayi(d), ek: " / \(Bicim.sayi(ongorulen))"), oran: min(1, CGFloat(d) / CGFloat(ongorulen)),
                              renk: d > ongorulen ? Ton.orta.renk : Renk.su, gecikme: 0.42)
        } else { donguSatir.ayarla(solukYazi("Bu iPhone göstermiyor"), oran: nil, renk: Renk.su, gecikme: 0) }
        if let c = o?.sicaklik {
            let durum = c >= 40 ? "  ·  sıcak" : c < 5 ? "  ·  soğuk" : "  ·  normal"
            sicaklikSatir.ayarla(degerYazi(Bicim.derece(c), ek: durum), oran: CGFloat(max(0, min(50, c))) / 50,
                                 renk: c >= 40 ? Ton.kotu.renk : c >= 35 ? Ton.orta.renk : Renk.su, gecikme: 0.48)
        } else { sicaklikSatir.ayarla(solukYazi("Bu iPhone göstermiyor"), oran: nil, renk: Renk.su, gecikme: 0) }
        if let p = o?.pilYuzde {
            sarjSatir.ayarla(degerYazi("%\(p)", ek: o?.sarjOluyor == true ? "  ·  şarjda" : nil), oran: CGFloat(p) / 100, renk: Renk.su, gecikme: 0.54)
        } else { sarjSatir.ayarla(solukYazi("Okunamadı"), oran: nil, renk: Renk.su, gecikme: 0) }
        if ilk && !hareketAzalt { kayarakGir([saglikSatir, kapasiteSatir, donguSatir, sicaklikSatir, sarjSatir]) }
    }
}

func kayarakGir(_ gorunumler: [NSView]) {
    for (i, v) in gorunumler.enumerated() {
        v.wantsLayer = true
        let op = CABasicAnimation(keyPath: "opacity"); op.fromValue = 0; op.toValue = 1
        let x = CABasicAnimation(keyPath: "transform.translation.x"); x.fromValue = 12; x.toValue = 0
        let g = CAAnimationGroup(); g.animations = [op, x]; g.duration = 0.6
        g.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        g.beginTime = CACurrentMediaTime() + Double(i) * 0.06; g.fillMode = .backwards
        v.layer?.add(g, forKey: "giris")
    }
}

// MARK: - Parçalar sayfası

final class ParcaSatiri: NSView {
    private let simge = NSImageView()
    private let ad = NSTextField(labelWithString: "")
    private let durum = NSTextField(labelWithString: "")
    private let durumSimge = NSImageView()
    let tur: ParcaTuru

    init(_ t: ParcaTuru) {
        tur = t
        super.init(frame: .zero)
        simge.image = t.simgeler.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }.first
        simge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        simge.contentTintColor = Renk.ikincil
        ad.stringValue = t.ad
        ad.font = .systemFont(ofSize: 13)
        durum.font = .systemFont(ofSize: 13, weight: .semibold)
        durum.alignment = .right
        durumSimge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        for v in [simge, ad, durum, durumSimge] as [NSView] { addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 46),
            simge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            simge.centerYAnchor.constraint(equalTo: centerYAnchor),
            simge.widthAnchor.constraint(equalToConstant: 20),
            ad.leadingAnchor.constraint(equalTo: simge.trailingAnchor, constant: 10),
            ad.centerYAnchor.constraint(equalTo: centerYAnchor),
            durumSimge.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            durumSimge.centerYAnchor.constraint(equalTo: centerYAnchor),
            durumSimge.widthAnchor.constraint(equalToConstant: 18),
            durum.trailingAnchor.constraint(equalTo: durumSimge.leadingAnchor, constant: -6),
            durum.firstBaselineAnchor.constraint(equalTo: ad.firstBaselineAnchor),
            durum.leadingAnchor.constraint(greaterThanOrEqualTo: ad.trailingAnchor, constant: 12),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func ayarla(_ d: ParcaDurumu?) {
        let (metin, ton): (String, Ton) = {
            switch d {
            case .orijinal?: return ("Orijinal", .iyi)
            case .degismis?: return ("Değişmiş olabilir", .kotu)
            case .bilinmiyor?: return ("Kontrol edilemedi", .bilinmiyor)
            case nil: return ("Okunuyor…", .bilinmiyor)
            }
        }()
        durum.stringValue = metin
        durum.textColor = ton.renk
        durumSimge.image = (d == .orijinal ? ["checkmark.seal.fill"] : d == .degismis ? ["exclamationmark.triangle.fill"] : ["minus.circle"])
            .lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }.first
        durumSimge.contentTintColor = ton.renk
        setAccessibilityLabel("\(tur.ad): \(metin)")
    }
}

final class ParcaPaneli: NSView {
    private let baslik = NSTextField(labelWithString: "Parçalar")
    private let alt = NSTextField(labelWithString: "Ekran, pil ve kameralar orijinal mi?")
    private let yorum = YorumKutusu()
    private let satirlar = ParcaTuru.allCases.map { ParcaSatiri($0) }
    private let ipucu = YorumKutusu()
    private var grup: NSView?
    private var gosterildi = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        baslik.font = .systemFont(ofSize: 26, weight: .bold)
        alt.font = .systemFont(ofSize: 13)
        alt.textColor = Renk.ikincil
        ipucu.ayarla(Yorum(ton: .bilinmiyor, baslik: "Kesin sonuç telefonda: Ayarlar › Genel › Hakkında",
                           aciklama: "iPhone onarım gördüyse orada \"Parça ve Servis Geçmişi\" bölümü çıkar ve her parça için \"Orijinal\" ya da \"Bilinmiyor\" yazar. Bu bölüm hiç yoksa telefon onarım görmemiştir (iOS 15.2 ve sonrası)."))
        let baslikYigin = NSStackView(views: [baslik, alt])
        baslikYigin.orientation = .vertical; baslikYigin.alignment = .leading; baslikYigin.spacing = 4
        let kart = Kart(satirlar)
        let yigin = NSStackView(views: [baslikYigin, yorum, bolumBasligi("PARÇALAR"), kart, ipucu])
        yigin.orientation = .vertical; yigin.alignment = .leading; yigin.spacing = 14
        yigin.setCustomSpacing(18, after: baslikYigin)
        yigin.setCustomSpacing(20, after: yorum)
        yigin.setCustomSpacing(20, after: kart)
        for v in [yorum, kart, ipucu] as [NSView] { v.widthAnchor.constraint(equalTo: yigin.widthAnchor).isActive = true }
        addSubview(yigin); yigin.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            yigin.widthAnchor.constraint(equalToConstant: 520),
            yigin.centerXAnchor.constraint(equalTo: centerXAnchor),
            yigin.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 8),
            yigin.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 36),
        ])
        grup = yigin
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Renk.zemin.cgColor }

    func yerlesim() -> String {
        guard let g = grup else { return "-" }
        let f = g.frame, b = bounds
        return String(format: "sol=%.1f sag=%.1f alt=%.1f ust=%.1f", f.minX, b.maxX - f.maxX, f.minY, b.maxY - f.maxY)
    }

    /// okunuyor: telefon bilgisi henüz gelmedi
    func goster(_ o: TelefonOzeti?, okunuyor: Bool, gorunur: Bool) {
        if okunuyor {
            yorum.ayarla(Yorum(ton: .bilinmiyor, baslik: "Parça bilgisi okunuyor…", aciklama: ""))
            for s in satirlar { s.ayarla(nil) }
        } else {
            yorum.ayarla(ParcaYorumu.yorum(o?.parcalar))
            for s in satirlar { s.ayarla(o?.parcalar?.first { $0.tur == s.tur }?.durum ?? .bilinmiyor) }
        }
        if gorunur && !gosterildi && !okunuyor {
            gosterildi = true
            if !hareketAzalt { kayarakGir(satirlar) }
        }
    }
}
