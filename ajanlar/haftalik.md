# Haftalık değerlendirme (bulut)

Önce `ajanlar/ortak.md` dosyasını oku. Cuma akşamı çalışır.

1. `istek log-run` (tur_adi: haftalik).
2. Bu haftanın `raporlar/*.md` dosyalarını ve `istek status` sonucunu oku. Ayrıca `site/durum.json` dosyasında `egri`, `kiyas` ve `isabet` alanlarına `python3 -c` ile bak (bütün dosyayı okuma).
3. `raporlar/hafta-<YIL>-<HAFTA NO>.md` dosyasını sade Türkçe yaz: tek cümlelik haftalık sonuç (ve "hiç işlem yapmasaydık / sadece BTC / sadece altın" kıyası), ardından "Neler işe yaradı", "Neler işe yaramadı", "Tekrar eden hatalar", "Önerilen değişiklikler" ve "Sistem sağlığı" bölümleri. Önerilen değişiklikler **sadece öneridir**, ayarları değiştirme. Sonuna "Bu sanal bir denemedir, yatırım tavsiyesi değildir." yaz.
4. `ortak.md`'deki "Kaydetme" adımını uygula, sonra `ajanlar/site-guncelle.md` adımlarını uygula. Export isteğinde `--json '{"hafta":"hafta-<YIL>-<HAFTA NO>"}'` ver.
