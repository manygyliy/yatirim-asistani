# Teşhis ölçümü: çıktıları referansla bant bant karşılaştırır. Kullanım: olc.py girdi_klasörü çıktı_klasörü uzantı
import sys, os, numpy as np
from PIL import Image
g, c, uz = sys.argv[1], sys.argv[2], sys.argv[3]
ref = np.load(f"{g}/_referans_rgb.npy").astype(float)
H, W, _ = ref.shape
print(f"{'dosya':34s} {'boyut':>10s} {'min bant korel.':>16s} {'maks bant fark':>15s} {'ort fark':>9s}  durum")
kotu = 0
for ad in sorted(os.listdir(g)):
    if ad.startswith("_"): continue
    kok = os.path.splitext(ad)[0]
    yol = f"{c}/{kok}.{uz}"
    if not os.path.exists(yol): print(f"{ad:34s} ÇIKTI YOK"); continue
    im = Image.open(yol).convert("RGB"); a = np.asarray(im).astype(float)
    if a.shape != ref.shape:
        if a.shape[0] == H and abs(a.shape[1] - W) < 5: r = ref[:, :a.shape[1]]
        elif abs(a.shape[1] / W - a.shape[0] / H) < 0.01:      # küçültülmüş: referansı da küçült
            r = np.asarray(Image.fromarray(ref.astype(np.uint8)).resize(im.size, Image.BOX)).astype(float)
        else: print(f"{ad:34s} {str(im.size):>10s} BOYUT FARKLI"); kotu += 1; continue
    else: r = ref
    yl = lambda z: z @ [0.3, 0.59, 0.11]
    korel = []; fark = []
    for y0 in range(0, a.shape[0], 16):
        p = yl(a[y0:y0+16]).ravel(); q = yl(r[y0:y0+16]).ravel()
        korel.append(np.corrcoef(p, q)[0, 1]); fark.append(np.abs(a[y0:y0+16] - r[y0:y0+16]).mean())
    ort = np.abs(a - r).mean()
    # renk sapması: ortalama farkın bantlar arası dalgalanması (bantlaşma) + mutlak düzey
    bozuk = min(korel) < 0.9 or max(fark) - min(fark) > 25 or ort > 45
    kotu += bozuk
    print(f"{ad:34s} {str(im.size):>10s} {min(korel):16.3f} {max(fark):15.1f} {ort:9.1f}  {'BOZUK' if bozuk else 'ok'}")
print("BOZUK SAYISI", kotu)
