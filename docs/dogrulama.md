# Veri Kaynağı Doğrulaması

Son güncelleme: 27 Kasım 2026, 00:35 (İstanbul). Ölçümler piyasa kapalıyken yapıldı.

## Kaynaklar

| Varlık | Kaynak | Sonuç | Not |
|---|---|---|---|
| BTC, ETH, USDT (TL) | `data-api.binance.vision/api/v3/ticker/price` | Çalışıyor | Gerçek zamanlı. Hesap ya da anahtar gerekmiyor. |
| Dakikalık mum (kripto) | `data-api.binance.vision/api/v3/klines` | Çalışıyor | Akşam denetimi bunu kullanacak. |
| Dolar/TL | Yahoo `USDTRY=X` | Çalışıyor | `regularMarketTime` güncel. |
| Ons altın | Yahoo `GC=F` (vadeli) | Çalışıyor | Bu bir vadeli işlem fiyatı, spot ile arasında küçük bir fark olabilir. Gram altın bundan hesaplanıyor ve sitede "hesaplanan" diye belirtiliyor. |
| BIST 30 (30 hisse) | Yahoo `<KOD>.IS` | Hepsi çalışıyor | Son zaman damgası 26.11 18:08–18:09, yani kapanış seansı fiyatı. |
| BIST 100 | Yahoo `XU100.IS` | Çalışıyor | Sadece gösterge olarak kullanılıyor, işlem yapılmıyor. |

**BIST gecikmesi:** Ölçülemedi, çünkü piyasa kapalı. Görev 11'deki kuru çalışmada borsa açıkken ölçülecek. Sistem gecikmeyi zaten hesaba katıyor: emir, kendi saatine ait ilk fiyattan gerçekleşir.

## BIST 30 bileşenleri (Ekim–Aralık 2026)

AEFES, AKBNK, ASELS, ASTOR, BIMAS, EKGYO, ENKAI, EREGL, FROTO, GARAN, GUBRF, ISCTR, KCHOL, KRDMD, MGROS, PETKM, PGSUS, SAHOL, SASA, SISE, TAVHL, TCELL, THYAO, TOASO, TRALT, TTKOM, TUPRS, VAKBN, YKBNK, TRMET

Kaynaklar:
- [yatirimci.ai BIST 30 listesi](https://yatirimci.ai/endeksler/xu030) (Eylül 2026 listesi)
- [hocaileborsa: 1 Ekim 2026 değişikliği](https://www.hocaileborsa.com/haber/bist-30-bist-50-bist-100-endeksleri-degisiyor-yeni-hisseler-aciklandi) (DSTKF çıktı, TRMET girdi)

Resmî Borsa İstanbul listesine erişilemedi. **Liste 1 Ocak 2027'de yeniden güncellenmeli** (endeks her çeyrek değişir).

## BIST tatilleri

**2026'nın kalanı:** 27 Kasım'dan sonra tatil yok.

**2027 (sabit tarihli resmî tatiller):**
- 1 Ocak (Cuma): kapalı
- 23 Nisan (Cuma): kapalı
- 1 Mayıs: cumartesiye denk geliyor
- 19 Mayıs (Çarşamba): kapalı
- 15 Temmuz (Perşembe): kapalı
- 28 Ekim (Perşembe): yarım gün, 13:00'e kadar
- 29 Ekim (Cuma): kapalı

**2027 dini bayramları:** Borsa İstanbul henüz duyurmadı (Ramazan ve Kurban Bayramı). Duyurulunca `config/ayarlar.json` dosyasına eklenmeli.

Kaynaklar:
- [Borsa İstanbul resmî tatil günleri](https://www.borsaistanbul.com/resmi-tatil-gunleri)
- [Borsa İstanbul 2026 tatil duyurusu](https://borsaistanbul.com/duyuru/15282/2026-yili-resmi-tatil-gunleri-nedeniyle-borsa-piyasa-ve-pazarlarinda-uygulanacak-islem-tescil-ve-takas-esaslari-hk)
