# Siteyi güncelleme adımları

Site: `https://claude.ai/artifact/R4yP35yCYaBHy1DzeX4UPp`

1. `.venv/bin/python -m asistan export` çalıştır (cuma akşamı haftalık rapor varsa `--hafta hafta-YYYY-WW` ekle). Çıktı, hazırlanan dosyaları listeler: `durum` ve varsa `rapor:<anahtar>`.
2. **Durum belgesi:**
   - `ArtifactData` → `action: "list"`, `collection: "durum"`, `out_dir: "veri/db"`, `url` site adresi. Sonuçta `guncel` belgesinin `version` değeri görünür. İçeriği okumana gerek yok.
   - `ArtifactData` → `action: "set"`, `collection: "durum"`, `doc_id: "guncel"`, `file_path: "<proje>/site/durum.json"`, `if_version: <o sürüm>`. Belge yoksa `if_version` verme.
   - Sürüm uyuşmazlığı hatası gelirse, hata mesajındaki güncel sürümle bir kez daha dene.
3. **Her `rapor:<anahtar>` için:**
   - `ArtifactData` → `action: "get"`, `collection: "raporlar"`, `doc_id: "<anahtar>"`, `out_dir: "veri/db"`. Belge varsa sürümünü al.
   - `ArtifactData` → `action: "set"`, `collection: "raporlar"`, `doc_id: "<anahtar>"`, `file_path: "<proje>/site/rapor-<anahtar>.json"`. Belge varsa `if_version` ekle.
   - Birden fazla yazma varsa hepsini tek bir `batch` çağrısında yapabilirsin.
4. Site güncellenemezse (araç yok, hata, izin istemi) `log-run limit --note "site güncellenemedi: <neden>"` çalıştır. Bu durumda kullanıcı `site/yerel.html` dosyasını açarak aynı sayfayı görebilir.
