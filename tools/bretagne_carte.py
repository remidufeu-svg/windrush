"""Met la carte marine de la Bretagne à jour là où le relief a changé.

  python3 tools/bretagne_carte.py avant.bin apres.bin

Les deux grilles viennent de tools/bretagne_retouche.gd (-- --essai) : 1167 x 727 flottants, pas de 4 m,
origine (-2332, -1452). Redessine seulement les zones modifiées, dans bretagne_marine.jpg (1 px par mètre)
et dans ses 60 carrés de 512 m (2 px par mètre). Peut être relancé sans dégât sur la même image.
Date d'avant la réduction de 15 % (tools/bretagne_echelle.py) : l'image couvre désormais 3964,4 x 2468,4 m.
Dépendances : numpy, scipy, Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd

ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui")
LARG, HAUT, PAS = 1167, 727, 4.0
FOND = (13, 24, 42)          # au-delà de 20 m
FONDS = [(-20.0, (20, 36, 59)), (-10.0, (29, 50, 79)), (-5.0, (38, 69, 100)), (-2.0, (52, 91, 124))]
ESTRAN, TERRE, TRAIT, COTE = (54, 75, 72), (52, 53, 58), (104, 146, 186), (214, 226, 232)
SONDE = (150, 172, 200)


def grille(chemin):
    return np.fromfile(chemin, "<f4").reshape(HAUT, LARG)


def zone(avant, apres):
    """Cellules à redessiner : relief changé, élargi de 12 m."""
    return nd.binary_dilation(np.abs(apres - avant) > 0.03, iterations=3)


def bord(t, flou, force):
    """Trait adouci le long de la limite d'un masque."""
    e = np.zeros(t.shape, np.float32)
    e[:, 1:] += t[:, 1:] != t[:, :-1]
    e[1:, :] += t[1:, :] != t[:-1, :]
    return np.clip(nd.gaussian_filter(np.minimum(e, 1.0), flou) * 2.6 * flou, 0, 1) * force


def dessine(h, x0, y0, w, ht, ppm):
    """Rend l'image w x ht dont le coin est au mètre (x0, y0) de la carte."""
    v, u = np.mgrid[0:ht, 0:w].astype(np.float32)
    u = ((u + 0.5) / ppm + x0) / PAS
    v = ((v + 0.5) / ppm + y0) / PAS
    z = nd.map_coordinates(h, [v, u], order=1, mode="nearest")
    # les creux de haut de plage, sans lien avec la mer, restent de la terre
    lab, n = nd.label(z <= 0.4)
    if n:
        mer = nd.minimum(z, lab, np.arange(n + 1)) < -1.0
        z = np.where((z <= 0.4) & ~mer[lab], 0.6, z)
    im = np.empty((ht, w, 3), np.float32)
    im[:] = FOND
    for seuil, c in FONDS:
        im[z > seuil] = c
    im[z > -0.5] = ESTRAN
    # ombrage doux des terres
    lisse = nd.gaussian_filter(h, 1.0)
    gz, gx = np.gradient(lisse, PAS)
    n = np.sqrt(1.0 + gx * gx + gz * gz)
    o = nd.map_coordinates((gx + gz) / n, [v, u], order=1, mode="nearest") * 17.0
    t = z > 0.45
    im[t] = np.clip(np.array(TERRE, np.float32) + np.clip(o[t], -20, 26)[:, None], 0, 255)
    # courbes de niveau et trait de côte, épaisseur constante à l'écran
    for seuil, _ in FONDS:
        k = bord(z > seuil, 0.5, 0.75)
        im += (np.array(TRAIT, np.float32) - im) * k[..., None]
    k = bord(z > 0.4, 0.55 * ppm, 1.0)
    im += (np.array(COTE, np.float32) - im) * k[..., None]
    return im


def sondes(h, m):
    """Points de sonde dans la zone : un tous les 95 m environ, en eau libre."""
    libre = nd.distance_transform_edt(h < -3.0) * PAS
    dedans = nd.distance_transform_edt(m) * PAS
    pris = []
    ys, xs = np.where((libre > 26.0) & (dedans > 16.0))
    ordre = np.random.default_rng(3).permutation(len(ys))
    for i in ordre:
        p = (xs[i] * PAS, ys[i] * PAS)
        if all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 > 95.0 ** 2 for q in pris):
            pris.append(p)
    return pris


def police(taille):
    for f in ("DejaVuSerif.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf", "georgia.ttf"):
        try:
            return ImageFont.truetype(f, taille)
        except OSError:
            pass
    return ImageFont.load_default(taille)


def retouche(chemin, x0, y0, ppm, h, m, pts):
    im = Image.open(chemin).convert("RGB")
    w, ht = im.size
    v, u = np.mgrid[0:ht, 0:w].astype(np.float32)
    k = nd.map_coordinates(m.astype(np.float32), [((v + 0.5) / ppm + y0) / PAS, ((u + 0.5) / ppm + x0) / PAS], order=1, mode="constant")
    k = np.clip(k * 2.0, 0, 1)
    if k.max() <= 0.0:
        return False
    # chiffres de l'ancienne carte coupés par le bord de la zone : on les prend en entier
    a = np.asarray(im).astype(np.float32)
    clair = np.abs(a - np.array(SONDE)).max(2) < 60
    lab, n = nd.label(nd.binary_dilation(clair, iterations=int(2 * ppm)))
    for i, s in enumerate(nd.find_objects(lab), 1):
        if max(s[0].stop - s[0].start, s[1].stop - s[1].start) > 34 * ppm:
            continue
        q = k[s]
        if q.max() > 0.0 and q.min() < 1.0:
            q[lab[s] == i] = 1.0
    b = dessine(h, x0, y0, w, ht, ppm)
    r = Image.fromarray(np.clip(a + (b - a) * k[..., None], 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(r)
    f1, f2 = police(int(16 * ppm)), police(int(10 * ppm))
    for x, y in pts:
        p = ((x - x0) * ppm, (y - y0) * ppm)
        if not (-40 < p[0] < w + 40 and -40 < p[1] < ht + 40):
            continue
        z = -h[int(y / PAS), int(x / PAS)]
        t = str(int(z))
        lt = d.textlength(t, font=f1)
        d.text((p[0] - lt / 2, p[1] - 9 * ppm), t, font=f1, fill=SONDE)
        d.text((p[0] + lt / 2 + ppm, p[1] - 1 * ppm), str(int(z * 10) % 10), font=f2, fill=SONDE)
    r.save(chemin, quality=93, subsampling=0)
    return True


def main():
    avant, apres = grille(sys.argv[1]), grille(sys.argv[2])
    m = zone(avant, apres)
    pts = sondes(apres, m)
    retouche(os.path.join(ICI, "bretagne_marine.jpg"), 0.0, 0.0, 1.0, apres, m, pts)
    n = 0
    for i in range(10):
        for j in range(6):
            n += retouche(os.path.join(ICI, "bretagne_marine_chunks", "c_%d_%d.jpg" % (i, j)), i * 512.0, j * 512.0, 2.0, apres, m, pts)
    print("%d carrés redessinés, %d sondes" % (n, len(pts)))


if __name__ == "__main__":
    main()
