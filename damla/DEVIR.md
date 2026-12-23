# Damla: devir notu

macOS 14+ menü çubuğu uygulaması. Swift 5, SwiftUI + AppKit, Xcode projesi yok; `kur.sh` kullanıcının Mac'inde `swiftc` ile derler ve `~/Applications/Damla.app` olarak kurar. Paket kimliği `app.damla.menubar`.

## Kurallar
- Yanıtlar Türkçe, çok kısa ve net. Yalnızca Mac için anlatım.
- Görünen sürüm her revizede **1.1** kalır (`CFBundleShortVersionString`). Yalnızca `CFBundleVersion` artar (şu an 12).
- Teslim: `Damla` klasörü zip olarak verilir, kullanıcı `bash ~/Downloads/Damla/kur.sh` çalıştırır.
- Kullanıcıya verilen sözler: dosya silmez, yönetici şifresi istemez, internete bağlanmaz, uygulamayı zorla kapatmaz, sistem süreçlerine dokunmaz.
- Rahatlat, uygulama kapatmadan bellek boşaltır; yalnızca kullanıcının seçtiği uygulamalar normal yolla kapanır.
- Takvim/toplantı özelliği istenmedi, kaldırıldı.
- Ekran geçişi: 0,26 sn, yalnızca kayma. Büyüme efekti ve boş ekran istenmiyor. Alt çubuk sabit, bütün ekranlar aynı boyda.

## Dosyalar (Kaynak/)
- `Uygulama.swift`: giriş, menü çubuğu simgesi, panel, sürükle-bırak
- `Model.swift`: durum, sekmeler, alt çubuk, ölçüm döngüsü
- `Panel.swift`, `PanelEkleri.swift`, `AnaEkran.swift`: ekranlar; `Acilis.swift`: açılış, kapanış ve geçiş; `Kure.swift`: küre ve renkler; `Temalar.swift`: 6 tema
- `Sistem.swift`: bellek, işlemci, disk, pil, ağ okumaları; `Supurge.swift`: Rahatlat; `Olcum.swift`: saf hesaplar; `PilSagligi.swift`: pil sağlığı, döngü ve durum hesabı (AppleSmartBattery + IOPowerSources, dakikada bir okunur)
- `Muzik.swift` (osascript ile MediaRemote, yedeği AppleScript), `Raf.swift`, `DiskAyrinti.swift`, `Zamanlayici.swift`, `Renkler.swift`, `RenkHesabi.swift`, `EkranYazisi.swift`, `Kisayol.swift`, `Baslangic.swift`

## Durum
- Kullanıcının Mac'inde çalıştığı görülen son ekranlar: ana panel, temalar, sabit alt çubuk, işlemci.
- Durum ekranında pil sağlığı, şarj döngüsü ve pil durumu kartları var (CFBundleVersion 14). GitHub Mac'inde pil yok; `-D ORNEK_PIL` ile örnek değerli kopya derlenip ekranı kontrol edildi, gerçek pilde Mac'te doğrulanmadı.
- Mac'te doğrulanmayan: YouTube Music'i tanıma, simgeye dosya sürükleme, Disk ekranı, "Ortalık Sakin", "Powered by Feridun Akgüngör" yazısı.
- Bulutta SwiftUI derlenemez; yalnızca `swiftc -frontend -parse` ve saf hesapların testi yapılabilir.
- Fikir olarak bekleyenler: kamera aynası, aksesuar pilleri, üstte sabitleme.
