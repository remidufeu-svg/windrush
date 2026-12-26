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
DEMI_L = 52.0            # demi-longueur (z)
PLAFOND = 15.0
TOIT = 24.0
ETAGE = 27.0             # dessus du second étage du toit
FOND = -12.0
PUITS = (10.0, 6.0, 4.2)  # trou de bombe dans le toit : x, z, rayon
MURS = [TRAVEE * (i - ALVEOLES / 2) for i in range(ALVEOLES + 1)]


def volume():
    lx = MURS[-1] + MUR
    m = bk.Volume((-lx - 2.5, -3.0, -DEMI_L - 4.0), (lx + 2.5, 35.0, DEMI_L + 4.0), 71)
    for x in MURS:
        m.plus(m.boite((x - MUR, -9, -DEMI_L), (x + MUR, PLAFOND + 1, DEMI_L)))
        g = 0 if x == MURS[0] else QUAI
        d = 0 if x == MURS[-1] else QUAI
        m.plus(m.boite((x - MUR - g, -9, -DEMI_L + 1.0), (x + MUR + d, QUAI_Y, DEMI_L - 1.0)))
        # contreforts des façades, en deux ressauts, jusque sous la corniche
        for s in (-1, 1):
            for large, avance, y in ((0.9, 2.6, 8.5), (0.5, 1.7, TOIT - 2.0)):
                a, b = sorted((s * (DEMI_L - 1.4), s * (DEMI_L + avance)))
                m.plus(m.boite((x - MUR - large, -9, a), (x + MUR + large, y, b)))
    m.plus(m.boite((-lx, PLAFOND, -DEMI_L), (lx, TOIT, DEMI_L)))
    # linteau puis corniche en surplomb, second étage de dalle en retrait
    m.plus(m.boite((-lx - 0.6, PLAFOND + 1.2, -DEMI_L - 0.9), (lx + 0.6, PLAFOND + 2.8, DEMI_L + 0.9)))
    m.plus(m.boite((-lx - 1.6, TOIT - 2.6, -DEMI_L - 2.4), (lx + 1.6, TOIT, DEMI_L + 2.4)))
    m.plus(m.boite((-37, TOIT - 0.3, -44), (37, ETAGE, 38)))
    # poutres de plafond
    for z in np.arange(-46, 47, 9.2):
        m.plus(m.boite((-lx, PLAFOND - 0.55, z - 0.6), (lx, PLAFOND + 0.5, z + 0.6)))
    # dalles pare-bombes : longrines puis poutres espacées
    for x in np.arange(-33, 34, 11.0):
        m.plus(m.boite((x - 0.7, ETAGE - 0.3, -40), (x + 0.7, ETAGE + 1.1, 32)))
    for z in np.arange(-39.4, 32, 2.9):
        m.plus(m.boite((-35, ETAGE + 0.9, z - 0.8), (35, ETAGE + 2.2, z + 0.8)))
    # tours de tir sur le toit, une par façade, en diagonale
    for x, z in ((-31.0, -46.5), (31.0, 46.5)):
        m.plus(m.boite((x - 6.5, TOIT - 0.3, z - 5.5), (x + 6.5, 31.0, z + 5.5)), m.boite((x - 7.3, 29.8, z - 6.3), (x + 7.3, 31.2, z + 6.3)))
        m.moins(m.boite((x - 5.0, 26.6, z - 4.0), (x + 5.0, 29.4, z + 4.0)), m.boite((x - 8, 27.8, z - 3.4), (x + 8, 28.7, z + 3.4)),
                m.boite((x - 4.4, 27.8, z - 7), (x + 4.4, 28.7, z + 7)))
    # portes et saignées des vannes, dans les murs, des deux côtés
    for x in MURS[1:-1]:
        for z in (-22.0, 20.0):
            m.moins(m.boite((x - 3, QUAI_Y, z - 1.1), (x + 3, QUAI_Y + 2.6, z + 1.1)))
    for z in (-41.0, -14.0, 14.0, 41.0):
        for s in (-1, 1):
            a, b = sorted((s * (lx - 0.6), s * (lx + 2)))
            m.moins(m.boite((a, 12.5, z - 2.6), (b, 17.5, z + 2.6)))
    # ruine : trou de bombe, angle emporté, linteau ébréché, poutres du toit tombées
    x, z, r = PUITS
    m.casser(m.tube(x, z, r, 9, 40), 0.9)
    m.casser(m.tube(x + 1.5, z - 1.0, r + 2.8, ETAGE + 0.6, 40), 1.2)
    m.casser(m.plan((-0.72, -0.62, 0.55), -61.2), 1.4)
    m.casser(m.plan((0.80, -0.55, -0.42), -59.3), 1.3)
    m.casser(m.tube(-24, 24, 7, ETAGE + 0.5, 30), 1.3)
    for cx, cz, cr in ((-13, -54, 2.6), (24, -54.3, 3.2), (6, 54.4, 3.0), (-30, 54.2, 2.4)):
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
    v, n, c, ix = bk.finir(volume(), 80000, 190)
    c[:, 0] *= penombre(v)
    for x in MURS:
        a, b, i = socle(x - MUR, x + MUR, -DEMI_L, DEMI_L)
        ix = np.concatenate([ix, i + len(v)])
        v, n = np.concatenate([v, a]), np.concatenate([n, b])
        c = np.concatenate([c, np.tile([0.5, 0.0, 0.0, 1.0], (len(a), 1))])
    bk.glb(dossier / "base.glb", "base", v, n, c, ix)
    print(len(v), "sommets,", len(ix) // 3, "triangles, de", v.min(0).round(2), "a", v.max(0).round(2))
