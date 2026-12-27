# Cebim ikonu (kot cebi, fotogerçekçi 3D): Feridun'un beyaz zeminli 1024x1024 görselinden iki ikon üretir.
#   python3 ikon_maske.py ikon-kaynak/kot-cep-1024.png Kaynak/AppIcon-1024.png Kaynak/AppIcon.icon/Assets/tam.png
# Görseldeki kot kare ölçüldü: x 58..966, y 59..964, köşe yarıçapı ~217 (dışı beyaz + gölge, altta açık kenar).
# 1) eski macOS (.icns): Apple ızgarası gibi 824 px kare (100,100), dışı şeffaf, hafif gölge
# 2) macOS 26 (Icon Composer): kare kenara kadar dolu; köşeyi sistem keser, köşeler kumaş rengiyle doldurulur
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

X0, Y0, X1, Y1, R = 60, 61, 964, 962, 215    # 2 px içeriden: beyaz/açık hale kalmasın
Q = 4

def maske(S, kutu, r):
    m = Image.new("L", (S * Q, S * Q), 0)
    ImageDraw.Draw(m).rounded_rectangle([v * Q for v in kutu], radius=r * Q, fill=255)
    return m.resize((S, S), Image.BOX)

def doldur(t, m):
    """Köşeleri kenar kumaşının ortalama rengiyle doldur; sonuç opak, maske kenarında beyaz sızmaz."""
    S = t.size[0]
    bant = ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(25)))  # kenarın hemen içindeki şerit
    renk = ImageStat.Stat(t, bant).median
    alt = Image.new("RGB", (S, S), tuple(renk))
    return Image.composite(t, alt, m)

kaynak, eski, tam = sys.argv[1:4]
im = Image.open(kaynak).convert("RGB")
assert im.size == (1024, 1024), im.size
govde = im.crop((X0, Y0, X1, Y1))           # opak; maske hep son boyutta uygulanır
G = X1 - X0

# 1) eski macOS
S, x0, boy = 1024, 100, 824
r2 = R * boy / G
kare = lambda dy: maske(S, (x0, x0 + dy, x0 + boy, x0 + boy + dy), r2)
out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
golge = Image.new("RGBA", (S, S), (0, 0, 0, 0)); golge.putalpha(kare(14).point(lambda v: v * 110 // 255))
out.alpha_composite(golge.filter(ImageFilter.GaussianBlur(18)))
g = Image.new("RGBA", (S, S), (0, 0, 0, 0)); g.paste(govde.resize((boy, boy), Image.LANCZOS), (x0, x0))
g.putalpha(kare(0))
out.alpha_composite(g)
out.save(eski)

# 2) macOS 26
t = govde.resize((1024, 1024), Image.LANCZOS)
i = 4  # kabartma kenarındaki açık çizgi görünmesin
doldur(t, maske(1024, (i, i, 1024 - i, 1024 - i), R * 1024 / G - i)).save(tam)
print("tamam:", eski, tam)
