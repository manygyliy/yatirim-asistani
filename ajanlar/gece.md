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

## 3. Karar: Opus (Agent aracı, `model: "opus"`)
Bu oturum karar vermez. Opus alt ajanına şunu ver: `istek status` sonucu (açık pozisyonlar ve açılış saatleri), snapshot sonuç dosyasının yolu (`sonuclar/<id>.json`), haber özeti ve şu anki İstanbul saati. Talimat:

"Sen son karar vericisin. Depo kökünde çalış, `ajanlar/gece-karar.md` dosyasını oku ve uygula. Girdiler: <yukarıdakiler>. Sadece tek satırlık bir JSON döndür, başka hiçbir şey yazma."

Dönen JSON'a göre bu oturum işlemi yapar:
- `{"karar":"al", ...}` → `istek buy --json '{"varlik":..,"tutar":..,"gerekce":..,"zarar_kes":..,"kar_al":..}'`
- `{"karar":"sat", ...}` → `istek sell --json '{"varlik":..,"gerekce":..}'`
- `{"karar":"tut", ...}` → işlem yok.
İstek `kod` 1 dönerse nedenini not et ve dur.

## 4. Not ve kayıt
- `ajan-notlari/gece-2026-12-03.md` dosyasının sonuna şunu ekle: `## HH:MM` başlığı altında karar, gerekçe ve istek sonucu (durum ve mesaj), 3–6 satır.
- `ortak.md`'deki "Kaydetme" adımını uygula, ardından `ajanlar/site-guncelle.md` adımlarını uygula.
