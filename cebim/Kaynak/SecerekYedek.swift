// Cebim: seçerek yedekleme. İşaretlenenler Masaüstü'nde bir klasöre çıkar. Fotoğraf ve videolar doğrudan telefondan,
// diğerleri Apple parça parça yedek vermediği için önce alınan tam yedekten gelir. Powered by Feridun Akgüngör
import Cocoa

/// Bekleme penceresindeki "Durdur" (arka plandaki işler de bakar)
private final class DurBayragi { var dur = false }

/// Fotoğraf ve videoları tek tek telefondan alıp klasörlerine koyar. Telefon kilitlenirse bekler, kablo çıkarsa durur.
private final class MedyaAlici {
    private let kaynak: TelefonKaynagi
    private let liste: [(oge: Oge, hedef: URL)]
    private let bayrak: DurBayragi
    private let ilerle: (Double, String) -> Void
    private let bitti: ([Oge], [String]) -> Void
    private let gecici = FileManager.default.temporaryDirectory.appendingPathComponent("Cebim-\(UUID().uuidString)")
    private var i = 0
    private var alinan: [Oge] = []
    private var hatalar: [String] = []
    private var bekci: Timer?
    private var sorunSaniyesi = 0
    private var tamam = false

    init(_ k: TelefonKaynagi, _ l: [(oge: Oge, hedef: URL)], bayrak: DurBayragi, ilerle: @escaping (Double, String) -> Void, bitti: @escaping ([Oge], [String]) -> Void) {
        kaynak = k; liste = l; self.bayrak = bayrak; self.ilerle = ilerle; self.bitti = bitti
    }

    private var hazir: Bool { if case .hazir = kaynak.durum { return true }; return false }
    private var kilitli: Bool { if case .kilitli = kaynak.durum { return true }; return false }

    func basla() {
        // Telefon yanıt vermeden giderse pencere takılı kalmasın
        bekci = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if self.bayrak.dur || !(self.hazir || self.kilitli) { self.sorunSaniyesi += 1 } else { self.sorunSaniyesi = 0 }
            if self.sorunSaniyesi >= 6 { self.bitir() }
        }
        sonraki()
    }

    private func bitir() {
        guard !tamam else { return }
        tamam = true
        bekci?.invalidate()
        try? FileManager.default.removeItem(at: gecici)
        bitti(alinan, hatalar)
    }

    private func sonraki() {
        guard !tamam else { return }
        if i >= liste.count || bayrak.dur { bitir(); return }
        guard hazir else {
            ilerle(Double(i) / Double(liste.count), kilitli ? "Telefonun kilidini aç, kaldığı yerden sürecek." : "Telefon bekleniyor…")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.sonraki() }
            return
        }
        let (o, hedef) = liste[i]
        ilerle(Double(i) / Double(liste.count), "\(Bicim.sayi(i + 1)) / \(Bicim.sayi(liste.count)) · \(o.ad)")
        let klasor = gecici.appendingPathComponent("\(i)")
        try? FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
        kaynak.indir(o, klasor: klasor) { url, hata in
            guard !self.tamam else { return }
            // İnerken kilitlendiyse aynı öğe yeniden denenir
            if url == nil && !self.hazir { self.sonraki(); return }
            DispatchQueue.global(qos: .userInitiated).async {
                var h = url == nil ? "\(o.ad): \(hata ?? "alınamadı")" : nil
                if let u = url {
                    do { _ = try Donusturucu.yerlestir(u, hedefKlasor: hedef, tarih: o.tarih) } catch { h = "\(o.ad): \(error.localizedDescription)" }
                }
                try? FileManager.default.removeItem(at: klasor)
                DispatchQueue.main.async {
                    guard !self.tamam else { return }
                    if let h = h { self.hatalar.append(h) } else { self.alinan.append(o) }
                    self.i += 1
                    self.sonraki()
                }
            }
        }
    }
}

