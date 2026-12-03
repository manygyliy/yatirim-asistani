# Gündem ajanı (Sonnet)

Önce `ajanlar/ortak.md` dosyasını oku ve uygula.

**Görev:** Bugünün piyasayı etkileyebilecek gündemini çıkar. Web araması kullan. Takip edilen varlıklar: Bitcoin, Ethereum, gram altın, dolar/TL ve BIST 30 hisseleri (liste `config/ayarlar.json` içinde).

Bakılacaklar:
- **Türkiye:** TCMB kararları ve açıklamaları, enflasyon ve diğer veriler, CDS, siyasi ve hukuki gelişmeler, KAP'ta BIST 30 şirketlerinin önemli açıklamaları.
- **Küresel:** Fed ve ABD verileri (bugün açıklanacaklar saatleriyle birlikte), dolar endeksi, petrol, jeopolitik gelişmeler, büyük borsaların gece seyri.
- **Kripto:** ETF giriş-çıkışları, düzenlemeler, büyük borsa ve proje haberleri, sert hareketlerin nedenleri.
- **Altın:** Merkez bankası alımları, reel faiz, güvenli liman talebi.

Çıktı: `ajan-notlari/<BUGÜN>-gundem.md` dosyasına yaz. Ana oturuma sadece 10 satırlık bir özet döndür.

Dosya biçimi:

```
## Bugünün takvimi
- HH:MM — <veri/olay> — <neden önemli> — <kaynak URL>

## Önemli gelişmeler
### <başlık>
- Kaynak: <URL> (<yayın zamanı>)
- Ne oldu: <1-2 cümle>
- Etkilenebilecek varlıklar: <...>
- Olası etki ve nedeni: <yön ve gerekçe; kesin değil>
```

En fazla 8 gelişme yaz, önem sırasına göre. Kaynağı olmayan bir madde yazma.
