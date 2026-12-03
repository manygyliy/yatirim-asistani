# Akşam kapanışı ve günlük rapor (bulut)

Önce `ajanlar/ortak.md` dosyasını oku. `<BUGÜN>` = İstanbul tarihi.

## 0. Kontrol
Hafta sonuysa dur. İstanbul saati 18:00'den önceyse 18:05'i bekleme, dur (kapanış Bekçi tarafından zaten yapılır, rapor bir sonraki çalışmada yazılır).

## 1. Kapanış ve denetim
- `istek log-run` (tur_adi: aksam).
- `python3 -m asistan istek close-day`. Sonucun `sonuc` alanını `ajan-notlari/kapanis-<BUGÜN>.json` dosyasına kaydet. Sonuçtaki `gun` alanı raporun tarihidir.

## 2. Rapor (Agent aracı, `model: "sonnet"`)
Talimat: "Depo kökünde çalış. `ajanlar/ortak.md` dosyasını oku. BUGÜN=<BUGÜN>. Şunları oku: `ajan-notlari/kapanis-<BUGÜN>.json` (günün gerçek sonuçları), varsa `raporlar/<BUGÜN>-sabah.md` ve `ajan-notlari/<BUGÜN>-gundem.md`.

A) `raporlar/<BUGÜN>.md` dosyasını sade Türkçe yaz:
```
# Gün sonu — <gün adı, tarih>
<Tek cümle: '10.000 TL ile başlayan sanal portföy bugün X TL'den Y TL'ye geldi (+/-%Z).' Rakamlar kapanış dosyasından.>
## Bugün ne yaptım
## Tutan ve tutmayan tahminler
## Denetim
## Yarın için not
---
Bu sanal bir denemedir, yatırım tavsiyesi değildir.
```
B) `hafiza/olaylar.md` dosyasının **sonuna** bugünün 1–4 önemli olayını ekle (başlık `## <BUGÜN> — <olay>`, sonra Kaynak, Gözlenen tepki ve Not satırları). Rakamı kaynakta olmayan bir tepkiyi yazma. Ana oturuma 5 satır özet döndür."

## 3. Kaydet ve site
`ortak.md`'deki "Kaydetme" adımını uygula, sonra `ajanlar/site-guncelle.md` adımlarını uygula.
