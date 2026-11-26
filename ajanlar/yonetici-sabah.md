# Sabah analizi ve günün planı (Yönetici)

Önce `ajanlar/ortak.md` dosyasını oku. Proje klasöründe çalış. `<BUGÜN>` = bugünün tarihi (YYYY-MM-DD, İstanbul saati).

## 0. Zamanlama kontrolü
- Bugün cumartesi ya da pazarsa hiçbir şey yapma ve dur.
- Saat 17:00'den sonraysa: `log-run kacirildi --note "sabah analizi 17:00'den sonra başladı, plan yazılmadı"`, ardından `ajanlar/site-guncelle.md` adımlarını uygula ve dur.
- Saat 10:30'dan sonraysa: `log-run kacirildi --note "sabah analizi geç başladı (HH:MM)"` çalıştır ve devam et. Plan özetinin başına "GEÇ BAŞLADI —" yaz.
- Ardından `log-run sabah` çalıştır.

## 1. Veri
- `mkdir -p veri/ajan`
- `.venv/bin/python -m asistan snapshot > veri/snapshot-<BUGÜN>-sabah.json`
- Dosyayı okuma, ajanlar okuyacak. Kendi genel görünümün için `.venv/bin/python -m asistan status` çalıştır.
- Snapshot bütün varlıklar için yaklaşık 100 istek yapar ve bunu günde sadece bir kez çalıştır. Gün içinde `--varliklar` ile sınırlı snapshot al.

## 2. Ajanlar (Agent aracı ile)
- **Paralel çalıştır:** Gündem ajanı (`model: "sonnet"`, talimat: "`ajanlar/gundem.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.") ve grafik ajanı (`model: "sonnet"`, talimat: "`ajanlar/grafik.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.").
- **Gündem bitince:** Tarihçi ajan (`model: "sonnet"`, talimat: "`ajanlar/tarihci.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.").
- Bir ajan başarısız olursa onun yerine "bu bölüm alınamadı" yaz ve diğerleriyle devam et.

## 3. Karar (bu oturum = Yönetici)
Üç ajan dosyasını (`veri/ajan/<BUGÜN>-*.md`) oku. Gerekiyorsa snapshot dosyasında **belirli** alanlara bak (`grep` ile, bütün dosyayı okuma).

Günün planını `veri/plan-<BUGÜN>.json` dosyasına yaz. Biçim `ajanlar/plan-ornegi.json` dosyasındaki gibidir. Kurallar:
- En fazla 5 kural. **Hiç kural yazmamak (bütün gün nakitte kalmak) geçerli bir karardır.**
- `alti` ve `ustu` seviyeleri snapshot'taki **gerçek** fiyata göre belirlenir. Gerekçede o fiyatı alan adıyla an (örneğin "snapshot BTC fiyat=3.081.859, %1 altı").
- Her alım kuralının gerekçesi üç şeye dayanır: (a) bir gündem maddesi ve kaynağı, (b) varsa tarihçinin bulduğu geçmiş örnek, (c) grafik göstergesi. Eksik olan varsa açıkça yaz.
- Maliyetleri hesaba kat (ortak.md'deki tablo). Gram altın ve dolar/TL'de gün içi işlem ancak güçlü bir gerekçeyle yapılır.
- BIST verisi gecikmeli olabilir. BIST'te 17:30'dan sonra alım yapılamaz.
- Zarar-kes en fazla %3, tek kural tutarı en fazla 4.000 TL.
- Ardından `.venv/bin/python -m asistan plan-load veri/plan-<BUGÜN>.json` çalıştır. Hata dönerse düzeltip tekrar dene (en fazla 2 kez). Hâlâ hata varsa planı boş kurallarla yükle ve nedenini özete yaz.

## 4. Sabah raporu (kullanıcı için)
`raporlar/<BUGÜN>-sabah.md` dosyasını sade Türkçe yaz:

```
# Sabah analizi — <gün adı, tarih>

<2-3 cümlelik genel görüş.>

## Gündem
## Geçmişte benzer durumlar
## Grafikler ne diyor
## Bugünün planı
(Her kural: ne, hangi koşulda, neden. Kural yoksa neden nakitte kalındığı.)
## Riskler ve planı bozabilecek gelişmeler
---
Bu sanal bir denemedir, yatırım tavsiyesi değildir.
```

## 5. Site
`ajanlar/site-guncelle.md` adımlarını uygula.
