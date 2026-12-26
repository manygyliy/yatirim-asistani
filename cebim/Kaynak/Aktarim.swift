// Cebim: yedekten dışa aktarma. WhatsApp ve Mesajlar okunur sayfa (HTML), Rehber kartvizit (.vcf),
// arama geçmişi Excel (.xlsx), sesli notlar ses dosyası. Powered by Feridun Akgüngör
import Foundation
import SQLite3

enum AktarimTuru: String, CaseIterable {
    case whatsapp, mesajlar, rehber, arama, sesli
    var ad: String {
        switch self {
        case .whatsapp: return "WhatsApp sohbetleri"
        case .mesajlar: return "Mesajlar"
        case .rehber: return "Rehber"
        case .arama: return "Arama geçmişi"
        case .sesli: return "Sesli notlar"
        }
    }
    var aciklama: String {
        switch self {
        case .whatsapp: return "Fotoğraflarıyla, her sohbet okunur bir sayfa"
        case .mesajlar: return "SMS ve iMessage, ekleriyle okunur sayfa"
        case .rehber: return "Kişiler tek kartvizit dosyası (.vcf)"
        case .arama: return "Gelen, giden ve cevapsız aramalar, Excel"
        case .sesli: return "Kayıtlar tarih ve adıyla ses dosyası"
        }
    }
    var simgeler: [String] {
        switch self {
        case .whatsapp: return ["bubble.left.and.bubble.right", "message"]
        case .mesajlar: return ["message", "text.bubble"]
        case .rehber: return ["person.crop.circle", "person"]
        case .arama: return ["phone", "phone.fill"]
        case .sesli: return ["waveform", "mic"]
        }
    }
    /// Apple bu bilgiyi yalnız şifreli yedeğe koyar
    var sifreliGerekir: Bool { self == .arama }
}

// MARK: - SQLite yardımcısı

final class Veritabani {
    private var db: OpaquePointer?
    init?(_ u: URL) {
        guard sqlite3_open_v2(u.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
    }
    deinit { sqlite3_close(db) }

    func tabloVar(_ ad: String) -> Bool { !satirlar("SELECT name FROM sqlite_master WHERE type='table' AND name=?", [ad]).isEmpty }
    func sutunlar(_ tablo: String) -> Set<String> { Set(satirlar("PRAGMA table_info(\(tablo))").compactMap { $0["name"] as? String }) }

    func satirlar(_ sql: String, _ arg: [Any] = []) -> [[String: Any]] {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(st) }
        let gecici = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, a) in arg.enumerated() {
            if let s = a as? String { sqlite3_bind_text(st, Int32(i + 1), s, -1, gecici) }
            else if let n = a as? Int { sqlite3_bind_int64(st, Int32(i + 1), Int64(n)) }
        }
        var r: [[String: Any]] = []
        while sqlite3_step(st) == SQLITE_ROW {
            var s: [String: Any] = [:]
            for i in 0..<sqlite3_column_count(st) {
                let ad = String(cString: sqlite3_column_name(st, i))
                switch sqlite3_column_type(st, i) {
                case SQLITE_INTEGER: s[ad] = Int(sqlite3_column_int64(st, i))
                case SQLITE_FLOAT: s[ad] = sqlite3_column_double(st, i)
                case SQLITE_TEXT: s[ad] = String(cString: sqlite3_column_text(st, i))
                case SQLITE_BLOB: if let p = sqlite3_column_blob(st, i) { s[ad] = Data(bytes: p, count: Int(sqlite3_column_bytes(st, i))) }
                default: break
                }
            }
            r.append(s)
        }
        return r
    }
}

// MARK: - Ortak

