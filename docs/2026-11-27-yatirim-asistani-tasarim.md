# Yatırım Asistanı — Tasarım Belgesi

Tarih: 27 Kasım 2026
Durum: Onay bekliyor

---

## 1. Ne yapıyoruz, neden?

Kod ve yatırım bilgisi olmayan bir kullanıcı için **kısa vadeli (gün içi) al-sat kararları üreten bir araştırma ve demo sistemi.**

Sistem sadece grafiklere (mumlara) bakmaz. Gündemi ve haberleri takip eder, bugünü geçmişteki benzer olaylarla karşılaştırır ve "geçmişte gündem böyleyken piyasa şöyle tepki vermişti" diye akıl yürüterek karar verir.

**Amaç, gerçek para yatırmadan önce bu yaklaşımın işe yarayıp yaramadığını görmek.** Bu yüzden sistem sanal 10.000 TL ile, gerçek ve güncel piyasa verileri kullanarak her gün işlem yapar. Kullanıcı birkaç hafta sonuçları izler, sistemi günceller ve ancak işe yaradığına kanaat getirirse kendi kararıyla gerçek parayla başlar. Gerçek işlemleri her zaman kullanıcı kendisi, elle yapar.

**Başarı ölçütü:** Birkaç haftanın sonunda sistemin, komisyonlar düşüldükten sonra, basit alternatiflerden daha iyi sonuç verip vermediğinin dürüstçe görülebilmesi. Basit alternatifler: hiç işlem yapmamak, sadece Bitcoin tutmak, sadece altın tutmak.

## 2. Hedefler, hedef olmayanlar, kesinlikle olmaması gerekenler

**Hedefler**
- Her gün gerçek verilerle sanal al-sat yapmak ve gün sonunda dürüst bir rapor sunmak.
- Her kararın gerekçesini (gündem, geçmiş örnekler, grafik) kayıt altına almak.
- Kullanıcının sonuçları tek bir siteden, telefondan da takip edebilmesi.
- Zamanla kendi "olay hafızasını" biriktirmek ("şu haber geldiğinde piyasa şöyle tepki verdi").

**Hedef olmayanlar**
- Gerçek bir borsa hesabına bağlanmak ya da gerçek işlem yapmak. Hiçbir API anahtarı, şifre ya da hesap bilgisi sisteme girmez.
- Kaldıraç, açığa satış ya da vadeli işlemler.
- Uzun vadeli yatırım planlaması.

**Kesinlikle olmaması gerekenler (bunlardan biri olursa sistem başarısız sayılır)**
- **Uydurma, tahmini ya da "yaklaşık" fiyat.** Her fiyat bir veri kaynağından program tarafından çekilir. Yapay zekâ hiçbir zaman bir fiyatı kendisi yazmaz.
- **Geriye dönük hikâye.** Kararın gerekçesi işlemden önce yazılır ve sonradan değiştirilemez.
- **Gerçekte olacağından daha iyi görünen sonuçlar.** Komisyon, alış-satış farkı ve veri gecikmesi hesaba katılır.
- **Sessizce yaşanan hatalar.** Veri alınamazsa, kullanım limiti dolarsa ya da bir görev çalışmazsa bu kayda ve rapora açıkça yazılır.

## 3. Kısıtlar

- **Claude Pro aboneliği.** Kullanım hakkı sınırlı. En pahalı model olan Opus az ve yerinde kullanılmalı.
- **Bilgisayar ve Claude uygulaması açık kalmalı.** Zamanlanmış görevler sadece uygulama açıkken çalışır. Mac 09:00–18:30 arası uyku moduna girmemeli.
- **Ücretsiz veri kaynakları.** Kripto için resmî ve gerçek zamanlı ücretsiz veri var. BIST, altın ve dolar/TL için ücretsiz kaynaklar gayriresmî ve BIST verisi büyük olasılıkla **15 dakika gecikmeli.**
- **Saat dilimi:** İstanbul (UTC+3). Çalışma günleri: hafta içi. BIST tatil günlerinde BIST hisseleriyle işlem yapılmaz.

## 4. Değerlendirilen yaklaşımlar

| Yaklaşım | Artısı | Eksisi |
|---|---|---|
| A) Sadece her sabah otomatik rapor | En basiti | Demo para yok, kayıt yok, işe yarayıp yaramadığı ölçülemez |
| **B) Rapor + site + demo portföy (seçilen)** | Her şey tek yerde, ölçülebilir, telefondan izlenebilir, kurulum ve hesap anahtarı gerektirmez | Bilgisayarın açık kalması gerekir |
| C) Bilgisayara kurulan ayrı bir uygulama ve ücretli yapay zekâ hesabı | En esnek seçenek | Kod bilmeyen biri için kurulumu ve bakımı fazla zahmetli, ayrıca ek maliyeti var |

