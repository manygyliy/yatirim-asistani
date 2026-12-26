// Cebim: Mac'teki iPhone yedeklerini bulur ve içinden dosya çıkarır (şifreli yedekleri de açar). Powered by Feridun Akgüngör
// Yedek biçimi: Manifest.db (SQLite) her dosyanın alan adı + yolunu ve şifre anahtarını tutar; dosyalar <ilk2>/<SHA1> adıyla durur.
// Şifreli yedek: Manifest.plist içindeki anahtar torbası, yedek şifresinden PBKDF2 ile türetilen anahtarla açılır (AES anahtar sarma, RFC 3394),
// her dosya kendi anahtarıyla AES-256-CBC şifrelidir.
import Foundation
import SQLite3
import CommonCrypto

struct YedekBilgisi: Equatable {
    let klasor: URL
    let cihazAdi: String
    let kimlik: String
    let tarih: Date?
    let iosSurumu: String?
    let sifreli: Bool
    var boyut: Int64?
    /// Yarım kalmış (bitmeden kesilmiş) yedek değil
    var tamam = true
}

enum YedekHata: LocalizedError {
    case erisimYok, bulunamadi(String), sifreYanlis, bozuk(String)
    var errorDescription: String? {
        switch self {
        case .erisimYok: return "Mac, yedek klasörünü okumaya izin vermiyor. Cebim'e Tam Disk Erişimi ver."
        case .bulunamadi(let s): return "Yedekte bulunamadı: \(s)"
        case .sifreYanlis: return "Yedek şifresi yanlış."
        case .bozuk(let s): return "Yedek okunamadı: \(s)"
        }
    }
}

enum Yedekler {
    /// Mac'in iPhone yedeklerini tuttuğu klasör (test için değiştirilebilir)
    static var kok: URL {
        if let p = ProcessInfo.processInfo.environment["CEBIM_YEDEK_KLASOR"] { return URL(fileURLWithPath: p) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MobileSync/Backup")
    }

    /// Yedek klasörü okunabiliyor mu (Tam Disk Erişimi)
    static func erisimVar() -> Bool {
        let fm = FileManager.default
        if !fm.fileExists(atPath: kok.path) {
            // Klasör hiç yoksa üst klasörü okuyabiliyor muyuz
            return (try? fm.contentsOfDirectory(atPath: kok.deletingLastPathComponent().path)) != nil
        }
        return (try? fm.contentsOfDirectory(atPath: kok.path)) != nil
    }

    static func liste() throws -> [YedekBilgisi] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: kok.path) else { return [] }
        guard let klasorler = try? fm.contentsOfDirectory(at: kok, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) else { throw YedekHata.erisimYok }
        var sonuc: [YedekBilgisi] = []
        for k in klasorler {
            if let y = oku(k) { sonuc.append(y) }
        }
        return sonuc.sorted { ($0.tarih ?? .distantPast) > ($1.tarih ?? .distantPast) }
    }

    /// Tek yedek klasörü. Info.plist'i Finder yazar, Apple'ın yedekleme aracı yazmaz; o yüzden asıl bilgi Manifest.plist ve Status.plist'ten.
    static func oku(_ k: URL) -> YedekBilgisi? {
        func plist(_ ad: String) -> [String: Any]? { NSDictionary(contentsOf: k.appendingPathComponent(ad)) as? [String: Any] }
        let info = plist("Info.plist"), manifest = plist("Manifest.plist"), durum = plist("Status.plist")
        guard info != nil || manifest != nil || durum != nil else { return nil }
        let telefon = manifest?["Lockdown"] as? [String: Any]
        let asama = durum?["SnapshotState"] as? String
        // Aynı klasöre sonradan yedek alınınca Info.plist eski kalabilir: tarihlerin en yenisi
        let tarih = [info?["Last Backup Date"], manifest?["Date"], durum?["Date"]].compactMap { $0 as? Date }.max()
        return YedekBilgisi(klasor: k,
                            cihazAdi: telefon?["DeviceName"] as? String ?? info?["Device Name"] as? String ?? info?["Display Name"] as? String ?? "iPhone",
                            kimlik: telefon?["UniqueDeviceID"] as? String ?? info?["Target Identifier"] as? String
                                ?? info?["Unique Identifier"] as? String ?? k.lastPathComponent,
                            tarih: tarih, iosSurumu: telefon?["ProductVersion"] as? String ?? info?["Product Version"] as? String,
                            sifreli: manifest?["IsEncrypted"] as? Bool ?? false, boyut: nil,
                            tamam: manifest != nil && (asama == nil || asama == "finished")
                                && FileManager.default.fileExists(atPath: k.appendingPathComponent("Manifest.db").path))
    }

    /// Mac'in diskinde kullanılabilir yer
    static func bosYer() -> Int64 {
        if let t = ProcessInfo.processInfo.environment["CEBIM_TEST_BOS"], let n = Int64(t) { return n }
        let v = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let n = v?.volumeAvailableCapacityForImportantUsage, n > 0 { return n }
        return Int64(v?.volumeAvailableCapacity ?? 0)
    }

    static func boyut(_ u: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: [.fileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var t: Int64 = 0
        for case let f as URL in e {
            if let v = try? f.resourceValues(forKeys: [.fileAllocatedSizeKey, .isRegularFileKey]), v.isRegularFile == true { t += Int64(v.fileAllocatedSize ?? 0) }
        }
        return t
    }
}

