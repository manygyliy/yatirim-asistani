# Sabah analizi ve günün planı (bulut)

**Model dağılımı:** Bu oturum (Haiku) sadece mekanik işleri yapar: istekler, dosyalar, ajanları başlatma, kayıt ve site. Araştırma alt modellerde (Sonnet/Haiku), **son karar Opus alt ajanındadır**. Bu oturum plan ya da rapor içeriğini kendisi yazmaz.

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
- **Paralel çalıştır:** Gündem ajanı (`model: "sonnet"`, talimat: "Depo kökünde çalış. `ajanlar/gundem.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.") ve grafik ajanı (`model: "haiku"`, talimat: "Depo kökünde çalış. `ajanlar/grafik.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.").
- **Gündem bitince:** Tarihçi ajan (`model: "sonnet"`, talimat: "Depo kökünde çalış. `ajanlar/tarihci.md` dosyasını oku ve uygula. BUGÜN=<BUGÜN>.").
- Bir ajan başarısız olursa "bu bölüm alınamadı" yaz ve diğerleriyle devam et.

## 3. Karar: Yönetici (Agent aracı, `model: "opus"`)
Yönetici alt ajanına şu talimatı ver (BUGÜN'ü doldur):

"Sen Yatırım Asistanı'nın yöneticisisin, son kararı sen verirsin. Depo kökünde çalış. Önce `ajanlar/ortak.md` ve `ajanlar/yonetici-karar.md` dosyalarını oku. BUGÜN=<BUGÜN>. Girdiler: `ajan-notlari/<BUGÜN>-gundem.md`, `ajan-notlari/<BUGÜN>-grafik.md`, `ajan-notlari/<BUGÜN>-tarihci.md`. Rakam gerekirse sadece `ajan-notlari/snapshot-<BUGÜN>-sabah.json` dosyasında `grep` ile belirli alanlara bak. Çıktıların: (1) `ajan-notlari/plan-<BUGÜN>.json`, (2) `raporlar/<BUGÜN>-sabah.md`. İstek gönderme, git kullanma. Bitince 3 satır özet döndür."

Sonra bu oturum planı yükler: `python3 -m asistan istek plan --dosya ajan-notlari/plan-<BUGÜN>.json`. `kod` 1 dönerse `sonuc.hatalar` listesini Yönetici alt ajanına geri ver ("Şu hatalara göre planı düzelt: ..."), düzeltilmiş planı tekrar yükle (en fazla 2 kez). Hâlâ hata varsa boş kurallı bir plan yükle ve nedeni raporun sonuna ekle.

## 5. Kaydet ve site
`ortak.md`'deki "Kaydetme" adımını uygula, sonra `ajanlar/site-guncelle.md` adımlarını uygula.
