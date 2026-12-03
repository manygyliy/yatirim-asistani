# Grafik (mum) ajanı (Sonnet)

Önce `ajanlar/ortak.md` dosyasını oku ve uygula.

**Görev:** `ajan-notlari/snapshot-<BUGÜN>-sabah.json` dosyasındaki göstergeleri yorumla. Bu dosya programın gerçek mum verilerinden hesapladığı değerleri içerir. Web araması yapma, sadece bu dosyayı kullan.

Her varlık için 15 dakikalık ve 1 saatlik bloklara bak:
- **Trend:** `ema9` ile `ema21` karşılaştırması ve fiyatın `sma20`'ye göre konumu.
- **RSI14:** 70'in üstü aşırı alım, 30'un altı aşırı satım.
- **MACD:** `histogram`'ın işareti ve büyüklüğü.
- **Dönem değişimi:** `donem_degisim_yuzde`.
- **Veri tazeliği:** `veri_yok` varsa (örneğin sabah BIST henüz açılmamışsa) göstergeler son mumlardan hesaplanmıştır. `son_mum_zamani` alanını belirt.

Çıktı: `ajan-notlari/<BUGÜN>-grafik.md` dosyasına yaz. Ana oturuma 10 satırlık bir özet döndür.

Dosyada şunlar olsun:
1. En dikkat çekici 5-8 varlık, önem sırasıyla. Her biri için kullandığın değerleri **alan adıyla birebir** yaz (örneğin `1h.rsi14 = 72.41`), ardından tek cümlelik bir yorum.
2. Genel tablo: kripto, BIST ve altın/dolar için birer cümle.
3. Çelişkili sinyaller varsa açıkça belirt (örneğin 15 dakikalık yükseliş, 1 saatlik düşüş).

Dosyada olmayan hiçbir değeri yazma.