enum Html {
    static func kac(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "\n", with: "<br>")
    }
    static func url(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s }

    static let stil = """
    body{font:15px -apple-system,BlinkMacSystemFont,sans-serif;background:#f4f7f8;color:#15202b;margin:0}
    header{position:sticky;top:0;background:#fff;border-bottom:1px solid #dde5e8;padding:14px 20px}
    header h1{font-size:18px;margin:0} header p{margin:2px 0 0;color:#5d6d75;font-size:12px}
    main{max-width:760px;margin:0 auto;padding:16px}
    .g{color:#5d6d75;font-size:11px;text-align:center;margin:18px 0 8px}
    .m{max-width:72%;margin:3px 0;padding:8px 12px;border-radius:16px;background:#fff;border:1px solid #e1e8e6;word-wrap:break-word}
    .m.b{margin-left:auto;background:#1ba88c;color:#fff;border-color:#1ba88c}
    .m .k{font-size:11px;font-weight:600;color:#0f7a65;margin-bottom:2px}
    .m .s{font-size:10px;opacity:.65;text-align:right;margin-top:3px}
    .m img,.m video{max-width:100%;border-radius:10px;display:block;margin-top:4px}
    .m a{color:inherit}
    ul.l{list-style:none;padding:0} ul.l li{background:#fff;border:1px solid #e1e8e6;border-radius:12px;margin:6px 0}
    ul.l a{display:flex;justify-content:space-between;padding:12px 16px;color:inherit;text-decoration:none}
    ul.l span{color:#5d6d75;font-size:12px}
    footer{color:#8d9aa0;font-size:11px;text-align:center;padding:20px}
    @media (prefers-color-scheme:dark){body{background:#16191c;color:#e9efec}header,ul.l li,.m{background:#1f2428;border-color:#2e3439}header p,.g,ul.l span{color:#8d9aa0}.m.b{background:#11806b;border-color:#11806b}}
    """

    static func sayfa(_ baslik: String, _ alt: String, _ govde: String) -> String {
        "<!doctype html><html lang=\"tr\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\"><title>\(kac(baslik))</title><style>\(stil)</style></head><body><header><h1>\(kac(baslik))</h1><p>\(kac(alt))</p></header><main>\(govde)</main><footer>Cebim ile aktarıldı · Powered by Feridun Akgüngör</footer></body></html>"
    }

    static let gunFormat: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "tr_TR"); f.dateFormat = "d MMMM yyyy, EEEE"; return f }()
    static let saatFormat: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "tr_TR"); f.dateFormat = "HH:mm"; return f }()
    static let tamFormat: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "tr_TR"); f.dateFormat = "d.MM.yyyy HH:mm"; return f }()
}

struct Ileti {
    let tarih: Date
    let benden: Bool
    let kimden: String?
    let metin: String
    let ekler: [URL]   // aktarım klasörüne göre dosya yolları
}

enum Aktarici {
    static let referans = Date(timeIntervalSinceReferenceDate: 0)

    /// Verilen türü yedekten hedef klasöre çıkarır, kısa sonuç cümlesi döndürür
    static func calistir(_ t: AktarimTuru, _ y: YedekOkuyucu, hedef: URL, ilerleme: (Double) -> Void) throws -> String {
        try FileManager.default.createDirectory(at: hedef, withIntermediateDirectories: true)
        switch t {
        case .whatsapp: return try whatsapp(y, hedef: hedef, ilerleme: ilerleme)
        case .mesajlar: return try mesajlar(y, hedef: hedef, rehber: rehberSozlugu((try? kisiler(y)) ?? []), ilerleme: ilerleme)
        case .rehber: return try rehber(y, hedef: hedef)
        case .arama: return try arama(y, hedef: hedef, rehber: rehberSozlugu((try? kisiler(y)) ?? []))
        case .sesli: return try sesli(y, hedef: hedef, ilerleme: ilerleme)
        }
    }

    /// Apple tarihleri: 2001'den beri saniye ya da nanosaniye
    static func appleTarih(_ v: Any?) -> Date? {
        let d: Double
        if let i = v as? Int { d = Double(i) } else if let f = v as? Double { d = f } else { return nil }
        guard d != 0 else { return nil }
        return Date(timeIntervalSinceReferenceDate: d > 1e11 ? d / 1e9 : d)
    }

    static func dosyaAdi(_ s: String) -> String {
        let yasak = CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t")
        let t = s.components(separatedBy: yasak).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        return String((t.isEmpty ? "adsiz" : t).prefix(80))
    }

