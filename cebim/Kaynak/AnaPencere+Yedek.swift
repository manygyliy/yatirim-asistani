// Cebim: ana pencerenin yedekleme ve dışa aktarma işleri (yalnız düğmeye basınca çalışır). Powered by Feridun Akgüngör
import Cocoa

extension AnaPencere {
    func yedekKur() {
        yedekPaneli.secerekDugme.target = self; yedekPaneli.secerekDugme.action = #selector(secerekTiklandi)
        yedekPaneli.yedekleDugme.target = self; yedekPaneli.yedekleDugme.action = #selector(yedekleTiklandi)
        yedekPaneli.sifreDugme.target = self; yedekPaneli.sifreDugme.action = #selector(sifreTiklandi)
        yedekPaneli.durdurDugme.target = self; yedekPaneli.durdurDugme.action = #selector(yedekDurdur)
        aktarPaneli.aktar = { [weak self] t in self?.aktarBaslat(t) }
    }

    var telefonKimligi: String? { sonOzet?.kimlik }
    var telefonHazir: Bool { if case .hazir = kaynak.durum { return true }; return false }

    /// Bu telefonun yedekleri, yeniden eskiye (telefonun kimliği bilinmiyorsa Mac'teki hepsi)
    private func yedekleri() -> [YedekBilgisi] {
        guard let l = try? Yedekler.liste() else { return [] }
        guard let k = telefonKimligi else { return l }
        return l.filter { $0.kimlik.caseInsensitiveCompare(k) == .orderedSame || $0.klasor.lastPathComponent.caseInsensitiveCompare(k) == .orderedSame }
    }

    /// En yeni bitmiş yedek
    func yedekBul() -> YedekBilgisi? { yedekleri().first { $0.tamam } }

    /// Telefon sonraki yedekleri şifreli mi alacak: telefonun kendi bilgisi, yoksa son yedeğe göre
    var yedekSifreliMi: Bool? { sonOzet?.yedekSifreli ?? sonYedek?.sifreli }

    /// Telefon bilgisi sonradan gelince açık olan yedek sayfası da yenilensin
    func yedekBilgisiGeldi() { if bolum == .yedek || bolum == .aktar { yedekGuncelle() } }

