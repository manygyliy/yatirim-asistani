// Cebim: yer açma. Büyük videolar, aynı fotoğrafın kopyaları, çok benzer kareler ve bulanık fotoğraflar. Powered by Feridun Akgüngör
import Cocoa

enum YerTuru: Int, CaseIterable {
    case videolar, kopyalar, benzerler, bulanik
    var baslik: String {
        switch self {
        case .videolar: return "Büyük videolar"
        case .kopyalar: return "Kopyalar"
        case .benzerler: return "Benzerler"
        case .bulanik: return "Bulanık"
        }
    }
}

/// Aynı ya da çok benzer öğeler; ilki saklanması önerilen
struct YerGrubu {
    let ogeler: [Oge]
    var fazla: [Oge] { Array(ogeler.dropFirst()) }
    var fazlaBayt: Int64 { fazla.reduce(0) { $0 + $1.boyut } }
}

enum Gorsel {
    static let kopyaFarki = 4       // 64 bitlik izde en çok bu kadar farklı bit: aynı fotoğraf
    static let benzerFarki = 13     // çok benzer kare
    static let benzerSure: TimeInterval = 90
    static let bulanikEsik = 45.0   // netlik puanı bunun altındaysa bulanık

    /// Küçük resimden parmak izi (dHash), netlik (Laplace varyansı) ve düzlük (çok az ayrıntı)
    static func incele(_ cg: CGImage) -> (iz: UInt64, netlik: Double, duz: Bool, renk: UInt32)? {
        guard let kucuk = gri(cg, 9, 8), let renk = ortalamaRenk(cg) else { return nil }
        var iz: UInt64 = 0
        for y in 0..<8 { for x in 0..<8 { iz = (iz << 1) | (kucuk[y * 9 + x] > kucuk[y * 9 + x + 1] ? 1 : 0) } }
        let olcek = 256.0 / Double(max(cg.width, cg.height))
        let w = max(8, Int((Double(cg.width) * min(1, olcek)).rounded())), h = max(8, Int((Double(cg.height) * min(1, olcek)).rounded()))
        guard let p = gri(cg, w, h) else { return nil }
        var top = 0.0, kare = 0.0, n = 0.0, ort = 0.0, ortKare = 0.0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let l = 4 * Double(p[i]) - Double(p[i - 1]) - Double(p[i + 1]) - Double(p[i - w]) - Double(p[i + w])
                top += l; kare += l * l; n += 1
                ort += Double(p[i]); ortKare += Double(p[i]) * Double(p[i])
            }
        }
        guard n > 0 else { return nil }
        let varyans = kare / n - (top / n) * (top / n)
        let sapma = (ortKare / n - (ort / n) * (ort / n)).squareRoot()
        return (iz, varyans, sapma < 12, renk)
    }

    /// Ortalama renk (R, G, B) tek sayıda: aynı biçimli ama farklı renkli kareleri ayırmak için
    static func ortalamaRenk(_ cg: CGImage) -> UInt32? {
        var p = [UInt8](repeating: 0, count: 4)
        let tamam: Bool = p.withUnsafeMutableBytes { t in
            guard let ctx = CGContext(data: t.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard tamam else { return nil }
        let r = UInt32(p[0]) << 16, g = UInt32(p[1]) << 8, b = UInt32(p[2])
        return r | g | b
    }

    static func renkFarki(_ a: UInt32?, _ b: UInt32?) -> Int {
        guard let a = a, let b = b else { return 0 }
        var enCok = 0
        for kaydir: UInt32 in [16, 8, 0] {
            let x = Int((a >> kaydir) & 0xff), y = Int((b >> kaydir) & 0xff)
            enCok = max(enCok, abs(x - y))
        }
        return enCok
    }

    private static func gri(_ cg: CGImage, _ w: Int, _ h: Int) -> [UInt8]? {
        var veri = [UInt8](repeating: 0, count: w * h)
        let tamam: Bool = veri.withUnsafeMutableBytes { tampon in
            guard let ctx = CGContext(data: tampon.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return tamam ? veri : nil
    }

    static func fark(_ a: UInt64, _ b: UInt64) -> Int { (a ^ b).nonzeroBitCount }
}

enum YerAnalizi {
    static func videolar(_ ogeler: [Oge]) -> [Oge] {
        ogeler.filter { $0.tur == .video }.sorted { $0.boyut > $1.boyut }
    }

    private static func boyutAnahtari(_ o: Oge) -> String { "\(min(o.genislik, o.yukseklik))x\(max(o.genislik, o.yukseklik))" }

    /// Aynı fotoğrafın (ya da videonun) kopyaları
    static func kopyalar(_ ogeler: [Oge]) -> [YerGrubu] {
        var gruplar: [[Oge]] = []
        // Fotoğraflar: aynı ölçü ve neredeyse aynı iz
        let fotolar = ogeler.filter { $0.tur == .foto && $0.iz != nil }
        for (_, kova) in Dictionary(grouping: fotolar, by: boyutAnahtari) where kova.count > 1 {
            // Aynı kare: iz ve renk neredeyse aynı, çekim anı aynı (ya da biri tarihsiz). Arka arkaya çekilenler Benzerler'e gider.
            // Yalnız çekim anı tutanlar karşılaştırılır: hepsini hepsiyle karşılaştırmak çok fotoğrafta pencereyi donduruyordu.
            func ayni(_ a: Oge, _ b: Oge) -> Bool {
                Gorsel.fark(a.iz!, b.iz!) <= Gorsel.kopyaFarki && Gorsel.renkFarki(a.renk, b.renk) <= 14
            }
            let tarihli = kova.filter { $0.tarih != nil }.sorted { $0.tarih! < $1.tarih! }
            let tarihsiz = kova.filter { $0.tarih == nil }
            let anlar = tarihli.map { $0.tarih!.timeIntervalSinceReferenceDate }
            var ciftler: [(Oge, Oge)] = []
            for i in tarihli.indices {
                var j = i + 1
                while j < tarihli.count && anlar[j] - anlar[i] <= 1 {
                    if ayni(tarihli[i], tarihli[j]) { ciftler.append((tarihli[i], tarihli[j])) }
                    j += 1
                }
            }
            for (i, a) in tarihsiz.enumerated() {
                for b in tarihli where ayni(a, b) { ciftler.append((a, b)) }
                for b in tarihsiz[(i + 1)...] where ayni(a, b) { ciftler.append((a, b)) }
            }
            gruplar += birlestir(kova, ciftler: ciftler)
        }
        // Videolar: aynı süre, ölçü ve boyut
        let videolar = ogeler.filter { $0.tur == .video && $0.boyut > 0 }
        for (_, kova) in Dictionary(grouping: videolar, by: { "\(Int(($0.sure * 10).rounded()))-\($0.boyut)-\(boyutAnahtari($0))" }) where kova.count > 1 {
            gruplar.append(kova)
        }
        return gruplar.map { g in
            // Saklanacak: en büyük dosya (en yüksek kalite), eşitse en eski
            YerGrubu(ogeler: g.sorted { $0.boyut != $1.boyut ? $0.boyut > $1.boyut : ($0.tarih ?? .distantFuture) < ($1.tarih ?? .distantFuture) })
        }.sorted(by: sirala)
    }

    static func sirala(_ a: YerGrubu, _ b: YerGrubu) -> Bool { a.fazlaBayt != b.fazlaBayt ? a.fazlaBayt > b.fazlaBayt : a.ogeler[0].ad < b.ogeler[0].ad }

    /// Arka arkaya çekilmiş çok benzer kareler (kopyalar hariç)
    static func benzerler(_ ogeler: [Oge], kopyaGruplari: [YerGrubu]) -> [YerGrubu] {
        let fotolar = ogeler.filter { $0.tur == .foto && $0.iz != nil && $0.tarih != nil && $0.ekranFotografi != true }
            .sorted { $0.tarih! < $1.tarih! }
        var komsu: [(Oge, Oge)] = []
        for i in fotolar.indices {
            var j = i + 1
            while j < fotolar.count && j - i <= 40 && fotolar[j].tarih!.timeIntervalSince(fotolar[i].tarih!) <= Gorsel.benzerSure {
                if Gorsel.fark(fotolar[i].iz!, fotolar[j].iz!) <= Gorsel.benzerFarki && Gorsel.renkFarki(fotolar[i].renk, fotolar[j].renk) <= 40 {
                    komsu.append((fotolar[i], fotolar[j]))
                }
                j += 1
            }
        }
        let gruplar = birlestir(fotolar, ciftler: komsu)
        var kopyaKimlik: [ObjectIdentifier: Int] = [:]
        for (n, g) in kopyaGruplari.enumerated() { for o in g.ogeler { kopyaKimlik[ObjectIdentifier(o)] = n } }
        return gruplar.compactMap { g -> YerGrubu? in
            // Hepsi aynı kopya grubundaysa zaten Kopyalar'da
            let k = Set(g.map { kopyaKimlik[ObjectIdentifier($0)].map { "k\($0)" } ?? "o\(ObjectIdentifier($0).hashValue)" })
            guard k.count > 1 else { return nil }
            return YerGrubu(ogeler: g.sorted { ($0.netlik ?? 0) != ($1.netlik ?? 0) ? ($0.netlik ?? 0) > ($1.netlik ?? 0) : $0.boyut > $1.boyut })
        }.sorted(by: sirala)
    }

    static func bulaniklar(_ ogeler: [Oge], duzler: Set<ObjectIdentifier>) -> [Oge] {
        ogeler.filter { $0.tur == .foto && $0.ekranFotografi != true && ($0.netlik ?? .infinity) < Gorsel.bulanikEsik && !duzler.contains(ObjectIdentifier($0)) }
            .sorted { ($0.netlik ?? 0) < ($1.netlik ?? 0) }
    }

    // Birleşim-bul ile gruplama
    private static func birlestir(_ ogeler: [Oge], ciftler: [(Oge, Oge)]) -> [[Oge]] {
        var sira: [ObjectIdentifier: Int] = [:]
        for (i, o) in ogeler.enumerated() { sira[ObjectIdentifier(o)] = i }
        var ust = Array(ogeler.indices)
        func kok(_ i: Int) -> Int { var i = i; while ust[i] != i { ust[i] = ust[ust[i]]; i = ust[i] }; return i }
        for (a, b) in ciftler {
            guard let i = sira[ObjectIdentifier(a)], let j = sira[ObjectIdentifier(b)] else { continue }
            let x = kok(i), y = kok(j); if x != y { ust[x] = y }
        }
        var kume: [Int: [Oge]] = [:]
        for i in ogeler.indices { kume[kok(i), default: []].append(ogeler[i]) }
        return kume.values.filter { $0.count > 1 }
    }
}

/// Telefondaki fotoğrafların küçük resimlerini sırayla inceler (kopya, benzer, bulanık için)
final class YerTarayici {
    let kaynak: TelefonKaynagi
    private(set) var calisiyor = false
    private(set) var toplam = 0, biten = 0
    private var kuyruk: [Oge] = []
    private var calisan = 0
    private(set) var duzler = Set<ObjectIdentifier>()
    var ilerledi: (() -> Void)?
    var bitti: (() -> Void)?
    private let isKuyrugu = DispatchQueue(label: "cebim.yer", attributes: .concurrent)

    init(kaynak: TelefonKaynagi) { self.kaynak = kaynak }

    func basla() {
        let yeni = kaynak.ogeler.filter { $0.tur == .foto && !$0.incelendi }
        let bekleyen = Set(kuyruk.map { ObjectIdentifier($0) })
        let eklenecek = yeni.filter { !bekleyen.contains(ObjectIdentifier($0)) }
        if !calisiyor { toplam = 0; biten = 0 }
        guard !eklenecek.isEmpty || calisiyor else { if !calisiyor { bitti?() }; return }
        kuyruk.append(contentsOf: eklenecek.reversed())
        toplam += eklenecek.count
        calisiyor = true
        while calisan < 4 && !kuyruk.isEmpty { sonraki() }
        ilerledi?()
    }

    private func sonraki() {
        guard let o = kuyruk.popLast() else {
            if calisan == 0 && calisiyor { calisiyor = false; bitti?() }
            return
        }
        calisan += 1
        kaynak.kucukResimIste(o) { [weak self] resim in
            guard let self = self else { return }
            let cg = resim?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            self.isKuyrugu.async {
                let sonuc = cg.flatMap { Gorsel.incele($0) }
                DispatchQueue.main.async {
                    o.incelendi = true
                    if let s = sonuc { o.iz = s.iz; o.netlik = s.netlik; o.renk = s.renk; if s.duz { self.duzler.insert(ObjectIdentifier(o)) } }
                    self.calisan -= 1
                    self.biten += 1
                    self.ilerledi?()
                    self.sonraki()
                }
            }
        }
    }
}