Kullanıcı B'yi seçti. Ajanlı yapı kullanıcının önerisiydi ve benimsendi (bkz. bölüm 6).

## 5. Kullanıcının verdiği kararlar

- Sanal başlangıç parası: **10.000 TL.**
- Takip edilecek varlıklar: **Bitcoin, Ethereum, gram altın, dolar/TL ve BIST 30 hisseleri.**
- Kontrol sıklığı: **her saat** (10:00–17:00), ek olarak sabah 09:30 derin analiz ve akşam 18:00 kapanış.
- **Saat 18:00'de bütün pozisyonlar kapanır.** Hafta sonu çalışılmaz, gece pozisyon taşınmaz.
- Dosyalar: `Masaüstü/Yatırım Asistanı` klasöründe tutulur.
- Gerçek veri şartı pazarlık konusu değil.

## 6. Nasıl çalışacak?

### 6.1 Temel ilke: sayılar programda, yorum yapay zekâda

Sistem iki katmandan oluşur:

1. **Program katmanı (yapay zekâ yok):** Fiyatları çeker, teknik göstergeleri hesaplar, sanal işlemleri yapar, komisyonu düşer, kâr/zararı hesaplar ve her şeyi deftere yazar. Bu katman doğrudan veri kaynaklarına bağlanır.
2. **Yapay zekâ katmanı (ajanlar):** Program katmanının çıktısını okur, haberleri araştırır, akıl yürütür ve karar verir. Kararını sadece bir komutla bildirebilir, örneğin "BTC'den 3.000 TL al". **Fiyatı program o anda kendisi çeker.** Yapay zekânın bir fiyat yazma imkânı yoktur.

### 6.2 Ekip

| Rol | Model | Ne zaman çalışır | Görevi |
|---|---|---|---|
| Veri toplayıcı | Program | Her 5 dakikada | Fiyat kaydı, gösterge hesabı |
| Bekçi | Program | Her 5 dakikada | Zarar-kes kurallarını uygular, 18:00'de her şeyi kapatır |
| Gündem ajanı | Sonnet | Sabah, gerektiğinde | Haberleri tarar ve kaynak linkleriyle özetler |
| Grafik ajanı | Sonnet | Sabah, gerektiğinde | Programın hesapladığı göstergeleri yorumlar |
| Tarihçi ajan | Sonnet | Sabah | "Geçmişte buna benzer ne oldu?" sorusunu araştırır, olay hafızasını kullanır |
| Hızlı kontrol | Haiku | Her saat | Son bir saatte kayda değer bir şey (fiyat hareketi, haber) var mı diye bakar |
| Yönetici | Opus | Sabah + günde en fazla 2 kez | Bütün ajanları okur, karar verir ve gerekçesini yazar |
| Raporcu | Sonnet | 18:00 | Günün raporunu yazar, olay hafızasını günceller |
| Denetçi | Program | 18:00 | Her işlemin fiyatını geçmiş dakika verisiyle yeniden doğrular |
| Haftalık değerlendirme | Opus | Cuma 18:30 | Haftayı değerlendirir ve kural değişikliği önerir (değişiklikleri kullanıcı onaylar) |

### 6.3 Bir günün akışı

