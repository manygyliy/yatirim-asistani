# PNG Yap ikonu.
#   python3 ikon_yap.py yuvarlak.png  -> eski macOS için kenar boşluklu, köşeleri yuvarlak ikon
#   python3 ikon_yap.py tam.png --tam -> macOS 26 (Icon Composer) için kenara kadar dolu kare
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 1024
out = sys.argv[1]
tam = "--tam" in sys.argv

if tam:
    x0, y0, x1, y1 = 0, 0, S, S
else:
    x0, y0, x1, y1 = 100, 100, 924, 924
k = (x1 - x0) / 824.0               # tasarım 824px kare üzerine çizildi
def P(x, y):                         # 824'lük tasarım koordinatı -> tuval
    return (x0 + (x - 100) * k, y0 + (y - 100) * k)

img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
if not tam:
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((x0, y0 + 14, x1, y1 + 14), 185, fill=(0, 0, 0, 110))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))

grad = Image.new("RGBA", (S, S))
top, bot = (34, 211, 197), (37, 70, 200)
gd = ImageDraw.Draw(grad)
for y in range(S):
    t = min(max((y - y0) / (y1 - y0), 0), 1)
    gd.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
if tam:
    img = grad
else:
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((x0, y0, x1, y1), 185, fill=255)
    img.paste(grad, (0, 0), mask)

d = ImageDraw.Draw(img)
W = (255, 255, 255, 255)
fx0, fy0 = P(322, 232); fx1, fy1 = P(702, 512)
d.rounded_rectangle((fx0, fy0, fx1, fy1), 38 * k, outline=W, width=round(30 * k))
d.polygon([P(362, 476), P(452, 352), P(540, 460), P(590, 404), P(662, 476)], fill=W)
d.ellipse((*P(598, 282), *P(652, 336)), fill=W)
d.polygon([P(470, 548), P(554, 548), P(554, 590), P(592, 590), P(512, 652), P(432, 590), P(470, 590)],
          fill=(255, 255, 255, 235))
font = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf", round(210 * k))
bb = d.textbbox((0, 0), "PNG", font=font)
tx, ty = P(0, 668)
d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], ty - bb[1]), "PNG", font=font, fill=W)
(img.convert("RGB") if tam else img).save(out)
