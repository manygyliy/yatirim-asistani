// Cebim: ana pencere. Powered by Feridun Akgüngör
import Cocoa

/// Ortada simge, başlık, açıklama ve ilerleme gösteren katman (bağlan, kilitli, okunuyor, boş liste)
final class DurumKatmani: NSView {
    enum Ilerleme { case yok, donen, cubuk(Double) }
    private let daire = NSView()
    private let simge = NSImageView()
    private let baslik = NSTextField(labelWithString: "")
    private let aciklama = NSTextField(wrappingLabelWithString: "")
    private let donen = NSProgressIndicator()
    private let cubuk = NSProgressIndicator()
    let opak: Bool

    init(opak: Bool) {
        self.opak = opak
        super.init(frame: .zero)
        wantsLayer = true
        daire.wantsLayer = true
        daire.layer?.cornerRadius = 44
        simge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 38, weight: .light)
        simge.contentTintColor = .secondaryLabelColor
        baslik.font = .systemFont(ofSize: 18, weight: .semibold)
        baslik.alignment = .center
        aciklama.font = .systemFont(ofSize: 13)
        aciklama.textColor = .secondaryLabelColor
        aciklama.alignment = .center
        aciklama.preferredMaxLayoutWidth = 400
        donen.style = .spinning; donen.controlSize = .small; donen.isDisplayedWhenStopped = false
        cubuk.style = .bar; cubuk.isIndeterminate = false; cubuk.minValue = 0; cubuk.maxValue = 100

        daire.addSubview(simge)
        let yigin = NSStackView(views: [daire, baslik, aciklama, donen, cubuk])
        yigin.orientation = .vertical
        yigin.alignment = .centerX
        yigin.spacing = 10
        yigin.setCustomSpacing(18, after: daire)
        yigin.setCustomSpacing(16, after: aciklama)
        addSubview(yigin)
        for v in [daire, simge, yigin, cubuk, aciklama] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            daire.widthAnchor.constraint(equalToConstant: 88), daire.heightAnchor.constraint(equalToConstant: 88),
            simge.centerXAnchor.constraint(equalTo: daire.centerXAnchor), simge.centerYAnchor.constraint(equalTo: daire.centerYAnchor),
            yigin.centerXAnchor.constraint(equalTo: centerXAnchor),
            yigin.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -10),
            aciklama.widthAnchor.constraint(lessThanOrEqualToConstant: 400),
            cubuk.widthAnchor.constraint(equalToConstant: 240),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = opak ? NSColor.windowBackgroundColor.cgColor : NSColor.clear.cgColor
        daire.layer?.backgroundColor = NSColor.quaternaryLabelColor.withAlphaComponent(0.08).cgColor
    }
    // Arkadaki ızgaraya tıklanmasın; katmanın dışındaki (üst çubuktaki sekmeler gibi) tıklamalara karışma
    override func hitTest(_ p: NSPoint) -> NSView? { isHidden || !frame.contains(p) ? nil : (super.hitTest(p) ?? self) }

    func goster(_ simgeAdi: [String], _ b: String, _ a: String, _ i: Ilerleme) {
        simge.image = simgeAdi.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }.first
        baslik.stringValue = b
        aciklama.stringValue = a
        aciklama.isHidden = a.isEmpty
        switch i {
        case .yok: donen.stopAnimation(nil); cubuk.isHidden = true
        case .donen: donen.startAnimation(nil); cubuk.isHidden = true
        case .cubuk(let d): donen.stopAnimation(nil); cubuk.isHidden = false; cubuk.doubleValue = d
        }
        isHidden = false
    }
}

final class AnaPencere: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate, TelefonKaynagiDelegate, NSWindowDelegate {
    enum Gorunum { case tumu, ekran, yer }

    let kaynak: TelefonKaynagi
    let pencere: NSWindow
    private(set) var gorunum: Gorunum = .tumu
    private(set) var gosterilen: [Oge] = []
    var test: TestSurucusu?

    // Arayüz parçaları
    private let ust = NSView()
    private let telefonSimge = NSImageView()
    private let adEtiket = NSTextField(labelWithString: "")
    private let bilgiEtiket = NSTextField(labelWithString: "")
    let gorunumSecici = NSSegmentedControl(labels: ["Tümü", "Ekran Fotoğrafları"], trackingMode: .selectOne, target: nil, action: nil)
    let tumunuSecButon = NSButton(title: "Tümünü Seç", target: nil, action: nil)
    private let uyariSarici = NSView()
    private let uyariKutu = NSView()
    private let kaydirma = NSScrollView()
    let izgara = Izgara()
    private let alt = NSView()
    let silKutusu = NSButton(checkboxWithTitle: "Aldıktan sonra telefondan sil", target: nil, action: nil)
    private let yerEtiket = NSTextField(labelWithString: "")
    private let yerButon = NSButton(title: "Değiştir…", target: nil, action: nil)
    let silButon = NSButton(title: "Telefondan Sil", target: nil, action: nil)
    let aktarButon = NSButton(title: "Mac'e Al", target: nil, action: nil)
    /// Izgara büyüt/küçült (Fotoğraflar uygulamasındaki gibi)
    let boyutCubugu = NSSlider(value: 150, minValue: 90, maxValue: 360, target: nil, action: nil)
    private let boyutYigin = NSStackView()
    private var onizlemeKuyrugu: [Oge] = []
    private var onizlemeCalisan = 0
    private var onizlemeSirasi: [Oge] = []   // bellekte tutulan büyük önizlemeler, eskiden yeniye
    private var yukseltmeBekliyor = false
    private let durumKatmani = DurumKatmani(opak: true)
    private let bosKatman = DurumKatmani(opak: false)
    let kenar = KenarCubugu()
    let panel = TelefonPaneli()
    let pilPaneli = PilPaneli()
    let yedekPaneli = YedekPaneli()
    let aktarPaneli = AktarPaneli()
    let yedekAraci = YedekAraci()
    var yedekSifresi: String?          // yalnız bellekte, oturum boyunca
    var yedekZamanlayici: Timer?
    var sonYedek: YedekBilgisi?
    let yerSecici = NSSegmentedControl(labels: YerTuru.allCases.map { $0.baslik }, trackingMode: .selectOne, target: nil, action: nil)
    private(set) var yerTuru: YerTuru = .videolar
    private(set) lazy var yerTarayici = YerTarayici(kaynak: kaynak)
    private var yerRozet: [ObjectIdentifier: (String, Bool)] = [:]
    private var yerOzet = ""
    private var bilgiGeldi = false
    private var sonPencereKonumu: NSPoint?
    let bilgiKaynagi: TelefonBilgisiKaynagi
    private(set) var bolum: Bolum = .telefon
    private let fotoAlani = NSView()
    var sonOzet: TelefonOzeti?

    // Ekran fotoğrafı taraması
    private(set) var taraniyor = false
    private var taramaKuyrugu: [Oge] = []
    private var taramaToplam = 0, taramaBiten = 0, taramaCalisan = 0
    private var yenilemeBekliyor = false

    // Aktarma
    private var iptal = false

