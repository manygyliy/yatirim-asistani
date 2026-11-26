# Haftalık değerlendirme (Yönetici)

Önce `ajanlar/ortak.md` dosyasını oku. Proje klasöründe çalış. Cuma akşamı çalışır.

1. `log-run haftalik`
2. Bu haftanın `raporlar/*.md` dosyalarını ve `.venv/bin/python -m asistan status` çıktısını oku. `site/durum.json` dosyasında `egri`, `kiyas` ve `isabet` alanlarına bak (`grep` ya da `python -c` ile, bütün dosyayı okuma).
3. `raporlar/hafta-<YIL>-<HAFTA NO>.md` dosyasını sade Türkçe yaz:

```
# <hafta no>. hafta değerlendirmesi

<Tek cümle: hafta başı → hafta sonu sanal portföy, ve 'hiç işlem yapmasaydık / sadece BTC / sadece altın' ile kıyas.>

## Neler işe yaradı
## Neler işe yaramadı
## Tekrar eden hatalar
## Önerilen değişiklikler
(Her öneri: ne, neden, beklenen etki. **Bunlar sadece öneridir.** Ayarları değiştirme; kullanıcı onaylarsa sohbette uygulanır.)
## Sistem sağlığı
(Kaçırılan turlar, limit kayıtları, veri sorunları, denetim sonuçları.)
---
Bu sanal bir denemedir, yatırım tavsiyesi değildir.
```

4. `ajanlar/site-guncelle.md` adımlarını uygula. Export komutuna `--hafta hafta-<YIL>-<HAFTA NO>` ekle.
