# Test için PSD/PSB dosyaları üretir (yalnızca birleşik görüntü). Sadece standart kütüphane.
import struct, sys, os

def packbits(row):
    out = bytearray(); i = 0; n = len(row)
    while i < n:
        j = i
        while j + 1 < n and row[j + 1] == row[i] and j - i < 127: j += 1
        if j > i:
            out += bytes([257 - (j - i + 1)]) + row[i:i+1]; i = j + 1
        else:
            j = i
            while j < n and j - i < 128 and not (j + 2 < n and row[j] == row[j+1] == row[j+2]): j += 1
            if j == i: j = i + 1
            out += bytes([j - i - 1]) + row[i:j]; i = j
    return bytes(out)

def yaz(yol, w, h, mod, derinlik, duzlemler, surum=2, rle=True, katman=None):
    f = bytearray(b"8BPS" + struct.pack(">H", surum) + b"\0" * 6)
    f += struct.pack(">HIIHH", len(duzlemler), h, w, derinlik, mod)
    f += struct.pack(">I", 0) + struct.pack(">I", 0)
    L = ">Q" if surum == 2 else ">I"
    lm = b"" if katman is None else struct.pack(L, 2) + struct.pack(">h", katman)
    f += struct.pack(L, len(lm)) + lm
    sb = w * derinlik // 8
    if rle:
        f += struct.pack(">H", 1)
        satirlar = [packbits(p[y*sb:(y+1)*sb]) for p in duzlemler for y in range(h)]
        f += b"".join(struct.pack(">I" if surum == 2 else ">H", len(s)) for s in satirlar) + b"".join(satirlar)
    else:
        f += struct.pack(">H", 0) + b"".join(duzlemler)
    open(yol, "wb").write(f)

def duzlem(w, h, f, derinlik=8):
    b = bytearray()
    for y in range(h):
        for x in range(w):
            v = f(x, y)
            b += struct.pack(">H", v * 257) if derinlik == 16 else bytes([v])
    return bytes(b)

def kare(x, y): return 20 <= x < 120 and 20 <= y < 120
TURUNCU, MAVI = (240, 120, 40), (30, 90, 200)
def rgb(w, h, d=8):
    return [duzlem(w, h, lambda x, y, c=c: (MAVI if kare(x, y) else TURUNCU)[c], d) for c in range(3)]

d = sys.argv[1]; os.makedirs(d, exist_ok=True)
yaz(f"{d}/renk.psb", 400, 300, 3, 8, rgb(400, 300))
yaz(f"{d}/derin.psb", 300, 200, 3, 16, rgb(300, 200, 16), rle=False)
daire = lambda x, y: 255 if (x - 150) ** 2 + (y - 100) ** 2 < 80 ** 2 else 0
yaz(f"{d}/saydam.psb", 300, 200, 3, 8, rgb(300, 200) + [duzlem(300, 200, daire)], katman=-1)
yaz(f"{d}/gri.psb", 300, 200, 1, 8, [duzlem(300, 200, lambda x, y: 60 if kare(x, y) else 200)])
# CMYK: PSD'de ters saklanır (255 = mürekkep yok). Tamamı %100 cyan.
yaz(f"{d}/cmyk.psb", 300, 200, 4, 8, [duzlem(300, 200, lambda x, y: v) for v in (0, 255, 255, 255)], rle=False)
yaz(f"{d}/eski.psd", 300, 200, 3, 8, rgb(300, 200), surum=1)
