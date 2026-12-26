"""Prolonge la carte marine de Port Gwen à l'ouest et à l'est, pour survoler le large (scripts/ui/forecast.gd).

  python3 tools/bretagne_carte_large.py hauteurs.bin

hauteurs.bin : la grille « hgt » de maps/bretagne/bretagne_data.res (1167 x 727 flottants, pas de 3,4 m).
Écrit dans assets/ui :
  bretagne_marine_ouest.jpg et _est.jpg : 510 m de plus de chaque côté, même dessin que la carte (bretagne_carte.py) ;
  bretagne_sondes.png : six points de sonde du large (42 m de fond), semés par le jeu là où il n'y a que de l'eau.
À relancer si le relief change au bord de la carte. L'unité est le pixel de bretagne_marine.jpg (0,85 m).
Dépendances : numpy, scipy, Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

from bretagne_carte import HAUT, ICI, LARG, PAS, SONDE, dessine, grille, police, sondes

LARGE = 150            # cellules ajoutées de chaque côté : 150 x 3,4 = 510 m
HAUT0 = 1000           # au nord de cette ligne de la carte, les bords ne sont que de l'eau profonde
PPM = 1.5
PROFOND = -42.0


def bruit(n, echelle, graine):
    b = nd.gaussian_filter1d(np.random.default_rng(graine).normal(size=n + 8 * echelle), echelle)[4 * echelle:][:n]
    return b / np.abs(b).max()


def prolonge(bord, graine):
    """Hauteurs au-delà d'un bord (colonne 0 = contre la carte) : le trait de côte ondule un peu, le fond descend."""
    d = np.arange(1, LARGE + 1, dtype=np.float32)
    depart = np.clip(d / 40.0, 0, 1)
    decal = (bruit(LARGE, 14, graine) * 11.0 + bruit(LARGE, 4, graine + 1) * 3.0) * depart
    lisse = nd.gaussian_filter1d(bord, 5.0)
    # la côte : la première terre en venant du sud ; au nord d'elle, le fond rejoint celui du large
    cote = np.where(bord < 0.0)[0].max()
    z = np.arange(HAUT, dtype=np.float32)
    h = np.empty((HAUT, LARGE), np.float32)
    for i in range(LARGE):
        src = z + decal[i]
        a = np.interp(src, z, bord)
        a += (np.interp(src, z, lisse) - a) * min(1.0, d[i] / 25.0)
        t = np.clip(d[i] / 125.0, 0, 1)
        t = t * t * (3 - 2 * t)
        loin = np.clip((cote - src) / 95.0, 0, 1) ** 0.8
        h[:, i] = np.where(a < 0.0, a + (PROFOND - a) * t * loin, a)
    return h


def main():
    g = grille(sys.argv[1])
    grand = np.hstack([prolonge(g[:, 0], 5)[:, ::-1], g, prolonge(g[:, -1], 21)])
    f1, f2 = police(int(16 * PPM)), police(int(10 * PPM))

    def sonde(d, x, y, z):
        t = str(int(z))
        lt = d.textlength(t, font=f1)
        d.text((x - lt / 2, y - 9 * PPM), t, font=f1, fill=SONDE)
        d.text((x + lt / 2 + PPM, y - PPM), str(int(z * 10) % 10), font=f2, fill=SONDE)

    for nom, c0 in (("ouest", 0), ("est", LARGE + LARG)):
        m = np.zeros(grand.shape, bool)
        m[HAUT0 // 4:-1, max(c0, 1):min(c0 + LARGE, grand.shape[1] - 1)] = True   # sondes entières, pas coupées au bord
        # la dernière cellule de la carte tombe sur son bord : décalage d'une demi-cellule négligeable
        w, ht = int(LARGE * PAS * PPM), int((HAUT * PAS - 4 - HAUT0) * PPM)
        im = dessine(grand, c0 * PAS, HAUT0, w, ht, PPM)
        r = Image.fromarray(np.clip(im, 0, 255).astype(np.uint8))
        d = ImageDraw.Draw(r)
        for x, y in sondes(grand, m):
            sonde(d, (x - c0 * PAS) * PPM, (y - HAUT0) * PPM, -grand[int(y / PAS), int(x / PAS)])
        r.save(os.path.join(ICI, "bretagne_marine_%s.jpg" % nom), quality=93, subsampling=0)
        print(nom, r.size)

    a = Image.new("RGBA", (6 * 64, 32), SONDE + (0,))
    d = ImageDraw.Draw(a)
    for i, z in enumerate((41.85, 42.05, 41.95, 42.15, 41.75, 42.25)):
        sonde(d, i * 64 + 28, 16, z)
    a.save(os.path.join(ICI, "bretagne_sondes.png"))


if __name__ == "__main__":
    main()
