"""Réduction de la Bretagne de 15 % (remi, 25 déc. 2026) : la même déformation que tools/bretagne_echelle.gd.
Tout se resserre de 15 % à l'horizontale, sauf les ZONES bâties, déplacées d'un bloc : le sol y garde sa
taille, donc quais, maisons, phares et château restent posés comme avant. Les hauteurs ne changent pas.
  python3 tools/bretagne_echelle.py point X Z      ancienne position -> nouvelle
  python3 tools/bretagne_echelle.py carte          redessine la carte marine (une seule fois, après git checkout)
Dépendances : numpy, Pillow."""
import glob, os, re, sys
import numpy as np

K = 0.85
# x0, z0, x1, z1 (bloc rigide, un rectangle vide = un point), rayon, ancre x, z, raccord (m)
ZONES = [
    (-625, 850, -90, 1345, 0, -358, 1390, 300),    # bourg et port
    (380, 1186, 380, 1186, 55, 380, 1186, 90),     # maisons du parc à huîtres
    (1610, 330, 1880, 632, 0, 1746, 500, 140),     # île du Port et phare vert
    (-713, -160, -713, -160, 50, -713, -160, 80),  # château
    (-17, -62, -17, -62, 115, -17, -62, 110),      # sémaphore et épave
    (800, -14, 800, -14, 28, 800, -14, 60),        # chapelle
    (-1312, -354, -1312, -354, 35, -1312, -354, 70),   # manoir
    (-987, 42, -987, 42, 95, -987, 42, 90),        # menhirs
    (672, -1120, 672, -1120, 75, 672, -1120, 90),  # fort
    (128, -800, 128, -800, 25, 128, -800, 50),     # phares
    (-1160, -962, -1160, -962, 45, -1160, -962, 60),
    (-2000, -640, -2000, -640, 40, -2000, -640, 60),
    (2016, -704, 2016, -704, 35, 2016, -704, 60),
    (2055, 1008, 2055, 1008, 45, 2055, 1008, 70),  # hameau de l'est
    (-1590, 1035, -1590, 1035, 95, -1590, 1035, 130),  # cimetière de bateaux
]


def _pas(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def neuf(x, z):
    """Ancienne position -> nouvelle."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    reste, sv, sx, sz = np.ones_like(x), np.zeros_like(x), np.zeros_like(x), np.zeros_like(x)
    sud = 1.0 - _pas(1350.0, 1440.0, z)            # la bande sud se raccorde au paysage lointain
    for x0, z0, x1, z1, r, ax, az, b in ZONES:
        d = np.hypot(np.maximum(np.maximum(x0 - x, x - x1), 0), np.maximum(np.maximum(z0 - z, z - z1), 0)) - r
        w = (1.0 - _pas(0.0, b, d)) * sud
        reste = reste * (1.0 - w)
        v = w / (1.0 - w + 1e-6)
        sv, sx, sz = sv + v, sx + v * ax, sz + v * az
    a = 1.0 - reste
    sv = np.maximum(sv, 1e-12)
    return K * x + (1 - K) * a * (x - sx / sv), K * z + (1 - K) * a * (z - sz / sv)


def ancien(x, z):
    """Nouvelle position -> ancienne (point fixe)."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    px, pz = x / K, z / K
    for _ in range(80):
        qx, qz = neuf(px, pz)
        px, pz = px + (x - qx) * 0.9, pz + (z - qz) * 0.9
    return px, pz


if __name__ == "__main__" and len(sys.argv) > 1 and sys.argv[1] == "point":
    print("%.1f %.1f" % tuple(float(v) for v in neuf(float(sys.argv[2]), float(sys.argv[3]))))

if __name__ == "__main__" and sys.argv[1:] == ["carte"]:
    from PIL import Image
    UI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui")
    X0, Z0, W, H, C = -2332.0, -1452.0, 4664.0, 2904.0, 512.0      # emprise dessinée, carrés de 512 m

    def ouvre(p):
        im = Image.open(p)
        return im, np.array(im.convert("RGB"))

    def ecrit(p, im, a):
        Image.fromarray(a).save(p, qtables=im.quantization, subsampling={(1, 1): 0, (2, 1): 1, (2, 2): 2}[im.layer[0][1:3]], optimize=True)

    def refait(im, a, x0, z0, s, lit):
        """a : image dont le pixel (i, j) dessine l'ancien point x0 + i / s ; lit(x, z) : couleur de l'ancienne carte."""
        h, w = a.shape[:2]
        X, Z = np.meshgrid(x0 + (np.arange(w) + 0.5) / s, z0 + (np.arange(h) + 0.5) / s)
        px, pz = X + bil(champ, (X - X0) / 4, (Z - Z0) / 4, 0), Z + bil(champ, (X - X0) / 4, (Z - Z0) / 4, 1)
        m = np.hypot(px - X, pz - Z) > 0.15
        if m.any():
            a[m] = np.clip(np.round(lit(px[m], pz[m])), 0, 255).astype(np.uint8)
        return int(m.sum())

    # écart entre l'ancien point et celui que le pixel montre désormais, tous les 4 m
    gx, gz = np.meshgrid(np.arange(X0, X0 + W + 1, 4.0), np.arange(Z0, Z0 + H + 1, 4.0))
    qx, qz = ancien(gx * K, gz * K)
    champ = np.stack([qx - gx, qz - gz], -1)

    def bil(a, u, v, c=None):
        h, w = a.shape[:2]
        u, v = np.clip(u, 0, w - 1.001), np.clip(v, 0, h - 1.001)
        i, j = u.astype(int), v.astype(int)
        f, g = u - i, v - j
        if c is None:
            f, g = f[:, None], g[:, None]
        else:
            a = a[..., c]
        return (a[j, i] * (1 - f) + a[j, i + 1] * f) * (1 - g) + (a[j + 1, i] * (1 - f) + a[j + 1, i + 1] * f) * g

    p = os.path.join(UI, "bretagne_marine.jpg")
    im, a = ouvre(p)
    src = a.copy()
    print("carte", refait(im, a, X0, Z0, 1.0, lambda x, z: bil(src, x - X0 - 0.5, z - Z0 - 0.5)), "px")
    ecrit(p, im, a)
    # détail : tous les carrés réunis en une seule image
    P = {tuple(map(int, re.findall(r"c_(\d+)_(\d+)", f)[0])): f for f in glob.glob(os.path.join(UI, "bretagne_marine_chunks", "c_*.jpg"))}
    im0 = {k: ouvre(f) for k, f in P.items()}
    s = im0[(0, 0)][1].shape[1] / C
    big = np.zeros((int(round(H * s)) + 2, int(round(W * s)) + 2, 3), np.uint8)
    for (i, j), (im, a) in im0.items():
        y, x = int(round(j * C * s)), int(round(i * C * s))
        b = big[y:y + a.shape[0], x:x + a.shape[1]]
        b[:] = a[:b.shape[0], :b.shape[1]]
    for (i, j), (im, a) in sorted(im0.items()):
        a = a.copy()
        n = refait(im, a, X0 + i * C, Z0 + j * C, s, lambda x, z: bil(big, (x - X0) * s - 0.5, (z - Z0) * s - 0.5))
        if n:
            ecrit(P[(i, j)], im, a)
            print(os.path.basename(P[(i, j)]), n, "px")
