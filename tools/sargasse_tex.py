#!/usr/bin/env python3
"""Dessine les textures des sargasses (scripts/world/course_nature.gd, shaders/ocean.gdshader).

    python3 tools/sargasse_tex.py [assets/textures/sargasse]

nappe.png : tapis vu de dessus, 2 m de côté, raccordable (couleur, hauteur dans l'alpha) ; nappe_n.png : relief ;
brins.png : quatre brins détourés côte à côte (feuilles dentées, flotteurs ronds) pour les touffes en volume.
"""
import sys
from pathlib import Path

import cv2
import numpy as np

SS = 2                       # suréchantillonnage
rng = np.random.default_rng(12)
FONCE, CLAIR, OR = (np.array(c, float) for c in ((24, 48, 74), (38, 104, 152), (62, 150, 196)))   # BGR


def feuille(p, a, l, w):
    """Contour d'une feuille en fer de lance, bord légèrement denté."""
    u = np.linspace(0, 1, 11)
    larg = w * np.sin(np.pi * u ** 0.75) * (1 + 0.22 * (np.arange(11) % 2))
    cour = l * 0.12 * np.sin(np.pi * u) * rng.choice([-1, 1])
    d, n = np.array([np.cos(a), np.sin(a)]), np.array([-np.sin(a), np.cos(a)])
    axe = p + np.outer(u * l, d) + np.outer(cour, n)
    return axe, axe + np.outer(larg, n), axe - np.outer(larg, n)


def poly(im, pts, c, fermé=True):
    q = np.round(np.asarray(pts) * 16).astype(np.int32)
    if fermé:
        cv2.fillPoly(im, [q], c, cv2.LINE_AA, 4)
    else:
        cv2.polylines(im, [q], False, c, 1, cv2.LINE_AA, 4)


def brin(cibles, p, a, long, ech, ton):
    """Un brin : tige courbe, feuilles alternées, flotteurs. cibles : [(image, decalage)] pour le raccord des bords."""
    n = int(long / (7.0 * ech))
    tige, courbe = [np.array(p, float)], rng.uniform(-0.09, 0.09)
    for _ in range(n):
        a += courbe + rng.normal(0, 0.07)
        tige.append(tige[-1] + 7.0 * ech * np.array([np.cos(a), np.sin(a)]))
    tige = np.array(tige)
    ops = []
    for i in range(1, n + 1):
        d = tige[i] - tige[i - 1]
        ai = np.arctan2(d[1], d[0])
        k = 1.0 - 0.45 * i / n
        for s in ((1, -1) if rng.random() < 0.55 else (rng.choice([-1, 1]),)):
            c = (FONCE + (CLAIR - FONCE) * rng.uniform(0.35, 1.0)) * ton
            if rng.random() < 0.16:
                c = OR * ton * rng.uniform(0.85, 1.05)
            axe, g, dr = feuille(tige[i], ai + s * rng.uniform(0.5, 1.15), rng.uniform(15, 27) * ech * k, rng.uniform(2.0, 3.3) * ech * k)
            ops.append(("f", axe, g, dr, c))
        if rng.random() < 0.5:
            s = rng.choice([-1, 1])
            q = tige[i] + rng.uniform(4, 8) * ech * np.array([np.cos(ai + s * 1.3), np.sin(ai + s * 1.3)])
            ops.append(("b", q, rng.uniform(2.3, 3.7) * ech, OR * ton * rng.uniform(0.85, 1.15), tige[i]))
    for im, o in cibles:
        poly(im, tige + o, (*(FONCE * 1.1 * ton), 255), False)
        for op in ops:
            if op[0] == "f":
                _, axe, g, dr, c = op
                poly(im, np.vstack([g, axe[::-1]]) + o, (*np.clip(c * 1.12, 0, 255), 255))
                poly(im, np.vstack([dr, axe[::-1]]) + o, (*(c * 0.8), 255))
                poly(im, axe + o, (*np.clip(c * 1.35, 0, 255), 255), False)
            else:
                _, q, r, c, t = op
                poly(im, [t + o, q + o], (*(c * 0.6), 255), False)
                for rr, dc, dd in ((r, 0.62, 0.0), (r * 0.82, 1.0, -0.12), (r * 0.36, 1.45, -0.36)):
                    ctr = np.round((q + o + dd * r) * 16).astype(int)
                    cv2.circle(im, tuple(int(v) for v in ctr), int(rr * 16), (*np.clip(c * dc, 0, 255), 255), -1, cv2.LINE_AA, 4)


