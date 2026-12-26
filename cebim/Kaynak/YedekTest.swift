// Cebim: test için sahte iPhone yedeği üretir (şifresiz ya da şifreli; gerçek yedekle aynı biçimde). Powered by Feridun Akgüngör
import Foundation
import SQLite3
import CommonCrypto
import CryptoKit
import AppKit

enum SahteYedek {
    static func sql(_ yol: URL, _ komutlar: String) {
        try? FileManager.default.removeItem(at: yol)
        var db: OpaquePointer?
        sqlite3_open(yol.path, &db)
        sqlite3_exec(db, komutlar, nil, nil, nil)
        sqlite3_close(db)
    }

    static func kac(_ s: String) -> String { s.replacingOccurrences(of: "'", with: "''") }

    /// 1x1'den büyük küçük bir JPG
    static func resim(_ renk: NSColor) -> Data {
        let r = NSImage(size: NSSize(width: 120, height: 90))
        r.lockFocus(); renk.setFill(); NSRect(x: 0, y: 0, width: 120, height: 90).fill(); r.unlockFocus()
        let b = NSBitmapImageRep(data: r.tiffRepresentation!)!
        return b.representation(using: .jpeg, properties: [.compressionFactor: 0.8])!
    }

    /// <kok>/<kimlik>/ altına yedek yazar. sifre verilirse şifreli yedek olur.
    static func yap(kok: URL, kimlik: String, sifre: String?) throws {
        let fm = FileManager.default
        let k = kok.appendingPathComponent(kimlik)
        try? fm.removeItem(at: k)
        try fm.createDirectory(at: k, withIntermediateDirectories: true)
        let is_ = fm.temporaryDirectory.appendingPathComponent("Cebim-sahte-\(UUID().uuidString)")
        try fm.createDirectory(at: is_, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: is_) }
        let ref = Date(timeIntervalSinceReferenceDate: 0)
        func t(_ s: String) -> Double { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)!.timeIntervalSince(ref) }

        var dosyalar: [(alan: String, yol: String, url: URL)] = []
        // Rehber
        let rehber = is_.appendingPathComponent("AddressBook.sqlitedb")
        sql(rehber, """
            CREATE TABLE ABPerson (ROWID INTEGER PRIMARY KEY, First TEXT, Last TEXT, Organization TEXT);
            CREATE TABLE ABMultiValue (UID INTEGER PRIMARY KEY, record_id INTEGER, property INTEGER, label INTEGER, value TEXT);
            CREATE TABLE ABMultiValueLabel (ROWID INTEGER PRIMARY KEY, value TEXT);
            INSERT INTO ABMultiValueLabel VALUES (1, '_$!<Mobile>!$_'), (2, '_$!<Work>!$_');
            INSERT INTO ABPerson VALUES (1, 'Ayşe', 'Yılmaz', NULL), (2, 'Mehmet', 'Demir', 'Simple Ajans'), (3, NULL, NULL, 'Kadıköy Fırını');
            INSERT INTO ABMultiValue VALUES (1, 1, 3, 1, '+90 532 111 22 33'), (2, 1, 4, 2, 'ayse@ornek.com'), (3, 2, 3, 1, '0533 444 55 66'), (4, 3, 3, 2, '0216 333 44 55');
            """)
        dosyalar.append(("HomeDomain", "Library/AddressBook/AddressBook.sqlitedb", rehber))
        // Mesajlar: biri düz metin, biri iOS 16+ gibi attributedBody içinde, biri fotoğraflı
        let ab = NSArchiver.archivedData(withRootObject: NSAttributedString(string: "Akşam görüşürüz 👋"))
        let sms = is_.appendingPathComponent("sms.db")
        sql(sms, """
            CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT, service TEXT);
            CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT, display_name TEXT);
            CREATE TABLE message (ROWID INTEGER PRIMARY KEY, text TEXT, attributedBody BLOB, handle_id INTEGER, date INTEGER, is_from_me INTEGER, cache_has_attachments INTEGER);
            CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
            CREATE TABLE attachment (ROWID INTEGER PRIMARY KEY, filename TEXT, mime_type TEXT);
            CREATE TABLE message_attachment_join (message_id INTEGER, attachment_id INTEGER);
            INSERT INTO handle VALUES (1, '+905321112233', 'iMessage');
            INSERT INTO chat VALUES (1, '+905321112233', '');
            INSERT INTO message VALUES (1, 'Merhaba, toplantı kaçta?', NULL, 1, \(Int64(t("2026-12-20 09:15") * 1e9)), 0, 0);
            INSERT INTO message VALUES (2, 'Saat 3''te', NULL, 1, \(Int64(t("2026-12-20 09:16") * 1e9)), 1, 0);
            INSERT INTO message VALUES (3, NULL, X'\(ab.map { String(format: "%02x", $0) }.joined())', 1, \(Int64(t("2026-12-20 18:02") * 1e9)), 0, 0);
            INSERT INTO message VALUES (4, NULL, NULL, 1, \(Int64(t("2026-12-21 10:00") * 1e9)), 1, 1);
            INSERT INTO chat_message_join VALUES (1,1),(1,2),(1,3),(1,4);
            INSERT INTO attachment VALUES (1, '~/Library/SMS/Attachments/ab/11/GUID-1/IMG_0001.jpeg', 'image/jpeg');
            INSERT INTO message_attachment_join VALUES (4, 1);
            """)
        dosyalar.append(("HomeDomain", "Library/SMS/sms.db", sms))
        let ek = is_.appendingPathComponent("IMG_0001.jpeg"); try resim(.systemTeal).write(to: ek)
        dosyalar.append(("MediaDomain", "Library/SMS/Attachments/ab/11/GUID-1/IMG_0001.jpeg", ek))
        // Arama geçmişi (Apple bunu yalnız şifreli yedeğe koyar)
        if sifre != nil {
            let arama = is_.appendingPathComponent("CallHistory.storedata")
            sql(arama, """
                CREATE TABLE ZCALLRECORD (Z_PK INTEGER PRIMARY KEY, ZADDRESS TEXT, ZDATE REAL, ZDURATION REAL, ZORIGINATED INTEGER, ZANSWERED INTEGER, ZCALLTYPE INTEGER, ZNAME TEXT);
                INSERT INTO ZCALLRECORD VALUES (1, '+905321112233', \(t("2026-12-21 14:05")), 125, 1, 1, 1, NULL);
                INSERT INTO ZCALLRECORD VALUES (2, '05334445566', \(t("2026-12-21 16:40")), 0, 0, 0, 1, NULL);
                INSERT INTO ZCALLRECORD VALUES (3, '+905551234567', \(t("2026-12-22 08:12")), 61, 0, 1, 16, NULL);
                """)
            dosyalar.append(("HomeDomain", "Library/CallHistoryDB/CallHistory.storedata", arama))
        }
        // WhatsApp
        let wa = is_.appendingPathComponent("ChatStorage.sqlite")
        sql(wa, """
            CREATE TABLE ZWACHATSESSION (Z_PK INTEGER PRIMARY KEY, ZPARTNERNAME TEXT, ZCONTACTJID TEXT, ZSESSIONTYPE INTEGER);
            CREATE TABLE ZWAMESSAGE (Z_PK INTEGER PRIMARY KEY, ZCHATSESSION INTEGER, ZISFROMME INTEGER, ZTEXT TEXT, ZMESSAGEDATE REAL, ZGROUPMEMBER INTEGER, ZMEDIAITEM INTEGER, ZMESSAGETYPE INTEGER);
            CREATE TABLE ZWAGROUPMEMBER (Z_PK INTEGER PRIMARY KEY, ZCONTACTNAME TEXT, ZMEMBERJID TEXT);
            CREATE TABLE ZWAMEDIAITEM (Z_PK INTEGER PRIMARY KEY, ZMEDIALOCALPATH TEXT, ZTITLE TEXT);
            INSERT INTO ZWACHATSESSION VALUES (1, 'Annem', '905321112233@s.whatsapp.net', 0), (2, 'Ajans Ekibi', '1203630@g.us', 1);
            INSERT INTO ZWAGROUPMEMBER VALUES (1, 'Mehmet', '905334445566@s.whatsapp.net');
            INSERT INTO ZWAMEDIAITEM VALUES (1, 'Media/905321112233@s.whatsapp.net/a/b/foto1.jpg', NULL);
            INSERT INTO ZWAMESSAGE VALUES (1, 1, 0, 'Yemeğe geliyor musun?', \(t("2026-12-21 12:00")), NULL, NULL, 0);
            INSERT INTO ZWAMESSAGE VALUES (2, 1, 1, 'Geliyorum anne', \(t("2026-12-21 12:03")), NULL, NULL, 0);
            INSERT INTO ZWAMESSAGE VALUES (3, 1, 0, NULL, \(t("2026-12-21 12:10")), NULL, 1, 1);
            INSERT INTO ZWAMESSAGE VALUES (4, 2, 0, 'Brief geldi', \(t("2026-12-22 09:00")), 1, NULL, 0);
            """)
        dosyalar.append((Aktarici.whatsappAlani, "ChatStorage.sqlite", wa))
        let waFoto = is_.appendingPathComponent("foto1.jpg"); try resim(.systemOrange).write(to: waFoto)
        dosyalar.append((Aktarici.whatsappAlani, "Message/Media/905321112233@s.whatsapp.net/a/b/foto1.jpg", waFoto))
        // Sesli notlar
        let ses = is_.appendingPathComponent("20261215 101500-ABCD.m4a"); try Data((0..<4000).map { UInt8($0 % 251) }).write(to: ses)
        dosyalar.append((Aktarici.sesliAlani, "Recordings/20261215 101500-ABCD.m4a", ses))
        let sdb = is_.appendingPathComponent("CloudRecordings.db")
        sql(sdb, """
            CREATE TABLE ZCLOUDRECORDING (Z_PK INTEGER PRIMARY KEY, ZPATH TEXT, ZCUSTOMLABEL TEXT, ZDATE REAL, ZDURATION REAL);
            INSERT INTO ZCLOUDRECORDING VALUES (1, '20261215 101500-ABCD.m4a', 'Müşteri toplantısı', \(t("2026-12-15 10:15")), 62);
            """)
        dosyalar.append((Aktarici.sesliAlani, "Recordings/CloudRecordings.db", sdb))

        // Şifreleme hazırlığı
        var sinifAnahtari: [Int32: Data] = [:]
        var torba = Data()
        func tlv(_ e: String, _ d: Data) { torba += Data(e.utf8); var n = UInt32(d.count).bigEndian; torba += Data(bytes: &n, count: 4); torba += d }
        func s4(_ v: UInt32) -> Data { var b = v.bigEndian; return Data(bytes: &b, count: 4) }
        if let s = sifre {
            let tuz = Sifre.rastgele(20), dpsl = Sifre.rastgele(20)
            let ilk = Sifre.pbkdf2(Data(s.utf8), dpsl, 2000, sha256: true)!
            let kek = Sifre.pbkdf2(ilk, tuz, 1000, sha256: false)!
            tlv("VERS", s4(4)); tlv("TYPE", s4(1)); tlv("UUID", Sifre.rastgele(16)); tlv("HMCK", Sifre.rastgele(40)); tlv("WRAP", s4(0))
            tlv("SALT", tuz); tlv("ITER", s4(1000)); tlv("DPWT", s4(1)); tlv("DPIC", s4(2000)); tlv("DPSL", dpsl)
            for c in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] as [Int32] {
                let a = Sifre.rastgele(32); sinifAnahtari[c] = a
                tlv("UUID", Sifre.rastgele(16)); tlv("CLAS", s4(UInt32(c))); tlv("WRAP", s4(2)); tlv("KTYP", s4(0)); tlv("WPKY", Sifre.sar(kek, a)!)
            }
        }

        // Manifest.db
        let manifest = is_.appendingPathComponent("Manifest.db")
        var satirlar = ""
        for d in dosyalar {
            let kim = Insecure.SHA1.hash(data: Data("\(d.alan)-\(d.yol)".utf8)).map { String(format: "%02x", $0) }.joined()
            let alt = k.appendingPathComponent(String(kim.prefix(2)))
            try fm.createDirectory(at: alt, withIntermediateDirectories: true)
            let mb = MBDosya()
            mb.boyut = Int64((try? fm.attributesOfItem(atPath: d.url.path)[.size] as? Int) ?? 0)
            mb.koruma = 3
            if sifre != nil {
                let anahtar = Sifre.rastgele(32)
                var sinif = Int32(3).littleEndian
                mb.anahtar = Data(bytes: &sinif, count: 4) + Sifre.sar(sinifAnahtari[3]!, anahtar)!
                try Sifre.dosya(d.url, alt.appendingPathComponent(kim), anahtar: anahtar, sifrele: true)
            } else {
                try fm.copyItem(at: d.url, to: alt.appendingPathComponent(kim))
            }
            let blob = mb.arsivle().map { String(format: "%02x", $0) }.joined()
            satirlar += "INSERT INTO Files VALUES ('\(kim)', '\(kac(d.alan))', '\(kac(d.yol))', 1, X'\(blob)');\n"
        }
        sql(manifest, "CREATE TABLE Files (fileID TEXT PRIMARY KEY, domain TEXT, relativePath TEXT, flags INTEGER, file BLOB);\n" + satirlar)

        // Apple'ın aracı (AppleMobileBackup) Info.plist yazmaz; onu Finder yazar. Sahte yedek de öyle: telefon bilgisi Manifest.plist'te.
        let env = ProcessInfo.processInfo.environment
        let simdi = Date()
        var mplist: [String: Any] = ["IsEncrypted": sifre != nil, "Version": "10.0", "Date": simdi, "WasPasscodeSet": true, "Applications": [String: Any](),
                                     "Lockdown": ["DeviceName": "Feridun'un iPhone'u", "ProductType": "iPhone16,1", "ProductVersion": "26.2",
                                                  "BuildVersion": "23C55", "UniqueDeviceID": kimlik]]
        if sifre != nil {
            let anahtar = Sifre.rastgele(32)
            var sinif = Int32(4).littleEndian
            mplist["ManifestKey"] = Data(bytes: &sinif, count: 4) + Sifre.sar(sinifAnahtari[4]!, anahtar)!
            mplist["BackupKeyBag"] = torba
            try Sifre.dosya(manifest, k.appendingPathComponent("Manifest.db"), anahtar: anahtar, sifrele: true)
        } else {
            try fm.copyItem(at: manifest, to: k.appendingPathComponent("Manifest.db"))
        }
        (mplist as NSDictionary).write(to: k.appendingPathComponent("Manifest.plist"), atomically: true)
        if env["CEBIM_SAHTE_INFO"] == "1" {   // Finder'ın aldığı yedek
            let info: [String: Any] = ["Device Name": "Feridun'un iPhone'u", "Display Name": "Feridun'un iPhone'u", "Target Identifier": kimlik,
                                       "Unique Identifier": kimlik, "Last Backup Date": simdi, "Product Version": "26.2", "Product Type": "iPhone16,1"]
            (info as NSDictionary).write(to: k.appendingPathComponent("Info.plist"), atomically: true)
        }
        // CEBIM_SAHTE_DURUM=uploading: yarım kalmış yedek
        (["BackupState": "new", "IsFullBackup": true, "Version": "3.3", "Date": simdi, "UUID": UUID().uuidString,
          "SnapshotState": env["CEBIM_SAHTE_DURUM"] ?? "finished"] as NSDictionary).write(to: k.appendingPathComponent("Status.plist"), atomically: true)
    }
}
