# Bütün ajanlar için ortak kurallar (bulut)

Bulutta çalışıyorsun. Depo zaten klonlanmış durumda, deponun kök klasöründe çalış. Önce `git pull -q --rebase origin main` çalıştır.

## SON TARİH (önce bunu kontrol et)
Kullanıcının isteği: sistem **4 Aralık 2026 cuma 23:30'dan (İstanbul) sonra çalışmaz.** `TZ=Europe/Istanbul date '+%Y-%m-%d %H:%M'` çıktısı `2026-12-04 23:30` ya da sonrasıysa hiçbir komut çalıştırmadan, hiçbir alt ajan başlatmadan hemen dur ve sadece "Son tarih geçti, sistem durduruldu." yaz.

## Saat
Bulut sunucusu UTC saatinde çalışır. **Her zaman İstanbul saatini kullan:** `TZ=Europe/Istanbul date '+%Y-%m-%d %H:%M %A'`. Talimatlardaki bütün saatler İstanbul saatidir. `<BUGÜN>` = `TZ=Europe/Istanbul date +%Y-%m-%d`.

## Komutlar: hepsi istek üzerinden
Bu sunucudan fiyat kaynaklarına erişilemez ve deftere doğrudan yazılmaz. Her şeyi GitHub'daki Bekçiye istek göndererek yaparsın. Komut isteği gönderir, sonucu bekler (genelde 10–60 saniye, en fazla 10 dakika) ve JSON olarak yazdırır. `kod` 0 ise başarılı demektir.

| Ne | Komut |
|---|---|
| Durum | `python3 -m asistan istek status` |
| Tur kaydı | `python3 -m asistan istek log-run --json '{"tur_adi":"sabah","not":"..."}'` (tur_adi: sabah, saatlik, opus_extra, aksam, haftalik, kacirildi, limit) |
| Veri özeti | `python3 -m asistan istek snapshot` ya da `--json '{"varliklar":["BTC","ETH"]}'` |
| Saatlik ön kontrol | `python3 -m asistan istek precheck` |
| Plan yükle | `python3 -m asistan istek plan --dosya ajan-notlari/plan-<BUGÜN>.json` |
| Alım | `python3 -m asistan istek buy --json '{"varlik":"BTC","tutar":"2000","gerekce":"...","zarar_kes":"3","kar_al":"2"}'` |
| Satış | `python3 -m asistan istek sell --json '{"varlik":"BTC","gerekce":"..."}'` |
| Gün kapanışı | `python3 -m asistan istek close-day` |
| Site verisi hazırla | `python3 -m asistan istek export` (cuma haftalık raporda: `--json '{"hafta":"hafta-YYYY-WW"}'`) |

Bir isteğin tam sonucu `sonuclar/<id>.json` dosyasında da durur. Büyük sonuçları (snapshot gibi) yazdırılan çıktıdan okumak yerine bu dosyadan oku.

## Değişmez kurallar
1. **Rakam uydurma yok.** Fiyat, seviye, yüzde, gösterge değeri gibi her rakam ya istek sonuçlarından ya da linkini verdiğin bir kaynaktan alınır. Bir rakamı nereden aldığını söyleyemiyorsan yazma.
2. **Her haberin kaynağı ve zamanı olur.** Her haber iddiasında kaynak URL'si ve yayın zamanı bulunur. Son 48 saatten eski bir haberi "güncel" diye sunma. Bulamadığın şeyi "bulunamadı" diye yaz.
3. **Geçmiş benzerlikler kaynaklı olur.** Emin olmadığın yere "doğrulanamadı" yaz.
4. **İşlem sadece istekle yapılır** (`buy`, `sell`, `plan`). `veri/`, `site/durum.json`, `sonuclar/`, `config/` ve `asistan/` klasörlerine dokunma.
5. **Dil:** Kullanıcı için yazılan her şey sade Türkçe olur.
6. **Bu bir sanal denemedir,** raporlar yatırım tavsiyesi değildir.
7. **Hata ya da limit:** Bir istek 10 dakikada sonuç vermezse ya da araç hata verirse `log-run` ile `limit` kaydı bırakmayı dene, planı değiştirmeden dur.

## Kaydetme
Yazdığın dosyalar (`raporlar/`, `hafiza/`, `ajan-notlari/`) depoya gönderilmezse kaybolur. İş bitince:
```
git add raporlar hafiza ajan-notlari
git commit -q -m "ajan: <tur> <BUGÜN>" || true
for i in 1 2 3 4 5; do git push -q origin HEAD:main && break; git pull -q --rebase origin main; sleep 3; done
```

## Maliyet bilinci
Bir al-sat turunun yaklaşık maliyeti: kripto %0,2, BIST %0,4, gram altın %1, dolar/TL %0,5. Beklenen hareket bunun belirgin şekilde üstünde değilse nakitte kalmak geçerli ve çoğu zaman en iyi karardır.
