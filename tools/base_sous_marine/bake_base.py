#!/usr/bin/env python3
"""Fabrique la base sous-marine abandonnée de la Bretagne (assets/bretagne/base_sous_marine/base.glb).

Même méthode que les blockhaus (tools/bunkers/bake_bunkers.py : volume, érosion, cassures, fers à béton).

  pip install numpy scipy scikit-image fast-simplification
  python3 tools/base_sous_marine/bake_base.py assets/bretagne/base_sous_marine

Repère : mètres, y = 0 au niveau de la mer, les alvéoles traversent le bloc selon Z. Les cotes ci-dessous
sont reprises dans scripts/world/bretagne/base_sous_marine.gd : à changer aux deux endroits.
COLOR : comme les blockhaus ; r (occlusion) tombe presque à zéro au fond des alvéoles.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bunkers"))
import bake_bunkers as bk  # noqa: E402

bk.PAS = 0.25
ALVEOLES = 4
TRAVEE = 20.0            # d'axe en axe des murs
MUR = 1.5                # demi-épaisseur
QUAI = 1.4               # largeur du quai le long de chaque mur
QUAI_Y = 1.3
DEMI_L = 40.0            # demi-longueur (z)
PLAFOND = 12.0
TOIT = 16.6
FOND = -12.0
PUITS = (10.0, 6.0, 4.2)  # trou de bombe dans le toit : x, z, rayon
MURS = [TRAVEE * (i - ALVEOLES / 2) for i in range(ALVEOLES + 1)]


def volume():
    lx = MURS[-1] + MUR
    m = bk.Volume((-lx - 2.5, -3.0, -DEMI_L - 3.0), (lx + 2.5, 21.5, DEMI_L + 3.0), 71)
    for x in MURS:
        m.plus(m.boite((x - MUR, -9, -DEMI_L), (x + MUR, PLAFOND + 1, DEMI_L)))
        g = 0 if x == MURS[0] else QUAI
        d = 0 if x == MURS[-1] else QUAI
        m.plus(m.boite((x - MUR - g, -9, -DEMI_L + 1.0), (x + MUR + d, QUAI_Y, DEMI_L - 1.0)))
        # contreforts des façades
        for s in (-1, 1):
            m.plus(m.boite((x - MUR - 0.4, -9, min(s * 38.6, s * 41.0)), (x + MUR + 0.4, PLAFOND + 2.5, max(s * 38.6, s * 41.0))))
    m.plus(m.boite((-lx, PLAFOND, -DEMI_L), (lx, TOIT, DEMI_L)))
    m.plus(m.boite((-lx - 0.8, 14.4, -DEMI_L - 1.4), (lx + 0.8, 15.8, DEMI_L + 1.4)))
    # poutres de plafond
    for z in np.arange(-34, 35, 8.5):
        m.plus(m.boite((-lx, PLAFOND - 0.55, z - 0.6), (lx, PLAFOND + 0.5, z + 0.6)))
    # dalles pare-bombes : longrines puis poutres espacées
    for x in np.arange(-36, 37, 12.0):
        m.plus(m.boite((x - 0.7, TOIT - 0.3, -30), (x + 0.7, 17.7, 24)))
    for z in np.arange(-29.4, 24, 2.6):
        m.plus(m.boite((-38, 17.5, z - 0.75), (38, 18.8, z + 0.75)))
    # poste de tir sur le toit
    m.plus(m.boite((-34, TOIT - 0.3, 28), (-24, 20.0, 37)))
    m.moins(m.boite((-32.8, 17.2, 29.2), (-25.2, 19.0, 35.8)), m.boite((-35, 18.0, 30.5), (-23, 18.7, 34.5)))
    # portes et saignées des vannes, dans les murs, des deux côtés
    for x in MURS[1:-1]:
        for z in (-22.0, 20.0):
            m.moins(m.boite((x - 3, QUAI_Y, z - 1.1), (x + 3, QUAI_Y + 2.6, z + 1.1)))
    for z in (-33.0, -8.0, 14.0):
        for s in (-1, 1):
            a, b = sorted((s * (lx - 0.6), s * (lx + 2)))
            m.moins(m.boite((a, 4.5, z - 2.2), (b, 8.5, z + 2.2)))
    # ruine : trou de bombe, angle emporté, linteau ébréché, poutres du toit tombées
    x, z, r = PUITS
    m.casser(m.tube(x, z, r, 9, 30), 0.9)
    m.casser(m.tube(x + 1.5, z - 1.0, r + 2.8, 17.3, 30), 1.2)
    m.casser(m.plan((-0.72, -0.62, 0.55), -50.5), 1.4)
    m.casser(m.plan((0.80, -0.55, -0.42), -50.0), 1.3)
    m.casser(m.tube(-27, 22, 7, 17.2, 19.5), 1.3)
    for cx, cz, cr in ((-13, -42, 2.4), (24, -42.3, 3.0), (6, 42.4, 2.8), (-30, 42.2, 2.2)):
        m.casser(np.sqrt((m.x - cx) ** 2 + (m.y - PLAFOND - 0.6) ** 2 + (m.z - cz) ** 2) - cr, 0.8)
    m.user(0.8)
    return m


def penombre(p):
    """Jour qui reste au point p dans une alvéole : entrées, puis trou du toit. 1 dehors."""
    dedans = (np.abs(p[:, 0]) < MURS[-1] - MUR + 0.05) & (p[:, 1] < PLAFOND + 0.6) & (np.abs(p[:, 2]) < DEMI_L - 0.2)
    jour = 0.05 + 0.95 * np.exp(-np.maximum(DEMI_L - np.abs(p[:, 2]) - 1.0, 0) / 8.0)
    x, z, r = PUITS
    ici = np.abs(p[:, 0] - x) < TRAVEE / 2 - MUR + 0.1
    d = np.hypot(p[:, 0] - x, p[:, 2] - z)
    jour = np.maximum(jour, ici * 0.75 * np.exp(-np.maximum(d - r, 0) / 6.0))
    return np.where(dedans, jour, 1.0)


def socle(x0, x1, z0, z1):
    """Fondation simple, sous l'eau, jusqu'au fond."""
    v, n, ix = [], [], []
    for a, b, q in (((x0, z0), (x1, z0), (0, 0, -1)), ((x1, z0), (x1, z1), (1, 0, 0)),
                    ((x1, z1), (x0, z1), (0, 0, 1)), ((x0, z1), (x0, z0), (-1, 0, 0))):
        o = len(v)
        v += [(a[0], FOND, a[1]), (b[0], FOND, b[1]), (b[0], -2.7, b[1]), (a[0], -2.7, a[1])]
        n += [q] * 4
        ix += [o, o + 2, o + 1, o, o + 3, o + 2]
    return np.array(v, float), np.array(n, float), np.array(ix, np.uint32)


if __name__ == "__main__":
    dossier = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/bretagne/base_sous_marine")
    dossier.mkdir(parents=True, exist_ok=True)
    v, n, c, ix = bk.finir(volume(), 62000, 170)
    c[:, 0] *= penombre(v)
    for x in MURS:
        a, b, i = socle(x - MUR, x + MUR, -DEMI_L, DEMI_L)
        ix = np.concatenate([ix, i + len(v)])
        v, n = np.concatenate([v, a]), np.concatenate([n, b])
        c = np.concatenate([c, np.tile([0.5, 0.0, 0.0, 1.0], (len(a), 1))])
    bk.glb(dossier / "base.glb", "base", v, n, c, ix)
    print(len(v), "sommets,", len(ix) // 3, "triangles, de", v.min(0).round(2), "a", v.max(0).round(2))
