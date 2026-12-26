#!/usr/bin/env python3
"""Textures de la lande de la Bretagne (assets/textures/bretagne/cotes), lues par terrain_bretagne.gdshader,
fourre.gdshader et scripts/world/bretagne/cotes.gd. Elles ne dépendent pas du relief : inutile de les refaire
quand une île change. Les refaire : python3 tools/bretagne_cotes_tex.py   (numpy et Pillow, 10 s)

cote_carte.png : toute la map (même cadre que splat_rect)
  r = nuance de la parcelle, g = distance au talus (0 à 12 m), b = fourrés, a = présence des champs
cote_detail.png : motif raccordable
  r = relief des touffes, g et b = pente de ce relief (x, z), a = taches larges
"""
import os
import numpy as np
from PIL import Image

RECT = (-1983.9, -1235.9, 3967.8, 2471.8)      # splat_rect des matières de la Bretagne
W, H = 1536, 957
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "bretagne", "cotes")
rng = np.random.default_rng(1951)


def bruit(h, w, cell, octaves=4, gain=0.5):
    """Bruit fractal raccordable, ramené à 0..1 par rang (répartition uniforme)."""
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    for _ in range(octaves):
        nx, ny = max(int(round(w / cell)), 1), max(int(round(h / cell)), 1)
        g = rng.random((ny, nx), dtype=np.float32)
        u, v = xx * nx / w, yy * ny / h
        i, j = u.astype(int), v.astype(int)
        fu, fv = u - i, v - j
        fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
        i1, j1 = (i + 1) % nx, (j + 1) % ny
        out += amp * ((g[j, i] * (1 - fu) + g[j, i1] * fu) * (1 - fv) + (g[j1, i] * (1 - fu) + g[j1, i1] * fu) * fv)
        amp *= gain
        cell /= 2.03
        if cell < 1.5:
            break
    r = np.empty(out.size, np.float32)
    r[np.argsort(out, axis=None)] = np.linspace(0, 1, out.size, dtype=np.float32)
    return r.reshape(h, w)


def pas(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def carte():
    m = RECT[2] / W                              # mètres par pixel
    z, x = np.mgrid[0:H, 0:W].astype(np.float32) * m
    # parcelles : Voronoï étiré et tourné, bords gauchis
    wx = (bruit(H, W, 170 / m, 3) - 0.5) * 95
    wz = (bruit(H, W, 170 / m, 3) - 0.5) * 70
    u = (0.94 * (x + wx) - 0.34 * (z + wz)) / 105 + 20
    v = (0.34 * (x + wx) + 0.94 * (z + wz)) / 68 + 5
    n = 90
    ox, oy, ton = (rng.random((n, n), dtype=np.float32) for _ in range(3))
    iu, iv = np.floor(u).astype(int), np.floor(v).astype(int)
    d1 = np.full(u.shape, 9.0, np.float32)
    d2 = d1.copy()
    best = np.zeros_like(d1)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            a, b = (iv + dy) % n, (iu + dx) % n
            d = np.hypot(iu + dx + ox[a, b] * 0.8 + 0.1 - u, iv + dy + oy[a, b] * 0.8 + 0.1 - v)
            near = d < d1
            d2 = np.where(near, d1, np.minimum(d2, d))
            best = np.where(near, ton[a, b], best)
            d1 = np.where(near, d, d1)
    bord = np.clip((d2 - d1) * 80 / 12, 0, 1)
    champs = pas(0.50, 0.60, bruit(H, W, 330 / m, 3))
    # fourrés : grandes nappes déchiquetées, quelques clairières
    f = 0.55 * bruit(H, W, 150 / m, 5, 0.55) + 0.45 * bruit(H, W, 42 / m, 4, 0.6)
    four = np.clip(f, 0, 1)
    im = np.stack([best, bord, four, champs], -1)
    Image.fromarray((im * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "cote_carte.png"))


def detail():
    n = 512
    # coussins de végétation : cellules rondes de deux tailles, plus un grain fin
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    def coussins(k):
        c = n / k
        ox, oy, ht = (rng.random((k, k), dtype=np.float32) for _ in range(3))
        i, j = (xx / c).astype(int), (yy / c).astype(int)
        out = np.zeros((n, n), np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                a, b = (j + dy) % k, (i + dx) % k
                d = np.hypot(i + dx + ox[a, b] - xx / c, j + dy + oy[a, b] - yy / c)
                out = np.maximum(out, np.sqrt(np.clip(1 - (d / 0.85) ** 2, 0, 1)) * (0.45 + 0.55 * ht[a, b]))
        return out
    h = 0.55 * coussins(20) + 0.30 * coussins(47) + 0.15 * bruit(n, n, 9, 2)
    h = (h - h.min()) / (h.max() - h.min())
    gx = (np.roll(h, 1, 1) - np.roll(h, -1, 1)) * 3.2
    gz = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * 3.2
    im = np.stack([h, np.clip(gx * 0.5 + 0.5, 0, 1), np.clip(gz * 0.5 + 0.5, 0, 1), bruit(n, n, 150, 5, 0.6)], -1)
    Image.fromarray((im * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "cote_detail.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    carte()
    detail()
