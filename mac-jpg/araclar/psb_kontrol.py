# PSB/PSD testlerinin JPG çıktılarını piksel piksel kontrol eder. Kullanım: psb_kontrol.py klasör
import sys
from PIL import Image
d = sys.argv[1]; hata = 0
def yakin(a, b, t=10): return all(abs(x - y) <= t for x, y in zip(a, b))   # JPG kayıplı: pay biraz geniş
def kontrol(ad, kosul):
    global hata
    print(("GEÇTİ: " if kosul else "KALDI: ") + ad); hata |= not kosul
def ac(n):
    im = Image.open(f"{d}/{n}.jpg"); kontrol(f"{n} -> jpg", im.format == "JPEG"); return im

im = ac("renk"); r = im.convert("RGB")
kontrol("renk.psb boyut", im.size == (400, 300))
kontrol("renk.psb mavi kare", yakin(r.getpixel((60, 60)), (30, 90, 200)))
kontrol("renk.psb turuncu zemin", yakin(r.getpixel((300, 200)), (240, 120, 40)))
r = ac("derin").convert("RGB")
kontrol("derin.psb (16 bit) renkler", yakin(r.getpixel((60, 60)), (30, 90, 200)) and yakin(r.getpixel((250, 150)), (240, 120, 40)))
r = ac("saydam").convert("RGB")
kontrol("saydam.psb saydam yer beyaz", yakin(r.getpixel((5, 5)), (255, 255, 255), 4))
kontrol("saydam.psb renk", yakin(r.getpixel((150, 100)), (240, 120, 40)))
r = ac("gri").convert("L")
kontrol("gri.psb", yakin([r.getpixel((60, 60))], [60], 8) and yakin([r.getpixel((250, 150))], [200], 8))
r = ac("cmyk"); print("  cmyk modu:", r.mode); r = r.convert("RGB"); p = r.getpixel((100, 100)); print("  cmyk ->", p)
kontrol("cmyk.psb RGB'ye çevrildi", ac("cmyk").mode in ("RGB", "L"))
kontrol("cmyk.psb camgöbeği", p[0] < 80 and p[2] > 180 and p[1] > 120)
r = ac("eski").convert("RGB")
kontrol("eski.psd", yakin(r.getpixel((60, 60)), (30, 90, 200)))
sys.exit(1 if hata else 0)
