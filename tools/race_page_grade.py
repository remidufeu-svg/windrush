#!/usr/bin/env python3
"""Photos de la page de réglage d'une course : PNG de race_page_shots.gd -> assets/ui/race_sky/*.jpg.

    python3 tools/race_page_grade.py <dossier des PNG>

Même retouche pour toutes, légère : surtout ne pas les accorder entre elles comme card_grade.py, leurs écarts de
lumière sont le sujet. 1200 x 900 : jusqu'à cinq images sont chargées à la fois sur la page.
"""
import sys
from pathlib import Path

from PIL import Image, ImageEnhance

src = Path(sys.argv[1])
dst = Path(__file__).resolve().parent.parent / "assets/ui/race_sky"
dst.mkdir(parents=True, exist_ok=True)
for f in sorted(src.glob("*_*_*.png")):
    im = Image.open(f).convert("RGB").resize((1200, 900), Image.LANCZOS)
    im = ImageEnhance.Color(im).enhance(1.15)
    im = ImageEnhance.Contrast(im).enhance(1.05)
    if f.stem.endswith("_5"):      # heure bleue : le nuage rose l'emporte sur une photo fixe, on rend le bleu
        r, g, b = im.split()
        im = Image.merge("RGB", (r.point(lambda v: int(v * 0.86)), g, b.point(lambda v: min(255, int(v * 1.14)))))
    im.save(dst / (f.stem + ".jpg"), quality=88, optimize=True, progressive=False)
    print(f.stem)
