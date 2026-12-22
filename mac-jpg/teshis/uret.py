# Teşhis: zorlu girdiler üretir (gerçek ajans dosyalarına benzer). Kullanım: uret.py klasör
import sys, os, struct, numpy as np
from PIL import Image
import tifffile
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "mac-png", "araclar"))
d = sys.argv[1]; os.makedirs(d, exist_ok=True)
W, H = 2570, 648
rng = np.random.default_rng(1)
x = np.linspace(0, 1, W)[None, :]; y = np.linspace(0, 1, H)[:, None]
def rgb8():
    r = (255 * x * np.ones_like(y)); g = 255 * y * np.ones_like(x); b = 128 + 100 * np.sin(8 * x + 3 * y)
    a = np.stack([r, g, b], -1)
    a[100:300, 200:900] = (20, 40, 120)                     # lacivert blok
    a[350:500, 1500:2300] = (230, 190, 60)                  # altın blok
    a += rng.normal(0, 6, a.shape)                          # foto gürültüsü (RLE'yi zorlar)
    return np.clip(a, 0, 255).astype(np.uint8)
RGB = rgb8()
np.save(f"{d}/_referans_rgb.npy", RGB)
CMYK = np.array(Image.fromarray(RGB).convert("CMYK"))        # basit dönüşüm (referans)
np.save(f"{d}/_referans_cmyk.npy", CMYK)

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

def psd(yol, mod, planes, derinlik=8, surum=1, rle=True, alfa_katman=False):
    """planes: list of 2D uint8/uint16 arrays (PSD sırasıyla, CMYK ters saklanmış olarak)"""
    h, w = planes[0].shape
    f = bytearray(b"8BPS" + struct.pack(">H", surum) + b"\0" * 6)
    f += struct.pack(">HIIHH", len(planes), h, w, derinlik, mod)
    f += struct.pack(">I", 0) + struct.pack(">I", 0)
    L = ">Q" if surum == 2 else ">I"
    lm = b"" if not alfa_katman else struct.pack(L, 2) + struct.pack(">h", -1)
    f += struct.pack(L, len(lm)) + lm
    raw = [p.astype(">u2").tobytes() if derinlik == 16 else p.astype(np.uint8).tobytes() for p in planes]
    sb = w * derinlik // 8
    if rle:
        f += struct.pack(">H", 1)
        rows = [packbits(r[i*sb:(i+1)*sb]) for r in raw for i in range(h)]
        f += b"".join(struct.pack(">I" if surum == 2 else ">H", len(s)) for s in rows) + b"".join(rows)
    else:
        f += struct.pack(">H", 0) + b"".join(raw)
    open(yol, "wb").write(f)

C = [255 - CMYK[..., i] for i in range(4)]                   # PSD'de CMYK ters
R3 = [RGB[..., i] for i in range(3)]
A = np.full((H, W), 255, np.uint8); A[:, :60] = 0
S = (rng.random((H, W)) * 255).astype(np.uint8)              # spot / ek kanal
psd(f"{d}/psd_cmyk_rle.psd", 4, C)
psd(f"{d}/psd_cmyk_ham.psd", 4, C, rle=False)
psd(f"{d}/psd_cmyk_spot_rle.psd", 4, C + [S])
psd(f"{d}/psd_cmyk_2spot_rle.psd", 4, C + [S, 255 - S])
psd(f"{d}/psd_cmyk16_rle.psd", 4, [c.astype(np.uint16) * 257 for c in C], derinlik=16)
psd(f"{d}/psd_cmyk16_ham.psd", 4, [c.astype(np.uint16) * 257 for c in C], derinlik=16, rle=False)
psd(f"{d}/psb_cmyk_rle.psb", 4, C, surum=2)
psd(f"{d}/psd_rgb_rle.psd", 3, R3)
psd(f"{d}/psd_rgb_ekkanal_rle.psd", 3, R3 + [S, S])
psd(f"{d}/psd_rgb_alfa_rle.psd", 3, R3 + [A], alfa_katman=True)
psd(f"{d}/psd_rgb16_rle.psd", 3, [c.astype(np.uint16) * 257 for c in R3], derinlik=16)
psb_big = None