    var hedefKlasor: URL {
        get {
            if let p = UserDefaults.standard.string(forKey: "hedefKlasor") { return URL(fileURLWithPath: p) }
            let resimler = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures")
            return resimler.appendingPathComponent("Cebim")
        }
        set { UserDefaults.standard.set(newValue.path, forKey: "hedefKlasor"); yerGuncelle() }
    }

    init(kaynak: TelefonKaynagi, bilgi: TelefonBilgisiKaynagi) {
        self.kaynak = kaynak
        self.bilgiKaynagi = bilgi
        pencere = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        pencere.title = "Cebim"
        pencere.titlebarAppearsTransparent = true
        pencere.titleVisibility = .hidden
        pencere.minSize = NSSize(width: 940, height: 620)
        pencere.isReleasedWhenClosed = false
        pencere.delegate = self
        kur()
        pencere.center()
        kaynak.delegate = self
    }

    // MARK: Kurulum

    private func kur() {
        let pencereKok = NSView()
        pencere.contentView = pencereKok
        let kok = fotoAlani
        let icerik = NSView()
        let kenarCizgi = NSBox(); kenarCizgi.boxType = .separator
        for v in [kenar, kenarCizgi, icerik] as [NSView] { pencereKok.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        for v in [kok, panel, pilPaneli, yedekPaneli, aktarPaneli] as [NSView] { icerik.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        for p in [pilPaneli, yedekPaneli, aktarPaneli] as [NSView] {
            NSLayoutConstraint.activate([
                p.leadingAnchor.constraint(equalTo: icerik.leadingAnchor), p.trailingAnchor.constraint(equalTo: icerik.trailingAnchor),
                p.topAnchor.constraint(equalTo: icerik.topAnchor), p.bottomAnchor.constraint(equalTo: icerik.bottomAnchor),
            ])
        }
        NSLayoutConstraint.activate([
            kenar.leadingAnchor.constraint(equalTo: pencereKok.leadingAnchor),
            kenar.topAnchor.constraint(equalTo: pencereKok.topAnchor),
            kenar.bottomAnchor.constraint(equalTo: pencereKok.bottomAnchor),
            kenar.widthAnchor.constraint(equalToConstant: 200),
            kenarCizgi.leadingAnchor.constraint(equalTo: kenar.trailingAnchor),
            kenarCizgi.topAnchor.constraint(equalTo: pencereKok.topAnchor),
            kenarCizgi.bottomAnchor.constraint(equalTo: pencereKok.bottomAnchor),
            kenarCizgi.widthAnchor.constraint(equalToConstant: 1),
            icerik.leadingAnchor.constraint(equalTo: kenarCizgi.trailingAnchor),
            icerik.trailingAnchor.constraint(equalTo: pencereKok.trailingAnchor),
            icerik.topAnchor.constraint(equalTo: pencereKok.topAnchor),
            icerik.bottomAnchor.constraint(equalTo: pencereKok.bottomAnchor),
            kok.leadingAnchor.constraint(equalTo: icerik.leadingAnchor), kok.trailingAnchor.constraint(equalTo: icerik.trailingAnchor),
            kok.topAnchor.constraint(equalTo: icerik.topAnchor), kok.bottomAnchor.constraint(equalTo: icerik.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: icerik.leadingAnchor), panel.trailingAnchor.constraint(equalTo: icerik.trailingAnchor),
            panel.topAnchor.constraint(equalTo: icerik.topAnchor), panel.bottomAnchor.constraint(equalTo: icerik.bottomAnchor),
        ])
        kenar.secildi = { [weak self] b in self?.bolumAyarla(b) }
        panel.fotograflaraGit = { [weak self] in self?.bolumAyarla(.fotograflar) }
        panel.ekranaGit = { [weak self] in self?.bolumAyarla(.ekran) }
        bilgiKaynagi.degisti = { [weak self] o in self?.bilgiGeldi = true; self?.panelGuncelle(ozet: o); self?.yedekBilgisiGeldi() }
        panel.telefon.webDurum = { [weak self] d in self?.test?.log("sivi:\(d)") }
        pilPaneli.pil.webDurum = { [weak self] d in self?.test?.log("pil-sivi:\(d)") }
        yerTarayici.ilerledi = { [weak self] in self?.yerIlerledi() }
        yerTarayici.bitti = { [weak self] in self?.yerBitti() }
        yedekKur()
        icerik.addSubview(durumKatmani); durumKatmani.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            durumKatmani.topAnchor.constraint(equalTo: icerik.topAnchor),
            durumKatmani.leadingAnchor.constraint(equalTo: icerik.leadingAnchor),
            durumKatmani.trailingAnchor.constraint(equalTo: icerik.trailingAnchor),
            durumKatmani.bottomAnchor.constraint(equalTo: icerik.bottomAnchor),
        ])

        // Üst çubuk
        telefonSimge.image = NSImage(systemSymbolName: "iphone", accessibilityDescription: nil)
        telefonSimge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        telefonSimge.contentTintColor = .secondaryLabelColor
        adEtiket.font = .systemFont(ofSize: 13, weight: .semibold)
        adEtiket.lineBreakMode = .byTruncatingTail
        bilgiEtiket.font = .systemFont(ofSize: 11)
        bilgiEtiket.textColor = .secondaryLabelColor
        bilgiEtiket.lineBreakMode = .byTruncatingTail
        let adYigin = NSStackView(views: [adEtiket, bilgiEtiket])
        adYigin.orientation = .vertical; adYigin.alignment = .leading; adYigin.spacing = 1
        gorunumSecici.selectedSegment = 0
        gorunumSecici.target = self; gorunumSecici.action = #selector(gorunumDegisti)
        gorunumSecici.segmentStyle = .rounded
        gorunumSecici.isHidden = true
        yerSecici.selectedSegment = 0
        yerSecici.target = self; yerSecici.action = #selector(yerSeciciDegisti)
        yerSecici.segmentStyle = .rounded
        yerSecici.isHidden = true
        tumunuSecButon.bezelStyle = .rounded
        tumunuSecButon.target = self; tumunuSecButon.action = #selector(tumunuSec)
        for v in [telefonSimge, adYigin, gorunumSecici, yerSecici, tumunuSecButon] as [NSView] { ust.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            ust.heightAnchor.constraint(equalToConstant: 56),
            telefonSimge.leadingAnchor.constraint(equalTo: ust.leadingAnchor, constant: 18),
            telefonSimge.centerYAnchor.constraint(equalTo: ust.centerYAnchor),
            telefonSimge.widthAnchor.constraint(equalToConstant: 22),
            adYigin.leadingAnchor.constraint(equalTo: telefonSimge.trailingAnchor, constant: 10),
            adYigin.centerYAnchor.constraint(equalTo: ust.centerYAnchor),
            adYigin.trailingAnchor.constraint(lessThanOrEqualTo: gorunumSecici.leadingAnchor, constant: -12),
            gorunumSecici.centerXAnchor.constraint(equalTo: ust.centerXAnchor),
            gorunumSecici.centerYAnchor.constraint(equalTo: ust.centerYAnchor),
            yerSecici.centerXAnchor.constraint(equalTo: ust.centerXAnchor),
            yerSecici.centerYAnchor.constraint(equalTo: ust.centerYAnchor),
            adYigin.trailingAnchor.constraint(lessThanOrEqualTo: yerSecici.leadingAnchor, constant: -12),
            tumunuSecButon.trailingAnchor.constraint(equalTo: ust.trailingAnchor, constant: -16),
            tumunuSecButon.centerYAnchor.constraint(equalTo: ust.centerYAnchor),
        ])