/// Manifest.db'deki dosya kaydı (NSKeyedArchiver ile saklanan MBFile)
@objc(CebimMBDosya) final class MBDosya: NSObject, NSCoding {
    var boyut: Int64 = 0
    var koruma: Int32 = 0
    var anahtar: Data?
    override init() {}
    init?(coder c: NSCoder) {
        boyut = (c.decodeObject(forKey: "Size") as? NSNumber)?.int64Value ?? c.decodeInt64(forKey: "Size")
        koruma = (c.decodeObject(forKey: "ProtectionClass") as? NSNumber)?.int32Value ?? c.decodeInt32(forKey: "ProtectionClass")
        anahtar = c.decodeObject(forKey: "EncryptionKey") as? Data
    }
    func encode(with c: NSCoder) {
        c.encode(NSNumber(value: boyut), forKey: "Size")
        c.encode(NSNumber(value: koruma), forKey: "ProtectionClass")
        if let a = anahtar { c.encode(NSMutableData(data: a), forKey: "EncryptionKey") }
    }

    static func coz(_ veri: Data) -> MBDosya? {
        guard let u = try? NSKeyedUnarchiver(forReadingFrom: veri) else { return nil }
        u.requiresSecureCoding = false
        u.setClass(MBDosya.self, forClassName: "MBFile")
        defer { u.finishDecoding() }
        return u.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? MBDosya
    }

    func arsivle() -> Data {
        let a = NSKeyedArchiver(requiringSecureCoding: false)
        a.setClassName("MBFile", for: MBDosya.self)
        a.encode(self, forKey: NSKeyedArchiveRootObjectKey)
        a.finishEncoding()
        return a.encodedData
    }
}

// MARK: - Şifreleme yardımcıları

