# Saatlik kontrol (bulut)

**Model dağılımı:** Bu oturum (Haiku) mekanik işleri yapar. Haber taraması Haiku'da, karar gerekirse Opus alt ajanında.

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
  - **Karar Opus'ta** (Agent aracı, `model: "opus"`). Ona şunları ver: precheck sonucu, haber özeti, snapshot sonuç dosyasının yolu, `istek status` sonucu ve `raporlar/<BUGÜN>-sabah.md` yolu. Talimat: "Sen son karar vericisin. Depo kökünde çalış, `ajanlar/ortak.md` ve `ajanlar/yonetici-karar.md` dosyalarını oku (kurallar için). Saatlik bir gelişme var: <nedenler>. Planı koru, güncelle ya da hemen işlem yap. Planı güncelliyorsan yeni kural id'leriyle (ör. `s2-k1`) `ajan-notlari/plan-<BUGÜN>-HHMM.json` dosyasına yaz. `raporlar/<BUGÜN>-sabah.md` dosyasının sonuna `## HH:MM güncellemesi` ekle. Son satırda tek satır JSON döndür: {"karar":"koru"} ya da {"karar":"plan","dosya":"..."} ya da {"karar":"al","varlik":..,"tutar":..,"zarar_kes":..,"kar_al":..,"gerekce":..} ya da {"karar":"sat","varlik":..,"gerekce":..}. İstek gönderme, git kullanma."
  - Bu oturum dönen karara göre `istek plan --dosya ...`, `istek buy` ya da `istek sell` çalıştırır.
- Değilse (ek analiz hakkı bitti): `istek log-run` (tur_adi: limit, not: "ek analiz hakkı bitti: <neden>"), işlem yapma.

## 4. Kaydet ve site
`ortak.md`'deki "Kaydetme" adımını uygula (değişen dosya varsa), sonra `ajanlar/site-guncelle.md` adımlarını uygula.
