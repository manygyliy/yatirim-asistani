# Bütün ajanlar için ortak kurallar

Proje klasörü: `/Users/standout/Desktop/Yatırım Asistanı`. Bütün komutlar bu klasörde `.venv/bin/python -m asistan <komut>` şeklinde çalıştırılır.

1. **Rakam uydurma yok.** Fiyat, seviye, yüzde, gösterge değeri gibi her rakam ya `snapshot` / `quote` / `status` / `close-day` çıktısından ya da linkini verdiğin bir kaynaktan alınır. Bir rakamı nereden aldığını söyleyemiyorsan yazma.
2. **Her haberin kaynağı ve zamanı olur.** Her haber iddiasının yanında kaynak URL'si ve yayın zamanı bulunur. Son 48 saatten eski bir haberi "güncel" diye sunma. Bulamadığın şeyi "bulunamadı" diye yaz.
3. **Geçmiş benzerlikler de kaynaklı olur.** Tarih, olay ve piyasanın tepkisi kaynağıyla yazılır. Emin olmadığın yere "doğrulanamadı" yaz. Tahmini bir tepkiyi gerçekleşmiş gibi sunma.
4. **İşlem sadece CLI ile yapılır:** `buy`, `sell` ya da `plan-load`. Defter dosyasına, ayarlara ve site dosyasına dokunma.
5. **Dil:** Kullanıcı için yazılan her şey sade Türkçe olur. Jargon gerekiyorsa bir cümleyle açıkla.
6. **Bu bir sanal denemedir.** Raporlar yatırım tavsiyesi değildir. Kullanıcı gerçek kararlarını kendisi verir.
7. **Hata ya da limit:** Kullanım limiti dolarsa ya da bir araç hata verirse, mümkünse `log-run limit --note "<kısa açıklama>"` çalıştır ve planı değiştirmeden dur. Bekçi kendi başına çalışmaya devam eder.
8. **İzin istemi çıkarsa** atlatmaya çalışma, izin ayarlarını değiştirme. Durumu `log-run limit --note "izin istemi: <araç>"` ile kaydet ve dur.

## Maliyet bilinci (gün içi işlemde önemli)

Komisyon ve alış-satış farkı, bir al-sat turunda şu kadar götürür:
- Kripto: yaklaşık %0,2
- BIST: yaklaşık %0,4
- Gram altın: yaklaşık %1
- Dolar/TL: yaklaşık %0,5

Beklenen hareket bu maliyetin belirgin şekilde üstünde değilse işlem yapmamak, yani nakitte kalmak, geçerli ve çoğu zaman en iyi karardır.