extension AnaPencere {
    @objc func secerekTiklandi() {
        let secim = yedekPaneli.secili
        guard !secim.isEmpty, telefonHazir, !yedekAraci.calisiyor else { return }
        let yedekten = secim.contains { $0.aktarim != nil }
        if yedekten && !Yedekler.erisimVar() {
            soru("Bir kez izin vermen gerekiyor.", "Fotoğraf ve videolar dışındakiler için: Sistem Ayarları › Gizlilik ve Güvenlik › Tam Disk Erişimi'nde Cebim'i aç, sonra Cebim'i kapatıp yeniden aç.",
                 evet: "Ayarı Aç", yikici: false) { [weak self] evet in
                if evet { tamDiskErisiminiAc() }
                self?.test?.adimBitti()
            }
            return
        }
        if yedekten && telefonKimligi == nil {
            bilgi("Telefonun bilgisi okunamadı.", "Kabloyu çıkarıp yeniden tak, telefonda sorarsa Güven'e dokun.", ek: nil, sonra: nil)
            return
        }
        // JPG, telefondaki HEIC'ten yaklaşık iki kat büyük olur
        var medya: Int64 = 0
        for o in kaynak.ogeler {
            if o.tur == .foto, secim.contains(.fotograflar) { medya += o.boyut * 2 }
            if o.tur == .video, secim.contains(.videolar) { medya += o.boyut }
        }
        yerKontrol(tamYedek: yedekten, medya: medya) { [weak self] mevcut in
            guard let self = self else { return }
            // Şifre baştan sorulur ki sonrası başında beklemeden bitsin
            guard yedekten && self.yedekSifreliMi == true else { self.secerekCalistir(secim, sifre: nil, mevcut: mevcut); return }
            self.sifreSor { s in
                guard let s = s else { self.test?.adimBitti(); return }
                self.secerekCalistir(secim, sifre: s, mevcut: mevcut)
            }
        }
    }

