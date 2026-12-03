# Sabah analizi ve günün planı (Yönetici, bulut)

Önce `ajanlar/ortak.md` dosyasını oku ve uygula. `<BUGÜN>` = İstanbul tarihi.

## 0. Zamanlama (İstanbul saati)
- Cumartesi ya da pazarsa hiçbir şey yapma, dur.
- Saat 17:00'den sonraysa: `istek log-run` (tur_adi: kacirildi, not: "sabah analizi 17:00'den sonra başladı, plan yazılmadı"), ardından `ajanlar/site-guncelle.md` adımlarını uygula ve dur.
- Saat 10:30'dan sonraysa: `istek log-run` (tur_adi: kacirildi, not: "sabah analizi geç başladı (HH:MM)") ve devam et. Plan özetinin başına "GEÇ BAŞLADI —" yaz.
- `istek log-run` (tur_adi: sabah).

## 1. Veri
- `python3 -m asistan istek snapshot --bekle 900` çalıştır. Sonuç dosyasındaki (`sonuclar/<id>.json`) `sonuc` alanını `ajan-notlari/snapshot-<BUGÜN>-sabah.json` dosyasına kaydet: `python3 -c "import json,sys; d=json.load(open(sys.argv[1])); json.dump(d['sonuc'], open(sys.argv[2],'w'), ensure_ascii=False, indent=1)" sonuclar/<id>.json ajan-notlari/snapshot-<BUGÜN>-sabah.json`
- Bütün dosyayı okuma. Genel görünüm için `istek status` yeterli.

## 2. Ajanlar (Agent aracı)
- **Paralel çalıştır:** Gündem ajanı (`model: "sonnet"`, talimat: "Depo kökünde çalış. `ajanlar/gundem.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.") ve grafik ajanı (`model: "sonnet"`, talimat: "Depo kökünde çalış. `ajanlar/grafik.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.").
- **Gündem bitince:** Tarihçi ajan (`model: "sonnet"`, talimat: "Depo kökünde çalış. `ajanlar/tarihci.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.").
- Bir ajan başarısız olursa "bu bölüm alınamadı" yaz ve diğerleriyle devam et.

## 3. Karar (bu oturum = Yönetici)
`ajan-notlari/<BUGÜN>-*.md` dosyalarını oku. Gerekirse snapshot dosyasında belirli alanlara bak (`grep` ya da `python3 -c` ile).

Günün planını `ajan-notlari/plan-<BUGÜN>.json` dosyasına yaz (biçim: `ajanlar/plan-ornegi.json`):
- En fazla 5 kural. **Hiç kural yazmamak geçerli bir karardır.**
- `alti`/`ustu` seviyeleri snapshot'taki **gerçek** fiyata göre belirlenir. Gerekçede o fiyatı alan adıyla an.
- Her alım kuralının gerekçesi: (a) gündem maddesi ve kaynağı, (b) varsa tarihçinin geçmiş örneği, (c) grafik göstergesi. Eksik olanı açıkça yaz.
- Maliyetleri hesaba kat. BIST verisi gecikmeli olabilir, BIST'te 17:30'dan sonra alım yapılamaz.
- Zarar-kes en fazla %3, tek kural en fazla 4.000 TL.
- Bekçi 10 dakikada bir çalışır (zaman zaman daha geç). Tetik seviyelerini buna göre makul tut.
- `python3 -m asistan istek plan --dosya ajan-notlari/plan-<BUGÜN>.json` çalıştır. `kod` 1 dönerse `sonuc.hatalar` listesine göre düzelt ve tekrar dene (en fazla 2 kez). Hâlâ hata varsa boş kurallı plan yükle ve nedenini özete yaz.

### AKTİF DENEME GÜNÜ (yalnızca <BUGÜN> = 2026-12-04 ise geçerli)
Kullanıcı bugün sistemin gerçekten işlem yaptığını görmek istiyor. Bu yüzden bugün "hiç kural yazmamak" seçeneği **yok**:
- En az 1, en fazla 3 alım kuralı yaz. En az biri `tetik: "hemen"` olsun ve şu anda işlem gören bir varlıkta olsun (`islem_goruyor: true`; sabah 10:00'dan önce yükleniyorsa 10:00'da Bekçi uygular).
- Her kural en fazla 2.000 TL. Zarar-kes en fazla %3, mümkünse bir kâr-al seviyesi de ver.
- Seçimi gerekçeye göre yap: maliyeti en düşük (kripto, BIST) ve gündem/grafik/tarih dayanağı en güçlü olanlar. Gerekçede bunun "aktif deneme günü" olduğunu ve neden bu varlığın seçildiğini açıkça yaz.
- Gerçek veri kuralları aynen geçerlidir: seviyeler snapshot'taki gerçek fiyatlardan, gerekçeler kaynaklı.
- Saatlik kontroller de bugün, gerekçesi varsa pozisyonu erken kapatabilir ya da yeni bir kural ekleyebilir.

## 4. Sabah raporu
`raporlar/<BUGÜN>-sabah.md` dosyasını sade Türkçe yaz:
```
# Sabah analizi — <gün adı, tarih>
<2-3 cümle genel görüş.>
## Gündem
## Geçmişte benzer durumlar
## Grafikler ne diyor
## Bugünün planı
## Riskler ve planı bozabilecek gelişmeler
---
Bu sanal bir denemedir, yatırım tavsiyesi değildir.
```

## 5. Kaydet ve site
`ortak.md`'deki "Kaydetme" adımını uygula, sonra `ajanlar/site-guncelle.md` adımlarını uygula.
