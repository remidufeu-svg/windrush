"""Masques de zones des planches BABOU STARSHIPS et BERNARD SLALOM (scripts/player/deck_design.gd).

    python3 tools/deck_masks.py [dossier_apercus]

Lit les livrées peintes et écrit assets/textures/boards/mask_<nom>.png : le poids de chaque zone
par pixel, R = deck_a, V = deck_b, B = deck_c, A = accent, lettrage = 1 - (R + V + B + A).
Affiche la couleur moyenne de chaque zone, à recopier dans DeckDesign.REFS.
À relancer si une livrée change.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

TEX = Path(__file__).resolve().parent.parent / "assets/textures"


def step(a, b, x):
    k = np.clip((x - a) / (b - a), 0.0, 1.0)
    return k * k * (3.0 - 2.0 * k)


def stats(img):
    """Couleur, valeur max, saturation et excès de rouge sur le bleu."""
    c = np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0
    hi = c.max(axis=2)
    sat = (hi - c.min(axis=2)) / np.maximum(hi, 0.04)
    return c, hi, sat, c[..., 0] - c[..., 2]


def starships(img):
    c, hi, sat, warm = stats(img)
    accent = step(0.05, 0.35, warm)
    ink = step(0.62, 0.35, sat) * step(0.5, 0.75, hi) * (1 - accent)
    # turquoise : vert proche du bleu ; bleus : vert bien plus bas
    turq = step(0.62, 0.8, c[..., 1] / np.maximum(c[..., 2], 0.04))
    light = step(0.5, 0.68, c[..., 2])
    rest = 1 - accent - ink
    return [rest * turq, rest * (1 - turq) * light, rest * (1 - turq) * (1 - light), accent, ink]


def bernard_deck(img):
    c, hi, sat, warm = stats(img)
    accent = step(0.04, 0.2, warm)
    ink = step(0.3, 0.12, sat) * step(0.62, 0.8, hi) * (1 - accent)
    carbon = step(0.36, 0.22, sat) * (1 - accent - ink)
    paint = 1 - accent - ink - carbon
    light = step(0.2, 0.62, hi)
    return [paint * light, carbon, paint * (1 - light), accent, ink]


def bernard_bottom(img):
    c, hi, sat, warm = stats(img)
    accent = step(0.04, 0.2, warm)
    ink = step(0.55, 0.75, hi) * (1 - accent)
    zero = np.zeros_like(hi)
    return [1 - accent - ink, zero, zero, accent, ink]


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    for name, src, fn in [("starships_deck", "custom/planche_starships_pont.jpg", starships),
                          ("bernard_deck", "boards/bernard_deck.png", bernard_deck),
                          ("bernard_bottom", "boards/bernard_bottom.png", bernard_bottom)]:
        img = Image.open(TEX / src)
        z = fn(img)
        lin = (np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0) ** 2.2
        refs = []
        for w in z:
            k = float(w.sum())
            m = (lin * w[..., None]).sum(axis=(0, 1)) / k if k > 1 else np.zeros(3)
            refs.append("".join("%02x" % round(255 * v ** (1 / 2.2)) for v in m))
        print(name, refs)
        rgba = np.round(np.stack(z[:4], axis=2) * 255).astype(np.uint8)
        Image.fromarray(rgba, "RGBA").save(TEX / ("boards/mask_%s.png" % name))
        if out:
            pal = np.array([[1, .2, .2], [.2, 1, .2], [.2, .3, 1], [1, 1, 0], [1, 1, 1]], dtype=np.float32)
            seen = sum(w[..., None] * p for w, p in zip(z, pal))
            Image.fromarray(np.uint8(np.clip(seen, 0, 1) * 255)).resize((320, 1000)).save(out / (name + ".png"))


if __name__ == "__main__":
    main()