    /// Sohbet sayfası: günlere bölünmüş balonlar
    static func sohbetSayfasi(_ baslik: String, _ iletiler: [Ileti], kaynak: String) -> String {
        var g = ""
        var sonGun = ""
        for m in iletiler.sorted(by: { $0.tarih < $1.tarih }) {
            let gun = Html.gunFormat.string(from: m.tarih)
            if gun != sonGun { g += "<div class=\"g\">\(Html.kac(gun))</div>"; sonGun = gun }
            g += "<div class=\"m\(m.benden ? " b" : "")\">"
            if let k = m.kimden, !m.benden, !k.isEmpty { g += "<div class=\"k\">\(Html.kac(k))</div>" }
            for e in m.ekler {
                let yol = Html.url("ekler/" + e.lastPathComponent)
                switch e.pathExtension.lowercased() {
                case "jpg", "jpeg", "png", "gif", "heic", "webp": g += "<a href=\"\(yol)\"><img src=\"\(yol)\" loading=\"lazy\"></a>"
                case "mp4", "mov", "m4v": g += "<video src=\"\(yol)\" controls preload=\"none\"></video>"
                default: g += "<div><a href=\"\(yol)\">📎 \(Html.kac(e.lastPathComponent))</a></div>"
                }
            }
            if !m.metin.isEmpty { g += "<div>\(Html.kac(m.metin))</div>" }
            g += "<div class=\"s\">\(Html.saatFormat.string(from: m.tarih))</div></div>"
        }
        return Html.sayfa(baslik, "\(Bicim.sayi(iletiler.count)) ileti · \(kaynak)", g)
    }

    static func dizinSayfasi(_ baslik: String, _ alt: String, _ ogeler: [(ad: String, dosya: String, ek: String)]) -> String {
        let l = ogeler.map { "<li><a href=\"\(Html.url($0.dosya))\">\(Html.kac($0.ad))<span>\(Html.kac($0.ek))</span></a></li>" }.joined()
        return Html.sayfa(baslik, alt, "<ul class=\"l\">\(l)</ul>")
    }

    // MARK: Mesajlar (SMS / iMessage)

