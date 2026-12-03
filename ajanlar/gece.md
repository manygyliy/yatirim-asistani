# Gece kripto seansı (bulut, yarım saatte bir)

Önce `ajanlar/ortak.md` dosyasını oku. Kısa ve hızlı bir tur. `<BUGÜN>` = İstanbul tarihi.

## 0. Seans kontrolü
`config/ayarlar.json` dosyasındaki `ozel_seans` alanına bak. Alan yoksa ya da şu anki İstanbul saati `baslangic` ile `bitis` arasında değilse, hiçbir şey yapmadan dur. Bitişe 20 dakikadan az kaldıysa yeni alım yapma (Bekçi seans sonunda pozisyonları kendisi kapatır).

`istek log-run` (tur_adi: gece).

## 1. Durum ve veri
- `istek status` ile açık pozisyonlara bak.
- `istek snapshot --json '{"varliklar":["BTC","ETH"]}'` çalıştır. Sonucu `sonuclar/<id>.json` dosyasından oku: fiyat, 15 dakikalık ve 1 saatlik göstergeler.

## 2. Hızlı haber (Agent aracı, `model: "haiku"`)
"Son 60 dakikada Bitcoin veya Ethereum fiyatını oynatabilecek önemli bir haber var mı? Web araması yap. Varsa başlık, kaynak URL ve saatiyle en fazla 3 madde yaz. Yoksa 'önemli haber yok' yaz."

## 3. Karar (kullanıcı bu gece işlem görmek istiyor)
- **Açık pozisyon yoksa:** BTC ya da ETH'den birini al. Hangisinin, göstergelere (trend, RSI, MACD) ve haberlere göre daha iyi gerekçesi varsa onu seç. Kurallar:
  - Tutar en fazla 2.000 TL.
  - Zarar-kes en fazla %3, kâr-al %1 ile %2 arası.
  - Komut: `istek buy --json '{"varlik":"BTC","tutar":"1500","gerekce":"...","zarar_kes":"2","kar_al":"1.5"}'`
  - Gerekçeye snapshot'taki değerleri alan adıyla yaz (ör. "1h.rsi14=41.2, ema9<ema21") ve haberi kaynağıyla ekle.
- **Açık pozisyon varsa:** Tut ya da sat:
  - Pozisyon 60 dakikadan uzun süredir açıksa ve kâr-al ya da zarar-kes seviyesine yaklaşmadıysa, ya da göstergeler alış gerekçesinin bozulduğunu gösteriyorsa sat: `istek sell --json '{"varlik":"BTC","gerekce":"..."}'`. Satıştan sonra aynı turda yeni alım yapma.
  - Aksi halde tut ve nedenini not et.
- İstek `kod` 1 dönerse (ör. risk reddi) nedenini not et ve dur.

## 4. Not ve kayıt
- `ajan-notlari/gece-2026-12-03.md` dosyasının sonuna şunu ekle: `## HH:MM` başlığı altında karar, gerekçe ve istek sonucu (durum ve mesaj), 3–6 satır.
- `ortak.md`'deki "Kaydetme" adımını uygula, ardından `ajanlar/site-guncelle.md` adımlarını uygula.
