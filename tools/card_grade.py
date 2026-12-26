#!/usr/bin/env python3
"""Accorde entre elles les photos des cartes du menu : même lumière, même contraste, même saturation.

    python3 tools/card_grade.py <dossier des PNG de card_shots> [assets/ui/cards] [jpg ou webp]

Chaque image est ramenée vers les mêmes cibles (moyenne et écart de clarté, vivacité, teinte moyenne), puis
toutes reçoivent la même courbe. Les corrections sont bornées pour ne pas dénaturer un plan.
"""
import sys
from pathlib import Path

import cv2
import numpy as np

# cibles de la série, en Lab (clarté 0..100, couleurs autour de 0)
CLARTE, CONTRASTE, VIVACITE = 59.0, 20.0, 19.0
TEINTE = np.array([-2.5, -13.0])      # bleu de mer, un rien de vert


def mesure(lab):
    l, ab = lab[..., 0], lab[..., 1:]
    return l.mean(), l.std(), np.linalg.norm(ab, axis=2).mean(), ab.reshape(-1, 2).mean(0)


def accorde(bgr):
    lab = cv2.cvtColor(bgr.astype(np.float32) / 255.0, cv2.COLOR_BGR2LAB)
    m, e, v, t = mesure(cv2.resize(lab, (240, 200), interpolation=cv2.INTER_AREA))
    # clarté : gamma vers la moyenne visée, puis contraste autour d'elle
    l = np.clip(lab[..., 0] / 100.0, 0.0, 1.0)
    g = np.clip(np.log(CLARTE / 100.0) / np.log(m / 100.0), 0.75, 1.4)
    l = l ** (1.0 + (g - 1.0) * 0.85)
    k = np.clip(CONTRASTE / e, 0.85, 1.25)
    c = float(l.mean())
    l = c + (l - c) * k
    # épaule douce : les blancs et les noirs ne se bouchent pas
    l = np.where(l > 0.85, 0.85 + 0.15 * np.tanh((l - 0.85) / 0.15), l)
    l = np.where(l < 0.14, 0.14 * np.exp((l - 0.14) / 0.14), l)
    lab[..., 0] = l * 100.0
    # teinte moyenne puis vivacité ; les couleurs déjà vives (voiles, bouées) sont moins poussées
    ab = lab[..., 1:] + np.clip((TEINTE - t) * 0.45, -5.0, 5.0)
    n = np.linalg.norm(ab, axis=2, keepdims=True)
    s = np.clip(VIVACITE / max(np.linalg.norm(ab, axis=2).mean(), 1.0), 0.9, 1.9)
    lab[..., 1:] = ab * (1.0 + (s - 1.0) * np.exp(-n / 60.0))
    out = cv2.cvtColor(lab.astype(np.float32), cv2.COLOR_LAB2BGR)
    # netteté légère
    out += (out - cv2.GaussianBlur(out, (0, 0), 1.0)) * 0.35
    return (np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def main():
    src = Path(sys.argv[1])
    dst = Path(sys.argv[2] if len(sys.argv) > 2 else "assets/ui/cards")
    ext = sys.argv[3] if len(sys.argv) > 3 else "jpg"
    dst.mkdir(parents=True, exist_ok=True)
    for p in sorted(src.glob("*.png")):
        img = accorde(cv2.imread(str(p)))
        cv2.imwrite(str(dst / (p.stem + "." + ext)), img, [cv2.IMWRITE_WEBP_QUALITY if ext == "webp" else cv2.IMWRITE_JPEG_QUALITY, 91])
        m, e, v, _ = mesure(cv2.cvtColor(img.astype(np.float32) / 255.0, cv2.COLOR_BGR2LAB))
        print(f"{p.stem:16s} clarté {m:5.1f}  contraste {e:5.1f}  vivacité {v:5.1f}")


main()