def nappe(taille=1024, couches=9, par_couche=75):
    n = taille * SS
    coul = np.full((n, n, 3), FONCE * 0.35, np.float32)
    haut = np.zeros((n, n), np.float32)
    # amas : les brins se serrent par paquets, avec des creux entre eux
    amas = rng.uniform(0, n, (26, 2))
    for k in range(couches):
        im = np.zeros((n, n, 4), np.uint8)
        for _ in range(par_couche):
            c = amas[rng.integers(len(amas))] if rng.random() < 0.3 + 0.07 * k else rng.uniform(0, n, 2)
            p = (c + rng.normal(0, n * 0.05, 2)) % n
            cibles = [(im, np.array([x, y]) * n) for x in (-1, 0, 1) for y in (-1, 0, 1)
                      if -300 < p[0] + x * n < n + 300 and -300 < p[1] + y * n < n + 300]
            brin(cibles, p, rng.uniform(0, 2 * np.pi), rng.uniform(90, 190) * SS, SS * 1.15, rng.uniform(0.7, 1.12) * (0.7 + 0.35 * k / couches))
        m = im[..., 3:].astype(np.float32) / 255
        # chaque couche fait de l'ombre sur celles du dessous
        o = np.roll(m[..., 0], (5 * SS, 4 * SS), (0, 1))
        o = cv2.GaussianBlur(np.tile(o, (3, 3))[n - 64:2 * n + 64, n - 64:2 * n + 64], (0, 0), 3.5 * SS)[64:-64, 64:-64]
        coul *= (1 - 0.5 * o)[..., None]
        coul = coul * (1 - m) + im[..., :3] * m
        clarte = im[..., :3].max(2) / 255.0
        haut = haut * (1 - m[..., 0]) + (((k + 1) / couches) * 0.86 + 0.14 * clarte) * m[..., 0]
    r = lambda x: cv2.resize(x, (taille, taille), interpolation=cv2.INTER_AREA)
    coul, haut = r(coul.astype(np.float32)), r(haut.astype(np.float32))
    g = cv2.GaussianBlur(np.tile(haut, (3, 3)), (0, 0), 1.1)
    dx, dy = (cv2.Sobel(g, cv2.CV_32F, *d)[taille:2 * taille, taille:2 * taille] for d in ((1, 0), (0, 1)))
    nm = np.dstack([-dx * 2.2, dy * 2.2, np.ones_like(dx)])
    nm /= np.linalg.norm(nm, axis=2, keepdims=True)
    return np.dstack([coul, haut * 255]).clip(0, 255).astype(np.uint8), ((nm[..., ::-1] * 0.5 + 0.5) * 255).astype(np.uint8)


def brins(l=256, h=512):
    out = []
    for _ in range(4):
        im = np.zeros((h * SS, l * SS, 4), np.uint8)
        base = np.array([l * SS / 2, h * SS - 10.0])
        for a in (-1.57, -1.57 + 0.17, -1.57 - 0.17):
            brin([(im, np.zeros(2))], base, a + rng.normal(0, 0.05), rng.uniform(330, 440) * SS, SS * 2.3, rng.uniform(0.9, 1.15))
        im = im.astype(np.float32)
        im[..., :3] = np.where(im[..., 3:] > 0, im[..., :3], CLAIR * 0.8)
        out.append(cv2.resize(im, (l, h), interpolation=cv2.INTER_AREA))
    return np.hstack(out).clip(0, 255).astype(np.uint8)


if __name__ == "__main__":
    d = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/textures/sargasse")
    d.mkdir(parents=True, exist_ok=True)
    c, n = nappe()
    cv2.imwrite(str(d / "nappe.png"), c)
    cv2.imwrite(str(d / "nappe_n.png"), n)
    cv2.imwrite(str(d / "brins.png"), brins())
