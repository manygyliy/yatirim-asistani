# PSB testlerinin çıktılarını piksel piksel kontrol eder. Kullanım: psb_kontrol.py klasör
import sys
from PIL import Image
d = sys.argv[1]; hata = 0
def yakin(a, b, t=3): return all(abs(x - y) <= t for x, y in zip(a, b))
def kontrol(ad, kosul):
    global hata
    print(("GEÇTİ: " if kosul else "KALDI: ") + ad); hata |= not kosul
def ac(n): return Image.open(f"{d}/{n}.png")

im = ac("renk"); r = im.convert("RGB")
kontrol("renk.psb boyut", im.size == (400, 300))
kontrol("renk.psb mavi kare", yakin(r.getpixel((60, 60)), (30, 90, 200)))
kontrol("renk.psb turuncu zemin", yakin(r.getpixel((300, 200)), (240, 120, 40)))
im = ac("derin"); r = im.convert("RGB")
print("  derin.png modu:", im.mode, im.info.get("bitdepth", ""))
kontrol("derin.psb (16 bit) renkler", yakin(r.getpixel((60, 60)), (30, 90, 200)) and yakin(r.getpixel((250, 150)), (240, 120, 40)))
im = ac("saydam").convert("RGBA")
kontrol("saydam.psb saydamlık", im.getpixel((5, 5))[3] == 0 and im.getpixel((150, 100))[3] == 255)
kontrol("saydam.psb renk", yakin(im.getpixel((150, 100))[:3], (240, 120, 40)))
im = ac("gri"); r = im.convert("L")
kontrol("gri.psb", yakin([r.getpixel((60, 60))], [60], 6) and yakin([r.getpixel((250, 150))], [200], 6))
r = ac("cmyk").convert("RGB"); p = r.getpixel((100, 100)); print("  cmyk ->", p)
kontrol("cmyk.psb camgöbeği", p[0] < 80 and p[2] > 180 and p[1] > 120)
r = ac("eski").convert("RGB")
kontrol("eski.psd", yakin(r.getpixel((60, 60)), (30, 90, 200)))
sys.exit(1 if hata else 0)
