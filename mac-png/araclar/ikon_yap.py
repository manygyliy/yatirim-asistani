# PNG Yap uygulama ikonu (1024x1024) üretir.
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 1024
out = sys.argv[1]
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

# macOS ikon ızgarası: 824px kare, 100px kenar boşluğu
x0, y0, x1, y1 = 100, 100, 924, 924
r = 185

# gölge
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(sh).rounded_rectangle((x0, y0 + 14, x1, y1 + 14), r, fill=(0, 0, 0, 110))
sh = sh.filter(ImageFilter.GaussianBlur(18))
img.alpha_composite(sh)

# degrade zemin (üst: turkuaz, alt: lacivert)
grad = Image.new("RGBA", (S, S))
top, bot = (34, 211, 197), (37, 70, 200)
gd = ImageDraw.Draw(grad)
for y in range(S):
    t = min(max((y - y0) / (y1 - y0), 0), 1)
    c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,)
    gd.line([(0, y), (S, y)], fill=c)
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((x0, y0, x1, y1), r, fill=255)
img.paste(grad, (0, 0), mask)

d = ImageDraw.Draw(img)
W = (255, 255, 255, 255)

# fotoğraf çerçevesi
fx0, fy0, fx1, fy1 = 322, 232, 702, 512
d.rounded_rectangle((fx0, fy0, fx1, fy1), 38, outline=W, width=30)
# dağlar
d.polygon([(fx0 + 40, fy1 - 36), (452, 352), (540, 460), (590, 404), (fx1 - 40, fy1 - 36)], fill=W)
# güneş
d.ellipse((598, 282, 652, 336), fill=W)

# aşağı ok
d.polygon([(470, 548), (554, 548), (554, 590), (592, 590), (512, 652), (432, 590), (470, 590)], fill=(255, 255, 255, 235))

# PNG yazısı
font = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf", 210)
text = "PNG"
bb = d.textbbox((0, 0), text, font=font)
tw = bb[2] - bb[0]
d.text(((S - tw) / 2 - bb[0], 668 - bb[1]), text, font=font, fill=W)

img.save(out)
