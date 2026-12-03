# Buluta Taşıma — Tasarım

Tarih: 3 Aralık 2026 · Durum: onay bekliyor
Ana tasarım: `docs/2026-11-27-yatirim-asistani-tasarim.md` (kurallar aynen geçerli)

## Neden
Mac kapalıyken ya da Claude uygulaması kapalıyken turlar kaçıyor (1–3 Aralık). Sistem bilgisayardan bağımsız çalışmalı.

## Değişmeyenler
Gerçek veri kuralları, risk kuralları, değiştirilemez defter, ajan rolleri, site. Program kodu (`asistan/`) büyük ölçüde aynı kalır.

## Yeni yapı

| Parça | Nerede çalışır | Ne yapar |
|---|---|---|
| Kod + defter | Özel bir GitHub deposu | Tek doğru kaynak. Defter (`veri/defter.sqlite`) depoda saklanır. |
| Bekçi | GitHub Actions (ücretsiz zamanlayıcı), hafta içi 09:55–18:15 her 5 dk | Planı, zarar-kes ve kapanışı uygular; **deftere yazan tek parça budur**. Ajanların isteklerini de işler. |
| Ajanlar | Claude bulut zamanlanmış görevleri | Sabah analizi, saatlik kontrol, akşam raporu, haftalık değerlendirme. Deftere doğrudan yazmaz; **istek dosyası** bırakır (plan, al, sat, tur kaydı). |
| Site | claude.ai (aynı adres) | Ajanlar her turda günceller. |

**İstek akışı:** Ajan `istekler/` klasörüne bir dosya yazıp depoya gönderir → Actions bunu hemen işler (fiyatı o anda kendisi çeker) → sonucu `sonuclar/` klasörüne yazar → ajan sonucu okur. Böylece aynı anda iki parçanın deftere yazması imkânsız olur.

## Bilinen sınırlar (dürüstçe)
- **GitHub'ın zamanlayıcısı dakikası dakikasına değildir.** Yoğun saatlerde 5 dakikalık turlar 5–15 dakika gecikebilir. Zarar-kes bu yüzden biraz geç çalışabilir; gecikme kayıtta görünür.
- Bulut görevlerinin en sık aralığı 1 saattir (saatlik kontrol için yeterli).
- Kullanım hakkı yine Pro aboneliğinden harcanır. Bulut görevleri varsayılan olarak Sonnet modeliyle çalışır.

## Doğrulanacaklar (ilk adım, kod yazmadan önce)
1. Bulut ajanının depoya doğrudan gönderim yapabildiği (ana dala).
2. Bulut ajanının siteyi güncelleyebildiği (claude.ai bağlantısı).
3. GitHub Actions'ın Binance ve Yahoo'ya erişebildiği.
Biri çalışmazsa alternatif yola geçilir ve kullanıcıya söylenir.

## Kullanıcının yapacakları
1. GitHub hesabı (yoksa github.com'dan ücretsiz açılır; şifre ve doğrulama kodunu kullanıcı girer).
2. Terminalde `gh auth login` komutuyla GitHub'a giriş (tarayıcıda onay).
3. Claude'un GitHub uygulamasını bu depoya yükleme (claude.ai/code üzerinden, birkaç tık).

Gerisini (depoyu açma, kodu uyarlama, zamanlayıcıları kurma, testler, Mac'teki eski görevleri kapatma) Claude yapar.

## Geçiş
Bulut tarafı test edilip çalışana kadar Mac'teki sistem açık kalır. Bulut çalışınca Mac'teki görevler ve Bekçi kapatılır; defter buluta aynen taşınır (geçmiş korunur).
