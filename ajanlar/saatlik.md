# Saatlik kontrol (bulut)

Önce `ajanlar/ortak.md` dosyasını oku. Bu tur kısa ve ucuz olmalı. `<BUGÜN>` = İstanbul tarihi.

## 0. Zamanlama (İstanbul saati)
- Hafta sonuysa dur.
- Saat 10:00'dan önce ya da 17:45'ten sonraysa dur (bu saatlerde kontrol yapılmaz).
- `istek log-run` (tur_adi: saatlik).

## 1. Ön kontrol
`python3 -m asistan istek precheck`. Sonuçta `onemli`, `nedenler` ve `opus_kalan` alanları bulunur.

## 2. Hızlı haber taraması (Agent aracı, `model: "haiku"`)
Talimat: "Son 70 dakikada şu varlıkları etkileyebilecek **önemli** bir haber var mı: <precheck nedenlerinde ve aktif planda geçen varlıklar + BTC, ETH, altın, dolar/TL>? Web araması yap. Sadece piyasayı gerçekten oynatabilecek haberleri yaz. Her biri için başlık, kaynak URL ve yayın saati ver. Yoksa sadece 'önemli haber yok' yaz. En fazla 5 madde."

## 3. Karar
- `onemli` false ve önemli haber yoksa: hiçbir şey yapma, 4. adıma geç.
- Değilse ve `opus_kalan` > 0 ise:
  - `istek log-run` (tur_adi: opus_extra, not: neden).
  - `istek snapshot --json '{"varliklar":[...ilgili varlıklar...]}'` ile güncel veriyi al.
  - Karar ver:
    - **Planı güncelle:** Yeni kural id'leriyle (ör. `s2-k1`) `ajan-notlari/plan-<BUGÜN>-HHMM.json` dosyasına yaz ve `istek plan --dosya ...` ile yükle. Önceki plandaki tetiklenmemiş kurallar, yeni plana yazılmazsa geçersiz olur.
    - **Hemen işlem:** `istek buy` / `istek sell`, gerekçede haber, kaynak ve gösterge olsun.
  - `raporlar/<BUGÜN>-sabah.md` dosyasının sonuna `## HH:MM güncellemesi` başlığıyla ne değiştiğini ve nedenini ekle.
- Değilse (ek analiz hakkı bitti): `istek log-run` (tur_adi: limit, not: "ek analiz hakkı bitti: <neden>"), işlem yapma.

## 4. Kaydet ve site
`ortak.md`'deki "Kaydetme" adımını uygula (değişen dosya varsa), sonra `ajanlar/site-guncelle.md` adımlarını uygula.
