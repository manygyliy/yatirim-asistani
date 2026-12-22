# Teşhis: dev PSB dosyaları (hızlı, numpy). Kullanım: buyuk.py klasör
import sys, os, struct, numpy as np
d = sys.argv[1]; os.makedirs(d, exist_ok=True)
W, H = 12800, 3200
x = np.arange(W)[None, :]; y = np.arange(H)[:, None]
R = (x * 255 // W) * np.ones_like(y); G = (y * 255 // H) * np.ones_like(x); B = np.full((H, W), 140)
RGB = np.stack([R, G, B], -1).astype(np.uint8)
RGB[400:1200, 800:3600] = (20, 70, 60)                          # koyu yeşil blok
RGB[1600:2800, 6000:11000] = (250, 250, 250)                    # beyaz blok
RGB[(y % 200 < 6) & (x < W)] = (200, 30, 30)                    # ince kırmızı yatay çizgiler (kayma görünsün)
np.save(f"{d}/_referans_rgb.npy", RGB)
CMYK = np.empty((H, W, 4), np.uint8)
k = 255 - RGB.max(-1)
CMYK[..., 3] = k
den = np.maximum(255 - k, 1)
for i in range(3): CMYK[..., i] = ((255 - RGB[..., i].astype(int) - k) * 255 // den).clip(0, 255)

def rle_satirlar(duz):          # her satır: 128'lik düz parçalar (geçerli PackBits)
    h, sb = duz.shape
    assert sb % 128 == 0
    p = duz.reshape(h, sb // 128, 128)
    bas = np.full((h, sb // 128, 1), 127, np.uint8)
    return np.concatenate([bas, p], -1).reshape(h, -1), sb // 128 * 129

def psb(yol, mod, planes, derinlik=8, alfa=False):
    f = open(yol, "wb")
    f.write(b"8BPS" + struct.pack(">H", 2) + b"\0" * 6)
    f.write(struct.pack(">HIIHH", len(planes), H, W, derinlik, mod) + struct.pack(">II", 0, 0))
    lm = struct.pack(">Q", 2) + struct.pack(">h", -1) if alfa else b""
    f.write(struct.pack(">Q", len(lm)) + lm + struct.pack(">H", 1))
    satirlar = []
    for p in planes:
        raw = p.astype(">u2").view(np.uint8).reshape(H, -1) if derinlik == 16 else p.astype(np.uint8)
        s, n = rle_satirlar(raw); satirlar.append(s)
    f.write(np.full(len(planes) * H, n, ">u4").tobytes())
    for s in satirlar: f.write(s.tobytes())
    f.close()

C = [255 - CMYK[..., i] for i in range(4)]
R3 = [RGB[..., i] for i in range(3)]
S = ((x * 7 + y * 3) % 256).astype(np.uint8) * np.ones((H, 1), np.uint8)
psb(f"{d}/dev_rgb.psb", 3, R3)
psb(f"{d}/dev_rgb_ekkanal.psb", 3, R3 + [S, S])
psb(f"{d}/dev_rgb16.psb", 3, [c.astype(np.uint16) * 257 for c in R3], 16)
psb(f"{d}/dev_cmyk.psb", 4, C)
psb(f"{d}/dev_cmyk_spot.psb", 4, C + [S])
print(sorted(os.listdir(d)))