# TIFF çeşitleri (Photoshop'un yazabildikleri)
cm = CMYK
tifffile.imwrite(f"{d}/tif_cmyk_lzw.tif", cm, photometric="separated", compression="lzw")
tifffile.imwrite(f"{d}/tif_cmyk_zip.tif", cm, photometric="separated", compression="zlib")
tifffile.imwrite(f"{d}/tif_cmyk_ham.tif", cm, photometric="separated")
tifffile.imwrite(f"{d}/tif_cmyk_planar.tif", np.moveaxis(cm, -1, 0), photometric="separated", planarconfig="separate")
tifffile.imwrite(f"{d}/tif_cmyk_planar_lzw.tif", np.moveaxis(cm, -1, 0), photometric="separated", planarconfig="separate", compression="lzw")
tifffile.imwrite(f"{d}/tif_cmyk_lzw_pred.tif", cm, photometric="separated", compression="lzw", predictor=2)
tifffile.imwrite(f"{d}/tif_cmyk16_lzw.tif", cm.astype(np.uint16) * 257, photometric="separated", compression="lzw")
tifffile.imwrite(f"{d}/tif_cmyk16_lzw_pred.tif", cm.astype(np.uint16) * 257, photometric="separated", compression="lzw", predictor=2)
tifffile.imwrite(f"{d}/tif_cmyka_lzw.tif", np.dstack([cm, A]), photometric="separated", compression="lzw", extrasamples=["unassalpha"])
tifffile.imwrite(f"{d}/tif_cmyk_spot.tif", np.dstack([cm, S]), photometric="separated", compression="lzw", extrasamples=["unspecified"])
tifffile.imwrite(f"{d}/tif_cmyk_tile.tif", cm, photometric="separated", compression="lzw", tile=(256, 256))
tifffile.imwrite(f"{d}/tif_cmyk_jpeg_rows.tif", cm, photometric="separated", rowsperstrip=7)
tifffile.imwrite(f"{d}/tif_rgb_lzw_pred.tif", RGB, photometric="rgb", compression="lzw", predictor=2)
tifffile.imwrite(f"{d}/tif_rgb16_lzw_pred.tif", RGB.astype(np.uint16) * 257, photometric="rgb", compression="lzw", predictor=2)
tifffile.imwrite(f"{d}/tif_rgb_planar_lzw.tif", np.moveaxis(RGB, -1, 0), photometric="rgb", planarconfig="separate", compression="lzw")
tifffile.imwrite(f"{d}/tif_rgba_zip_pred.tif", np.dstack([RGB, A]), photometric="rgb", compression="zlib", predictor=2, extrasamples=["unassalpha"])
tifffile.imwrite(f"{d}/tif_rgb32f.tif", RGB.astype(np.float32) / 255, photometric="rgb", compression="zlib")
tifffile.imwrite(f"{d}/tif_rgb_bigtiff.tif", RGB, photometric="rgb", compression="lzw", bigtiff=True)
# Tek satır genişliği tek sayı (bytesPerRow hizasız)
Image.fromarray(RGB[:, :2571 - 2]).save(f"{d}/png_tekgenislik.png")
Image.fromarray(RGB).convert("CMYK").save(f"{d}/tif_pillow_cmyk.tif", compression="tiff_lzw")
print(sorted(os.listdir(d)))
Image.fromarray(RGB).convert("CMYK").save(f"{d}/jpg_cmyk_adobe.jpg", quality=92)
Image.fromarray(RGB).convert("CMYK").save(f"{d}/jpg_cmyk_progressive.jpg", quality=92, progressive=True)
