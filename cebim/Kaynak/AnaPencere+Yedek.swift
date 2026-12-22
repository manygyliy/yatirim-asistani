// Cebim: ana pencerenin yedekleme ve dışa aktarma işleri (yalnız düğmeye basınca çalışır). Powered by Feridun Akgüngör
import Cocoa

extension AnaPencere {
    func yedekKur() {
        yedekPaneli.yedekleDugme.target = self; yedekPaneli.yedekleDugme.action = #selector(yedekleTiklandi)
        yedekPaneli.sifreDugme.target = self; yedekPaneli.sifreDugme.action = #selector(sifreTiklandi)
        yedekPaneli.durdurDugme.target = self; yedekPaneli.durdurDugme.action = #selector(yedekDurdur)
        aktarPaneli.aktar = { [weak self] t in self?.aktarBaslat(t) }
    }

    var telefonKimligi: String? { sonOzet?.kimlik }
    var telefonHazir: Bool { if case .hazir = kaynak.durum { return true }; return false }

    /// Bu telefonun en yeni yedeği (kimlik bilinmiyorsa en yenisi)
    func yedekBul() -> YedekBilgisi? {
        guard let l = try? Yedekler.liste() else { return nil }
        if let k = telefonKimligi { return l.first { $0.kimlik == k || $0.klasor.lastPathComponent == k } }
        return l.first
    }