        // iCloud uyarısı
        uyariKutu.wantsLayer = true
        uyariKutu.layer?.cornerRadius = 8
        uyariKutu.layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.16).cgColor
        let uyariSimge = NSImageView(image: NSImage(systemSymbolName: "icloud", accessibilityDescription: nil) ?? NSImage())
        uyariSimge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        uyariSimge.contentTintColor = .systemOrange
        let uyariYazi = NSTextField(wrappingLabelWithString: "Bu iPhone'da iCloud Fotoğrafları açık. Ayarlar'da \"iPhone Saklama Alanını Optimize Et\" seçiliyse bazı fotoğrafların aslı telefonda değil iCloud'dadır; bunlar listede görünmeyebilir ya da Mac'e alınamayabilir.")
        uyariYazi.font = .systemFont(ofSize: 12)
        uyariYazi.textColor = .labelColor
        for v in [uyariSimge, uyariYazi] as [NSView] { uyariKutu.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        uyariSarici.addSubview(uyariKutu); uyariKutu.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            uyariKutu.leadingAnchor.constraint(equalTo: uyariSarici.leadingAnchor, constant: 16),
            uyariKutu.trailingAnchor.constraint(equalTo: uyariSarici.trailingAnchor, constant: -16),
            uyariKutu.topAnchor.constraint(equalTo: uyariSarici.topAnchor, constant: 12),
            uyariKutu.bottomAnchor.constraint(equalTo: uyariSarici.bottomAnchor),
            uyariSimge.leadingAnchor.constraint(equalTo: uyariKutu.leadingAnchor, constant: 12),
            uyariSimge.centerYAnchor.constraint(equalTo: uyariKutu.centerYAnchor),
            uyariSimge.widthAnchor.constraint(equalToConstant: 20),
            uyariYazi.leadingAnchor.constraint(equalTo: uyariSimge.trailingAnchor, constant: 10),
            uyariYazi.trailingAnchor.constraint(equalTo: uyariKutu.trailingAnchor, constant: -12),
            uyariYazi.topAnchor.constraint(equalTo: uyariKutu.topAnchor, constant: 9),
            uyariYazi.bottomAnchor.constraint(equalTo: uyariKutu.bottomAnchor, constant: -9),
        ])
        uyariSarici.isHidden = true

        // Izgara
        let duzen = IzgaraDuzeni()
        izgara.collectionViewLayout = duzen
        izgara.dataSource = self
        izgara.delegate = self
        izgara.isSelectable = true
        izgara.allowsMultipleSelection = true
        izgara.allowsEmptySelection = true
        izgara.backgroundColors = [.clear]
        izgara.register(Hucre.self, forItemWithIdentifier: Hucre.kimlik)
        kaydirma.documentView = izgara
        kaydirma.hasVerticalScroller = true
        kaydirma.drawsBackground = false
        kaydirma.automaticallyAdjustsContentInsets = false
        kaydirma.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(gorunenleriYukselt), name: NSView.boundsDidChangeNotification, object: kaydirma.contentView)

        // Alt çubuk
        silKutusu.target = self; silKutusu.action = #selector(silKutusuDegisti)
        silKutusu.state = UserDefaults.standard.bool(forKey: "aldiktanSonraSil") ? .on : .off
        yerEtiket.font = .systemFont(ofSize: 11)
        yerEtiket.textColor = .secondaryLabelColor
        yerEtiket.lineBreakMode = .byTruncatingMiddle
        yerButon.bezelStyle = .inline
        yerButon.controlSize = .small
        yerButon.font = .systemFont(ofSize: 11)
        yerButon.target = self; yerButon.action = #selector(yerSec)
        let yerYigin = NSStackView(views: [yerEtiket, yerButon])
        yerYigin.orientation = .horizontal; yerYigin.spacing = 6; yerYigin.alignment = .centerY
        let solYigin = NSStackView(views: [silKutusu, yerYigin])
        solYigin.orientation = .vertical; solYigin.alignment = .leading; solYigin.spacing = 5
        silButon.bezelStyle = .rounded
        silButon.hasDestructiveAction = true
        silButon.target = self; silButon.action = #selector(silTiklandi)
        aktarButon.bezelStyle = .rounded
        aktarButon.keyEquivalent = "\r"
        aktarButon.target = self; aktarButon.action = #selector(aktarTiklandi)
        let kayitli = UserDefaults.standard.double(forKey: "izgaraBoyutu")
        boyutCubugu.doubleValue = kayitli > 0 ? kayitli : 150
        boyutCubugu.controlSize = .small
        boyutCubugu.isContinuous = true
        boyutCubugu.target = self; boyutCubugu.action = #selector(boyutDegisti)
        boyutCubugu.toolTip = "Büyüt / küçült"
        let kucukSimge = NSImageView(image: NSImage(systemSymbolName: "photo", accessibilityDescription: "küçült") ?? NSImage())
        kucukSimge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .regular)
        let buyukSimge = NSImageView(image: NSImage(systemSymbolName: "photo", accessibilityDescription: "büyüt") ?? NSImage())
        buyukSimge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        for s in [kucukSimge, buyukSimge] { s.contentTintColor = .secondaryLabelColor }
        for v in [kucukSimge, boyutCubugu, buyukSimge] as [NSView] { boyutYigin.addArrangedSubview(v) }
        boyutYigin.orientation = .horizontal; boyutYigin.spacing = 6; boyutYigin.alignment = .centerY
        (izgara.collectionViewLayout as? IzgaraDuzeni)?.hedef = CGFloat(boyutCubugu.doubleValue)
        for v in [solYigin, boyutYigin, silButon, aktarButon] as [NSView] { alt.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            alt.heightAnchor.constraint(equalToConstant: 64),
            solYigin.leadingAnchor.constraint(equalTo: alt.leadingAnchor, constant: 18),
            solYigin.centerYAnchor.constraint(equalTo: alt.centerYAnchor),
            solYigin.trailingAnchor.constraint(lessThanOrEqualTo: boyutYigin.leadingAnchor, constant: -16),
            boyutCubugu.widthAnchor.constraint(equalToConstant: 110),
            boyutYigin.trailingAnchor.constraint(equalTo: silButon.leadingAnchor, constant: -24),
            boyutYigin.centerYAnchor.constraint(equalTo: alt.centerYAnchor),
            yerEtiket.widthAnchor.constraint(lessThanOrEqualToConstant: 340),
            aktarButon.trailingAnchor.constraint(equalTo: alt.trailingAnchor, constant: -16),
            aktarButon.centerYAnchor.constraint(equalTo: alt.centerYAnchor),
            aktarButon.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            silButon.trailingAnchor.constraint(equalTo: aktarButon.leadingAnchor, constant: -10),
            silButon.centerYAnchor.constraint(equalTo: alt.centerYAnchor),
        ])

        let cizgi1 = NSBox(); cizgi1.boxType = .separator
        let cizgi2 = NSBox(); cizgi2.boxType = .separator
        let yigin = NSStackView(views: [ust, cizgi1, uyariSarici, kaydirma, cizgi2, alt])
        yigin.orientation = .vertical; yigin.spacing = 0; yigin.alignment = .width; yigin.distribution = .fill
        kaydirma.setContentHuggingPriority(.defaultLow, for: .vertical)
        kaydirma.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        for v in [yigin, bosKatman] as [NSView] { kok.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            yigin.topAnchor.constraint(equalTo: kok.topAnchor, constant: 28),
            yigin.leadingAnchor.constraint(equalTo: kok.leadingAnchor),
            yigin.trailingAnchor.constraint(equalTo: kok.trailingAnchor),
            yigin.bottomAnchor.constraint(equalTo: kok.bottomAnchor),
            bosKatman.topAnchor.constraint(equalTo: kaydirma.topAnchor),
            bosKatman.leadingAnchor.constraint(equalTo: kaydirma.leadingAnchor),
            bosKatman.trailingAnchor.constraint(equalTo: kaydirma.trailingAnchor),
            bosKatman.bottomAnchor.constraint(equalTo: kaydirma.bottomAnchor),
        ])
        yerGuncelle()
        bolumAyarla(.telefon)
        arayuzGuncelle()
    }

    // MARK: Bölümler

    func bolumAyarla(_ b: Bolum) {
        bolum = b
        kenar.sec(b)
        panel.isHidden = b != .telefon
        pilPaneli.isHidden = b != .pil
        yedekPaneli.isHidden = b != .yedek
        aktarPaneli.isHidden = b != .aktar
        fotoAlani.isHidden = ![.fotograflar, .ekran, .yer].contains(b)
        yerSecici.isHidden = b != .yer
        switch b {
        case .fotograflar: gorunumAyarla(.tumu)
        case .ekran: gorunumAyarla(.ekran)
        case .yer: gorunumAyarla(.yer); yerTarayici.basla(); taramaBaslat()
        case .yedek, .aktar: yedekGuncelle()
        case .telefon, .pil:
            // Her gelişte sıvı boştan yeniden dolsun
            if b == .telefon { panel.telefon.bosalt() } else { pilPaneli.pil.bosalt() }
            panelGuncelle(ozet: sonOzet); bilgiKaynagi.yenile()
        }
        test?.log("bolum:\(b)")
    }

    func panelGuncelle(ozet: TelefonOzeti?) {
        sonOzet = ozet
        let liste = kaynak.ogeler
        var medya = MedyaOzeti()
        medya.hazir = { if case .hazir = kaynak.durum { return true }; return false }()
        medya.foto = liste.filter { $0.tur == .foto }.count
        medya.video = liste.filter { $0.tur == .video }.count
        medya.bayt = liste.reduce(0) { $0 + $1.boyut }
        medya.ekran = liste.allSatisfy({ $0.ekranFotografi != nil }) ? liste.filter { $0.ekranFotografi == true }.count : nil
        let ad: String? = { if case .hazir(let a) = kaynak.durum { return a }; return nil }()
        let ekranda = medya.hazir && pencere.isVisible
        panel.goster(ozet: ozet, medya: medya, yedekAd: ad, gorunur: ekranda && bolum == .telefon)
        pilPaneli.goster(ozet, gorunur: ekranda && bolum == .pil)
        test?.log("panel:ad=\(ozet?.ad ?? ad ?? "-") bos=\(ozet?.bosBayt.map { String($0) } ?? "-") foto=\(medya.foto) video=\(medya.video) ekran=\(medya.ekran.map { String($0) } ?? "-")")
    }

    func goster() {
        pencere.makeKeyAndOrderFront(nil)
        kaynak.basla()
        bilgiKaynagi.basla()
        test?.log("pencere:\(pencere.windowNumber)")
    }

    // MARK: Durum

    func durumDegisti(_ durum: TelefonDurumu) {
        test?.log("durum:\(durum)")
        arayuzGuncelle()
        if case .hazir = durum { test?.hazir() }
    }

    func ogelerDegisti() {
        if gorunum == .ekran { taramaBaslat() }
        if gorunum == .yer { yerTarayici.basla() }
        listeyiYenile()
        panelGuncelle(ozet: sonOzet)
    }

    private func arayuzGuncelle() {
        switch kaynak.durum {
        case .araniyor:
            durumKatmani.goster(["iphone"], "iPhone'unu kabloyla bağla",
                                "Telefonun kilidini aç. Ekranda \"Bu bilgisayara güvenilsin mi?\" sorusu çıkarsa Güven'e dokun.", .donen)
        case .kilitli(let ad):
            durumKatmani.goster(["lock.iphone", "lock.fill"], "\(ad) kilitli",
                                "Telefonun kilidini aç. \"Bu bilgisayara güvenilsin mi?\" sorusu çıkarsa Güven'e dokun ve telefon şifreni gir.", .donen)
        case .okunuyor(let ad, let yuzde):
            durumKatmani.goster(["photo.on.rectangle.angled", "photo.on.rectangle"], "Fotoğraflar okunuyor",
                                "\(ad) · %\(yuzde)", .cubuk(Double(yuzde)))
        case .hazir(let ad):
            durumKatmani.isHidden = true
            adEtiket.stringValue = ad
            panelGuncelle(ozet: sonOzet)
        }
        let hazir: Bool = { if case .hazir = kaynak.durum { return true }; return false }()
        ust.isHidden = false
        uyariSarici.isHidden = !(hazir && kaynak.iCloudAcik == true)
        bosGuncelle()
        altGuncelle()
    }

    private func bosGuncelle() {
        guard case .hazir = kaynak.durum, gosterilen.isEmpty else { bosKatman.isHidden = true; return }
        if gorunum == .yer {
            if yerTuru != .videolar && yerTarayici.calisiyor {
                let y = yerTarayici.toplam > 0 ? Double(yerTarayici.biten) / Double(yerTarayici.toplam) * 100 : 0
                bosKatman.goster(["sparkles", "magnifyingglass"], "Fotoğraflar inceleniyor", "\(Bicim.sayi(yerTarayici.biten)) / \(Bicim.sayi(yerTarayici.toplam))", .cubuk(y))
            } else {
                let (b, a): (String, String) = {
                    switch yerTuru {
                    case .videolar: return ("Telefonda video yok", "")
                    case .kopyalar: return ("Kopya bulunamadı", "Aynı fotoğrafın birden fazla kopyası yok.")
                    case .benzerler: return ("Benzer kare bulunamadı", "Arka arkaya çekilmiş çok benzer fotoğraf yok.")
                    case .bulanik: return ("Bulanık fotoğraf bulunamadı", "")
                    }
                }()
                bosKatman.goster(["checkmark.circle"], b, a, .yok)
            }
        } else if gorunum == .ekran {
            if taraniyor {
                let y = taramaToplam > 0 ? Double(taramaBiten) / Double(taramaToplam) * 100 : 0
                bosKatman.goster(["magnifyingglass"], "Ekran fotoğrafları aranıyor", "\(Bicim.sayi(taramaBiten)) / \(Bicim.sayi(taramaToplam))", .cubuk(y))
            } else {
                bosKatman.goster(["checkmark.circle"], "Ekran fotoğrafı yok", "Bu telefonda ekran fotoğrafı bulunamadı.", .yok)
            }
        } else {
            bosKatman.goster(["photo"], "Telefonda fotoğraf yok", "", .yok)
        }
    }

    var seciliOgeler: [Oge] {
        izgara.selectionIndexPaths.map { $0.item }.sorted().compactMap { $0 < gosterilen.count ? gosterilen[$0] : nil }
    }

    private func altGuncelle() {
        let n = izgara.selectionIndexPaths.count
        aktarButon.title = n > 0 ? "Mac'e Al (\(Bicim.sayi(n)))" : "Mac'e Al"
        aktarButon.isEnabled = n > 0
        silButon.isEnabled = n > 0
        tumunuSecButon.isEnabled = !gosterilen.isEmpty
        tumunuSecButon.title = (!gosterilen.isEmpty && n == gosterilen.count) ? "Seçimi Kaldır" : "Tümünü Seç"
        var bilgi: String
        if gorunum == .yer {
            bilgi = yerTuru != .videolar && yerTarayici.calisiyor
                ? "Fotoğraflar inceleniyor… \(Bicim.sayi(yerTarayici.biten)) / \(Bicim.sayi(yerTarayici.toplam))" : yerOzet
        } else if gorunum == .ekran {
            bilgi = taraniyor ? "Ekran fotoğrafları aranıyor… \(Bicim.sayi(taramaBiten)) / \(Bicim.sayi(taramaToplam))"
                              : "\(Bicim.sayi(gosterilen.count)) ekran fotoğrafı"
        } else {
            bilgi = "\(Bicim.sayi(gosterilen.count)) öğe"
        }
        if n > 0 { bilgi += " · \(Bicim.sayi(n)) seçili" }
        bilgiEtiket.stringValue = bilgi
    }

    private func yerGuncelle() {
        let p = hedefKlasor.path
        let parcalar = FileManager.default.componentsToDisplay(forPath: p) ?? p.split(separator: "/").map(String.init)
        yerEtiket.stringValue = "Kayıt yeri: " + parcalar.suffix(2).joined(separator: " › ")
        yerEtiket.toolTip = p
    }

    // MARK: Liste

    private func listeyiYenile() {
        let secili = Set(seciliOgeler.map { ObjectIdentifier($0) })
        switch gorunum {
        case .tumu: gosterilen = kaynak.ogeler
        case .ekran: gosterilen = kaynak.ogeler.filter { $0.ekranFotografi == true }
        case .yer: gosterilen = yerListesi()
        }
        izgara.reloadData()
        let yeniSecim = Set(gosterilen.indices.filter { secili.contains(ObjectIdentifier(gosterilen[$0])) }.map { IndexPath(item: $0, section: 0) })
        if !yeniSecim.isEmpty { izgara.selectItems(at: yeniSecim, scrollPosition: []) }
        bosGuncelle()
        altGuncelle()
    }

    private func yenilemeIste() {
        guard !yenilemeBekliyor else { return }
        yenilemeBekliyor = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.yenilemeBekliyor = false
            self?.listeyiYenile()
        }
    }

    func collectionView(_ cv: NSCollectionView, numberOfItemsInSection s: Int) -> Int { gosterilen.count }

    func collectionView(_ cv: NSCollectionView, itemForRepresentedObjectAt ip: IndexPath) -> NSCollectionViewItem {
        let h = cv.makeItem(withIdentifier: Hucre.kimlik, for: ip) as! Hucre
        let o = gosterilen[ip.item]
        let r = gorunum == .yer ? yerRozet[ObjectIdentifier(o)] : nil
        h.doldur(o, rozet: r?.0, vurgu: r?.1 ?? false)
        if o.kucukResim == nil && !o.kucukIstendi {
            o.kucukIstendi = true
            kaynak.kucukResimIste(o) { [weak self] r in
                o.kucukResim = r
                guard let self = self, o.onizleme == nil else { return }
                self.hucreyiYenile(o)
            }
        }
        onizlemeIste(o)
        return h
    }

    // MARK: Net önizleme

    private func hucreyiYenile(_ o: Oge) {
        for case let g as Hucre in izgara.visibleItems() where g.oge === o { g.gorunum.resimAyarla(o.gorunenResim) }
    }

    /// Hücre boyuna (ekranın retina ölçeğiyle) göre gereken piksel; az sayıda basamak, sık sık yeniden istenmesin
    var istenenPiksel: Int {
        let boy = (izgara.collectionViewLayout as? NSCollectionViewFlowLayout)?.itemSize.width ?? 150
        let gereken = Int(ceil(boy * (pencere.backingScaleFactor > 0 ? pencere.backingScaleFactor : 2)))
        return [256, 384, 512, 768, 1024].first { $0 >= gereken } ?? 1024
    }

    private func onizlemeIste(_ o: Oge) {
        let px = istenenPiksel
        guard o.onizlemePiksel < px, o.onizlemeIstenen < px else { return }
        o.onizlemeIstenen = px
        onizlemeKuyrugu.removeAll { $0 === o }
        onizlemeKuyrugu.append(o)
        // Görünürlük yerleşimden sonra belli olur
        DispatchQueue.main.async { [weak self] in self?.onizlemeSonraki() }
    }

    /// Kaydırınca ve çubuk bırakılınca: görünen hücreler için net önizleme iste
    @objc func gorunenleriYukselt() {
        guard !yukseltmeBekliyor else { return }
        yukseltmeBekliyor = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self = self else { return }
            self.yukseltmeBekliyor = false
            for case let h as Hucre in self.izgara.visibleItems() { if let o = h.oge { self.onizlemeIste(o) } }
        }
    }

    private func onizlemeSonraki() {
        let gorunen = Set(izgara.indexPathsForVisibleItems().compactMap { $0.item < gosterilen.count ? ObjectIdentifier(gosterilen[$0.item]) : nil })
        while onizlemeCalisan < 3, let o = onizlemeKuyrugu.popLast() {
            // Kaydırıp geçilen öğeyi atla; yeniden görününce tekrar istenir
            guard gorunen.contains(ObjectIdentifier(o)) else { o.onizlemeIstenen = o.onizlemePiksel; continue }
            let px = o.onizlemeIstenen
            onizlemeCalisan += 1
            kaynak.onizlemeIste(o, piksel: px) { [weak self] r in
                guard let self = self else { return }
                self.onizlemeCalisan -= 1
                if let r = r, px > o.onizlemePiksel {
                    o.onizleme = r; o.onizlemePiksel = px
                    self.onizlemeSirasi.removeAll { $0 === o }
                    self.onizlemeSirasi.append(o)
                    self.bellekSinirla()
                    self.hucreyiYenile(o)
                } else if r == nil {
                    o.onizlemePiksel = max(o.onizlemePiksel, px)   // telefon veremedi: küçükle kal, tekrar sorma
                }
                self.onizlemeSonraki()
                if self.onizlemeCalisan == 0 && self.onizlemeKuyrugu.isEmpty { self.test?.log("onizleme-bitti:\(self.onizlemeOzeti())") }
            }
        }
    }

    /// Belleği şişirmesin: büyük önizlemelerin toplamı ~350 MB'ı geçince en eskiyi bırak
    private func bellekSinirla() {
        let gorunen = Set(izgara.visibleItems().compactMap { ($0 as? Hucre)?.oge }.map { ObjectIdentifier($0) })
        var toplam = onizlemeSirasi.reduce(0) { $0 + $1.onizlemePiksel * $1.onizlemePiksel * 4 }
        var i = 0
        while toplam > 350_000_000 && i < onizlemeSirasi.count {
            let o = onizlemeSirasi[i]
            if gorunen.contains(ObjectIdentifier(o)) { i += 1; continue }
            toplam -= o.onizlemePiksel * o.onizlemePiksel * 4
            o.onizleme = nil; o.onizlemePiksel = 0; o.onizlemeIstenen = 0
            onizlemeSirasi.remove(at: i)
        }
    }

    /// Test için: görünen hücrelerin boyu ve önizleme çözünürlükleri
    func onizlemeOzeti() -> String {
        let boy = (izgara.collectionViewLayout as? NSCollectionViewFlowLayout)?.itemSize.width ?? 0
        let gorunen = izgara.indexPathsForVisibleItems().compactMap { $0.item < gosterilen.count ? gosterilen[$0.item] : nil }
        let enAz = gorunen.map { $0.onizlemePiksel }.min() ?? 0
        let net = gorunen.filter { $0.onizlemePiksel >= istenenPiksel }.count
        return "boy=\(Int(boy)) istenen=\(istenenPiksel) gorunen=\(gorunen.count) net=\(net) enaz=\(enAz)"
    }

    @objc func boyutDegisti() {
        UserDefaults.standard.set(boyutCubugu.doubleValue, forKey: "izgaraBoyutu")
        guard let d = izgara.collectionViewLayout as? IzgaraDuzeni else { return }
        let yeni = CGFloat(boyutCubugu.doubleValue.rounded())
        guard yeni != d.hedef else { return }
        // Kaydırma konumunu oransal koru
        let kv = kaydirma.contentView
        let eskiBoy = max(1, izgara.frame.height - kv.bounds.height)
        let oran = kv.bounds.origin.y / eskiBoy
        d.hedef = yeni
        d.invalidateLayout()
        izgara.layoutSubtreeIfNeeded()
        let yeniBoy = max(0, izgara.frame.height - kv.bounds.height)
        kv.scroll(to: NSPoint(x: 0, y: min(yeniBoy, max(0, oran * yeniBoy))))
        kaydirma.reflectScrolledClipView(kv)
        gorunenleriYukselt()
    }

    func collectionView(_ cv: NSCollectionView, didSelectItemsAt ip: Set<IndexPath>) { altGuncelle() }
    func collectionView(_ cv: NSCollectionView, didDeselectItemsAt ip: Set<IndexPath>) { altGuncelle() }

    // MARK: Eylemler

    @objc func gorunumDegisti() {
        gorunumAyarla(gorunumSecici.selectedSegment == 1 ? .ekran : .tumu)
    }

    func gorunumAyarla(_ g: Gorunum) {
        gorunumSecici.selectedSegment = g == .ekran ? 1 : 0
        guard g != gorunum else { return }
        gorunum = g
        izgara.deselectAll(nil)
        if g == .ekran { taramaBaslat() }
        listeyiYenile()
        if g == .yer { oneriSec() }
        izgara.scroll(.zero)
    }

    // MARK: Yer açma

    @objc func yerSeciciDegisti() { yerTuruAyarla(YerTuru(rawValue: yerSecici.selectedSegment) ?? .videolar) }

    func yerTuruAyarla(_ t: YerTuru) {
        yerSecici.selectedSegment = t.rawValue
        guard t != yerTuru else { return }
        yerTuru = t
        izgara.deselectAll(nil)
        listeyiYenile()
        oneriSec()
        izgara.scroll(.zero)
        test?.log("yer-tur:\(t)")
    }

    /// Seçili sekmenin listesi; kopya ve benzerlerde gruplar yan yana, saklanması önerilen başta
    private func yerListesi() -> [Oge] {
        yerRozet = [:]
        let liste = kaynak.ogeler
        func boyutRozeti(_ o: Oge) -> (String, Bool) { (Boyut.yaz(o.boyut), false) }
        switch yerTuru {
        case .videolar:
            let v = YerAnalizi.videolar(liste)
            for o in v { yerRozet[ObjectIdentifier(o)] = boyutRozeti(o) }
            let toplam = v.reduce(Int64(0)) { $0 + $1.boyut }
            yerOzet = v.isEmpty ? "Video yok" : "\(Bicim.sayi(v.count)) video · toplam \(Boyut.yaz(toplam)) · en büyükler başta"
            return v
        case .kopyalar, .benzerler:
            let kopya = YerAnalizi.kopyalar(liste)
            let gruplar = yerTuru == .kopyalar ? kopya : YerAnalizi.benzerler(liste, kopyaGruplari: kopya)
            var sonuc: [Oge] = []
            for (n, g) in gruplar.enumerated() {
                for (i, o) in g.ogeler.enumerated() {
                    yerRozet[ObjectIdentifier(o)] = i == 0 ? ("\(n + 1) · \(yerTuru == .kopyalar ? "Saklanacak" : "En net")", true) : ("\(n + 1)", false)
                    sonuc.append(o)
                }
            }
            let kazanc = gruplar.reduce(Int64(0)) { $0 + $1.fazlaBayt }
            let fazla = gruplar.reduce(0) { $0 + $1.fazla.count }
            yerOzet = gruplar.isEmpty ? "" : "\(Bicim.sayi(gruplar.count)) grup · fazla olan \(Bicim.sayi(fazla)) öğe seçildi · \(Boyut.yaz(kazanc)) yer açılır"
            return sonuc
        case .bulanik:
            let b = YerAnalizi.bulaniklar(liste, duzler: yerTarayici.duzler)
            let toplam = b.reduce(Int64(0)) { $0 + $1.boyut }
            yerOzet = b.isEmpty ? "" : "\(Bicim.sayi(b.count)) bulanık olabilecek fotoğraf · \(Boyut.yaz(toplam)) · silmeden önce bak"
            return b
        }
    }

    /// Kopya ve benzerlerde saklanacak olan dışındakileri seçer (silmek yine düğmeye ve onaya bağlı)
    func oneriSec() {
        guard gorunum == .yer, yerTuru == .kopyalar || yerTuru == .benzerler else { altGuncelle(); return }
        let secilecek = Set(gosterilen.indices.filter { yerRozet[ObjectIdentifier(gosterilen[$0])]?.1 == false }.map { IndexPath(item: $0, section: 0) })
        izgara.deselectAll(nil)
        if !secilecek.isEmpty { izgara.selectItems(at: secilecek, scrollPosition: []) }
        altGuncelle()
        test?.log("yer-secili:\(secilecek.count)")
    }

    private func yerIlerledi() {
        guard gorunum == .yer, yerTuru != .videolar else { return }
        if gosterilen.isEmpty { bosGuncelle() }
        altGuncelle()
    }

    private func yerBitti() {
        let liste = kaynak.ogeler
        let kopya = YerAnalizi.kopyalar(liste)
        func ad(_ g: [YerGrubu]) -> String { g.map { $0.ogeler.map { $0.ad }.joined(separator: "+") }.joined(separator: "|") }
        test?.log("yer-bitti:kopya=\(ad(kopya)) benzer=\(ad(YerAnalizi.benzerler(liste, kopyaGruplari: kopya))) bulanik=\(YerAnalizi.bulaniklar(liste, duzler: yerTarayici.duzler).map { $0.ad }.joined(separator: ",")) video=\(YerAnalizi.videolar(liste).map { $0.ad }.joined(separator: ","))")
        test?.log("yer-netlik:" + liste.filter { $0.netlik != nil }.sorted { $0.ad < $1.ad }.map { String(format: "%@=%.0f", $0.ad, $0.netlik!) }.joined(separator: ","))
        guard gorunum == .yer else { return }
        listeyiYenile()
        oneriSec()
    }

    func windowDidMove(_ notification: Notification) {
        let k = pencere.frame.origin
        if let s = sonPencereKonumu, bolum == .telefon || bolum == .pil {
            let g = max(-1.5, min(1.5, (k.x - s.x) / 30))
            if abs(g) > 0.05 { panel.telefon.sars(g); pilPaneli.pil.sars(g) }
        }
        sonPencereKonumu = k
    }

    @objc func tumunuSec() {
        if !gosterilen.isEmpty && izgara.selectionIndexPaths.count == gosterilen.count { izgara.deselectAll(nil) }
        else { izgara.selectAll(nil) }
        altGuncelle()
    }

    func ilkleriSec(_ n: Int) {
        izgara.deselectAll(nil)
        izgara.selectItems(at: Set((0..<min(n, gosterilen.count)).map { IndexPath(item: $0, section: 0) }), scrollPosition: [])
        altGuncelle()
    }

    @objc func silKutusuDegisti() {
        UserDefaults.standard.set(silKutusu.state == .on, forKey: "aldiktanSonraSil")
    }

    @objc func yerSec() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.prompt = "Seç"; p.message = "Mac'e alınanların kaydedileceği klasörü seç"
        p.directoryURL = hedefKlasor.deletingLastPathComponent()
        p.beginSheetModal(for: pencere) { [weak self] r in
            if r == .OK, let u = p.url { self?.hedefKlasor = u }
        }
    }

    // MARK: Ekran fotoğrafları

    func taramaBaslat() {
        var yeni: [Oge] = []
        for o in kaynak.ogeler where o.ekranFotografi == nil {
            if o.tur == .foto && EkranFotografi.aday(uzanti: o.uzanti, genislik: o.genislik, yukseklik: o.yukseklik) { yeni.append(o) }
            else { o.ekranFotografi = false }
        }
        let kuyrukta = Set(taramaKuyrugu.map { ObjectIdentifier($0) })
        yeni = yeni.filter { !kuyrukta.contains(ObjectIdentifier($0)) }
        if !taraniyor { taramaToplam = 0; taramaBiten = 0 }
        guard !yeni.isEmpty || taraniyor else { test?.log("ss-bitti:" + ekranAdlari()); return }
        taramaKuyrugu.append(contentsOf: yeni.reversed())
        taramaToplam += yeni.count
        taraniyor = true
        while taramaCalisan < 4 && !taramaKuyrugu.isEmpty { taramaSonraki() }
        bosGuncelle(); altGuncelle()
    }

    private func taramaSonraki() {
        guard let o = taramaKuyrugu.popLast() else {
            if taramaCalisan == 0 && taraniyor {
                taraniyor = false
                listeyiYenile()
                panelGuncelle(ozet: sonOzet)
                test?.log("ss-bitti:" + ekranAdlari())
            }
            return
        }
        taramaCalisan += 1
        kaynak.metadataIste(o) { [weak self] md in
            guard let self = self else { return }
            o.ekranFotografi = EkranFotografi.karar(metadata: md, uzanti: o.uzanti, genislik: o.genislik, yukseklik: o.yukseklik)
            self.taramaCalisan -= 1
            self.taramaBiten += 1
            if self.gorunum == .ekran { self.yenilemeIste(); self.bosGuncelle(); self.altGuncelle() }
            self.taramaSonraki()
        }
    }

    private func ekranAdlari() -> String {
        kaynak.ogeler.filter { $0.ekranFotografi == true }.map { $0.ad }.sorted().joined(separator: ",")
    }

    // MARK: Silme

    @objc func silTiklandi() {
        let secilen = seciliOgeler
        guard !secilen.isEmpty else { return }
        soru("\(Bicim.sayi(secilen.count)) öğe telefondan silinsin mi?",
             "Silinenler bu Mac'e alınmaz. Bu işlem geri alınamayabilir.",
             evet: "Sil", yikici: true) { [weak self] tamam in
            if tamam { self?.sil(secilen, sonra: nil) }
        }
    }

    private func sil(_ secilen: [Oge], sonra: ((Int, String?) -> Void)?) {
        let bekle = BeklemePenceresi(baslik: "Telefondan siliniyor…", durdurulabilir: false)
        bekle.ac(pencere)
        bekle.ayarla(nil, "\(Bicim.sayi(secilen.count)) öğe")
        kaynak.sil(secilen) { [weak self] silinen, hata in
            guard let self = self else { return }
            bekle.kapat(self.pencere)
            self.test?.log("silindi:\(silinen.count)")
            if let sonra = sonra { sonra(silinen.count, hata); return }
            var bilgi = ""
            if let h = hata { bilgi = "\(Bicim.sayi(secilen.count - silinen.count)) öğe silinemedi: \(h)" }
            self.bilgi("\(Bicim.sayi(silinen.count)) öğe telefondan silindi.", bilgi, ek: nil, sonra: nil)
        }
    }

    // MARK: Mac'e alma

    @objc func aktarTiklandi() {
        let secilen = seciliOgeler
        guard !secilen.isEmpty else { return }
        if silKutusu.state == .on {
            soru("\(Bicim.sayi(secilen.count)) öğe Mac'e alınıp telefondan silinsin mi?",
                 "Yalnızca Mac'e sorunsuz alınanlar telefondan silinir. Silme işlemi geri alınamayabilir.",
                 evet: "Al ve Sil", yikici: true) { [weak self] tamam in
                if tamam { self?.aktar(secilen, sil: true) }
            }
        } else {
            aktar(secilen, sil: false)
        }
    }

    private func aktar(_ secilen: [Oge], sil silinsin: Bool) {
        let hedef = hedefKlasor
        let bekle = BeklemePenceresi(baslik: "Mac'e alınıyor…", durdurulabilir: true)
        iptal = false
        bekle.durdur = { [weak self] in self?.iptal = true }
        bekle.ac(pencere)
        var alinan: [Oge] = []
        var sonDosyalar: [URL] = []
        var hatalar: [String] = []
        let gecici = FileManager.default.temporaryDirectory.appendingPathComponent("Cebim-\(UUID().uuidString)")

        func bitir() {
            try? FileManager.default.removeItem(at: gecici)
            let ozet: (Int, String?) -> Void = { [weak self] silinen, silHata in
                guard let self = self else { return }
                bekle.kapat(self.pencere)
                self.test?.log("aktar-sonuc:alinan=\(alinan.count) silinen=\(silinen) hata=\(hatalar.count)")
                var satirlar: [String] = []
                if !alinan.isEmpty { satirlar.append("Fotoğraflar JPG olarak, videolar olduğu gibi kaydedildi.") }
                if silinsin && silinen > 0 { satirlar.append("\(Bicim.sayi(silinen)) öğe telefondan silindi.") }
                if let h = silHata { satirlar.append("Telefondan silinemeyenler var: \(h)") }
                if !hatalar.isEmpty {
                    let ilk = hatalar.prefix(5).joined(separator: "\n")
                    satirlar.append("\(Bicim.sayi(hatalar.count)) öğe alınamadı (aslı iCloud'da olabilir):\n\(ilk)\(hatalar.count > 5 ? "\n…" : "")")
                }
                if self.iptal { satirlar.insert("Durduruldu.", at: 0) }
                let baslik = alinan.isEmpty ? "Hiçbir öğe alınamadı." : "\(Bicim.sayi(alinan.count)) öğe Mac'e alındı."
                self.bilgi(baslik, satirlar.joined(separator: "\n\n"), ek: sonDosyalar.isEmpty ? nil : "Klasörü Göster") { [weak self] ek in
                    if ek { NSWorkspace.shared.activateFileViewerSelecting(sonDosyalar.isEmpty ? [self?.hedefKlasor].compactMap { $0 } : sonDosyalar) }
                }
            }
            if silinsin && !alinan.isEmpty && !iptal {
                bekle.ayarla(nil, "Telefondan siliniyor…")
                kaynak.sil(alinan) { silinen, hata in ozet(silinen.count, hata) }
            } else {
                ozet(0, nil)
            }
        }

        func sonraki(_ i: Int) {
            if i >= secilen.count || iptal { bitir(); return }
            let o = secilen[i]
            bekle.ayarla(Double(i) / Double(secilen.count) * 100, "\(Bicim.sayi(i + 1)) / \(Bicim.sayi(secilen.count)) · \(o.ad)")
            let klasor = gecici.appendingPathComponent("\(i)")
            try? FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
            kaynak.indir(o, klasor: klasor) { url, hata in
                if let url = url {
                    do {
                        let son = try Donusturucu.yerlestir(url, hedefKlasor: hedef, tarih: o.tarih)
                        alinan.append(o); sonDosyalar.append(son)
                    } catch {
                        hatalar.append("\(o.ad): \(error.localizedDescription)")
                    }
                } else {
                    hatalar.append("\(o.ad): \(hata ?? "alınamadı")")
                }
                try? FileManager.default.removeItem(at: klasor)
                sonraki(i + 1)
            }
        }
        sonraki(0)
    }

    // MARK: Uyarılar

    func soru(_ mesaj: String, _ aciklama: String, evet: String, yikici: Bool, _ sonuc: @escaping (Bool) -> Void) {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = mesaj
        a.informativeText = aciklama
        let b = a.addButton(withTitle: evet)
        b.hasDestructiveAction = yikici
        a.addButton(withTitle: "Vazgeç")
        test?.log("soru:\(mesaj)")
        a.beginSheetModal(for: pencere) { r in sonuc(r == .alertFirstButtonReturn) }
        test?.otomatikBas(a)
    }

    func bilgi(_ mesaj: String, _ aciklama: String, ek: String?, sonra: ((Bool) -> Void)?) {
        let a = NSAlert()
        a.messageText = mesaj
        a.informativeText = aciklama
        a.addButton(withTitle: "Tamam")
        if let ek = ek { a.addButton(withTitle: ek) }
        test?.log("bilgi:\(mesaj)")
        a.beginSheetModal(for: pencere) { [weak self] r in
            sonra?(r == .alertSecondButtonReturn)
            self?.test?.adimBitti()
        }
        test?.otomatikBas(a)
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
}

