# macOS'un bozuk okuduğu PSD türleri (ek kanal, spot, 16 bit RLE) için test dosyaları üretir ve çıktıları denetler.
#   psd_zor.py yap KLASÖR           -> zor_*.psd dosyaları
#   psd_zor.py kontrol KLASÖR UZANTI -> çıktılar (png/jpg) doğru mu
import struct, sys, os
from PIL import Image

W, H = 800, 200
def kare(x, y): return 20 <= x < 220 and 20 <= y < 180
TURUNCU, MAVI = (240, 120, 40), (30, 90, 200)

def packbits(row):
    out = bytearray(); i = 0; n = len(row)
    while i < n:
        j = i
        while j + 1 < n and row[j + 1] == row[i] and j - i < 127: j += 1
        if j > i: out += bytes([257 - (j - i + 1)]) + row[i:i+1]; i = j + 1
        else:
            j = i
            while j < n and j - i < 128 and not (j + 2 < n and row[j] == row[j+1] == row[j+2]): j += 1
            if j == i: j = i + 1
            out += bytes([j - i - 1]) + row[i:j]; i = j
    return bytes(out)

def duzlem(f, d=8):
    b = bytearray()
    for y in range(H):
        for x in range(W):
            v = f(x, y)
            b += struct.pack(">H", v * 257) if d == 16 else bytes([v])
    return bytes(b)

def yaz(yol, mod, duzlemler, d=8, alfa=False):
    f = bytearray(b"8BPS" + struct.pack(">H", 1) + b"\0" * 6)
    f += struct.pack(">HIIHH", len(duzlemler), H, W, d, mod) + struct.pack(">II", 0, 0)
    lm = struct.pack(">I", 2) + struct.pack(">h", -1) if alfa else b""
    f += struct.pack(">I", len(lm)) + lm + struct.pack(">H", 1)
    sb = W * d // 8
    satirlar = [packbits(p[y*sb:(y+1)*sb]) for p in duzlemler for y in range(H)]
    f += b"".join(struct.pack(">H", len(s)) for s in satirlar) + b"".join(satirlar)
    open(yol, "wb").write(f)

def rgb(d=8): return [duzlem(lambda x, y, c=c: (MAVI if kare(x, y) else TURUNCU)[c], d) for c in range(3)]
# CMYK (PSD'de ters: 255 = mürekkep yok): kare %100 cyan, zemin %100 sarı
def cmyk(d=8):
    return [duzlem(lambda x, y, c=c: (0 if kare(x, y) else 255) if c == 0 else (255 if kare(x, y) else 0) if c == 2 else 255, d)
            for c in range(4)]
spot = duzlem(lambda x, y: (x * 7 + y * 3) % 256)           # alakasız desenli ek kanal
tam = duzlem(lambda x, y: 255)

if sys.argv[1] == "yap":
    d = sys.argv[2]; os.makedirs(d, exist_ok=True)
    yaz(f"{d}/zor_rgb_ekkanal.psd", 3, rgb() + [spot, spot])
    yaz(f"{d}/zor_rgb_alfa_ekkanal.psd", 3, rgb() + [tam, spot], alfa=True)
    yaz(f"{d}/zor_rgb16.psd", 3, rgb(16), 16)
    yaz(f"{d}/zor_cmyk_spot.psd", 4, cmyk() + [spot])
    yaz(f"{d}/zor_cmyk_2spot.psd", 4, cmyk() + [spot, spot])
    yaz(f"{d}/zor_cmyk16.psd", 4, cmyk(16), 16)
    sys.exit(0)

d, uz = sys.argv[2], sys.argv[3]; hata = 0
def yakin(a, b, t): return all(abs(x - y) <= t for x, y in zip(a, b))
def kontrol(ad, kosul):
    global hata
    print(("GEÇTİ: " if kosul else "KALDI: ") + ad); hata |= not kosul
def satir_bandi_yok(r):
    # Bozulmada renkler satır bantları halinde kayıyordu: zemindeki her satır aynı renkte olmalı
    ilk = r.getpixel((600, 5))
    return all(yakin(r.getpixel((600, y)), ilk, 12) and yakin(r.getpixel((400, y)), ilk, 12) for y in range(0, H, 7))
for ad in ["zor_rgb_ekkanal", "zor_rgb_alfa_ekkanal", "zor_rgb16"]:
    yol = f"{d}/{ad}.{uz}"
    if not os.path.exists(yol): kontrol(f"{ad} çıktı var", False); continue
    r = Image.open(yol).convert("RGB")
    kontrol(f"{ad}: mavi kare + turuncu zemin, bant yok",
            yakin(r.getpixel((100, 100)), MAVI, 12) and yakin(r.getpixel((600, 100)), TURUNCU, 12) and satir_bandi_yok(r))
for ad in ["zor_cmyk_spot", "zor_cmyk_2spot", "zor_cmyk16"]:
    yol = f"{d}/{ad}.{uz}"
    if not os.path.exists(yol): kontrol(f"{ad} çıktı var", False); continue
    r = Image.open(yol).convert("RGB"); k, z = r.getpixel((100, 100)), r.getpixel((600, 100))
    print(f"  {ad}: kare {k} zemin {z}")
    kontrol(f"{ad}: camgöbeği kare + sarı zemin, bant yok",
            k[0] < 80 and k[2] > 180 and z[2] < 90 and z[0] > 200 and z[1] > 180 and satir_bandi_yok(r))
sys.exit(1 if hata else 0)
