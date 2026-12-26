"""Efface le contour de la zone TIDE BULL incrusté dans la carte marine de Bretagne (remi 25 déc.).
Le jeu ne dessine la zone que pendant le TIDE BULL CHALLENGE (forecast.gd, _paint_tide_bretagne).
Usage : python3 tools/carte_sans_tide_bull.py   (pip install opencv-python-headless numpy pillow)
À relancer si la carte est régénérée avec le contour ; sans effet sur une image déjà propre."""
import glob, os, re
import cv2
import numpy as np
from PIL import Image

UI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui")
X0, Z0, W, H = -1982.2, -1234.2, 3964.4, 2468.4     # ForecastPanel.PORZ_RECT
CHUNK_M = 435.2                                     # ForecastPanel.CHUNK_M
ZONE = [(442.0, -564.4), (863.6, -625.6), (945.2, -394.4), (523.6, -326.4)]   # TideBullParcours.ZONE


def clean(path, x0, z0, w_m):
    src = Image.open(path)
    a = np.array(src.convert("RGB"))
    s = a.shape[1] / w_m     # pixels par mètre
    pts = np.array([[(x - x0) * s, (z - z0) * s] for x, z in ZONE])
    band = np.zeros(a.shape[:2], np.uint8)
    cv2.polylines(band, [np.round(pts).astype(np.int32)], True, 255, int(round(8 * s)))
    if not band.any():
        return
    r, b = a[..., 0].astype(int), a[..., 2].astype(int)
    line = ((band > 0) & (r - b > 0)).astype(np.uint8)     # trait ocre, sur une mer toujours bleue
    if line.sum() < 20:
        return
    # le JPEG bave d'un bloc de chrominance autour du trait
    k = int(round(3 * s)) * 2 + 1
    mask = cv2.dilate(line, np.ones((k, k), np.uint8))
    out = cv2.inpaint(a, mask, 3, cv2.INPAINT_TELEA)
    # halo restant : tout ce qui est presque la couleur du grand fond le redevient exactement
    halo = cv2.dilate(line, np.ones((61, 61), np.uint8)) > 0
    around = (cv2.dilate(line, np.ones((121, 121), np.uint8)) > 0) & ~halo
    deep = np.median(a[around & (a[..., 2] < 50)], axis=0)
    out[halo & (np.abs(out.astype(int) - deep).max(axis=2) <= 9)] = deep
    # mêmes tables de quantification : le reste de l'image ne bouge pratiquement pas
    q, sub = src.quantization, src.layer[0][1:3]
    Image.fromarray(out).save(path, qtables=q, subsampling={(1, 1): 0, (2, 1): 1, (2, 2): 2}[sub], optimize=True)
    print(os.path.relpath(path, UI), int(line.sum()), "px")


clean(os.path.join(UI, "bretagne_marine.jpg"), X0, Z0, W)
for p in sorted(glob.glob(os.path.join(UI, "bretagne_marine_chunks", "c_*.jpg"))):
    i, j = map(int, re.findall(r"c_(\d+)_(\d+)", p)[0])
    cx, cz = X0 + i * CHUNK_M, Z0 + j * CHUNK_M
    clean(p, cx, cz, min(CHUNK_M, X0 + W - cx))