/// İlerleme çubuklu küçük sayfa (Mac'e alırken, silerken)
final class BeklemePenceresi {
    let pencere: NSWindow
    private let baslik = NSTextField(labelWithString: "")
    private let ayrinti = NSTextField(labelWithString: "")
    private let cubuk = NSProgressIndicator()
    private let durdurButon = NSButton(title: "Durdur", target: nil, action: nil)
    var durdur: (() -> Void)?

    init(baslik metin: String, durdurulabilir: Bool) {
        pencere = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 132), styleMask: [.titled], backing: .buffered, defer: false)
        let kok = NSView()
        pencere.contentView = kok
        baslik.stringValue = metin
        baslik.font = .systemFont(ofSize: 13, weight: .semibold)
        ayrinti.font = .systemFont(ofSize: 11)
        ayrinti.textColor = .secondaryLabelColor
        ayrinti.lineBreakMode = .byTruncatingMiddle
        cubuk.style = .bar; cubuk.minValue = 0; cubuk.maxValue = 100
        // Mac'e alırken yüzde gösterilir; silerken telefon yüzde vermez
        cubuk.isIndeterminate = !durdurulabilir
        if !durdurulabilir { cubuk.startAnimation(nil) }
        durdurButon.bezelStyle = .rounded
        durdurButon.target = self; durdurButon.action = #selector(durdurTiklandi)
        durdurButon.isHidden = !durdurulabilir
        for v in [baslik, cubuk, ayrinti, durdurButon] as [NSView] { kok.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            baslik.topAnchor.constraint(equalTo: kok.topAnchor, constant: 20),
            baslik.leadingAnchor.constraint(equalTo: kok.leadingAnchor, constant: 20),
            baslik.trailingAnchor.constraint(lessThanOrEqualTo: kok.trailingAnchor, constant: -20),
            cubuk.topAnchor.constraint(equalTo: baslik.bottomAnchor, constant: 12),
            cubuk.leadingAnchor.constraint(equalTo: kok.leadingAnchor, constant: 20),
            cubuk.trailingAnchor.constraint(equalTo: kok.trailingAnchor, constant: -20),
            ayrinti.topAnchor.constraint(equalTo: cubuk.bottomAnchor, constant: 8),
            ayrinti.leadingAnchor.constraint(equalTo: kok.leadingAnchor, constant: 20),
            ayrinti.trailingAnchor.constraint(lessThanOrEqualTo: durdurButon.leadingAnchor, constant: -12),
            durdurButon.trailingAnchor.constraint(equalTo: kok.trailingAnchor, constant: -20),
            durdurButon.bottomAnchor.constraint(equalTo: kok.bottomAnchor, constant: -16),
            ayrinti.centerYAnchor.constraint(equalTo: durdurButon.centerYAnchor),
        ])
    }

    @objc private func durdurTiklandi() {
        durdurButon.isEnabled = false
        ayrinti.stringValue = "Durduruluyor…"
        durdur?()
    }

    func ac(_ ana: NSWindow) { ana.beginSheet(pencere, completionHandler: nil) }
    func kapat(_ ana: NSWindow) { ana.endSheet(pencere) }

    func ayarla(_ yuzde: Double?, _ metin: String) {
        if let y = yuzde {
            if cubuk.isIndeterminate { cubuk.stopAnimation(nil); cubuk.isIndeterminate = false }
            cubuk.doubleValue = y
        } else if !cubuk.isIndeterminate {
            cubuk.isIndeterminate = true; cubuk.startAnimation(nil)
        }
        if durdurButon.isEnabled || durdurButon.isHidden { ayrinti.stringValue = metin }
    }
}
