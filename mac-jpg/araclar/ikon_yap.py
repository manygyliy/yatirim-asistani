# JPG Yap ikonu. Üç öğe (görsel simgesi, ok, JPG yazısı) tek grup olarak yatay ve dikey tam ortalanır,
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

Q = 4                              # öğeler 4 kat büyük çizilir, sonra tek seferde küçültülür

def simge():
    """Fotoğraf simgesi: çerçeve + içine kırpılmış dağlar + güneş."""
    Wf, Hf, t, R = 380 * Q, 280 * Q, 30 * Q, 48 * Q        # dış ölçü, çizgi kalınlığı, dış köşe
    ix0, iy0, ix1, iy1 = t, t, Wf - t, Hf - t              # iç alan
    Wi, Hi = ix1 - ix0, iy1 - iy0
    # İçerik katmanı (iç alana kırpılacak)
    ic = Image.new("RGBA", (Wf, Hf), (0, 0, 0, 0)); d = ImageDraw.Draw(ic)
    X = lambda f: ix0 + f * Wi
    Y = lambda f: iy0 + f * Hi
    taban = iy1 + t                                         # dağ tabanı iç kenarın altına taşar (boşluk kalmaz)
    # Dağ etekleri yan iç kenarlara köşe yuvarlağının üstünde değer; dışa doğru uzatılıp kırpılır
    def uzat(p1, p2, x):                                    # p1->p2 doğrusunu x'e kadar uzat
        return (x, p1[1] + (p2[1] - p1[1]) * (x - p1[0]) / (p2[0] - p1[0]))
    tepe1, cukur, tepe2 = (X(0.36), Y(0.34)), (X(0.60), Y(0.68)), (X(0.76), Y(0.50))
    sol = uzat(tepe1, (X(0.0), Y(0.86)), ix0 - t)
    sag = uzat(tepe2, (X(1.0), Y(0.86)), ix1 + t)
    d.polygon([(ix0 - t, taban), sol, tepe1, cukur, tepe2, sag, (ix1 + t, taban)], fill=W)
    r = 0.115 * Hi; m = 0.15 * Hi                           # güneş: üst ve sağ iç kenardan eşit uzaklık
    d.ellipse((ix1 - m - 2 * r, iy0 + m, ix1 - m, iy0 + m + 2 * r), fill=W)
    maske = Image.new("L", (Wf, Hf), 0)
    ImageDraw.Draw(maske).rounded_rectangle((ix0 - Q, iy0 - Q, ix1 + Q, iy1 + Q), R - t + Q, fill=255)
    im = Image.new("RGBA", (Wf, Hf), (0, 0, 0, 0))
    im.paste(ic, (0, 0), maske)
    ImageDraw.Draw(im).rounded_rectangle((0, 0, Wf - 1, Hf - 1), R, outline=W, width=t)
    return kirp(im)

def ok():
    im = Image.new("RGBA", (300 * Q, 200 * Q), (0, 0, 0, 0))
    pts = [(108, 20), (192, 20), (192, 62), (230, 62), (150, 124), (70, 62), (108, 62)]
    ImageDraw.Draw(im).polygon([(x * Q, y * Q) for x, y in pts], fill=W)
    return kirp(im)

def yazi():
    im = Image.new("RGBA", (900 * Q, 400 * Q), (0, 0, 0, 0))
    f = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf", 210 * Q)
    ImageDraw.Draw(im).text((50 * Q, 50 * Q), "JPG", font=f, fill=W)
    return kirp(im)

# Kare alan (ikonun dolu kısmı)
if tam:
    ax0, ay0, ax1, ay1 = 0, 0, S, S
else:
    ax0, ay0, ax1, ay1 = 100, 100, 924, 924
A = ax1 - ax0

ham = [simge(), ok(), yazi()]
bosluk_tasarim = 34 * Q                          # öğeler arası boşluk (tasarım ölçüsü)
k0 = (A * 0.62) / (sum(p.height for p in ham) + bosluk_tasarim * 2)   # grup, alanın %62'si yüksekliğinde
# Üst ve alt boşluk tam eşit olsun diye (tek/çift piksel farkı kalmasın) ölçeği çok az oynat
for d_ in [0, 1, -1, 2, -2, 3, -3, 4, -4]:
    k = k0 * (1 + d_ * 0.002)
    parcalar = [kirp(p.resize((round(p.width * k / 2) * 2, round(p.height * k)), Image.LANCZOS)) for p in ham]
    bosluk = round(bosluk_tasarim * k)
    grup_h = sum(p.height for p in parcalar) + bosluk * 2
    if (A - grup_h) % 2 == 0 and all((A - p.width) % 2 == 0 for p in parcalar):
        break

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
