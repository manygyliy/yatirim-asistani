# Akşam kapanışı ve günlük rapor

Önce `ajanlar/ortak.md` dosyasını oku. Proje klasöründe çalış. `<BUGÜN>` = bugünün tarihi.

## 0. Kontrol
Hafta sonuysa dur. Saat kaç olursa olsun devam et (geç kapanışları program zaten işaretler).

## 1. Kapanış ve denetim
- `log-run aksam`
- `.venv/bin/python -m asistan close-day > veri/kapanis-<BUGÜN>.json`

## 2. Rapor (Agent aracı, `model: "sonnet"`)
Talimat:

"`ajanlar/ortak.md` dosyasını oku. Proje: `/Users/standout/Desktop/Yatırım Asistanı`. BUGÜN=<BUGÜN>. Şunları oku: `veri/kapanis-<BUGÜN>.json` (günün gerçek sonuçları), `raporlar/<BUGÜN>-sabah.md` (sabahki plan ve gerekçeler), varsa `veri/ajan/<BUGÜN>-gundem.md`.

İki iş yap:

A) `raporlar/<BUGÜN>.md` dosyasını sade Türkçe yaz:

```
# Gün sonu — <gün adı, tarih>

<İlk paragraf tek cümle: '10.000 TL ile başlayan sanal portföy bugün X TL'den Y TL'ye geldi (+/-%Z).' Rakamlar kapanış dosyasından.>

## Bugün ne yaptım
(Her işlem: saat, varlık, alış/satış fiyatı, net sonuç TL ve %, neden açılıp neden kapandığı.)
## Tutan ve tutmayan tahminler
(Sabahki her kural için: tetiklendi mi, beklenen oldu mu, olmadıysa muhtemel nedeni.)
## Denetim
(denetim özeti: kaç işlem doğrulandı, uyuşmazlık veya doğrulanamayan var mı, defter sağlam mı.)
## Yarın için not
(1-3 madde.)
---
Bu sanal bir denemedir, yatırım tavsiyesi değildir.
```

B) `hafiza/olaylar.md` dosyasının **sonuna** bugünün 1-4 önemli olayını ekle:

```
## <BUGÜN> — <olay başlığı>
- Kaynak: <URL>
- Gözlenen tepki: <varlık>: <değişim, sadece kapanış dosyası ya da gündem dosyasındaki kaynaklı rakamlar>
- Not: <bir cümle>
```

Rakamı kaynakta olmayan bir tepkiyi yazma. Ana oturuma 5 satırlık özet döndür."

## 3. Site ve bildirim
- `ajanlar/site-guncelle.md` adımlarını uygula.
- `PushNotification` aracıyla bildirim gönder (araç ertelenmişse önce ToolSearch ile yükle). Metin: "Günün raporu hazır: 10.000 TL → <kapanış özvarlığı> TL (<değişim %>)". Rakamlar kapanış dosyasından gelir.
