#!/usr/bin/env python3
"""Matières du sol et des falaises de la Bretagne, tirées de photos Poly Haven (CC0).

Chaque image tient en une seule lecture dans le shader (shaders/bretagne_roche.gdshaderinc, terrain_bretagne) :
r = clarté (moyenne 0,5, grandes taches retirées pour que la répétition ne se voie pas), g = teinte, b et a = relief.
    roche_bloc    blocs et diaclases, 5,7 m photographiés   g : froid -> chaud (oxydation)
    roche_paroi   paroi fissurée, 8 m, lue en grand         g : idem
    herbe         gazon ras, 2 m                            g : vert -> paille
    sol_cote      gazon troué de cailloux vu d'en haut, 15 m g : herbe -> caillou et terre nue

python3 tools/bretagne_matieres_tex.py DOSSIER_PHOTOS   (télécharge ce qui manque, écrit assets/textures/bretagne/matieres)
"""
import os
import sys
import urllib.request

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "assets", "textures", "bretagne", "matieres")
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{0}/{0}_{1}_2k.jpg"
# nom : (photo, taille, rayon des taches retirées en part d'image, écart type voulu de la clarté, teinte)
MATIERES = {
    "roche_bloc": ("marble_cliff_03", 1024, 0.16, 0.17, "chaud"),
    "roche_paroi": ("marble_cliff_06", 1024, 0.20, 0.17, "chaud"),
    "herbe": ("leafy_grass", 1024, 0.10, 0.17, "paille"),
    "sol_cote": ("coast_sand_rocks_02", 1024, 0.25, 0.15, "nu"),
}


def photo(dossier, nom, sorte):
    f = os.path.join(dossier, "%s_%s_2k.jpg" % (nom, sorte))
    if not os.path.exists(f):
        req = urllib.request.Request(URL.format(nom, sorte), headers={"User-Agent": "asset-fetch"})
        with urllib.request.urlopen(req) as r, open(f, "wb") as o:
            o.write(r.read())
    return Image.open(f).convert("RGB")


def etale(x):
    """0..1 entre les centiles 3 et 97."""
    a, b = np.percentile(x, (3, 97))
    return np.clip((x - a) / (b - a), 0.0, 1.0)


def main():
    dossier = sys.argv[1]
    os.makedirs(SORTIE, exist_ok=True)
    for nom, (src, n, rayon, ecart, teinte) in MATIERES.items():
        c = np.asarray(photo(dossier, src, "diff").resize((n, n), Image.LANCZOS), np.float32) / 255.0
        nor = np.asarray(photo(dossier, src, "nor_gl").resize((n, n), Image.LANCZOS), np.float32) / 255.0
        lum = np.log(c @ np.array([0.299, 0.587, 0.114], np.float32) + 0.02)
        lum -= gaussian_filter(lum, rayon * n, mode="wrap") * 0.85
        lum = (lum - lum.mean()) / lum.std()
        r = np.clip(0.5 + ecart * lum, 0.0, 1.0)
        if teinte == "chaud":
            t = (c[..., 0] - c[..., 2]) / (c.sum(-1) + 0.05)
        else:
            t = (c[..., 0] - c[..., 1]) / (c.sum(-1) + 0.05)
        t = etale(gaussian_filter(t, 1.0, mode="wrap"))
        im = np.dstack([r, t, nor[..., 0], nor[..., 1]])
        Image.fromarray((im * 255.0 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(SORTIE, nom + ".png"))
        print(nom, "clarté", r.mean().round(3), "teinte", t.mean().round(3), "relief", nor[..., :2].std().round(3))


main()
