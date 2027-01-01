#!/usr/bin/env python3
"""Dessine la matière de l'écume (shaders/ocean.gdshader, foam_mat), raccordable.

    python3 tools/ecume_tex.py [assets/textures/ocean/ecume.png]

R : ordre de disparition (0 part en premier, 1 tient le plus longtemps), réparti de façon égale : garder R > 1 - c
    laisse exactement la part c de mousse. Des trous ronds de toutes tailles s'ouvrent, se touchent, et il ne reste
    que des filets rompus : ce que fait la vraie mousse, sans cellules régulières.
V : relief du bouillon (mousse épaisse). B : grandes plaques, pour déchirer la nappe.
"""
import sys

import cv2
import numpy as np

N = 1024
rng = np.random.default_rng(21)


def bruit(beta, lo=1.0, hi=N / 2):
    """Bruit raccordable de spectre 1/f^beta entre lo et hi cycles par image, écart type 1."""
    f = np.hypot(np.fft.fftfreq(N)[:, None], np.fft.fftfreq(N)[None]) * N
    a = np.where((f >= lo) & (f <= hi), np.maximum(f, 1.0) ** -beta, 0.0)
    x = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * a).real
    return (x / x.std()).astype(np.float32)


def rang(x):
    """Répartition égale entre 0 et 1."""
    r = np.empty(N * N, np.float32)
    r[np.argsort(x, axis=None)] = np.linspace(0, 1, N * N, dtype=np.float32)
    return r.reshape(N, N)


def tordre(x, px, beta=1.7, lo=2.0):
    y, c = np.mgrid[0:N, 0:N].astype(np.float32)
    return cv2.remap(x, c + bruit(beta, lo) * px, y + bruit(beta, lo) * px, cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)


def trous(n, r0, r1, expo):
    """Distance au trou le plus proche, rapportée à sa taille : les gros trous mangent les petits."""
    d = np.full((N, N), 9.0, np.float32)
    u = rng.random(n)
    r = (r0 ** -expo + u * (r1 ** -expo - r0 ** -expo)) ** (-1.0 / expo)
    for q in np.sort(r)[::-1]:
        cx, cy = rng.uniform(0, N, 2)
        w = int(min(q * 4.0, N / 2 - 1))
        xs, ys = np.arange(int(cx) - w, int(cx) + w + 1), np.arange(int(cy) - w, int(cy) + w + 1)
        a, e = rng.uniform(0, np.pi), rng.uniform(0.72, 1.0)
        dx, dy = (xs - cx)[None], (ys - cy)[:, None]
        k = np.hypot((dx * np.cos(a) + dy * np.sin(a)) * e, (dy * np.cos(a) - dx * np.sin(a)) / e) / q
        ix = np.ix_(ys % N, xs % N)
        d[ix] = np.minimum(d[ix], k)
    return d


gros = tordre(trous(900, 9, 95, 1.5), 9.0)
fins = tordre(trous(9000, 3.0, 16, 1.6), 3.0)
plaques = bruit(1.5, 2, 40)
# filets entre les gros trous, percés de petites bulles, rompus par plaques
r = rang(np.log(gros + 0.05) + 0.30 * np.log(fins + 0.08) + 0.17 * plaques + 0.05 * bruit(0.8, 60))
# bouillon : bosses rondes serrées et grain
v = rang(0.8 * np.log(tordre(trous(2600, 7, 40, 1.4), 6.0) + 0.1) * -1.0 + 0.55 * bruit(1.1, 6, 120) + 0.25 * bruit(0.3, 90, 400))
b = rang(bruit(1.35, 2, 90))
out = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/ocean/ecume.png"
cv2.imwrite(out, (np.dstack([b, v, r]) * 255).round().astype(np.uint8))