enum Sifre {
    static func pbkdf2(_ parola: Data, _ tuz: Data, _ tur: Int, sha256: Bool) -> Data? {
        var cikti = Data(count: 32)
        let r = cikti.withUnsafeMutableBytes { o in
            parola.withUnsafeBytes { p in
                tuz.withUnsafeBytes { t in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), p.baseAddress?.assumingMemoryBound(to: Int8.self), parola.count,
                                         t.baseAddress?.assumingMemoryBound(to: UInt8.self), tuz.count,
                                         CCPseudoRandomAlgorithm(sha256 ? kCCPRFHmacAlgSHA256 : kCCPRFHmacAlgSHA1), UInt32(tur),
                                         o.baseAddress?.assumingMemoryBound(to: UInt8.self), 32)
                }
            }
        }
        return r == kCCSuccess ? cikti : nil
    }

    static func ac(_ kek: Data, _ sarili: Data) -> Data? {
        guard sarili.count >= 24 else { return nil }
        var cikti = Data(count: sarili.count - 8)
        var uzunluk = cikti.count
        let r = cikti.withUnsafeMutableBytes { o in
            kek.withUnsafeBytes { k in
                sarili.withUnsafeBytes { s in
                    CCSymmetricKeyUnwrap(CCWrappingAlgorithm(kCCWRAPAES), CCrfc3394_iv, CCrfc3394_ivLen,
                                         k.baseAddress?.assumingMemoryBound(to: UInt8.self), kek.count,
                                         s.baseAddress?.assumingMemoryBound(to: UInt8.self), sarili.count,
                                         o.baseAddress?.assumingMemoryBound(to: UInt8.self), &uzunluk)
                }
            }
        }
        return r == kCCSuccess ? cikti.prefix(uzunluk) : nil
    }

    static func sar(_ kek: Data, _ anahtar: Data) -> Data? {
        var cikti = Data(count: anahtar.count + 8)
        var uzunluk = cikti.count
        let r = cikti.withUnsafeMutableBytes { o in
            kek.withUnsafeBytes { k in
                anahtar.withUnsafeBytes { a in
                    CCSymmetricKeyWrap(CCWrappingAlgorithm(kCCWRAPAES), CCrfc3394_iv, CCrfc3394_ivLen,
                                       k.baseAddress?.assumingMemoryBound(to: UInt8.self), kek.count,
                                       a.baseAddress?.assumingMemoryBound(to: UInt8.self), anahtar.count,
                                       o.baseAddress?.assumingMemoryBound(to: UInt8.self), &uzunluk)
                }
            }
        }
        return r == kCCSuccess ? cikti.prefix(uzunluk) : nil
    }

    /// AES-256-CBC, IV sıfır, PKCS7 dolgu. Büyük dosyalar parça parça işlenir.
    static func dosya(_ giris: URL, _ cikis: URL, anahtar: Data, sifrele: Bool) throws {
        var cryptor: CCCryptorRef?
        let iv = [UInt8](repeating: 0, count: 16)
        let r = anahtar.withUnsafeBytes { k in
            CCCryptorCreate(CCOperation(sifrele ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                            k.baseAddress, anahtar.count, iv, &cryptor)
        }
        guard r == kCCSuccess, let c = cryptor else { throw YedekHata.bozuk("şifre çözücü açılamadı") }
        defer { CCCryptorRelease(c) }
        FileManager.default.createFile(atPath: cikis.path, contents: nil)
        guard let oku = try? FileHandle(forReadingFrom: giris), let yaz = try? FileHandle(forWritingTo: cikis) else { throw YedekHata.bozuk("dosya açılamadı") }
        defer { try? oku.close(); try? yaz.close() }
        var tampon = [UInt8](repeating: 0, count: 1 << 20 + 32)
        while true {
            let parca = oku.readData(ofLength: 1 << 20)
            if parca.isEmpty { break }
            var cikan = 0
            let s = parca.withUnsafeBytes { p in CCCryptorUpdate(c, p.baseAddress, parca.count, &tampon, tampon.count, &cikan) }
            guard s == kCCSuccess else { throw YedekHata.sifreYanlis }
            yaz.write(Data(tampon[0..<cikan]))
        }
        var son = 0
        guard CCCryptorFinal(c, &tampon, tampon.count, &son) == kCCSuccess else { throw YedekHata.sifreYanlis }
        yaz.write(Data(tampon[0..<son]))
    }

    static func rastgele(_ n: Int) -> Data {
        var d = Data(count: n)
        _ = d.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, n, $0.baseAddress!) }
        return d
    }
}

/// Manifest.plist'teki yedek anahtar torbası
struct AnahtarTorbasi {
    var ozellik: [String: Data] = [:]
    var siniflar: [Int32: [String: Data]] = [:]
    var anahtarlar: [Int32: Data] = [:]

    static func sayi(_ d: Data?) -> Int? {
        guard let d = d, d.count == 4 else { return nil }
        return d.reduce(0) { ($0 << 8) | Int($1) }
    }

