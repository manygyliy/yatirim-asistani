# ESKİ (27 Ara 2026 öncesi turkuaz logo). Güncel ikon: ikon_maske.py + ikon-kaynak/kot-cep-1024.png
# Cebim logosu ve ikonu: turkuaz zeminde, içinde zıt yönlü iki ok boşluğu olan beyaz kalkan (Feridun'un logosu, vektör çizim).
#   python3 ikon_yap.py yuvarlak.png        -> eski macOS: kenar boşluklu, yuvarlak köşeli, gölgeli
#   python3 ikon_yap.py tam.png --tam       -> macOS 26 (Icon Composer): kenara kadar dolu kare
#   python3 ikon_yap.py logo.svg            -> vektör (kare zemin + beyaz işaret)
# Ölçüler Feridun'un gönderdiği 1254x1254 görselin koordinatlarında.
import math, sys

K = 1254
ZEMIN = (1, 134, 120)
SOL, SAG, UST, DIP = 303.7, 950.4, 265.4, 998.6      # DIP: yuvarlanmadan önceki sivri uç
ORTA, EGIM = (SOL + SAG) / 2, 0.6
YON = 133.5                                          # okların orta çizgiden uzaklığı

def ok(eksen, govde, taban, uc, egim, r_uc, r_yan):
    """Okun köşeleri: gövde solu, baş solu, uç, baş sağı, gövde sağı (uç: yuvarlanmadan önce)"""
    yarim = abs(uc - taban) / egim
    return [((eksen - govde / 2, taban), 0), ((eksen - yarim, taban), r_yan), ((eksen, uc), r_uc),
            ((eksen + yarim, taban), r_yan), ((eksen + govde / 2, taban), 0)]

def koseler():
    alt = lambda x: DIP - EGIM * abs(x - ORTA)
    yukari = ok(ORTA - YON, 122, 568.3, 397.4, 0.99, 32.7, 23.5)
    asagi = ok(ORTA + YON, 118, 620.2, 804.3, 1.042, 32.6, 25)
    k = [((SOL, UST), 122), ((asagi[0][0][0], UST), 0)] + asagi + [((asagi[-1][0][0], UST), 0)]
    k += [((SAG, UST), 122), ((SAG, alt(SAG)), 90), ((ORTA, DIP), 50)]
    a, b = yukari[-1][0][0], yukari[0][0][0]
    k += [((a, alt(a)), 0)] + yukari[::-1] + [((b, alt(b)), 0), ((SOL, alt(SOL)), 90)]
    return k

def parcalar():
    """Her köşe için (giriş, çıkış, yarıçap, yön, merkez); keskin köşede giriş = çıkış"""
    ks = koseler(); n = len(ks); son = []
    for i, (p, r) in enumerate(ks):
        if r == 0: son.append((p, p, 0, 0, None)); continue
        o, s = ks[i - 1][0], ks[(i + 1) % n][0]
        def birim(q):
            d = math.hypot(q[0] - p[0], q[1] - p[1]); return ((q[0] - p[0]) / d, (q[1] - p[1]) / d)
        u, v = birim(o), birim(s)
        yarim = math.acos(u[0] * v[0] + u[1] * v[1]) / 2
        t = r / math.tan(yarim); h = r / math.sin(yarim)
        w = (u[0] + v[0], u[1] + v[1]); wl = math.hypot(*w)
        son.append(((p[0] + u[0] * t, p[1] + u[1] * t), (p[0] + v[0] * t, p[1] + v[1] * t), r,
                    1 if u[0] * v[1] - u[1] * v[0] < 0 else 0, (p[0] + w[0] / wl * h, p[1] + w[1] / wl * h)))
    return son

def yol():
    f = lambda q: f"{q[0]:.2f} {q[1]:.2f}"
    s = ""
    for i, (a, b, r, yon, _) in enumerate(parcalar()):
        s += ("M" if i == 0 else "L") + f(a)
        if r: s += f"A{r} {r} 0 0 {yon} {f(b)}"
    return s + "Z"

def cokgen():
    n = []
    for a, b, r, yon, m in parcalar():
        n.append(a)
        if not r: continue
        t0, t1 = math.atan2(a[1] - m[1], a[0] - m[0]), math.atan2(b[1] - m[1], b[0] - m[0])
        d = (t1 - t0 + math.pi) % (2 * math.pi) - math.pi
        n += [(m[0] + r * math.cos(t0 + d * i / 48), m[1] + r * math.sin(t0 + d * i / 48)) for i in range(1, 49)]
    return n

def ciz(S=1024, tam=False, Q=8):
    from PIL import Image, ImageDraw, ImageFilter
    oran = S / 1024
    x0, boy = (0, S) if tam else (100 * oran, 824 * oran)
    def maske(cizim):
        m = Image.new("L", (S * Q, S * Q), 0); cizim(ImageDraw.Draw(m)); return m.resize((S, S), Image.BOX)
    img = Image.new("RGBA", (S, S), ZEMIN + (255,) if tam else (0, 0, 0, 0))
    if not tam:
        kare = lambda dy: maske(lambda d: d.rounded_rectangle([v * Q for v in (x0, x0 + dy, x0 + boy, x0 + boy + dy)], 185 * oran * Q, fill=255))
        golge = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        golge.putalpha(kare(14 * oran).point(lambda a: a * 110 // 255))
        img.alpha_composite(golge.filter(ImageFilter.GaussianBlur(18 * oran)))
        z = Image.new("RGBA", (S, S), ZEMIN + (0,)); z.putalpha(kare(0)); img.alpha_composite(z)
    k = boy / K
    b = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    b.putalpha(maske(lambda d: d.polygon([((x0 + x * k) * Q, (x0 + y * k) * Q) for x, y in cokgen()], fill=255)))
    img.alpha_composite(b)
    return img.convert("RGB") if tam else img

if __name__ == "__main__":
    out = sys.argv[1]
    if out.endswith(".svg"):
        renk = "#%02x%02x%02x" % ZEMIN
        open(out, "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {K} {K}"><rect width="{K}" height="{K}" fill="{renk}"/><path fill="#fff" d="{yol()}"/></svg>\n')
    else:
        ciz(tam="--tam" in sys.argv).save(out)