    /// iOS 16+ mesajların çoğunda metin 'attributedBody' (NSAttributedString arşivi) içindedir
    static func attributedMetin(_ d: Data?) -> String? {
        guard let d = d else { return nil }
        if let a = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSAttributedString.self, from: d) { return a.string }
        // typedstream (NSArchiver) biçimi "\u{04}\u{0B}streamtyped" ile başlar; başka veride NSUnarchiver çöker
        if d.starts(with: [0x04, 0x0b]), d.range(of: Data("streamtyped".utf8)) != nil,
           let u = NSUnarchiver.unarchiveObject(with: d) as? NSAttributedString { return u.string }
        // Elle ayıkla: "NSString" sonrası uzunluk önekli UTF-8
        let b = [UInt8](d)
        guard let r = d.range(of: Data("NSString".utf8)) else { return nil }
        var i = r.upperBound + 5
        guard i < b.count else { return nil }
        var n = Int(b[i]); i += 1
        if n == 0x81, i + 2 <= b.count { n = Int(b[i]) | Int(b[i + 1]) << 8; i += 2 }
        guard i + n <= b.count else { return nil }
        return String(bytes: b[i..<(i + n)], encoding: .utf8)
    }

    static func mesajlar(_ y: YedekOkuyucu, hedef: URL, rehber: [String: String], ilerleme: (Double) -> Void) throws -> String {
        let dbUrl = try y.geciciCikar(alan: "HomeDomain", yol: "Library/SMS/sms.db")
        guard let db = Veritabani(dbUrl), db.tabloVar("message") else { throw YedekHata.bozuk("sms.db") }
        let sutun = db.sutunlar("message")
        let attr = sutun.contains("attributedBody") ? ", m.attributedBody AS ab" : ""
        let sohbetler = db.satirlar("SELECT ROWID AS id, chat_identifier AS kim, display_name AS ad FROM chat")
        let ekKlasor = hedef.appendingPathComponent("ekler")
        try FileManager.default.createDirectory(at: ekKlasor, withIntermediateDirectories: true)
        var dizin: [(ad: String, dosya: String, ek: String, tarih: Date)] = []
        for (n, s) in sohbetler.enumerated() {
            ilerleme(Double(n) / Double(max(1, sohbetler.count)))
            let id = s["id"] as? Int ?? 0
            let satir = db.satirlar("""
                SELECT m.ROWID AS id, m.text AS metin, m.date AS tarih, m.is_from_me AS ben, h.id AS kimden\(attr)
                FROM chat_message_join j JOIN message m ON m.ROWID = j.message_id LEFT JOIN handle h ON h.ROWID = m.handle_id
                WHERE j.chat_id = ? ORDER BY m.date
                """, [id])
            guard !satir.isEmpty else { continue }
            var iletiler: [Ileti] = []
            for m in satir {
                var ekler: [URL] = []
                for e in db.satirlar("SELECT a.filename AS f FROM message_attachment_join j JOIN attachment a ON a.ROWID = j.attachment_id WHERE j.message_id = ?", [m["id"] as? Int ?? 0]) {
                    guard var f = e["f"] as? String else { continue }
                    if f.hasPrefix("~/") { f.removeFirst(2) } else if let r = f.range(of: "Library/SMS/") { f = String(f[r.lowerBound...]) }
                    let ad = "\(m["id"] as? Int ?? 0)-\(dosyaAdi((f as NSString).lastPathComponent))"
                    if let k = try? y.bul(alan: "MediaDomain", yol: f).first, (try? y.cikar(k, hedef: ekKlasor.appendingPathComponent(ad))) != nil {
                        ekler.append(ekKlasor.appendingPathComponent(ad))
                    }
                }
                var metin = (m["metin"] as? String) ?? attributedMetin(m["ab"] as? Data) ?? ""
                metin = metin.replacingOccurrences(of: "\u{FFFC}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !metin.isEmpty || !ekler.isEmpty, let t = appleTarih(m["tarih"]) else { continue }
                let kim = (m["kimden"] as? String).map { rehberAdi($0, rehber) }
                iletiler.append(Ileti(tarih: t, benden: (m["ben"] as? Int ?? 0) == 1, kimden: kim, metin: metin, ekler: ekler))
            }
            guard !iletiler.isEmpty else { continue }
            let kim = s["kim"] as? String ?? "Sohbet"
            let ad = (s["ad"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? rehberAdi(kim, rehber)
            let dosya = "\(dosyaAdi(ad))-\(id).html"
            try sohbetSayfasi(ad, iletiler, kaynak: "Mesajlar").write(to: hedef.appendingPathComponent(dosya), atomically: true, encoding: .utf8)
            let son = iletiler.map { $0.tarih }.max() ?? .distantPast
            dizin.append((ad, dosya, "\(Bicim.sayi(iletiler.count)) ileti · \(Html.tamFormat.string(from: son))", son))
        }
        dizin.sort { $0.tarih > $1.tarih }
        try dizinSayfasi("Mesajlar", "\(Bicim.sayi(dizin.count)) sohbet · \(y.bilgi.cihazAdi)", dizin.map { ($0.ad, $0.dosya, $0.ek) })
            .write(to: hedef.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        if (try? FileManager.default.contentsOfDirectory(atPath: ekKlasor.path))?.isEmpty == true { try? FileManager.default.removeItem(at: ekKlasor) }
        return "\(Bicim.sayi(dizin.count)) sohbet aktarıldı."
    }

    // MARK: WhatsApp

    static let whatsappAlani = "AppDomainGroup-group.net.whatsapp.WhatsApp.shared"

    static func whatsapp(_ y: YedekOkuyucu, hedef: URL, ilerleme: (Double) -> Void) throws -> String {
        guard let dbUrl = try? y.geciciCikar(alan: whatsappAlani, yol: "ChatStorage.sqlite") else {
            throw YedekHata.bulunamadi("WhatsApp sohbetleri (telefonda WhatsApp yok ya da yedekte değil)")
        }
        guard let db = Veritabani(dbUrl), db.tabloVar("ZWAMESSAGE") else { throw YedekHata.bozuk("WhatsApp veritabanı") }
        let ekKlasor = hedef.appendingPathComponent("ekler")
        try FileManager.default.createDirectory(at: ekKlasor, withIntermediateDirectories: true)
        let uyeler = Dictionary(db.satirlar("SELECT Z_PK AS id, ZCONTACTNAME AS ad, ZMEMBERJID AS jid FROM ZWAGROUPMEMBER").map {
            ($0["id"] as? Int ?? 0, ($0["ad"] as? String) ?? ($0["jid"] as? String).map { j in "+" + (j.split(separator: "@").first.map(String.init) ?? j) } ?? "")
        }, uniquingKeysWith: { a, _ in a })
        let medyaSutun = db.sutunlar("ZWAMESSAGE").contains("ZMEDIAITEM")
        let sohbetler = db.satirlar("SELECT Z_PK AS id, ZPARTNERNAME AS ad, ZCONTACTJID AS jid FROM ZWACHATSESSION")
        var dizin: [(ad: String, dosya: String, ek: String, tarih: Date)] = []
        for (n, s) in sohbetler.enumerated() {
            ilerleme(Double(n) / Double(max(1, sohbetler.count)))
            let id = s["id"] as? Int ?? 0
            let sql = medyaSutun
                ? "SELECT m.Z_PK AS id, m.ZTEXT AS metin, m.ZMESSAGEDATE AS tarih, m.ZISFROMME AS ben, m.ZGROUPMEMBER AS uye, i.ZMEDIALOCALPATH AS medya FROM ZWAMESSAGE m LEFT JOIN ZWAMEDIAITEM i ON i.Z_PK = m.ZMEDIAITEM WHERE m.ZCHATSESSION = ? ORDER BY m.ZMESSAGEDATE"
                : "SELECT Z_PK AS id, ZTEXT AS metin, ZMESSAGEDATE AS tarih, ZISFROMME AS ben, ZGROUPMEMBER AS uye FROM ZWAMESSAGE WHERE ZCHATSESSION = ? ORDER BY ZMESSAGEDATE"
            var iletiler: [Ileti] = []
            for m in db.satirlar(sql, [id]) {
                var ekler: [URL] = []
                if let yol = m["medya"] as? String, !yol.isEmpty {
                    let temiz = yol.hasPrefix("/") ? String(yol.dropFirst()) : yol
                    let ad = "\(m["id"] as? Int ?? 0)-\(dosyaAdi((temiz as NSString).lastPathComponent))"
                    let aday = (try? y.bul(alan: whatsappAlani, yol: "Message/" + temiz).first) ?? (try? y.bul(alan: whatsappAlani, yol: temiz).first)
                    if let k = aday, (try? y.cikar(k, hedef: ekKlasor.appendingPathComponent(ad))) != nil { ekler.append(ekKlasor.appendingPathComponent(ad)) }
                }
                let metin = (m["metin"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !metin.isEmpty || !ekler.isEmpty, let t = appleTarih(m["tarih"]) else { continue }
                iletiler.append(Ileti(tarih: t, benden: (m["ben"] as? Int ?? 0) == 1, kimden: uyeler[m["uye"] as? Int ?? -1], metin: metin, ekler: ekler))
            }
            guard !iletiler.isEmpty else { continue }
            let ad = (s["ad"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (s["jid"] as? String ?? "Sohbet")
            let dosya = "\(dosyaAdi(ad))-\(id).html"
            try sohbetSayfasi(ad, iletiler, kaynak: "WhatsApp").write(to: hedef.appendingPathComponent(dosya), atomically: true, encoding: .utf8)
            let son = iletiler.map { $0.tarih }.max() ?? .distantPast
            dizin.append((ad, dosya, "\(Bicim.sayi(iletiler.count)) ileti · \(Html.tamFormat.string(from: son))", son))
        }
        dizin.sort { $0.tarih > $1.tarih }
        try dizinSayfasi("WhatsApp", "\(Bicim.sayi(dizin.count)) sohbet · \(y.bilgi.cihazAdi)", dizin.map { ($0.ad, $0.dosya, $0.ek) })
            .write(to: hedef.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        if (try? FileManager.default.contentsOfDirectory(atPath: ekKlasor.path))?.isEmpty == true { try? FileManager.default.removeItem(at: ekKlasor) }
        return "\(Bicim.sayi(dizin.count)) sohbet aktarıldı."
    }

    // MARK: Rehber

    struct Kisi { var ad = "", soyad = "", sirket = ""; var telefonlar: [(String, String)] = []; var epostalar: [(String, String)] = []
        var tamAd: String { [ad, soyad].filter { !$0.isEmpty }.joined(separator: " ").isEmpty ? sirket : [ad, soyad].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    static func kisiler(_ y: YedekOkuyucu) throws -> [Kisi] {
        let u = try y.geciciCikar(alan: "HomeDomain", yol: "Library/AddressBook/AddressBook.sqlitedb")
        guard let db = Veritabani(u), db.tabloVar("ABPerson") else { throw YedekHata.bozuk("rehber") }
        let etiketler = db.tabloVar("ABMultiValueLabel")
            ? Dictionary(db.satirlar("SELECT ROWID AS id, value AS v FROM ABMultiValueLabel").map { ($0["id"] as? Int ?? 0, $0["v"] as? String ?? "") }, uniquingKeysWith: { a, _ in a }) : [:]
        var kisiler: [Int: Kisi] = [:]
        for p in db.satirlar("SELECT ROWID AS id, First AS a, Last AS s, Organization AS o FROM ABPerson") {
            kisiler[p["id"] as? Int ?? 0] = Kisi(ad: p["a"] as? String ?? "", soyad: p["s"] as? String ?? "", sirket: p["o"] as? String ?? "")
        }
        for v in db.satirlar("SELECT record_id AS r, property AS p, label AS l, value AS v FROM ABMultiValue") {
            guard let r = v["r"] as? Int, let deger = v["v"] as? String, !deger.isEmpty else { continue }
            let etiket = etiketAdi(etiketler[v["l"] as? Int ?? -1] ?? "")
            if v["p"] as? Int == 3 { kisiler[r]?.telefonlar.append((etiket, deger)) }
            if v["p"] as? Int == 4 { kisiler[r]?.epostalar.append((etiket, deger)) }
        }
        return kisiler.values.filter { !$0.tamAd.isEmpty || !$0.telefonlar.isEmpty }.sorted { $0.tamAd.localizedCompare($1.tamAd) == .orderedAscending }
    }

    static func etiketAdi(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "_$!<", with: "").replacingOccurrences(of: ">!$_", with: "")
        return ["Mobile": "CELL", "iPhone": "IPHONE", "Home": "HOME", "Work": "WORK", "Main": "MAIN"][t] ?? (t.isEmpty ? "OTHER" : t)
    }

    /// Telefon numarasını eşleştirmek için son 10 rakam
    static func numaraAnahtari(_ s: String) -> String { String(s.filter { $0.isNumber }.suffix(10)) }

    static func rehberSozlugu(_ k: [Kisi]) -> [String: String] {
        var d: [String: String] = [:]
        for x in k { for t in x.telefonlar where !x.tamAd.isEmpty { d[numaraAnahtari(t.1)] = x.tamAd }; for e in x.epostalar where !x.tamAd.isEmpty { d[e.1.lowercased()] = x.tamAd } }
        return d
    }

    static func rehberAdi(_ kim: String, _ r: [String: String]) -> String {
        if kim.contains("@") { return r[kim.lowercased()] ?? kim }
        let a = numaraAnahtari(kim)
        return a.count >= 7 ? (r[a] ?? kim) : kim
    }

    static func rehber(_ y: YedekOkuyucu, hedef: URL) throws -> String {
        let k = try kisiler(y)
        func v(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: ";", with: "\\;").replacingOccurrences(of: "\n", with: "\\n") }
        var vcf = ""
        for x in k {
            vcf += "BEGIN:VCARD\r\nVERSION:3.0\r\nN:\(v(x.soyad));\(v(x.ad));;;\r\nFN:\(v(x.tamAd))\r\n"
            if !x.sirket.isEmpty { vcf += "ORG:\(v(x.sirket))\r\n" }
            for t in x.telefonlar { vcf += "TEL;TYPE=\(t.0):\(v(t.1))\r\n" }
            for e in x.epostalar { vcf += "EMAIL;TYPE=INTERNET:\(v(e.1))\r\n" }
            vcf += "END:VCARD\r\n"
        }
        try vcf.write(to: hedef.appendingPathComponent("Rehber.vcf"), atomically: true, encoding: .utf8)
        return "\(Bicim.sayi(k.count)) kişi aktarıldı."
    }

    // MARK: Arama geçmişi

    static func arama(_ y: YedekOkuyucu, hedef: URL, rehber: [String: String]) throws -> String {
        guard y.bilgi.sifreli else { throw YedekHata.bulunamadi("arama geçmişi (yalnız şifreli yedekte olur)") }
        let u = try y.geciciCikar(alan: "HomeDomain", yol: "Library/CallHistoryDB/CallHistory.storedata")
        guard let db = Veritabani(u), db.tabloVar("ZCALLRECORD") else { throw YedekHata.bozuk("arama geçmişi") }
        var satirlar: [[String]] = [["Tarih", "Kişi", "Numara", "Yön", "Süre", "Tür"]]
        let kayitlar = db.satirlar("SELECT ZADDRESS AS n, ZDATE AS t, ZDURATION AS d, ZORIGINATED AS o, ZANSWERED AS a, ZCALLTYPE AS c, ZNAME AS ad FROM ZCALLRECORD ORDER BY ZDATE DESC")
        for r in kayitlar {
            let numara: String = (r["n"] as? String) ?? (r["n"] as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let t = appleTarih(r["t"]).map { Html.tamFormat.string(from: $0) } ?? ""
            let giden = (r["o"] as? Int ?? 0) == 1, cevap = (r["a"] as? Int ?? 0) == 1
            let yon = giden ? "Giden" : (cevap ? "Gelen" : "Cevapsız")
            let sn = Int((r["d"] as? Double ?? Double(r["d"] as? Int ?? 0)).rounded())
            let sure = String(format: "%d:%02d", sn / 60, sn % 60)
            let tur = [1: "Telefon", 8: "FaceTime görüntülü", 16: "FaceTime sesli"][r["c"] as? Int ?? 1] ?? "Diğer"
            let ad = (r["ad"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? rehberAdi(numara, rehber)
            satirlar.append([t, ad == numara ? "" : ad, numara, yon, sure, tur])
        }
        try Excel.yaz(satirlar, sayfa: "Aramalar", hedef: hedef.appendingPathComponent("Arama geçmişi.xlsx"))
        return "\(Bicim.sayi(kayitlar.count)) arama aktarıldı."
    }

    // MARK: Sesli notlar

    static let sesliAlani = "AppDomainGroup-group.com.apple.VoiceMemos.shared"

    static func sesli(_ y: YedekOkuyucu, hedef: URL, ilerleme: (Double) -> Void) throws -> String {
        var adlar: [String: (String, Date?)] = [:]
        for (alan, yol) in [(sesliAlani, "Recordings/CloudRecordings.db"), ("MediaDomain", "Media/Recordings/Recordings.db")] {
            guard let u = try? y.geciciCikar(alan: alan, yol: yol), let db = Veritabani(u) else { continue }
            if db.tabloVar("ZCLOUDRECORDING") {
                let s = db.sutunlar("ZCLOUDRECORDING")
                let baslik = s.contains("ZCUSTOMLABELFORSORTING") ? "ZCUSTOMLABELFORSORTING" : s.contains("ZCUSTOMLABEL") ? "ZCUSTOMLABEL" : "ZENCRYPTEDTITLE"
                for r in db.satirlar("SELECT ZPATH AS p, \(baslik) AS b, ZDATE AS t FROM ZCLOUDRECORDING") {
                    if let p = r["p"] as? String { adlar[(p as NSString).lastPathComponent] = (r["b"] as? String ?? "", appleTarih(r["t"])) }
                }
            }
        }
        var dosyalar = (try? y.bul(alan: sesliAlani, yol: "Recordings/%.m4a")) ?? []
        dosyalar += (try? y.bul(alan: "MediaDomain", yol: "Media/Recordings/%.m4a")) ?? []
        guard !dosyalar.isEmpty else { throw YedekHata.bulunamadi("sesli not (iCloud'la eşleşiyorsa yedekte olmayabilir)") }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm"
        var kullanilan = Set<String>()
        for (n, k) in dosyalar.enumerated() {
            ilerleme(Double(n) / Double(dosyalar.count))
            let ham = (k.yol as NSString).lastPathComponent
            let bilgi = adlar[ham]
            var ad = [bilgi?.1.map { f.string(from: $0) }, bilgi?.0.isEmpty == false ? bilgi?.0 : nil].compactMap { $0 }.joined(separator: " ")
            if ad.isEmpty { ad = (ham as NSString).deletingPathExtension }
            ad = dosyaAdi(ad)
            var son = ad, i = 2
            while kullanilan.contains(son) { son = "\(ad) \(i)"; i += 1 }
            kullanilan.insert(son)
            let h = hedef.appendingPathComponent(son + ".m4a")
            try y.cikar(k, hedef: h)
            if let t = bilgi?.1 { try? FileManager.default.setAttributes([.creationDate: t, .modificationDate: t], ofItemAtPath: h.path) }
        }
        return "\(Bicim.sayi(dosyalar.count)) sesli not aktarıldı."
    }
}

/// En basit .xlsx: tek sayfa, metin hücreleri (Excel ve Numbers açar)
enum Excel {
    static func yaz(_ satirlar: [[String]], sayfa: String, hedef: URL) throws {
        let fm = FileManager.default
        let k = fm.temporaryDirectory.appendingPathComponent("Cebim-xlsx-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: k) }
        func x(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
        func sutun(_ i: Int) -> String { var n = i, s = ""; repeat { s = String(UnicodeScalar(65 + n % 26)!) + s; n = n / 26 - 1 } while n >= 0; return s }
        var veri = ""
        for (r, satir) in satirlar.enumerated() {
            veri += "<row r=\"\(r + 1)\">"
            for (c, h) in satir.enumerated() { veri += "<c r=\"\(sutun(c))\(r + 1)\" t=\"inlineStr\"\(r == 0 ? " s=\"1\"" : "")><is><t xml:space=\"preserve\">\(x(h))</t></is></c>" }
            veri += "</row>"
        }
        let dosyalar: [String: String] = [
            "[Content_Types].xml": "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/></Types>",
            "_rels/.rels": "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>",
            "xl/workbook.xml": "<?xml version=\"1.0\" encoding=\"UTF-8\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"\(x(sayfa))\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>",
            "xl/_rels/workbook.xml.rels": "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/><Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/></Relationships>",
            "xl/styles.xml": "<?xml version=\"1.0\" encoding=\"UTF-8\"?><styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><fonts count=\"2\"><font><sz val=\"12\"/><name val=\"Calibri\"/></font><font><b/><sz val=\"12\"/><name val=\"Calibri\"/></font></fonts><fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border/></borders><cellStyleXfs count=\"1\"><xf/></cellStyleXfs><cellXfs count=\"2\"><xf/><xf fontId=\"1\" applyFont=\"1\"/></cellXfs></styleSheet>",
            "xl/worksheets/sheet1.xml": "<?xml version=\"1.0\" encoding=\"UTF-8\"?><worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetViews><sheetView workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" activePane=\"bottomLeft\" state=\"frozen\"/></sheetView></sheetViews><cols><col min=\"1\" max=\"1\" width=\"18\" customWidth=\"1\"/><col min=\"2\" max=\"3\" width=\"22\" customWidth=\"1\"/><col min=\"4\" max=\"6\" width=\"14\" customWidth=\"1\"/></cols><sheetData>\(veri)</sheetData></worksheet>",
        ]
        for (yol, icerik) in dosyalar {
            let u = k.appendingPathComponent(yol)
            try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try icerik.write(to: u, atomically: true, encoding: .utf8)
        }
        try? fm.removeItem(at: hedef)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.currentDirectoryURL = k
        p.arguments = ["-X", "-q", "-r", hedef.path, "[Content_Types].xml", "_rels", "xl"]
        try p.run(); p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw YedekHata.bozuk("Excel dosyası yazılamadı") }
    }
}
