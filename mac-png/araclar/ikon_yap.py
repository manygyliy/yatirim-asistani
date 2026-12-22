# PNG Yap ikonu. Üç öğe (görsel simgesi, ok, PNG yazısı) tek grup olarak yatay ve dikey tam ortalanır,
# aralarındaki boşluklar eşittir; ölçüler mürekkep (piksel) sınırlarına göre alınır.
#   python3 ikon_yap.py yuvarlak.png        -> eski macOS: kenar boşluklu, yuvarlak köşeli
#   python3 ikon_yap.py tam.png --tam       -> macOS 26 (Icon Composer): kenara kadar dolu kare
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 1024
out = sys.argv[1]
tam = "--tam" in sys.argv
W = (255, 255, 255, 255)

def kirp(im):                     # yarı saydamlık eşiğine (%50) göre kırp: görünen kenar
    return im.crop(im.getchannel("A").point(lambda a: 255 if a >= 128 else 0).getbbox())

def simge():                      # fotoğraf çerçevesi + dağ + güneş (tasarım ölçüsü)
    im = Image.new("RGBA", (500, 400), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    x0, y0, x1, y1 = 60, 60, 440, 340
    d.rounded_rectangle((x0, y0, x1, y1), 38, outline=W, width=30)
    d.polygon([(x0 + 40, y1 - 36), (190, 180), (278, 288), (328, 232), (x1 - 40, y1 - 36)], fill=W)
    d.ellipse((336, 110, 390, 164), fill=W)
    return kirp(im)

def ok():
    im = Image.new("RGBA", (300, 200), (0, 0, 0, 0))
    ImageDraw.Draw(im).polygon([(108, 20), (192, 20), (192, 62), (230, 62), (150, 124), (70, 62), (108, 62)], fill=W)
    return kirp(im)

def yazi():
    im = Image.new("RGBA", (900, 400), (0, 0, 0, 0))
    f = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf", 210)
    ImageDraw.Draw(im).text((50, 50), "PNG", font=f, fill=W)
    return kirp(im)

# Kare alan (ikonun dolu kısmı)
if tam:
    ax0, ay0, ax1, ay1 = 0, 0, S, S
else:
    ax0, ay0, ax1, ay1 = 100, 100, 924, 924
A = ax1 - ax0

parcalar = [simge(), ok(), yazi()]
bosluk_tasarim = 34                          # öğeler arası boşluk (tasarım ölçüsü)
grup_h = sum(p.height for p in parcalar) + bosluk_tasarim * 2
k = (A * 0.62) / grup_h                      # grup, alanın %62'si yüksekliğinde
parcalar = [kirp(p.resize((round(p.width * k / 2) * 2, round(p.height * k)), Image.LANCZOS)) for p in parcalar]
bosluk = round(bosluk_tasarim * k)
grup_h = sum(p.height for p in parcalar) + bosluk * 2

img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
if not tam:
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((ax0, ay0 + 14, ax1, ay1 + 14), 185, fill=(0, 0, 0, 110))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
grad = Image.new("RGBA", (S, S)); gd = ImageDraw.Draw(grad)
top, bot = (34, 211, 197), (37, 70, 200)
for y in range(S):
    t = min(max((y - ay0) / A, 0), 1)
    gd.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
if tam:
    img = grad
else:
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).rounded_rectangle((ax0, ay0, ax1, ay1), 185, fill=255)
    img.paste(grad, (0, 0), m)

cx = (ax0 + ax1) / 2
y = round(ay0 + (A - grup_h) / 2)
katman = Image.new("RGBA", (S, S), (0, 0, 0, 0))
for p in parcalar:
    katman.alpha_composite(p, (round(cx - p.width / 2), y))
    y += p.height + bosluk
img.alpha_composite(katman)

(img.convert("RGB") if tam else img).save(out)

# Ölçüm raporu: beyaz mürekkebin alan içindeki boşlukları
if "--olc" in sys.argv:
    g = katman.getchannel("A").crop((ax0, ay0, ax1, ay1))
    px = g.load(); xs = []; ys = []
    for yy in range(A):
        for xx in range(A):
            if px[xx, yy] >= 128: xs.append(xx); ys.append(yy)
    print(f"grup: sol {min(xs)} sağ {A-1-max(xs)} üst {min(ys)} alt {A-1-max(ys)}")
    # her öğe için yatay ortalama (satır bantlarına göre)
    satirlar = sorted(set(ys)); bantlar = []; bas = satirlar[0]; onceki = bas
    for r in satirlar[1:]:
        if r != onceki + 1: bantlar.append((bas, onceki)); bas = r
        onceki = r
    bantlar.append((bas, onceki))
    for (b0, b1) in bantlar:
        bx = [x for x, yv in zip(xs, ys) if b0 <= yv <= b1]
        print(f"  öğe y {b0}-{b1}: sol {min(bx)} sağ {A-1-max(bx)}")
    print("  aralar:", [bantlar[i+1][0] - bantlar[i][1] - 1 for i in range(len(bantlar)-1)])