    init(_ veri: Data) throws {
        var i = 0
        var simdiki: [String: Data]?
        var uuidSayisi = 0, wrapGoruldu = false
        let b = [UInt8](veri)
        while i + 8 <= b.count {
            let etiket = String(bytes: b[i..<(i + 4)], encoding: .ascii) ?? ""
            let n = Int(b[i + 4]) << 24 | Int(b[i + 5]) << 16 | Int(b[i + 6]) << 8 | Int(b[i + 7])
            guard i + 8 + n <= b.count else { throw YedekHata.bozuk("anahtar torbası") }
            let d = Data(b[(i + 8)..<(i + 8 + n)])
            i += 8 + n
            switch etiket {
            case "UUID":
                uuidSayisi += 1
                if uuidSayisi == 1 { ozellik["UUID"] = d; continue }
                if let s = simdiki, let c = Self.sayi(s["CLAS"]) { siniflar[Int32(c)] = s }
                simdiki = ["UUID": d]
            case "WRAP" where !wrapGoruldu && simdiki == nil: wrapGoruldu = true; ozellik["WRAP"] = d
            case "CLAS", "WRAP", "WPKY", "KTYP", "PBKY":
                if simdiki != nil { simdiki?[etiket] = d }
            default: ozellik[etiket] = d
            }
        }
        if let s = simdiki, let c = Self.sayi(s["CLAS"]) { siniflar[Int32(c)] = s }
    }

    /// Şifreyle aç: SHA256 PBKDF2 (DPSL, DPIC), ardından SHA1 PBKDF2 (SALT, ITER)
    mutating func ac(_ parola: String) throws {
        guard let tuz = ozellik["SALT"], let tur = Self.sayi(ozellik["ITER"]), tur > 0, tur <= 50_000_000 else { throw YedekHata.bozuk("anahtar torbası") }
        var p = Data(parola.utf8)
        if let dpsl = ozellik["DPSL"], let dpic = Self.sayi(ozellik["DPIC"]), dpic > 0, dpic <= 50_000_000 {
            guard let ilk = Sifre.pbkdf2(p, dpsl, dpic, sha256: true) else { throw YedekHata.sifreYanlis }
            p = ilk
        }
        guard let kek = Sifre.pbkdf2(p, tuz, tur, sha256: false) else { throw YedekHata.sifreYanlis }
        for (c, s) in siniflar {
            guard let w = s["WPKY"], let sar = Self.sayi(s["WRAP"]), sar & 2 != 0 else { continue }
            guard let k = Sifre.ac(kek, w) else { throw YedekHata.sifreYanlis }
            anahtarlar[c] = k
        }
        guard !anahtarlar.isEmpty else { throw YedekHata.sifreYanlis }
    }

    func dosyaAnahtari(sinif: Int32, sarili: Data) -> Data? {
        guard let k = anahtarlar[sinif] else { return nil }
        return Sifre.ac(k, sarili)
    }
}

/// Bir yedeği açar ve içinden dosya çıkarır
final class YedekOkuyucu {
    let bilgi: YedekBilgisi
    private var db: OpaquePointer?
    private var torba: AnahtarTorbasi?
    private let gecici: URL

    init(_ b: YedekBilgisi, sifre: String?) throws {
        bilgi = b
        gecici = FileManager.default.temporaryDirectory.appendingPathComponent("Cebim-yedek-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: gecici, withIntermediateDirectories: true)
        var manifestYolu = b.klasor.appendingPathComponent("Manifest.db")
        if b.sifreli {
            guard let s = sifre, !s.isEmpty else { throw YedekHata.sifreYanlis }
            guard let m = NSDictionary(contentsOf: b.klasor.appendingPathComponent("Manifest.plist")) as? [String: Any],
                  let kb = m["BackupKeyBag"] as? Data, let mk = m["ManifestKey"] as? Data, mk.count > 4 else { throw YedekHata.bozuk("Manifest.plist") }
            var t = try AnahtarTorbasi(kb)
            try t.ac(s)
            let sinif = mk.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }  // küçük sonlu
            guard let anahtar = t.dosyaAnahtari(sinif: Int32(littleEndian: sinif), sarili: mk.dropFirst(4)) else { throw YedekHata.sifreYanlis }
            let acik = gecici.appendingPathComponent("Manifest.db")
            try Sifre.dosya(manifestYolu, acik, anahtar: anahtar, sifrele: false)
            manifestYolu = acik
            torba = t
        }
        guard sqlite3_open_v2(manifestYolu.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw b.sifreli ? YedekHata.sifreYanlis : YedekHata.erisimYok }
        // Şifre yanlışsa bozuk veri SQLite olarak okunamaz
        guard (try? sorgu("SELECT count(*) FROM Files", []).first) != nil else { throw b.sifreli ? YedekHata.sifreYanlis : YedekHata.bozuk("Manifest.db") }
    }

