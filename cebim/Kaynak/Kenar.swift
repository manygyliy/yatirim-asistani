// Cebim: soldaki bölüm listesi (Telefon, Fotoğraflar, Ekran Fotoğrafları). Powered by Feridun Akgüngör
import Cocoa

enum Bolum: Int, CaseIterable { case telefon, fotograflar, ekran, yer, pil, yedek, aktar }

final class KenarOgesi: NSButton {
    let bolum: Bolum
    var secili = false { didSet { needsDisplay = true; renkleriGuncelle() } }
    private let simgeGorunum = NSImageView()
    private let yazi = NSTextField(labelWithString: "")
    private let zemin = NSView()

    init(_ b: Bolum, _ baslik: String, _ simgeler: [String]) {
        bolum = b
        super.init(frame: .zero)
        title = ""; isBordered = false; bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        wantsLayer = true
        zemin.wantsLayer = true
        zemin.layer?.cornerRadius = 8
        simgeGorunum.image = simgeler.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }.first
        simgeGorunum.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        yazi.stringValue = baslik
        yazi.font = .systemFont(ofSize: 13)
        for v in [zemin, simgeGorunum, yazi] as [NSView] { addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 34),
            zemin.leadingAnchor.constraint(equalTo: leadingAnchor), zemin.trailingAnchor.constraint(equalTo: trailingAnchor),
            zemin.topAnchor.constraint(equalTo: topAnchor), zemin.bottomAnchor.constraint(equalTo: bottomAnchor),
            simgeGorunum.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            simgeGorunum.centerYAnchor.constraint(equalTo: centerYAnchor),
            simgeGorunum.widthAnchor.constraint(equalToConstant: 18),
            yazi.leadingAnchor.constraint(equalTo: simgeGorunum.trailingAnchor, constant: 9),
            yazi.centerYAnchor.constraint(equalTo: centerYAnchor),
            yazi.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
        ])
        setAccessibilityLabel(baslik)
        renkleriGuncelle()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() { renkleriGuncelle() }

    private func renkleriGuncelle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            zemin.layer?.backgroundColor = secili ? Renk.kart.cgColor : NSColor.clear.cgColor
            zemin.layer?.shadowOpacity = secili ? 0.08 : 0
            zemin.layer?.shadowRadius = 2; zemin.layer?.shadowOffset = CGSize(width: 0, height: -1)
        }
        yazi.font = .systemFont(ofSize: 13, weight: secili ? .semibold : .regular)
        yazi.textColor = secili ? .labelColor : Renk.ikincil
        simgeGorunum.contentTintColor = secili ? Renk.vurgu : Renk.ucuncul
    }
}

final class KenarCubugu: NSView {
    private(set) var ogeler: [KenarOgesi] = []
    var secildi: ((Bolum) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let baslik = NSTextField(labelWithString: "CEBİM")
        baslik.font = .systemFont(ofSize: 11, weight: .semibold)
        baslik.textColor = Renk.ucuncul
        ogeler = [
            KenarOgesi(.telefon, "Telefon", ["iphone"]),
            KenarOgesi(.fotograflar, "Fotoğraflar", ["photo.on.rectangle", "photo"]),
            KenarOgesi(.ekran, "Ekran Fotoğrafları", ["camera.viewfinder", "viewfinder"]),
        ]
        let bakim = [
            KenarOgesi(.yer, "Yer Aç", ["sparkles", "trash"]),
            KenarOgesi(.pil, "Pil", ["battery.75percent", "battery.75"]),
        ]
        let yedek = [
            KenarOgesi(.yedek, "Yedek", ["externaldrive", "internaldrive"]),
            KenarOgesi(.aktar, "Dışa Aktar", ["square.and.arrow.up", "tray.and.arrow.up"]),
        ]
        ogeler += bakim + yedek
        for o in ogeler { o.target = self; o.action = #selector(tiklandi(_:)) }
        let yedekBaslik = NSTextField(labelWithString: "YEDEK")
        yedekBaslik.font = .systemFont(ofSize: 11, weight: .semibold)
        yedekBaslik.textColor = Renk.ucuncul
        let yigin3 = NSStackView(views: yedek)
        yigin3.orientation = .vertical; yigin3.alignment = .width; yigin3.spacing = 2
        for o in yedek {
            o.setContentHuggingPriority(.defaultLow, for: .horizontal)
            o.widthAnchor.constraint(equalTo: yigin3.widthAnchor).isActive = true
        }
        let bakimBaslik = NSTextField(labelWithString: "BAKIM")
        bakimBaslik.font = .systemFont(ofSize: 11, weight: .semibold)
        bakimBaslik.textColor = Renk.ucuncul
        let imza = NSTextField(labelWithString: "Powered by Feridun Akgüngör")
        imza.font = .systemFont(ofSize: 10)
        imza.textColor = Renk.ucuncul
        let yigin = NSStackView(views: Array(ogeler.prefix(3)))
        yigin.orientation = .vertical; yigin.alignment = .width; yigin.spacing = 2
        let yigin2 = NSStackView(views: bakim)
        yigin2.orientation = .vertical; yigin2.alignment = .width; yigin2.spacing = 2
        for o in bakim {
            o.setContentHuggingPriority(.defaultLow, for: .horizontal)
            o.widthAnchor.constraint(equalTo: yigin2.widthAnchor).isActive = true
        }
        for o in ogeler.prefix(3) {
            o.setContentHuggingPriority(.defaultLow, for: .horizontal)
            o.widthAnchor.constraint(equalTo: yigin.widthAnchor).isActive = true
        }
        for v in [baslik, yigin, bakimBaslik, yigin2, yedekBaslik, yigin3, imza] as [NSView] { addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            baslik.topAnchor.constraint(equalTo: topAnchor, constant: 48),
            baslik.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            yigin.topAnchor.constraint(equalTo: baslik.bottomAnchor, constant: 8),
            yigin.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            yigin.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            bakimBaslik.topAnchor.constraint(equalTo: yigin.bottomAnchor, constant: 20),
            bakimBaslik.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            yigin2.topAnchor.constraint(equalTo: bakimBaslik.bottomAnchor, constant: 8),
            yigin2.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            yigin2.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            yedekBaslik.topAnchor.constraint(equalTo: yigin2.bottomAnchor, constant: 20),
            yedekBaslik.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            yigin3.topAnchor.constraint(equalTo: yedekBaslik.bottomAnchor, constant: 8),
            yigin3.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            yigin3.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            imza.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            imza.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            imza.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Renk.kenar.cgColor }
    override func draw(_ r: NSRect) {}

    func sec(_ b: Bolum) { for o in ogeler { o.secili = o.bolum == b } }

    @objc private func tiklandi(_ o: KenarOgesi) { secildi?(o.bolum) }
}
