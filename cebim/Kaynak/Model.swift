// Cebim: ortak veri yapıları. Powered by Feridun Akgüngör
import Cocoa
import UniformTypeIdentifiers

enum OgeTuru { case foto, video }

/// Telefondaki bir fotoğraf ya da video.
final class Oge: Hashable {
    let ad: String
    let tarih: Date?
    let boyut: Int64
    let genislik: Int
    let yukseklik: Int
    let tur: OgeTuru
    let sure: Double
    /// Gerçek telefonda ICCameraFile, demo modunda dosya URL'si
    let kaynak: AnyObject
    var kucukResim: NSImage?
    var kucukIstendi = false
    /// Izgarada net görünmesi için büyük önizleme (piksel: uzun kenar)
    var onizleme: NSImage?
    var onizlemePiksel = 0
    var onizlemeIstenen = 0
    var gorunenResim: NSImage? { onizleme ?? kucukResim }
    /// nil: henüz bakılmadı
    var ekranFotografi: Bool?
    /// Yer açma için: küçük resmin parmak izi (dHash) ve netlik puanı (nil: henüz incelenmedi)
    var iz: UInt64?
    var netlik: Double?
    var renk: UInt32?
    var incelendi = false

    init(ad: String, tarih: Date?, boyut: Int64, genislik: Int, yukseklik: Int, tur: OgeTuru, sure: Double, kaynak: AnyObject) {
        self.ad = ad; self.tarih = tarih; self.boyut = boyut
        self.genislik = genislik; self.yukseklik = yukseklik
        self.tur = tur; self.sure = sure; self.kaynak = kaynak
    }

    var uzanti: String { (ad as NSString).pathExtension.lowercased() }
    static func == (a: Oge, b: Oge) -> Bool { a === b }
    func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(self)) }

    /// Dosya adından tür (bilinmeyen/desteklenmeyen dosyalar için nil)
    static func tur(adi: String, uti: String?) -> OgeTuru? {
        var tip: UTType?
        if let uti = uti { tip = UTType(uti) }
        if tip == nil || tip == .data || tip == .item { tip = UTType(filenameExtension: (adi as NSString).pathExtension) }
        guard let t = tip else { return nil }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
        if t.conforms(to: .image) { return .foto }
        return nil
    }
}

enum TelefonDurumu: Equatable {
    case araniyor
    case kilitli(String)
    case okunuyor(String, Int)
    case hazir(String)
}

protocol TelefonKaynagiDelegate: AnyObject {
    func durumDegisti(_ durum: TelefonDurumu)
    func ogelerDegisti()
}

protocol TelefonKaynagi: AnyObject {
    var delegate: TelefonKaynagiDelegate? { get set }
    var durum: TelefonDurumu { get }
    /// Yeniden eskiye sıralı
    var ogeler: [Oge] { get }
    /// iCloud Fotoğrafları açık mı (nil: bilinmiyor)
    var iCloudAcik: Bool? { get }
    func basla()
    func kucukResimIste(_ oge: Oge, _ bitti: @escaping (NSImage?) -> Void)
    /// Uzun kenarı en çok `piksel` olan net önizleme
    func onizlemeIste(_ oge: Oge, piksel: Int, _ bitti: @escaping (NSImage?) -> Void)
    func metadataIste(_ oge: Oge, _ bitti: @escaping ([AnyHashable: Any]?) -> Void)
    /// Dosyayı verilen (boş) klasöre indirir
    func indir(_ oge: Oge, klasor: URL, _ bitti: @escaping (URL?, String?) -> Void)
    /// Silinen öğeleri ve varsa hata metnini döndürür
    func sil(_ ogeler: [Oge], _ bitti: @escaping ([Oge], String?) -> Void)
}

enum Bicim {
    static func sayi(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "tr_TR")
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
    static func sure(_ s: Double) -> String {
        let t = Int(s.rounded())
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, (t / 60) % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
}
