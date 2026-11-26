# Saatlik kontrol

Önce `ajanlar/ortak.md` dosyasını oku. Proje klasöründe çalış. Bu tur kısa ve ucuz olmalı.

## 0. Zamanlama
- Hafta sonuysa hiçbir şey yapma ve dur.
- Planlanan saat başından 30 dakikadan fazla geç başladıysan: `log-run kacirildi --note "saatlik kontrol geç başladı (HH:MM)"`, ardından `ajanlar/site-guncelle.md` adımlarını uygula ve dur.
- Ardından `log-run saatlik` çalıştır.

## 1. Program ön kontrolü
`.venv/bin/python -m asistan hourly-precheck` çalıştır. Çıktıda `onemli`, `nedenler` ve `opus_kalan` alanları bulunur.

## 2. Hızlı haber taraması (Agent aracı, `model: "haiku"`)
Talimat: "`ajanlar/ortak.md` dosyasını oku. Son 70 dakikada şu varlıkları etkileyebilecek **önemli** bir haber var mı? Varlıklar: <precheck'te ve aktif planda geçen varlıklar + BTC, ETH, altın, dolar/TL>. Web araması yap. Sadece gerçekten piyasayı oynatabilecek haberleri yaz, her biri için başlık, kaynak URL ve yayın saati. Yoksa sadece 'önemli haber yok' yaz. En fazla 5 madde."

## 3. Karar
- `onemli` false ise ve önemli haber yoksa: hiçbir şey yapma, 4. adıma geç.
- Değilse ve `opus_kalan` > 0 ise:
  - `log-run opus_extra --note "<neden>"` çalıştır.
  - `.venv/bin/python -m asistan snapshot --varliklar <ilgili varlıklar>` ile güncel veriyi al.
  - Planı korumaya, güncellemeye ya da hemen işlem yapmaya karar ver:
    - **Planı güncelle:** Yeni planı yeni kural id'leriyle (örneğin `s2-k1`) `veri/plan-<BUGÜN>-HHMM.json` dosyasına yaz ve `plan-load` ile yükle. Önceki plandaki tetiklenmemiş kurallar, yeni plana yazılmazsa geçersiz olur.
    - **Hemen işlem:** `buy <VARLIK> <TL> --reason "<haber + kaynak + gösterge>" [--stop 3] [--take X]` ya da `sell <VARLIK> --reason "..."`.
  - `raporlar/<BUGÜN>-sabah.md` dosyasının sonuna `## HH:MM güncellemesi` başlığıyla ne değiştiğini ve nedenini ekle.
- Değilse (Opus hakkı bitti): `log-run limit --note "ek analiz hakkı bitti: <neden>"` çalıştır, işlem yapma.

## 4. Site
`ajanlar/site-guncelle.md` adımlarını uygula.