    func yedekGuncelle() {
        guard !yedekAraci.calisiyor else { return }
        let erisim = Yedekler.erisimVar()
        let hepsi = erisim ? yedekleri() : []
        var y = hepsi.first { $0.tamam }
        if var b = y, b.klasor == sonYedek?.klasor, let eski = sonYedek?.boyut, sonYedek?.tarih == b.tarih { b.boyut = eski; y = b }
        // Boyutu zaten hesaplanıyorsa yeniden başlatma
        let hesaplaniyor = y != nil && y == sonYedek && y?.boyut == nil
        sonYedek = y
        yedekGoster(erisim: erisim, yarim: y == nil && !hepsi.isEmpty)
        aktarPaneli.goster(yedek: y, erisimVar: erisim)
        test?.log("yedek-durum:erisim=\(erisim) yedek=\(y?.klasor.lastPathComponent ?? "-") sifreli=\(y?.sifreli ?? false) yarim=\(y == nil && !hepsi.isEmpty) arac=\(YedekAraci.yol != nil)")
        // Boyut hesabı uzun sürebilir: arkada
        if let b = y, b.boyut == nil, !hesaplaniyor {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let n = Yedekler.boyut(b.klasor)
                DispatchQueue.main.async {
                    guard let self = self, self.sonYedek?.klasor == b.klasor, self.sonYedek?.tarih == b.tarih else { return }
                    self.sonYedek?.boyut = n
                    self.yedekGoster(erisim: erisim, yarim: false)
                }
            }
        }
    }

    private func yedekGoster(erisim: Bool, yarim: Bool) {
        yedekPaneli.goster(yedek: sonYedek, yarim: yarim, erisimVar: erisim, telefonVar: telefonHazir, kimlikVar: telefonKimligi != nil,
                           aracVar: YedekAraci.yol != nil, sifreAcik: yedekSifreliMi, ogeler: kaynak.ogeler)
    }

    // MARK: Tam yedek

    /// Mac'te yer var mı bakar, yetmeyecekse söyler. devam: yedek klasörünün şimdiki boyutu
    func yerKontrol(tamYedek: Bool, medya: Int64, _ devam: @escaping (Int64) -> Void) {
        let klasor = tamYedek ? telefonKimligi.map { Yedekler.kok.appendingPathComponent($0) } : nil
        let bilinen = sonYedek?.klasor.lastPathComponent == klasor?.lastPathComponent ? sonYedek?.boyut : nil
        let dolu = max(0, (sonOzet?.toplamBayt ?? 0) - (sonOzet?.bosBayt ?? 0))
        yedekPaneli.ilerlemeGoster("Hazırlanıyor…", durdurulur: false)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let mevcut = bilinen ?? klasor.map { Yedekler.boyut($0) } ?? 0
            let bos = Yedekler.bosYer()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.yedekPaneli.ilerlemeGoster(nil)
                // Bitmiş yedek varsa yalnız değişenler yazılır; ne kadar değiştiği önceden bilinmez, dörtte biri kadar say
                var tam = tamYedek ? max(0, dolu - mevcut) : 0
                if tamYedek, let k = klasor, Yedekler.oku(k)?.tamam == true { tam = min(tam, max(5_000_000_000, mevcut / 4)) }
                let gerek = tam + medya
                self.test?.log("yer:gerek=\(gerek) bos=\(bos)")
                if bos >= gerek { devam(mevcut); return }
                self.soru("Mac'te yer yetmeyebilir.", "Yedek \(Boyut.yaz(gerek)) kadar yer isteyebilir, Mac'te \(Boyut.yaz(bos)) boş. Önce Mac'te yer açman daha iyi olur.",
                          evet: "Yine de yedekle", yikici: false) { evet in
                    if evet { devam(mevcut) } else { self.test?.adimBitti() }
                }
            }
        }
    }

    /// Tam yedeği alır. ilerle: kısa metin ve biliniyorsa oran. bitti: hata metni (nil: tamamlandı)
    func tamYedekAl(_ k: String, mevcut: Int64, ilerle: @escaping (String, Double?) -> Void, bitti: @escaping (String?) -> Void) {
        let bas = Date()
        let dolu = max(0, (sonOzet?.toplamBayt ?? 0) - (sonOzet?.bosBayt ?? 0))
        let klasor = Yedekler.kok.appendingPathComponent(k)
        let erisim = Yedekler.erisimVar()
        let onceki = Yedekler.oku(klasor)?.tarih
        var boyut = mevcut, olculuyor = false
        test?.log("yedek-basladi")
        ilerle("Yedek başlıyor… Telefonda şifre sorarsa gir.", nil)
        yedekZamanlayici?.invalidate()
        yedekZamanlayici = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self = self, self.yedekAraci.calisiyor else { return }
            let sn = Int(Date().timeIntervalSince(bas))
            let sure = "\(sn / 60) dk \(sn % 60) sn"
            let yazilan = boyut - mevcut
            if yazilan > 0 { ilerle("Tam yedek · \(sure) · \(Boyut.yaz(yazilan)) yazıldı", dolu > 0 && mevcut == 0 ? min(0.99, Double(boyut) / Double(dolu)) : nil) }
            else if sn < 40 { ilerle("Telefonda şifre sorarsa gir · \(sure)", nil) }
            else { ilerle("Tam yedek · \(sure)", nil) }
            // Büyük yedekte ölçüm uzun sürer: biri bitmeden yenisi başlamaz
            guard erisim, !olculuyor else { return }
            olculuyor = true
            DispatchQueue.global(qos: .utility).async {
                let n = Yedekler.boyut(klasor)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { boyut = n; olculuyor = false }
            }
        }
        yedekAraci.yedekle(k, satir: { _ in }) { [weak self] durum, satirlar in
            guard let self = self else { return }
            self.yedekZamanlayici?.invalidate()
            self.test?.log("yedek-bitti:\(durum)")
            if self.yedekAraci.durduruldu { bitti("Durduruldu."); return }
            if durum != 0 {
                let neden = satirlar.suffix(4).joined(separator: "\n")
                bitti(neden.isEmpty ? "Telefonun kilidini açık tutup yeniden dene." : neden); return
            }
            // Araç "bitti" dese de yedek yarım kaldıysa iyi sayma
            if erisim, Yedekler.oku(klasor)?.tamam != true { bitti("Yedek yarım kaldı. Telefonun kilidini açık tutup yeniden dene."); return }
            // Klasördeki hâlâ eski yedekse yenisi alınmamış demektir
            let yazildi = (try? FileManager.default.attributesOfItem(atPath: klasor.appendingPathComponent("Status.plist").path)[.modificationDate]) as? Date
            if erisim, let o = onceki, Yedekler.oku(klasor)?.tarih == o, let y = yazildi, y < bas {
                bitti("Yeni yedek alınamadı, eskisi duruyor. Telefonun kilidini açık tutup yeniden dene."); return
            }
            bitti(nil)
        }
    }

    @objc func yedekleTiklandi() {
        guard let k = telefonKimligi, !yedekAraci.calisiyor else { return }
        yerKontrol(tamYedek: true, medya: 0) { [weak self] mevcut in
            guard let self = self else { return }
            let bas = Date()
            let uyanik = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Telefon yedekleniyor")
            self.tamYedekAl(k, mevcut: mevcut, ilerle: { m, o in self.yedekPaneli.ilerlemeGoster(m, oran: o) }) { hata in
                ProcessInfo.processInfo.endActivity(uyanik)
                self.yedekPaneli.ilerlemeGoster(nil)
                self.sonYedek = nil
                self.yedekGuncelle()
                if let h = hata { self.bilgi("Yedek tamamlanamadı.", h, ek: nil, sonra: nil); return }
                let sn = Int(Date().timeIntervalSince(bas))
                self.bilgi("Yedek tamamlandı.", "\(sn / 60) dakika \(sn % 60) saniye sürdü. Mac'in kendi yedek klasöründe duruyor. Fotoğraf ve sohbetleri açılır dosya olarak almak için soldan seçip yedekle.",
                           ek: "Klasörü Göster") { ek in
                    if ek { NSWorkspace.shared.activateFileViewerSelecting([Yedekler.kok.appendingPathComponent(k)]) }
                }
            }
        }
    }

    @objc func yedekDurdur() { yedekAraci.durdur() }

    // MARK: Şifre

    @objc func sifreTiklandi() {
        guard let k = telefonKimligi else { return }
        let sifreli = yedekSifreliMi == true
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
            self.yedekPaneli.ilerlemeGoster(sifreli ? "Şifre kaldırılıyor…" : "Şifre koyuluyor… Telefonda şifre sorarsa gir.", durdurulur: false)
            self.yedekAraci.sifre(k, eski: sifreli ? bir : "", yeni: sifreli ? "" : bir) { durum, satirlar in
                self.yedekPaneli.ilerlemeGoster(nil)
                self.test?.log("sifre-bitti:\(durum)")
                if durum == 0 {
                    self.yedekSifresi = sifreli ? nil : bir
                    self.sonOzet?.yedekSifreli = !sifreli
                    self.bilgi(sifreli ? "Şifre kaldırıldı." : "Şifre koyuldu.",
                               sifreli ? "Sonraki yedekler şifresiz olacak." : "Bundan sonraki yedekler şifreli olacak. Arama geçmişini de artık seçebilirsin.",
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
    func sifreSor(yanlis: Bool = false, _ bitti: @escaping (String?) -> Void) {
        if let s = yedekSifresi { bitti(s); return }
        let a = NSAlert()
        a.messageText = yanlis ? "Şifre yanlış, yeniden gir" : "Yedek şifresini gir"
        a.informativeText = "Yedek şifreli. Şifre yalnız Cebim açıkken bellekte tutulur."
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
                let ilerle: (Double) -> Void = { p in DispatchQueue.main.async { bekle.ayarla(p * 100, "%\(Int(p * 100))") } }
                sonuc = .success(try Aktarici.calistir(t, o, hedef: hedef, ilerleme: ilerle))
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
