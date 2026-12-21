# Test görselleri: webp (saydam), CMYK jpg, EXIF ile döndürülmüş jpg, temel png.
import sys, os
from PIL import Image, ImageDraw
d = sys.argv[1]; os.makedirs(os.path.join(d, "alt-klasor"), exist_ok=True)
base = Image.new("RGB", (300, 200), (240, 120, 40))
ImageDraw.Draw(base).rectangle((20, 20, 120, 120), fill=(30, 90, 200))
base.save(os.path.join(d, "kaynak.png"))
t = Image.new("RGBA", (300, 200), (0, 0, 0, 0))
ImageDraw.Draw(t).ellipse((50, 20, 250, 180), fill=(200, 30, 80, 255))
t.save(os.path.join(d, "saydam.webp"), lossless=True)
base.convert("CMYK").save(os.path.join(d, "cmyk.jpg"), quality=90)
ex = Image.Exif(); ex[0x0112] = 6
base.save(os.path.join(d, "alt-klasor", "donuk.jpg"), exif=ex.tobytes(), quality=90)