    private func secerekCalistir(_ secim: [YedekSecimi], sifre: String?, mevcut: Int64) {
        let fm = FileManager.default
        let masaustu = ProcessInfo.processInfo.environment["CEBIM_MASAUSTU"].map { URL(fileURLWithPath: $0) } ?? fm.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm"
        var hedef = masaustu.appendingPathComponent("iPhone yedeği \(f.string(from: Date()))"), n = 2
        while fm.fileExists(atPath: hedef.path) { hedef = masaustu.appendingPathComponent("iPhone yedeği \(f.string(from: Date())) (\(n))"); n += 1 }
        do { try fm.createDirectory(at: hedef, withIntermediateDirectories: true) } catch {
            bilgi("Masaüstü'nde klasör açılamadı.", error.localizedDescription, ek: nil, sonra: nil)
            return
        }
        let sonHedef = hedef
        let bayrak = DurBayragi()
        let bekle = BeklemePenceresi(baslik: "Yedekleniyor…", durdurulabilir: true)
        bekle.durdur = { [weak self] in bayrak.dur = true; self?.yedekAraci.durdur() }
        bekle.ac(pencere)
        let uyanik = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Telefon yedekleniyor")
        let aktarimlar = secim.compactMap { $0.aktarim }
        let medyaTurleri = secim.filter { $0.aktarim == nil }
        var alindi: [String] = [], olmadi: [String] = []

        func bitir() {
            ProcessInfo.processInfo.endActivity(uyanik)
            bekle.kapat(pencere)
            for k in (try? fm.contentsOfDirectory(at: sonHedef, includingPropertiesForKeys: nil)) ?? []
            where (try? fm.contentsOfDirectory(atPath: k.path))?.isEmpty == true { try? fm.removeItem(at: k) }
            if alindi.isEmpty, (try? fm.contentsOfDirectory(atPath: sonHedef.path))?.isEmpty == true { try? fm.removeItem(at: sonHedef) }
            yedekGuncelle()
            test?.log("secerek-bitti:alindi=\(alindi.joined(separator: " | ")) olmadi=\(olmadi.joined(separator: " | "))")
            let baslik = bayrak.dur ? "Yedekleme durduruldu." : alindi.isEmpty ? "Yedek alınamadı." : olmadi.isEmpty ? "Yedek hazır." : "Yedek hazır, bazıları alınamadı."
            var metin: [String] = []
            if !alindi.isEmpty { metin.append("Masaüstü › \(sonHedef.lastPathComponent)"); metin.append(alindi.joined(separator: "\n")) }
            if !olmadi.isEmpty { metin.append(olmadi.joined(separator: "\n")) }
            bilgi(baslik, metin.joined(separator: "\n\n"), ek: alindi.isEmpty ? nil : "Klasörü Göster") { ek in
                if ek { NSWorkspace.shared.activateFileViewerSelecting([sonHedef]) }
            }
        }

        // 3. Seçilenleri tam yedekten çıkar
        func cikar(_ parola: String?) {
            guard !bayrak.dur, let y = yedekBul() else {
                if !bayrak.dur { olmadi += aktarimlar.map { "\($0.ad): yedek bulunamadı" } }
                bitir(); return
            }
            bekle.ayarla(nil, y.sifreli ? "Şifreli yedek açılıyor…" : "Yedek okunuyor…")
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                var sifreYanlis = false
                var iyi: [String] = [], kotu: [String] = []
                do {
                    let o = try YedekOkuyucu(y, sifre: parola)
                    for t in aktarimlar where !bayrak.dur {
                        let ad = YedekSecimi(rawValue: t.rawValue)?.ad ?? t.ad
                        DispatchQueue.main.async { bekle.ayarla(nil, "\(ad) çıkarılıyor…") }
                        do {
                            let m = try Aktarici.calistir(t, o, hedef: sonHedef.appendingPathComponent(ad), ilerleme: { p in
                                DispatchQueue.main.async { bekle.ayarla(p * 100, "\(ad) çıkarılıyor… %\(Int(p * 100))") }
                            })
                            iyi.append("\(ad): \(m)")
                        } catch { kotu.append("\(ad): \(error.localizedDescription)") }
                    }
                } catch YedekHata.sifreYanlis { sifreYanlis = true } catch { kotu = aktarimlar.map { "\($0.ad): \(error.localizedDescription)" } }
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    alindi += iyi; olmadi += kotu
                    guard sifreYanlis else {
                        if y.sifreli { self.yedekSifresi = parola }
                        bitir(); return
                    }
                    self.yedekSifresi = nil
                    bekle.kapat(self.pencere)
                    self.sifreSor(yanlis: parola != nil) { s in
                        bekle.ac(self.pencere)
                        if let s = s { cikar(s) } else { olmadi += aktarimlar.map { "\($0.ad): yedek şifresi girilmedi" }; bitir() }
                    }
                }
            }
        }

        // 2. Fotoğraf ve videoları doğrudan telefondan al
        func medyaAl(sonra: @escaping () -> Void) {
            var liste: [(oge: Oge, hedef: URL)] = []
            for o in kaynak.ogeler {
                let s: YedekSecimi = o.tur == .foto ? .fotograflar : .videolar
                if medyaTurleri.contains(s) { liste.append((oge: o, hedef: sonHedef.appendingPathComponent(s.ad))) }
            }
            guard !liste.isEmpty, !bayrak.dur else { sonra(); return }
            MedyaAlici(kaynak, liste, bayrak: bayrak, ilerle: { p, m in bekle.ayarla(p * 100, m) }) { alinan, hatalar in
                for s in medyaTurleri {
                    let tur: OgeTuru = s == .fotograflar ? .foto : .video
                    let a = alinan.filter { $0.tur == tur }.count, toplam = liste.filter { $0.oge.tur == tur }.count
                    if a > 0 { alindi.append("\(s.ad): \(Bicim.sayi(a)) alındı.") }
                    if a < toplam && !bayrak.dur { olmadi.append("\(s.ad): \(Bicim.sayi(toplam - a)) alınamadı (aslı iCloud'da olabilir).") }
                }
                if !hatalar.isEmpty { olmadi.append(hatalar.prefix(5).joined(separator: "\n") + (hatalar.count > 5 ? "\n…" : "")) }
                if !bayrak.dur && !self.telefonHazir { olmadi.append("Telefonun bağlantısı koptu.") }
                sonra()
            }.basla()
        }

        // 1. Gerekiyorsa tam yedek (telefon şifresini baştan sorsun diye önce bu)
        guard !aktarimlar.isEmpty, let k = telefonKimligi else { medyaAl { bitir() }; return }
        tamYedekAl(k, mevcut: mevcut, ilerle: { m, o in bekle.ayarla(o.map { $0 * 100 }, m) }) { hata in
            if let h = hata, !bayrak.dur { olmadi.append("\(secim.filter { $0.aktarim != nil }.map { $0.ad }.joined(separator: ", ")): tam yedek alınamadı. \(h)") }
            medyaAl { if hata == nil { cikar(sifre) } else { bitir() } }
        }
    }
}