    func yedekGuncelle() {
        let erisim = Yedekler.erisimVar()
        var y = erisim ? yedekBul() : nil
        if var b = y, b.klasor == sonYedek?.klasor, let eski = sonYedek?.boyut, sonYedek?.tarih == b.tarih { b.boyut = eski; y = b }
        sonYedek = y
        yedekPaneli.goster(yedek: y, erisimVar: erisim, telefonVar: telefonHazir && telefonKimligi != nil, aracVar: YedekAraci.yol != nil)
        aktarPaneli.goster(yedek: y, erisimVar: erisim)
        test?.log("yedek-durum:erisim=\(erisim) yedek=\(y?.klasor.lastPathComponent ?? "-") sifreli=\(y?.sifreli ?? false) arac=\(YedekAraci.yol != nil)")
        // Boyut hesabı uzun sürebilir: arkada
        if let b = y, b.boyut == nil {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let n = Yedekler.boyut(b.klasor)
                DispatchQueue.main.async {
                    guard let self = self, self.sonYedek?.klasor == b.klasor else { return }
                    self.sonYedek?.boyut = n
                    self.yedekPaneli.goster(yedek: self.sonYedek, erisimVar: erisim, telefonVar: self.telefonHazir && self.telefonKimligi != nil,
                                            aracVar: YedekAraci.yol != nil)
                }
            }
        }
    }

    // MARK: Tam yedek

    @objc func yedekleTiklandi() {
        guard let k = telefonKimligi else { return }
        let bas = Date()
        let dolu = max(0, (sonOzet?.toplamBayt ?? 0) - (sonOzet?.bosBayt ?? 0))
        let klasor = Yedekler.kok.appendingPathComponent(k)
        let ilkBoyut = Yedekler.erisimVar() ? Yedekler.boyut(klasor) : 0
        yedekPaneli.ilerlemeGoster("Yedek başlıyor… Telefonda şifre sorarsa gir.")
        test?.log("yedek-basladi")
        var sonSatir = ""
        yedekZamanlayici?.invalidate()
        yedekZamanlayici = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let sn = Int(Date().timeIntervalSince(bas))
            var m = "Yedekleniyor · \(sn / 60) dk \(sn % 60) sn"
            var oran: Double?
            if Yedekler.erisimVar() {
                DispatchQueue.global(qos: .utility).async {
                    let n = Yedekler.boyut(klasor)
                    DispatchQueue.main.async {
                        guard self.yedekAraci.calisiyor else { return }
                        let yazilan = max(0, n - ilkBoyut)
                        if yazilan > 0 { m += " · \(Boyut.yaz(yazilan)) yazıldı" }
                        if dolu > 0, ilkBoyut == 0 { oran = min(0.99, Double(n) / Double(dolu)) }
                        self.yedekPaneli.ilerlemeGoster(m, oran: oran)
                    }
                }
            } else { self.yedekPaneli.ilerlemeGoster(m + (sonSatir.isEmpty ? "" : " · \(sonSatir)")) }
        }
        yedekAraci.yedekle(k, satir: { s in sonSatir = String(s.prefix(60)) }) { [weak self] durum, satirlar in
            guard let self = self else { return }
            self.yedekZamanlayici?.invalidate()
            self.yedekPaneli.ilerlemeGoster(nil)
            self.sonYedek = nil
            self.yedekGuncelle()
            self.test?.log("yedek-bitti:\(durum)")
            let sn = Int(Date().timeIntervalSince(bas))
            if durum == 0 {
                self.bilgi("Yedek tamamlandı.", "\(sn / 60) dakika \(sn % 60) saniye sürdü.", ek: nil, sonra: nil)
            } else {
                let neden = satirlar.suffix(4).joined(separator: "\n")
                self.bilgi("Yedek tamamlanamadı.", neden.isEmpty ? "Telefonun kilidini açık tutup yeniden dene." : neden, ek: nil, sonra: nil)
            }
        }
    }

    @objc func yedekDurdur() { yedekAraci.durdur() }

    // MARK: Şifre

    @objc func sifreTiklandi() {
        guard let k = telefonKimligi else { return }
        let sifreli = sonYedek?.sifreli == true
        let a = NSAlert()
        a.messageText = sifreli ? "Yedek şifresi kaldırılsın mı?" : "Yedeğe şifre koy"
        a.informativeText = sifreli ? "Mevcut şifreyi gir. Sonraki yedekler şifresiz olur, arama geçmişi yedeğe girmez."
                                    : "Bu şifre bu telefonun bütün yedeklerini korur (Finder'dakiler de). Unutursan yedek açılamaz; bir yere not et."
        let y = NSStackView(); y.orientation = .vertical; y.alignment = .leading; y.spacing = 6
        let s1 = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        let s2 = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        s1.placeholderString = sifreli ? "Mevcut şifre" : "Yeni şifre"
        s2.placeholderString = "Yeni şifre (tekrar)"
        y.addArrangedSubview(s1)
        if !sifreli { y.addArrangedSubview(s2) }
        y.frame = NSRect(x: 0, y: 0, width: 260, height: sifreli ? 24 : 54)
        a.accessoryView = y
        a.addButton(withTitle: sifreli ? "Şifreyi kaldır" : "Şifre koy")
        a.addButton(withTitle: "Vazgeç")
        a.window.initialFirstResponder = s1
        if let t = test {
            t.log("soru:\(a.messageText)")
            let ts = ProcessInfo.processInfo.environment["CEBIM_TEST_SIFRE"] ?? "deneme123"
            s1.stringValue = ts; s2.stringValue = ts
            t.otomatikBas(a)
        }
        a.beginSheetModal(for: pencere) { [weak self] r in
            guard let self = self, r == .alertFirstButtonReturn else { self?.test?.adimBitti(); return }
            let bir = s1.stringValue, iki = s2.stringValue
            if !sifreli && (bir.count < 4 || bir != iki) {
                self.bilgi("Şifre koyulmadı.", bir.count < 4 ? "Şifre en az 4 karakter olmalı." : "İki şifre aynı değil.", ek: nil, sonra: nil)
                return
            }
            self.yedekPaneli.ilerlemeGoster(sifreli ? "Şifre kaldırılıyor…" : "Şifre koyuluyor… Telefonda şifre sorarsa gir.")
            self.yedekAraci.sifre(k, eski: sifreli ? bir : "", yeni: sifreli ? "" : bir) { durum, satirlar in
                self.yedekPaneli.ilerlemeGoster(nil)
                self.test?.log("sifre-bitti:\(durum)")
                if durum == 0 {
                    if !sifreli { self.yedekSifresi = bir }
                    self.bilgi(sifreli ? "Şifre kaldırıldı." : "Şifre koyuldu.",
                               sifreli ? "Sonraki yedekler şifresiz olacak." : "Şifreli yedek için şimdi \"Şimdi yedekle\"ye bas. Arama geçmişi ancak şifreli yedekte olur.",
                               ek: nil, sonra: nil)
                } else {
                    // Aracın çıktısında şifre yoktur (şifre yalnız argümanda)
                    self.bilgi("Şifre değiştirilemedi.", satirlar.suffix(3).joined(separator: "\n"), ek: nil, sonra: nil)
                }
                self.yedekGuncelle()
            }
        }
    }

    /// Şifreli yedeği açmak için şifre ister (oturum boyunca bellekte tutulur, hiçbir yere yazılmaz)
    func sifreSor(_ bitti: @escaping (String?) -> Void) {
        if let s = yedekSifresi { bitti(s); return }
        let a = NSAlert()
        a.messageText = "Yedek şifresini gir"
        a.informativeText = "Bu yedek şifreli. Şifre yalnız Cebim açıkken bellekte tutulur."
        let s = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        a.accessoryView = s
        a.addButton(withTitle: "Aç"); a.addButton(withTitle: "Vazgeç")
        a.window.initialFirstResponder = s
        if let t = test {
            t.log("soru:\(a.messageText)")
            s.stringValue = ProcessInfo.processInfo.environment["CEBIM_TEST_SIFRE"] ?? ""
            t.otomatikBas(a)
        }
        a.beginSheetModal(for: pencere) { r in bitti(r == .alertFirstButtonReturn ? s.stringValue : nil) }
    }

    // MARK: Dışa aktar

    func aktarBaslat(_ t: AktarimTuru) {
        guard let y = yedekBul() else { yedekGuncelle(); return }
        if y.sifreli {
            sifreSor { [weak self] s in
                guard let s = s else { self?.test?.adimBitti(); return }
                self?.aktarCalistir(t, y, sifre: s)
            }
        } else { aktarCalistir(t, y, sifre: nil) }
    }

    private func aktarCalistir(_ t: AktarimTuru, _ y: YedekBilgisi, sifre: String?) {
        let bekle = BeklemePenceresi(baslik: "\(t.ad) aktarılıyor…", durdurulabilir: false)
        bekle.ac(pencere)
        bekle.ayarla(nil, y.sifreli ? "Şifreli yedek açılıyor (biraz sürebilir)…" : "Yedek okunuyor…")
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm"
        let belgeler = ProcessInfo.processInfo.environment["CEBIM_AKTAR_KLASOR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Cebim")
        let hedef = belgeler.appendingPathComponent(Aktarici.dosyaAdi("\(y.cihazAdi) \(y.tarih.map { f.string(from: $0) } ?? "")"))
            .appendingPathComponent(t.ad)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var sonuc: Result<String, Error>
            do {
                try FileManager.default.createDirectory(at: hedef, withIntermediateDirectories: true)
                let o = try YedekOkuyucu(y, sifre: sifre)
                let rehber = Aktarici.rehberSozlugu((try? Aktarici.kisiler(o)) ?? [])
                let ilerle: (Double) -> Void = { p in DispatchQueue.main.async { bekle.ayarla(p * 100, "%\(Int(p * 100))") } }
                switch t {
                case .whatsapp: sonuc = .success(try Aktarici.whatsapp(o, hedef: hedef, ilerleme: ilerle))
                case .mesajlar: sonuc = .success(try Aktarici.mesajlar(o, hedef: hedef, rehber: rehber, ilerleme: ilerle))
                case .rehber: sonuc = .success(try Aktarici.rehber(o, hedef: hedef))
                case .arama: sonuc = .success(try Aktarici.arama(o, hedef: hedef, rehber: rehber))
                case .sesli: sonuc = .success(try Aktarici.sesli(o, hedef: hedef, ilerleme: ilerle))
                }
            } catch { sonuc = .failure(error) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                bekle.kapat(self.pencere)
                switch sonuc {
                case .success(let m):
                    if y.sifreli { self.yedekSifresi = sifre }
                    self.test?.log("aktar-bitti:\(t.rawValue):\(m)")
                    self.bilgi(m, "Kayıt yeri: Belgeler › Cebim › \(hedef.deletingLastPathComponent().lastPathComponent) › \(t.ad)", ek: "Klasörü Göster") { ek in
                        guard ek else { return }
                        let index = hedef.appendingPathComponent("index.html")
                        if FileManager.default.fileExists(atPath: index.path) { NSWorkspace.shared.activateFileViewerSelecting([index]) }
                        else { NSWorkspace.shared.activateFileViewerSelecting([hedef]) }
                    }
                case .failure(let e):
                    if case YedekHata.sifreYanlis = e { self.yedekSifresi = nil }
                    if (try? FileManager.default.contentsOfDirectory(atPath: hedef.path))?.isEmpty == true { try? FileManager.default.removeItem(at: hedef) }
                    self.test?.log("aktar-hata:\(t.rawValue):\(e.localizedDescription)")
                    self.bilgi("\(t.ad) aktarılamadı.", e.localizedDescription, ek: nil, sonra: nil)
                }
            }
        }
    }
}