    deinit {
        sqlite3_close(db)
        try? FileManager.default.removeItem(at: gecici)
    }

    struct Kayit { let kimlik: String; let alan: String; let yol: String; let dosya: Data? }

    private func sorgu(_ sql: String, _ arg: [String]) throws -> [Kayit] {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { throw YedekHata.bozuk("sorgu") }
        defer { sqlite3_finalize(st) }
        for (i, a) in arg.enumerated() { sqlite3_bind_text(st, Int32(i + 1), a, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
        var r: [Kayit] = []
        while sqlite3_step(st) == SQLITE_ROW {
            if sqlite3_column_count(st) == 1 { r.append(Kayit(kimlik: "", alan: "", yol: "", dosya: nil)); continue }
            func m(_ i: Int32) -> String { sqlite3_column_text(st, i).map { String(cString: $0) } ?? "" }
            var veri: Data?
            if let p = sqlite3_column_blob(st, 3) { veri = Data(bytes: p, count: Int(sqlite3_column_bytes(st, 3))) }
            r.append(Kayit(kimlik: m(0), alan: m(1), yol: m(2), dosya: veri))
        }
        return r
    }

    /// Alan adı ve yol (LIKE kalıbı olabilir) ile dosyaları bul
    func bul(alan: String, yol: String) throws -> [Kayit] {
        try sorgu("SELECT fileID, domain, relativePath, file FROM Files WHERE domain LIKE ? AND relativePath LIKE ? AND flags = 1 ORDER BY relativePath", [alan, yol])
    }

    /// Dosyayı (gerekirse şifresini çözerek) verilen yere yazar
    func cikar(_ k: Kayit, hedef: URL) throws {
        let kaynak = bilgi.klasor.appendingPathComponent(String(k.kimlik.prefix(2))).appendingPathComponent(k.kimlik)
        let kaynakSon = FileManager.default.fileExists(atPath: kaynak.path) ? kaynak : bilgi.klasor.appendingPathComponent(k.kimlik)
        guard FileManager.default.fileExists(atPath: kaynakSon.path) else { throw YedekHata.bulunamadi(k.yol) }
        try? FileManager.default.removeItem(at: hedef)
        try FileManager.default.createDirectory(at: hedef.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let t = torba {
            guard let d = k.dosya, let mb = MBDosya.coz(d), let a = mb.anahtar, a.count > 4,
                  let anahtar = t.dosyaAnahtari(sinif: mb.koruma, sarili: a.dropFirst(4)) else { throw YedekHata.bozuk(k.yol) }
            try Sifre.dosya(kaynakSon, hedef, anahtar: anahtar, sifrele: false)
            // Dosya boyutunu yedekteki gerçek boyuta kısalt
            if mb.boyut > 0, let h = try? FileHandle(forWritingTo: hedef) { try? h.truncate(atOffset: UInt64(mb.boyut)); try? h.close() }
        } else {
            try FileManager.default.copyItem(at: kaynakSon, to: hedef)
        }
    }

    /// Tek dosyayı geçici klasöre çıkarır
    func geciciCikar(alan: String, yol: String) throws -> URL {
        guard let k = try bul(alan: alan, yol: yol).first else { throw YedekHata.bulunamadi(yol) }
        let h = gecici.appendingPathComponent(UUID().uuidString).appendingPathComponent((yol as NSString).lastPathComponent)
        try cikar(k, hedef: h)
        // SQLite yan dosyaları (-wal) varsa onları da yanına koy: son mesajlar onlarda olabilir
        for ek in ["-wal", "-shm"] {
            if let w = try? bul(alan: alan, yol: yol + ek).first { try? cikar(w, hedef: URL(fileURLWithPath: h.path + ek)) }
        }
        return h
    }
}
