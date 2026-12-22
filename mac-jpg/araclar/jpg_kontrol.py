# Genel JPG çıktılarını kontrol eder. Kullanım: jpg_kontrol.py dosya kontrol
#   kontrol: beyaz-kose (saydam köşe beyaz olmuş), kalite (yaklaşık %90), rgb
import sys
from PIL import Image
f, ne = sys.argv[1], sys.argv[2]
im = Image.open(f)
if im.format != "JPEG": sys.exit(1)
if ne == "beyaz-kose":
    p = im.convert("RGB").getpixel((2, 2)); print("  köşe:", p); sys.exit(0 if min(p) >= 250 else 1)
if ne == "renkli-orta":
    p = im.convert("RGB").getpixel((im.width // 2, im.height // 2)); print("  orta:", p)
    sys.exit(0 if abs(p[0] - 200) <= 12 and p[1] < 50 and abs(p[2] - 80) <= 15 else 1)
if ne == "kalite":
    # Photoshop/Pillow tarzı kalite tahmini: parlaklık tablosunun standart tabloya oranı
    std = [16,11,10,16,24,40,51,61,12,12,14,19,26,58,60,55,14,13,16,24,40,57,69,56,14,17,22,29,51,87,80,62,
           18,22,37,56,68,109,103,77,24,35,55,64,81,104,113,92,49,64,78,87,103,121,120,101,72,92,95,98,112,100,103,99]
    q = im.quantization[0]; oran = sum(q) / sum(std) * 100
    kalite = (200 - oran) / 2 if oran <= 100 else 5000 / oran
    print(f"  tahmini kalite: {kalite:.0f}"); sys.exit(0 if 70 <= kalite <= 98 else 1)
if ne == "rgb":
    print("  mod:", im.mode); sys.exit(0 if im.mode in ("RGB", "L") else 1)
sys.exit(2)