- **09:30 — Sabah analizi.** Gündem, grafik ve tarihçi ajanları paralel çalışır. Yönetici (Opus) raporları okur ve günün planını yazar: hangi varlıklara bakılacak, hangi koşulda alınıp satılacak. İlk işlemler gerekirse 10:00 kontrolünde yapılır (BIST 10:00'da açılır).
- **Günün planı makinenin okuyabileceği kurallardan oluşur** *(uygulayıcı kararı)*. Yönetici planı serbest metin olarak değil, kural listesi olarak yazar: varlık, tetik koşulu (örneğin "BTC/TL ≤ 4.000.000"), tutar, zarar-kes ve kâr-al seviyeleri. Her kuralın yanında gerekçesi de bulunur. Program planı yazılırken kontrol eder: risk kurallarına aykırı ya da eksik bir kural reddedilir.
- **Gün boyu, her 5 dakikada — Bekçi.** Planın tetik koşullarını, zarar-kes ve kâr-al seviyelerini kontrol eder, koşul gerçekleşince işlemi kendisi yapar. Yapay zekâ kullanmaz, kullanım hakkı harcamaz. Böylece planlanmış işlemler saat başını beklemeden, dakikalar içinde yapılır.
- **10:00–17:00, her saat başı — Kontrol.** Hızlı kontrol (Haiku) son bir saatin fiyat hareketlerine ve haberlerine bakar. Plan dışı önemli bir gelişme varsa (beklenmedik bir haber ya da sert bir hareket) Yöneticiyi (Opus) çağırır, günde en fazla 2 kez. Yönetici planı değiştirebilir ya da yeni kural ekleyebilir. Hiçbir şey değişmediyse tur kısa ve ucuz biter. Hızlı kontrol kendi başına işlem yapmaz.
- **18:00 — Kapanış.** Bekçi açık pozisyonların hepsini satar. Denetçi işlemleri doğrular, Raporcu günün raporunu yazar, siteye güncel veri gönderilir ve kullanıcıya bildirim gelir.

### 6.4 Risk kuralları (varsayılan, kullanıcı değiştirebilir)

- Tek bir varlığa paranın en fazla %40'ı yatırılır.
- Bir pozisyon %3 zarara düşerse otomatik satılır.
- Gün içinde toplam zarar %5'i bulursa o gün başka işlem yapılmaz.
- Kaldıraç ve açığa satış yoktur.

Bu kurallar program katmanında uygulanır. Yapay zekâ bunları atlatamaz.

### 6.5 Gerçek veri güvenceleri

- **Her işlem kaydında şunlar bulunur:** varlık, miktar, fiyat, **veri kaynağı, fiyatın kaynaktaki zamanı, işlemin yapıldığı zaman,** komisyon ve gerekçe.
- **Gecikmeli veride işlemin fiyatı sonradan belirlenir** *(uygulayıcı kararı)*. BIST fiyatı 15 dakika gecikmeliyse, örneğin saat 11:00'de verilen bir emir "bekliyor" olarak kaydedilir. İşlem, gecikmeli veride 11:00 ya da sonrasına ait ilk fiyat göründüğünde o fiyattan gerçekleşir. Böylece ne eski fiyattan haksız bir avantaj sağlanır ne de geleceği bilmek gibi bir hile olur. Sitede bu işlemler "gecikmeli" etiketiyle gösterilir.
- **BIST pozisyonları 17:50'de kapanır** *(uygulayıcı kararı)*. 18:00'de BIST'te kapanış seansı başladığı için sürekli işlem fiyatıyla satmak için en son saat 17:50 kullanılır. Kripto, altın ve dolar/TL 18:00'de kapanır.
- **Bayat veri, veri yok sayılır** *(uygulayıcı kararı)*. Kripto fiyatı 2 dakikadan, diğer varlıkların fiyatı 20 dakikadan eskiyse işlem yapılmaz.
- **Veri alınamazsa işlem yapılmaz** ve bu durum kayda geçer.
- **Akşam denetimi:** Her işlem fiyatı, kaynağın geçmiş dakika (mum) verisiyle karşılaştırılır. Uyuşmazlık varsa raporda kırmızıyla görünür.
- **Defter değiştirilemez.** Kayıtlar sadece eklenebilir, silinemez ya da düzeltilemez. Bir düzeltme gerekirse yeni bir kayıt olarak eklenir.
- **Maliyetler gerçekçi tutulur.** Kripto için %0,1 komisyon. BIST için yaklaşık %0,2 komisyon (varsayım, gerçek aracı kurum oranıyla güncellenebilir). Gram altın ve dolar/TL için alış-satış farkı (varsayım, kaynaktan alınabiliyorsa gerçek fark kullanılır). Varsayılan değerler sitede açıkça "varsayım" olarak işaretlenir.

### 6.6 Veri kaynakları (aşama 0'da doğrulanacak)

| Varlık | Birincil kaynak | Yedek | Not |
|---|---|---|---|
| BTC, ETH (TL) | Binance herkese açık veri servisi (BTCTRY, ETHTRY) | — | Gerçek zamanlı, ücretsiz, hesap gerekmez |
| Dolar/TL | Yahoo Finance (TRY=X) | Binance USDTTRY | |
| Gram altın | Ons altın × dolar/TL ÷ 31,1035 (Yahoo) | Türk altın siteleri | Hesaplanan bir değer, sitede böyle belirtilir |
| BIST 30 hisseleri | Yahoo Finance (.IS) | İş Yatırım tabanlı servisler | Büyük olasılıkla 15 dk gecikmeli |
| Haberler | İnternet araması (ajanlar) | — | Her haber için kaynak linki zorunlu |

Bir kaynak güvenilir değilse o varlık takip listesinden çıkarılır, tahmini veriyle doldurulmaz.

### 6.7 Site

claude.ai üzerinde, telefondan da açılabilen özel bir sayfa. Bölümleri:

- **Bugün:** Sanal para, açık pozisyonlar, bugünkü işlemler ve günün planı.
- **İşlem defteri:** Her işlem fiyatı, kaynağı, saati, denetim sonucu ve gerekçesiyle birlikte.
- **Raporlar:** Günlük ve haftalık raporlar.
- **Performans:** Sanal paranın gün gün grafiği; "hiç işlem yapmasaydık", "sadece BTC tutsaydık" ve "sadece altın tutsaydık" senaryolarıyla karşılaştırma; isabetli karar oranı.
- **Olay hafızası:** Sistemin öğrendiği "olay → piyasa tepkisi" kayıtları.

Her bölümde "son güncelleme" saati görünür. Site, yapay zekâ ajanları her çalıştığında güncellenir. Bekçinin yaptığı işlemler bir sonraki güncellemede siteye düşer.

**Isabetli karar oranı** *(uygulayıcı kararı)*: kapanan işlemler içinde, komisyon ve alış-satış farkı düşüldükten sonra kârla kapananların oranı.

**Site sadece okunur** *(uygulayıcı kararı)*. Kurallar ve ayarlar sitede değiştirilmez. Kullanıcı bunları sohbette Claude'a söyler, Claude da klasördeki ayar dosyasını günceller. Haftalık değerlendirmenin önerdiği değişiklikler de aynı yolla, kullanıcı onay verdikten sonra uygulanır.

**Yedek plan** *(uygulayıcı kararı)*: Zamanlanmış görevlerin siteyi güncelleyemediği anlaşılırsa (aşama 0), program aynı bölümleri içeren bir sayfayı klasörde bir HTML dosyası olarak üretir. Bu durumda telefondan erişim kaybolur, diğer her şey aynı kalır.

### 6.8 Bir şeyler ters giderse *(uygulayıcı kararları)*

- **Kullanım limiti dolarsa** sistem durmaz, yavaşlar. Önce Opus çağrıları atlanır, sonra saatlik kontroller yalnızca programla yapılır. Bekçi her durumda çalışmaya devam eder: zarar-kes kuralları ve kapanış işler, planda olmayan yeni işlem yapılmaz. Bu durum rapora yazılır. İlk hafta gerçek kullanım ölçülür. Pro limitine sığmıyorsa sabah ajan sayısı ya da Opus kullanımı azaltılır.
- **Mac uykudaysa ya da uygulama kapalıysa:** Çalışma saatlerinde Mac'in uyanık kalması istenir. Kaçırılan bir tur "kaçırıldı" olarak kaydedilir. Sonradan geç çalışan bir sabah analizi, rapor ve sitede "geç" olarak işaretlenir.
- **18:00 kapanışı kaçırılırsa** pozisyonlar ilk uygun fiyattan kapatılır ve bu işlem raporda açıkça "geç kapanış" olarak gösterilir.
- **Gram altın ve dolar/TL'de gün içi al-sat** alış-satış farkı yüzünden genellikle zararla sonuçlanır. Yine de takip listesinde kalırlar, gerçek maliyetler düşüleceği için sonuçlar bunu dürüstçe gösterecektir.

### 6.9 Dosyalar

Her şey `Masaüstü/Yatırım Asistanı` klasöründe durur: programlar, defter (veritabanı), raporlar, olay hafızası ve ajan talimatları. Kullanıcının kendi başına bir şey kurmasına gerek yoktur.

## 7. Aşamalar

0. **Doğrulama:** Her veri kaynağını canlı test etmek (gecikme, doğruluk, erişim). Zamanlanmış görevlerin siteyi güncelleyebildiğini teyit etmek. Sonuçlar kullanıcıya rapor edilir.
1. **Defter ve işlem programı:** Fiyat çekme, sanal alım-satım, komisyon hesabı, denetim.
2. **Bekçi:** Zarar-kes, 18:00 kapanışı ve fiyat kaydı. Bilgisayar uyanık kaldığı sürece çalışır.
3. **Ajanlar ve zamanlanmış görevler.**
4. **Site.**
5. **Kuru çalışma:** Kullanıcı hiçbir şeye dokunmadan bir hafta çalıştırmak, hataları düzeltmek.

## 8. Uygulayıcıya bırakılanlar

- Programlama dili ve veritabanı (öneri: Python + SQLite).
- Teknik göstergelerin tam listesi.
- Ajan talimatlarının ayrıntılı metni.
- Sitenin görsel tasarımı.
- Bekçinin nasıl zamanlanacağı (öneri: macOS'in kendi zamanlayıcısı, böylece Claude kullanım hakkı harcamaz).
