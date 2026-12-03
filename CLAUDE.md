# Yatırım Asistanı

Gerçek piyasa verisiyle sanal 10.000 TL üzerinden gün içi al-sat yapan bir deneme sistemi. Kullanıcı kod ve yatırım bilmiyor; onunla sade Türkçe konuş.

## Değişmez kurallar

- **Hiçbir fiyatı, oranı ya da rakamı kendi bilginden yazma.** Rakamlar yalnızca `.venv/bin/python -m asistan ...` komutlarının çıktısından ya da linki verilmiş bir kaynaktan gelir.
- İşlem yalnızca `buy`, `sell`, `plan-load` komutlarıyla yapılır. Komutlar fiyat argümanı almaz; fiyatı program o anda kaynaktan çeker.
- `veri/defter.sqlite` dosyasına doğrudan dokunma. Defter yalnızca ekleme kabul eder.
- Gerçek para, gerçek borsa hesabı, API anahtarı yok. Sistem gerçek işlem yapmaz.
- Risk kuralları ve maliyet varsayımları `config/ayarlar.json` içindedir. Kullanıcı onay vermeden değiştirme.

## Yapı

- `asistan/`: Program (Python). Testler: `.venv/bin/python -m pytest -q` (canlı testler: `-m live`).
- `ajanlar/`: Zamanlanmış görevlerin ve ajanların talimatları.
- `raporlar/`: Günlük raporlar (`YYYY-MM-DD.md`, `YYYY-MM-DD-sabah.md`) ve haftalık raporlar (`hafta-YYYY-WW.md`).
- `hafiza/olaylar.md`: Olay hafızası.
- `site/index.html`: claude.ai sayfası (https://claude.ai/artifact/R4yP35yCYaBHy1DzeX4UPp). Veriyi `durum/guncel` ve `raporlar/<anahtar>` veritabanı belgelerinden okur.
- **Bulutta çalışır** (3 Aralık 2026'dan beri): Depo `manygyliy/yatirim-asistani`. Bekçi GitHub Actions'ta (`.github/workflows/bekci.yml`, hafta içi 10 dakikada bir) ve deftere yazan tek parçadır. Ajanlar Claude bulut zamanlanmış görevleridir; deftere `python3 -m asistan istek ...` ile istek bırakırlar (`asistan/requests.py`). Mac'teki eski launchd Bekçisi ve yerel görevler kapatıldı.
- Yerelde değişiklik yapmadan önce `git pull`, sonra `git push`. Defter (`veri/defter.sqlite`) depodadır; yerelde ona yazan komut çalıştırma.
- Tasarım: `docs/2026-11-27-yatirim-asistani-tasarim.md`. Veri kaynakları: `docs/dogrulama.md`.
