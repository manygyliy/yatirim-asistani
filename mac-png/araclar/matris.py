# PNG Yap / JPG Yap tam test matrisi.
#   matris.py yap KLASÖR [--buyuk]        -> girdiler + _ref/ (her dosyanın beklenen görüntüsü)
#   matris.py olc KLASÖR ÇIKTI UZANTI OLCEK -> her çıktıyı beklenenle piksel piksel karşılaştırır
# Yakalanan hatalar: renk kayması, kanal karışması, satır bantları/kayma, boyut, saydamlık.
import sys, os, json, struct, numpy as np
from PIL import Image
import tifffile

def tablo_yaz(d, t): json.dump(t, open(f"{d}/_ref/tablo.json", "w"), indent=0)

# ---------- içerik ----------
def icerik(W, H):
    x = np.arange(W)[None, :] / (W - 1); y = np.arange(H)[:, None] / (H - 1)
    R = 255 * x + 0 * y; G = 255 * y + 0 * x; B = 128 + 110 * np.sin(6.0 * x + 9.0 * y)
    a = np.stack([R, G, B], -1)
    a[int(.1*H):int(.4*H), int(.05*W):int(.3*W)] = (20, 70, 60)       # koyu yeşil blok
    a[int(.55*H):int(.9*H), int(.5*W):int(.85*W)] = (250, 250, 250)   # beyaz blok
    a[(np.arange(H) % max(8, H // 16) < max(2, H // 160))] = (200, 30, 30)  # kırmızı çizgiler (kayma görünür)
    rgb = np.clip(np.rint(a), 0, 255).astype(np.uint8)
    al = np.full((H, W), 255, np.uint8)
    al[:, :int(.08 * W)] = 0                                            # tam saydam şerit
    al[int(.45*H):int(.5*H), :] = 128                                   # yarı saydam şerit
    return rgb, al

def cmyk_of(rgb):  # basit (naif) dönüşüm; ICC'li dönüşümden farklı olacağı için ölçüm buna göre gevşek
    r = rgb.astype(float) / 255; k = 1 - r.max(-1); d = np.maximum(1 - k, 1e-6)
    c = [(1 - r[..., i] - k) / d for i in range(3)]
    return np.clip(np.rint(np.stack(c + [k], -1) * 255), 0, 255).astype(np.uint8)
def rgb_of_cmyk(c):
    c = c.astype(float) / 255
    return np.stack([255 * (1 - c[..., i]) * (1 - c[..., 3]) for i in range(3)], -1)

# ---------- PSD/PSB yazıcı ----------
def packbits(row):
    out = bytearray(); i = 0; n = len(row)
    while i < n:
        j = i
        while j + 1 < n and row[j + 1] == row[i] and j - i < 127: j += 1
        if j > i: out += bytes([257 - (j - i + 1)]) + row[i:i+1]; i = j + 1
        else:
            j = i
            while j < n and j - i < 128 and not (j + 2 < n and row[j] == row[j+1] == row[j+2]): j += 1
            if j == i: j = i + 1
            out += bytes([j - i - 1]) + row[i:j]; i = j
    return bytes(out)
def hizli_rle(raw):  # dev dosyalar için: 128'lik düz parçalar (geçerli PackBits)
    h, sb = raw.shape; pad = (-sb) % 128
    if pad: raw = np.concatenate([raw, np.zeros((h, pad), np.uint8)], 1)
    p = raw.reshape(h, -1, 128); n = p.shape[1]
    bas = np.full((h, n, 1), 127, np.uint8)
    out = np.concatenate([bas, p], -1).reshape(h, -1)
    if pad:  # son parçanın uzunluğunu düzelt
        son = 128 - pad; out = out[:, :-(pad)]; out[:, (n - 1) * 129] = son - 1
    return [bytes(r) for r in out]
def psd(yol, mod, planes, derinlik=8, surum=1, rle=True, alfa=False, hizli=False):
    h, w = planes[0].shape
    f = open(yol, "wb")
    f.write(b"8BPS" + struct.pack(">H", surum) + b"\0" * 6)
    f.write(struct.pack(">HIIHH", len(planes), h, w, derinlik, mod) + struct.pack(">II", 0, 0))
    L = ">Q" if surum == 2 else ">I"
    lm = struct.pack(L, 2) + struct.pack(">h", -1) if alfa else b""
    f.write(struct.pack(L, len(lm)) + lm)
    dt = {8: np.uint8, 16: ">u2", 32: ">f4"}[derinlik]
    raws = [np.ascontiguousarray(p.astype(dt)).view(np.uint8).reshape(h, -1) for p in planes]
    if rle:
        f.write(struct.pack(">H", 1))
        rows = [s for r in raws for s in (hizli_rle(r) if hizli else [packbits(bytes(q)) for q in r])]
        f.write(b"".join(struct.pack(">I" if surum == 2 else ">H", len(s)) for s in rows))
        for s in rows: f.write(s)
    else:
        f.write(struct.pack(">H", 0)); [f.write(r.tobytes()) for r in raws]
    f.close()

def dogrusal(rgb):  # sRGB -> doğrusal (32 bit belgeler doğrusal saklar)
    c = rgb.astype(np.float64) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)

def lab_of(rgb):
    from PIL import ImageCms
    t = ImageCms.buildTransform(ImageCms.createProfile("sRGB"), ImageCms.createProfile("LAB"), "RGB", "LAB")
    lab = np.asarray(ImageCms.applyTransform(Image.fromarray(rgb), t)).copy()
    lab[..., 1:] = (lab[..., 1:].astype(np.int8).astype(int) + 128).astype(np.uint8)   # Pillow: işaretli; PSD: +128
    return lab

# ---------- üretim ----------
def yap(d, buyuk):
    os.makedirs(f"{d}/_ref", exist_ok=True)
    W, H = 613, 307                   # tek sayılı genişlik: satır hizası (bytesPerRow) hatalarını yakalar
    rgb, al = icerik(W, H)
    rgba = np.dstack([rgb, al]); gri = np.asarray(Image.fromarray(rgb).convert("L"))
    cm = cmyk_of(rgb); spot = ((np.arange(W)[None, :] * 7 + np.arange(H)[:, None] * 3) % 256).astype(np.uint8)
    np.save(f"{d}/_ref/rgb.npy", rgb); np.save(f"{d}/_ref/al.npy", al); np.save(f"{d}/_ref/gri.npy", gri)
    np.save(f"{d}/_ref/cmykrgb.npy", rgb_of_cmyk(cm).astype(np.float32))
    T = {}
    def kaydet(ad, ref, tur, **k): T[ad] = dict(ref=ref, tur=tur, **k)
    # ref: rgb | rgba | gri | gria | cmyk | cmyka ; tur: kayipsiz | kayipli | gif | cmyk | float
    # PNG
    Image.fromarray(rgb).save(f"{d}/png_rgb8.png"); kaydet("png_rgb8.png", "rgb", "kayipsiz")
    Image.fromarray(rgba).save(f"{d}/png_rgba8.png"); kaydet("png_rgba8.png", "rgba", "kayipsiz")
    tifffile.imwrite(f"{d}/_tmp16.tif", rgba.astype(np.uint16) * 257)
    Image.fromarray(gri).save(f"{d}/png_gri8.png"); kaydet("png_gri8.png", "gri", "kayipsiz")
    Image.fromarray(np.dstack([gri, al]), "LA").save(f"{d}/png_gria8.png"); kaydet("png_gria8.png", "gria", "kayipsiz")
    Image.fromarray(rgb).quantize(256).save(f"{d}/png_palet.png"); kaydet("png_palet.png", "rgb", "gif")
    # 16 bit PNG: Pillow yazamıyor; macOS'ta sips ile 16 bit TIFF'ten yapılır (matris.sh)
    kaydet("png_rgba16.png", "rgba", "kayipsiz", sips_kaynak="_tmp16.tif", sips_bicim="png")
    # JPEG (JPG Yap bunları atlamalı)
    Image.fromarray(rgb).save(f"{d}/jpg_rgb.jpg", quality=95); kaydet("jpg_rgb.jpg", "rgb", "kayipli", jpg=True)
    Image.fromarray(gri).save(f"{d}/jpg_gri.jpg", quality=95); kaydet("jpg_gri.jpg", "gri", "kayipli", jpg=True)
    Image.fromarray(cm, "CMYK").save(f"{d}/jpg_cmyk.jpg", quality=95); kaydet("jpg_cmyk.jpg", "cmyk", "kayipli", jpg=True)
    Image.fromarray(rgb).save(f"{d}/jpg_progresif.jpeg", quality=95, progressive=True); kaydet("jpg_progresif.jpeg", "rgb", "kayipli", jpg=True)
    ex = Image.Exif(); ex[0x0112] = 6   # 90° döndürülmüş: beklenen = döndürülmüş görüntü
    Image.fromarray(np.rot90(rgb, 1)).save(f"{d}/jpg_exif_donuk.jpg", quality=95, exif=ex.tobytes())
    kaydet("jpg_exif_donuk.jpg", "rgb", "kayipli", jpg=True)
    # TIFF
    for ad, kw in [("tif_rgb8_ham", {}), ("tif_rgb8_lzw", dict(compression="lzw")),
                   ("tif_rgb8_lzw_tahmin", dict(compression="lzw", predictor=2)), ("tif_rgb8_zip", dict(compression="zlib")),
                   ("tif_rgb8_karo", dict(compression="lzw", tile=(128, 128))), ("tif_rgb8_bigtiff", dict(compression="lzw", bigtiff=True)),
                   ("tif_rgb8_satir7", dict(rowsperstrip=7))]:
        tifffile.imwrite(f"{d}/{ad}.tif", rgb, photometric="rgb", **kw); kaydet(f"{ad}.tif", "rgb", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_rgb8_duzlemli.tif", np.moveaxis(rgb, -1, 0), photometric="rgb", planarconfig="separate", compression="lzw"); kaydet("tif_rgb8_duzlemli.tif", "rgb", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_rgb16_lzw.tif", rgb.astype(np.uint16) * 257, photometric="rgb", compression="lzw", predictor=2); kaydet("tif_rgb16_lzw.tif", "rgb", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_rgba8.tif", rgba, photometric="rgb", compression="lzw", extrasamples=["unassalpha"]); kaydet("tif_rgba8.tif", "rgba", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_rgba16.tif", rgba.astype(np.uint16) * 257, photometric="rgb", compression="zlib", extrasamples=["unassalpha"]); kaydet("tif_rgba16.tif", "rgba", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_gri8.tif", gri, photometric="minisblack", compression="lzw"); kaydet("tif_gri8.tif", "gri", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_gri16.tif", gri.astype(np.uint16) * 257, photometric="minisblack"); kaydet("tif_gri16.tif", "gri", "kayipsiz")
    tifffile.imwrite(f"{d}/tif_rgb32f.tif", dogrusal(rgb), photometric="rgb", compression="zlib"); kaydet("tif_rgb32f.tif", "rgb", "float")
    tifffile.imwrite(f"{d}/tif_cmyk8.tif", cm, photometric="separated", compression="lzw"); kaydet("tif_cmyk8.tif", "cmyk", "cmyk")
    tifffile.imwrite(f"{d}/_ref/cmyk.tif", cm, photometric="separated")
    tifffile.imwrite(f"{d}/tif_cmyk8_duzlemli.tif", np.moveaxis(cm, -1, 0), photometric="separated", planarconfig="separate"); kaydet("tif_cmyk8_duzlemli.tif", "cmyk", "cmyk")
    tifffile.imwrite(f"{d}/tif_cmyk16.tif", cm.astype(np.uint16) * 257, photometric="separated", compression="lzw"); kaydet("tif_cmyk16.tif", "cmyk", "cmyk")
    tifffile.imwrite(f"{d}/tif_cmyka8.tif", np.dstack([cm, al]), photometric="separated", compression="lzw", extrasamples=["unassalpha"]); kaydet("tif_cmyka8.tif", "cmyka", "cmyk")
    tifffile.imwrite(f"{d}/tif_cmyk_spot.tif", np.dstack([cm, spot]), photometric="separated", compression="lzw", extrasamples=["unspecified"]); kaydet("tif_cmyk_spot.tif", "cmyk", "cmyk")
    # WebP
    Image.fromarray(rgba).save(f"{d}/webp_kayipsiz.webp", lossless=True); kaydet("webp_kayipsiz.webp", "rgba", "kayipsiz")
    Image.fromarray(rgb).save(f"{d}/webp_kayipli.webp", quality=95); kaydet("webp_kayipli.webp", "rgb", "kayipli")
    # macOS'ta sips ile: HEIC, GIF, BMP, Apple PSD, P3 profilli PNG
    kaydet("heic_rgb.heic", "rgb", "kayipli", sips_kaynak="png_rgb8.png", sips_bicim="heic")
    kaydet("gif_rgb.gif", "rgb", "gif", sips_kaynak="png_rgb8.png", sips_bicim="gif")
    kaydet("bmp_rgb.bmp", "rgb", "kayipsiz", sips_kaynak="png_rgb8.png", sips_bicim="bmp")
    kaydet("psd_apple_rgba.psd", "rgba", "kayipsiz", sips_kaynak="png_rgba8.png", sips_bicim="psd")
    kaydet("png_p3_profil.png", "rgb", "kayipsiz", sips_kaynak="png_rgb8.png", sips_bicim="png", sips_profil=True)
    # PSD / PSB (Photoshop biçimi): RGB, CMYK (ters saklanır), Gri, Lab; 8/16/32 bit; alfa; ek/spot kanallar; ham ve RLE
    R3 = [rgb[..., i] for i in range(3)]; C4 = [255 - cm[..., i] for i in range(4)]
    w16 = lambda ps: [p.astype(np.uint16) * 257 for p in ps]
    for sur, uz in [(1, "psd"), (2, "psb")]:
        psd(f"{d}/{uz}_rgb8.{uz}", 3, R3, surum=sur); kaydet(f"{uz}_rgb8.{uz}", "rgb", "kayipsiz")
        psd(f"{d}/{uz}_rgb8_ham.{uz}", 3, R3, surum=sur, rle=False); kaydet(f"{uz}_rgb8_ham.{uz}", "rgb", "kayipsiz")
        psd(f"{d}/{uz}_rgb16.{uz}", 3, w16(R3), 16, surum=sur); kaydet(f"{uz}_rgb16.{uz}", "rgb", "kayipsiz")
        psd(f"{d}/{uz}_rgba8.{uz}", 3, R3 + [al], surum=sur, alfa=True); kaydet(f"{uz}_rgba8.{uz}", "rgba", "kayipsiz")
        psd(f"{d}/{uz}_rgba16.{uz}", 3, w16(R3 + [al]), 16, surum=sur, alfa=True); kaydet(f"{uz}_rgba16.{uz}", "rgba", "kayipsiz")
        psd(f"{d}/{uz}_rgb8_ekkanal.{uz}", 3, R3 + [spot, spot], surum=sur); kaydet(f"{uz}_rgb8_ekkanal.{uz}", "rgb", "kayipsiz")
        psd(f"{d}/{uz}_rgba8_ekkanal.{uz}", 3, R3 + [al, spot], surum=sur, alfa=True); kaydet(f"{uz}_rgba8_ekkanal.{uz}", "rgba", "kayipsiz")
        psd(f"{d}/{uz}_cmyk8.{uz}", 4, C4, surum=sur); kaydet(f"{uz}_cmyk8.{uz}", "cmyk", "cmyk")
        psd(f"{d}/{uz}_cmyk8_ham.{uz}", 4, C4, surum=sur, rle=False); kaydet(f"{uz}_cmyk8_ham.{uz}", "cmyk", "cmyk")
        psd(f"{d}/{uz}_cmyk16.{uz}", 4, w16(C4), 16, surum=sur); kaydet(f"{uz}_cmyk16.{uz}", "cmyk", "cmyk")
        psd(f"{d}/{uz}_cmyk8_spot.{uz}", 4, C4 + [spot], surum=sur); kaydet(f"{uz}_cmyk8_spot.{uz}", "cmyk", "cmyk")
        psd(f"{d}/{uz}_cmyk8_2spot.{uz}", 4, C4 + [spot, 255 - spot], surum=sur); kaydet(f"{uz}_cmyk8_2spot.{uz}", "cmyk", "cmyk")
        psd(f"{d}/{uz}_gri8.{uz}", 1, [gri], surum=sur); kaydet(f"{uz}_gri8.{uz}", "gri", "kayipsiz")
        psd(f"{d}/{uz}_gri16.{uz}", 1, w16([gri]), 16, surum=sur); kaydet(f"{uz}_gri16.{uz}", "gri", "kayipsiz")
        psd(f"{d}/{uz}_gria8.{uz}", 1, [gri, al], surum=sur, alfa=True); kaydet(f"{uz}_gria8.{uz}", "gria", "kayipsiz")
        lab = lab_of(rgb)
        psd(f"{d}/{uz}_lab8.{uz}", 9, [lab[..., i] for i in range(3)], surum=sur); kaydet(f"{uz}_lab8.{uz}", "rgb", "kayipli")
        psd(f"{d}/{uz}_rgb32.{uz}", 3, [dogrusal(p) for p in R3], 32, surum=sur, rle=False)
        kaydet(f"{uz}_rgb32.{uz}", "rgb", "float")
    os.remove(f"{d}/_tmp16.tif") if False else None
    if buyuk:   # dev PSB'ler (kullanıcının bozulma bildirdiği tür)
        BW, BH = 12807, 3203
        brgb, bal = icerik(BW, BH); np.save(f"{d}/_ref/b_rgb.npy", brgb); np.save(f"{d}/_ref/b_al.npy", bal)
        bcm = cmyk_of(brgb); tifffile.imwrite(f"{d}/_ref/b_cmyk.tif", bcm, photometric="separated")
        bsp = ((np.arange(BW)[None, :] * 7 + np.arange(BH)[:, None] * 3) % 256).astype(np.uint8)
        BR = [brgb[..., i] for i in range(3)]; BC = [255 - bcm[..., i] for i in range(4)]
        psd(f"{d}/dev_rgb8.psb", 3, BR, surum=2, hizli=True); kaydet("dev_rgb8.psb", "b_rgb", "kayipsiz")
        psd(f"{d}/dev_rgba8_ekkanal.psb", 3, BR + [bal, bsp], surum=2, alfa=True, hizli=True); kaydet("dev_rgba8_ekkanal.psb", "b_rgba", "kayipsiz")
        psd(f"{d}/dev_rgb16.psb", 3, w16(BR), 16, surum=2, hizli=True); kaydet("dev_rgb16.psb", "b_rgb", "kayipsiz")
        psd(f"{d}/dev_cmyk8_spot.psb", 4, BC + [bsp], surum=2, hizli=True); kaydet("dev_cmyk8_spot.psb", "b_cmyk", "cmyk")
    json.dump(T, open(f"{d}/_ref/tablo.json", "w"), indent=0)

# ---------- ölçüm ----------
def kucult(a, boyut):  # a: float HxWxC; BOX ile (CoreGraphics "yüksek kalite" küçültmesine yakın)
    if a.shape[1] == boyut[0] and a.shape[0] == boyut[1]: return a
    return np.dstack([np.asarray(Image.fromarray(a[..., i].astype(np.float32), "F").resize(boyut, Image.BOX)) for i in range(a.shape[2])])

def beklenen(d, ref, boyut, jpg, donuk):
    pre = "b_" if ref.startswith("b_") else ""; ref = ref[2:] if pre else ref
    if ref in ("cmyk", "cmyka"): rgb = np.asarray(Image.open(f"{d}/_ref/{pre}cmyk_sips.png").convert("RGB")).astype(float)
    elif ref in ("gri", "gria"): g = np.load(f"{d}/_ref/gri.npy").astype(float); rgb = np.dstack([g, g, g])
    else: rgb = np.load(f"{d}/_ref/{pre}rgb.npy").astype(float)
    al = np.load(f"{d}/_ref/{pre}al.npy").astype(float) / 255 if ref in ("rgba", "gria", "cmyka") else np.ones(rgb.shape[:2])
    if donuk: rgb = rgb; al = al   # exif örneğinde kaynak zaten doğru yönde üretildi
    pm = np.dstack([rgb * al[..., None], al])          # premultiplied
    pm = kucult(pm, boyut)
    a = pm[..., 3]
    if jpg: return pm[..., :3] + 255 * (1 - a[..., None]), None
    rgbk = np.where(a[..., None] > 1e-3, pm[..., :3] / np.maximum(a[..., None], 1e-3), 0)
    return rgbk, a

def olc(d, c, uz, olcek):
    T = json.load(open(f"{d}/_ref/tablo.json")); jpg = uz == "jpg"; hata = 0
    sinir = {"kayipsiz": (4, 0.98), "kayipli": (12, 0.93), "gif": (22, 0.9), "cmyk": (6, 0.97), "float": (6, 0.97)}
    for ad, t in sorted(T.items()):
        kok, guz = os.path.splitext(ad); yol = f"{c}/{kok}.{uz}"
        ayni = guz.lower() in ((".jpg", ".jpeg", ".jpe") if jpg else (".png",))
        if ayni:   # uygulama kendi biçimindeki dosyaları atlar: kopya oluşmamalı
            ok = not os.path.exists(f"{c}/{kok} 2.{uz}") and not (guz.lower() != f".{uz}" and os.path.exists(yol)); hata |= not ok
            print(f"{'GEÇTİ' if ok else 'KALDI'}: {ad:28s} kendi biçimi, atlandı"); continue
        if not os.path.exists(yol): print(f"KALDI: {ad:28s} ÇIKTI YOK"); hata = 1; continue
        im = Image.open(yol); W0, H0 = (12807, 3203) if t["ref"].startswith("b_") else (613, 307)
        bek_boyut = (max(1, round(W0 * olcek + 1e-9)), max(1, round(H0 * olcek + 1e-9))) if olcek < 1 else (W0, H0)
        if "donuk" in kok: bek_boyut = bek_boyut
        if im.size != bek_boyut and not (abs(im.size[0] - bek_boyut[0]) <= 1 and abs(im.size[1] - bek_boyut[1]) <= 1):
            print(f"KALDI: {ad:28s} boyut {im.size} beklenen {bek_boyut}"); hata = 1; continue
        alfa_var = im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info
        if im.mode.startswith("I"):   # 16 bit gri PNG
            g16 = np.asarray(im).astype(float) / 257; o = np.dstack([g16, g16, g16, np.full(g16.shape, 255.0)])
        else: o = np.asarray(im.convert("RGBA")).astype(float)
        bek, bal = beklenen(d, t["ref"], im.size, jpg, False)
        renk = o[..., :3]
        maske = np.ones(renk.shape[:2], bool) if bal is None else bal > 0.9
        dosya_hata = []
        if bal is not None:   # PNG: saydamlık korunmalı
            if t["ref"] in ("rgba", "gria", "cmyka", "b_rgba"):
                if not alfa_var: dosya_hata.append("saydamlık kayboldu")
                else:
                    fa = np.abs(o[..., 3] / 255 - bal).mean() * 255
                    if fa > 4: dosya_hata.append(f"alfa farkı {fa:.1f}")
            elif alfa_var and (o[..., 3] < 250).mean() > 0.001: dosya_hata.append("istenmeyen saydamlık")
        else:
            if (np.asarray(im.convert("RGBA"))[..., 3] < 255).any(): dosya_hata.append("JPG'de saydamlık?")
        fark = np.abs(renk - bek)[maske].mean()
        # kanal kanal korelasyon (kanal karışması / renk kayması)
        korel = []
        for i in range(3):
            p, q = renk[..., i][maske], bek[..., i][maske]
            if q.std() > 8: korel.append(np.corrcoef(p, q)[0, 1])
        # satır bandı testi: 8 satırlık bantlarda ortalama işaretli farkın dalgalanması
        bant = []
        for y0 in range(0, renk.shape[0] - 7, 8):
            m = maske[y0:y0+8]
            if m.sum() > 20: bant.append((renk[y0:y0+8] - bek[y0:y0+8])[m].mean(0))
        bant = np.array(bant); dalga = float(np.abs(bant - np.median(bant, 0)).max()) if len(bant) else 0
        en_fark, en_korel = sinir[t["tur"]]
        if jpg: en_fark, en_korel = en_fark + 8, min(en_korel, 0.93)   # JPG çıktısı kendisi de kayıplı
        if olcek < 1:   # küçültme filtresi farkı (macOS'un yüksek kaliteli küçültmesi referanstan daha keskin)
            en_fark += 2 if olcek >= 0.8 else 5; en_korel = min(en_korel, 0.97)
        bant_sinir = 25 if (t["tur"] in ("kayipli", "gif") or olcek < 1 or jpg) else 12   # gerçek bozulmada 50+
        if fark > en_fark: dosya_hata.append(f"ort. renk farkı {fark:.1f}")
        if korel and min(korel) < en_korel: dosya_hata.append(f"kanal korelasyonu {min(korel):.3f}")
        if dalga > bant_sinir: dosya_hata.append(f"satır bandı {dalga:.1f}")
        ok = not dosya_hata; hata |= not ok
        print(f"{'GEÇTİ' if ok else 'KALDI'}: {ad:28s} {str(im.size):12s} fark {fark:5.1f} korel {min(korel) if korel else 1:.3f} bant {dalga:5.1f} {' / '.join(dosya_hata)}")
    return hata

if __name__ == "__main__":
    if sys.argv[1] == "yap": yap(sys.argv[2], "--buyuk" in sys.argv)
    else: sys.exit(1 if olc(sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5])) else 0)
