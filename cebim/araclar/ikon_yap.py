# Cebim ikonu: mor-lacivert zemin üstünde beyaz iPhone çerçevesi, ekranında fotoğraf simgesi (dağlar + güneş).
# Telefon tam ortada; ölçüler mürekkep (piksel) sınırlarına göre kontrol edilir.
#   python3 ikon_yap.py yuvarlak.png        -> eski macOS: kenar boşluklu, yuvarlak köşeli, gölgeli
#   python3 ikon_yap.py tam.png --tam       -> macOS 26 (Icon Composer): kenara kadar dolu kare
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 1024
out = sys.argv[1]
tam = "--tam" in sys.argv
W = (255, 255, 255, 255)
Q = 4

def telefon():
    Wf, Hf, t, R = 330 * Q, 600 * Q, 32 * Q, 78 * Q
    im = Image.new("RGBA", (Wf, Hf), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, Wf - 1, Hf - 1), R, outline=W, width=t)
    # Dinamik ada
    pw, ph = 96 * Q, 26 * Q
    d.rounded_rectangle(((Wf - pw) / 2, t + 22 * Q, (Wf + pw) / 2, t + 22 * Q + ph), ph / 2, fill=W)
    # Ekrandaki fotoğraf simgesi: ekran alanının ortasında
    ix0, iy0, ix1, iy1 = t, t, Wf - t, Hf - t
    gw, gh = 206 * Q, 164 * Q
    cx, cy = (ix0 + ix1) / 2, (iy0 + iy1) / 2 + 14 * Q
    gx0, gy0 = cx - gw / 2, cy - gh / 2
    g = Image.new("RGBA", (int(gw), int(gh)), (0, 0, 0, 0)); gd = ImageDraw.Draw(g)
    X = lambda f: f * gw
    Y = lambda f: f * gh
    gd.polygon([(X(0), Y(1)), (X(0), Y(0.78)), (X(0.36), Y(0.30)), (X(0.62), Y(0.66)), (X(0.78), Y(0.48)), (X(1), Y(0.76)), (X(1), Y(1))], fill=W)
    r = 0.15 * gh
    gd.ellipse((X(0.80) - r, Y(0.18) - r, X(0.80) + r, Y(0.18) + r), fill=W)
    m = Image.new("L", g.size, 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, gw - 1, gh - 1), 22 * Q, fill=255)
    g2 = Image.new("RGBA", g.size, (0, 0, 0, 0)); g2.paste(g, (0, 0), m)
    im.alpha_composite(g2, (int(gx0), int(gy0)))
    return im

if tam:
    ax0, ay0, ax1, ay1 = 0, 0, S, S
else:
    ax0, ay0, ax1, ay1 = 100, 100, 924, 924
A = ax1 - ax0

ham = telefon()
k = (A * 0.64) / ham.height
p = ham.resize((round(ham.width * k / 2) * 2, round(ham.height * k / 2) * 2), Image.LANCZOS)

img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
if not tam:
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((ax0, ay0 + 14, ax1, ay1 + 14), 185, fill=(0, 0, 0, 110))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
grad = Image.new("RGBA", (S, S)); gd = ImageDraw.Draw(grad)
top, bot = (167, 112, 255), (67, 56, 202)
for y in range(S):
    t = min(max((y - ay0) / A, 0), 1)
    gd.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
if tam:
    img = grad
else:
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).rounded_rectangle((ax0, ay0, ax1, ay1), 185, fill=255)
    img.paste(grad, (0, 0), m)

katman = Image.new("RGBA", (S, S), (0, 0, 0, 0))
katman.alpha_composite(p, ((S - p.width) // 2, (S - p.height) // 2))
img.alpha_composite(katman)
(img.convert("RGB") if tam else img).save(out)

if "--olc" in sys.argv:
    bb = katman.getchannel("A").point(lambda a: 255 if a >= 128 else 0).getbbox()
    print(f"telefon: sol {bb[0]-ax0} sağ {ax1-bb[2]} üst {bb[1]-ay0} alt {ay1-bb[3]}")
