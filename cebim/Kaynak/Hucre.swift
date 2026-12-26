// Cebim: ızgaradaki küçük resim hücresi ve ızgara. Powered by Feridun Akgüngör
import Cocoa

/// Sütun sayısını pencere genişliğine göre ayarlayan, hücreleri tam ortalayan düzen
final class IzgaraDuzeni: NSCollectionViewFlowLayout {
    /// Kaydırma çubuğuyla değişen hedef hücre boyu (nokta)
    var hedef: CGFloat = 150
    let bosluk: CGFloat = 6, kenar: CGFloat = 16

    override func prepare() {
        if let cv = collectionView {
            let w = cv.bounds.width
            let sutun = max(2, Int((w - 2 * kenar + bosluk) / (hedef + bosluk)))
            let boy = floor((w - 2 * kenar - CGFloat(sutun - 1) * bosluk) / CGFloat(sutun))
            let artan = w - CGFloat(sutun) * boy - CGFloat(sutun - 1) * bosluk
            itemSize = NSSize(width: boy, height: boy)
            minimumInteritemSpacing = bosluk
            minimumLineSpacing = bosluk
            sectionInset = NSEdgeInsets(top: kenar, left: floor(artan / 2), bottom: kenar, right: artan - floor(artan / 2))
        }
        super.prepare()
    }

    override func shouldInvalidateLayout(forBoundsChange yeni: NSRect) -> Bool {
        yeni.width != (collectionView?.bounds.width ?? 0) || super.shouldInvalidateLayout(forBoundsChange: yeni)
    }
}

/// Tek tıkla seç/bırak (Cmd ya da Shift ile normal davranış, boş yerden sürükleyerek çoklu seçim)
final class Izgara: NSCollectionView {
    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if e.modifierFlags.intersection([.shift, .command]).isEmpty, let ip = indexPathForItem(at: p) {
            window?.makeFirstResponder(self)
            if selectionIndexPaths.contains(ip) {
                deselectItems(at: [ip]); delegate?.collectionView?(self, didDeselectItemsAt: [ip])
            } else {
                selectItems(at: [ip], scrollPosition: []); delegate?.collectionView?(self, didSelectItemsAt: [ip])
            }
            return
        }
        super.mouseDown(with: e)
    }
}

final class HucreGorunum: NSView {
    let resim = CALayer()
    let golge = CAGradientLayer()
    let videoIkon = NSImageView()
    let sureEtiket = NSTextField(labelWithString: "")
    let isaret = NSImageView()
    let isaretZemin = NSView()
    /// Yer açmada sol üstteki küçük etiket (grup numarası, "En net", boyut)
    let rozet = NSTextField(labelWithString: "")
    let rozetZemin = NSView()
    var rozetVurgu = false { didSet { rozetZemin.layer?.backgroundColor = (rozetVurgu ? Renk.su.withAlphaComponent(0.92) : NSColor.black.withAlphaComponent(0.55)).cgColor } }

    var secili = false { didSet { needsDisplay = true; needsLayout = true; guncelle() } }
    var video = false { didSet { guncelle() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        resim.contentsGravity = .resizeAspectFill
        resim.masksToBounds = true
        resim.cornerRadius = 6
        layer?.addSublayer(resim)
        golge.colors = [NSColor.clear.cgColor, NSColor.black.withAlphaComponent(0.55).cgColor]
        golge.startPoint = CGPoint(x: 0.5, y: 0); golge.endPoint = CGPoint(x: 0.5, y: 1)  // katman ters (flipped): 0 üst
        resim.addSublayer(golge)

        videoIkon.image = NSImage(systemSymbolName: "video.fill", accessibilityDescription: "video")
        videoIkon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        videoIkon.contentTintColor = .white
        sureEtiket.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        sureEtiket.textColor = .white
        isaretZemin.wantsLayer = true
        isaretZemin.layer?.backgroundColor = NSColor.white.cgColor
        isaret.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "seçili")
        isaret.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        isaret.contentTintColor = .controlAccentColor
        rozetZemin.wantsLayer = true
        rozetZemin.layer?.cornerRadius = 8
        rozetZemin.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
        rozet.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
        rozet.textColor = .white
        rozetZemin.isHidden = true
        for v in [videoIkon, sureEtiket, isaretZemin, isaret, rozetZemin, rozet] { addSubview(v) }
        guncelle()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override var isFlipped: Bool { true }

    override func updateLayer() {
        resim.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        resim.borderColor = NSColor.controlAccentColor.cgColor
        resim.borderWidth = secili ? 3 : 0
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        resim.frame = bounds
        golge.frame = CGRect(x: 0, y: bounds.height - 30, width: bounds.width, height: 30)
        CATransaction.commit()
        let d: CGFloat = 22
        isaret.frame = NSRect(x: bounds.width - d - 6, y: 6, width: d, height: d)
        isaretZemin.frame = isaret.frame.insetBy(dx: 3, dy: 3)
        isaretZemin.layer?.cornerRadius = isaretZemin.frame.width / 2
        sureEtiket.sizeToFit()
        let h = sureEtiket.frame.height
        videoIkon.frame = NSRect(x: 7, y: bounds.height - 7 - h, width: 14, height: h)
        sureEtiket.frame.origin = NSPoint(x: videoIkon.frame.maxX + 3, y: bounds.height - 7 - h)
        rozet.sizeToFit()
        let r = rozet.frame.size
        rozetZemin.frame = NSRect(x: 6, y: 6, width: ceil(r.width) + 12, height: 16)
        rozet.frame = NSRect(x: rozetZemin.frame.minX + 6, y: rozetZemin.frame.midY - r.height / 2, width: ceil(r.width), height: r.height)
    }

    func guncelle() {
        isaret.isHidden = !secili
        isaretZemin.isHidden = !secili
        videoIkon.isHidden = !video
        sureEtiket.isHidden = !video
        CATransaction.begin(); CATransaction.setDisableActions(true)
        golge.isHidden = !video
        CATransaction.commit()
    }

    func resimAyarla(_ r: NSImage?) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        resim.contents = r
        CATransaction.commit()
    }
}

final class Hucre: NSCollectionViewItem {
    static let kimlik = NSUserInterfaceItemIdentifier("Hucre")
    weak var oge: Oge?
    var gorunum: HucreGorunum { view as! HucreGorunum }

    override func loadView() { view = HucreGorunum(frame: NSRect(x: 0, y: 0, width: 150, height: 150)) }

    override var isSelected: Bool { didSet { gorunum.secili = isSelected } }

    func doldur(_ o: Oge, rozet: String? = nil, vurgu: Bool = false) {
        oge = o
        gorunum.rozet.stringValue = rozet ?? ""
        gorunum.rozet.isHidden = rozet == nil
        gorunum.rozetZemin.isHidden = rozet == nil
        gorunum.rozetVurgu = vurgu
        gorunum.video = o.tur == .video
        gorunum.sureEtiket.stringValue = o.tur == .video ? Bicim.sure(o.sure) : ""
        gorunum.resimAyarla(o.gorunenResim)
        gorunum.secili = isSelected
        gorunum.needsLayout = true
        view.setAccessibilityLabel(o.ad)
    }
}
