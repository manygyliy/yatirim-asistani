# Siteyi güncelleme adımları (bulut)

Site: `https://claude.ai/artifact/R4yP35yCYaBHy1DzeX4UPp`

1. `python3 -m asistan istek export` çalıştır (cuma haftalık raporu varsa `--json '{"hafta":"hafta-YYYY-WW"}'` ekle). Bekçi `site/durum.json` ve bugünün `site/rapor-*.json` dosyalarını hazırlayıp depoya gönderir. Ardından `git pull -q --rebase origin main` çalıştır.
2. **Durum belgesi:** ArtifactData aracını kullan (ertelenmişse ToolSearch ile yükle).
   - `list` → `collection: "durum"`, `url`: site adresi. `out_dir` kullanabiliyorsan kullan. Buradan `guncel` belgesinin sürümünü al.
   - `set` → `collection: "durum"`, `doc_id: "guncel"`, `file_path: site/durum.json` (mutlak yol), `if_version: <sürüm>`.
   - Sürüm uyuşmazlığı hatası gelirse, hatadaki güncel sürümle bir kez daha dene.
3. **Bugünün raporları:** `ls site/rapor-<BUGÜN>*.json` (haftalıkta `site/rapor-hafta-*.json` da) dosyalarının her biri için:
   - `get` → `collection: "raporlar"`, `doc_id: <dosya adından rapor- ön eki ve .json uzantısı çıkarılmış hâli>`. Belge varsa sürümünü al.
   - `set` ile yaz (belge varsa `if_version` ver).
4. Site güncellenemezse (araç yok ya da hata) `log-run` ile `limit` kaydı bırak, notuna "site güncellenemedi: <neden>" yaz.
