#!/usr/bin/env python3
"""Décors des ailerons -> assets/textures/fins/<modèle>.png (1024 x 1024, fond transparent).
Une moitié par face, le bord d'attaque au milieu ; 1024 px = profondeur de la lame (voir fin_build.gd).
Les dessins sont en miroir d'une face à l'autre, jamais les textes.   python3 tools/fin_decals.py"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/textures/fins")
S = 1024
SS = 4
BLACK = (14, 16, 16)
WHITE = (236, 238, 240)
ORANGE = (236, 84, 22)


def font(name, px):
    return ImageFont.truetype(os.path.join(ROOT, "assets/fonts", name), int(px * SS))


DESIGNER = "Designer.otf"
BARLOW = "BarlowCondensed-SemiBold.ttf"


class Art:
    """Calque par couleur : pas de liseré sombre quand l'image est réduite."""

    def __init__(self):
        self.layers = {}

    def mask(self, col):
        if col not in self.layers:
            self.layers[col] = Image.new("L", (S * SS, S * SS), 0)
        return self.layers[col]

    def poly(self, col, pts):
        """pts : (a, s), a = distance au bord d'attaque, en parts de la profondeur."""
        d = ImageDraw.Draw(self.mask(col))
        for side in (-1, 1):
            d.polygon([((0.5 + side * a) * S * SS, s * S * SS) for a, s in pts], fill=255)

    def text(self, col, txt, fname, size, a, s, lean=0.0, length=None):
        """Texte qui descend le long de la lame, centré sur a, commençant à s. size, length en parts de la profondeur."""
        f = font(fname, size * S * 2)
        box = f.getbbox(txt)
        t = Image.new("L", (box[2] - box[0], box[3] - box[1]), 0)
        ImageDraw.Draw(t).text((-box[0], -box[1]), txt, font=f, fill=255)
        h = size * S * SS
        w = t.width * h / t.height if length is None else length * S * SS
        t = t.resize((int(w), int(h)), Image.LANCZOS)
        for side in (-1, 1):
            r = t.rotate(-90 - lean * side, expand=True, resample=Image.BICUBIC)
            cx = (0.5 + side * a) * S * SS
            m = self.mask(col)
            m.paste(255, (int(cx - r.width / 2), int(s * S * SS)), r)

    def save(self, name):
        cols = list(self.layers)
        out = Image.new("RGBA", (S, S), cols[0] + (0,))
        for c in cols:
            m = self.layers[c].resize((S, S), Image.LANCZOS)
            px = Image.new("RGBA", (S, S), c + (255,))
            a = out.getchannel("A")
            rgb = Image.composite(px.convert("RGB"), out.convert("RGB"), m.point(lambda v: 255 if v > 0 else 0))
            out = Image.merge("RGBA", (*rgb.split(), Image.composite(Image.new("L", (S, S), 255), a, m)))
        os.makedirs(OUT, exist_ok=True)
        out.save(os.path.join(OUT, name + ".png"), optimize=True)


def slash(art, col, a0, a1, s, w, rise, taper=1.0):
    """Hachure de a0 à a1, montant de rise vers l'avant, épaisse de w (taper : épaisseur au bout avant)."""
    art.poly(col, [(a1, s), (a0, s - rise), (a0, s - rise + w * taper), (a1, s + w)])


def babou():
    """G10 : grand mot BABOU, et des lames de houle qui s'affinent vers la pointe."""
    art = Art()
    art.text(BLACK, "BABOU", DESIGNER, 0.052, 0.238, 0.115)
    art.text(BLACK, "FREERIDE  G10", BARLOW, 0.017, 0.186, 0.118)
    for i in range(9):
        k = i / 8
        slash(art, BLACK, 0.212 - 0.022 * (1 - k) + 0.016 * k, 0.266 - 0.004 * k, 0.475 + i * 0.0235 + 0.02,
              0.0155 * (1 - k) + 0.0025, 0.05, 0.35)
    art.save("babou")


def brise():
    """Carbone fin : sobre, blanc."""
    art = Art()
    art.text(WHITE, "BRISE", DESIGNER, 0.050, 0.318, 0.20, lean=-5)
    art.text(WHITE, "BABOU", DESIGNER, 0.021, 0.345, 0.475, lean=-5.5)
    art.text(WHITE, "CARBON  36", BARLOW, 0.019, 0.357, 0.625, lean=-5.5)
    art.save("brise")


def puissance():
    """Carbone tressé : hachures orange serrées le long du bord de fuite."""
    art = Art()
    for i in range(5):
        slash(art, ORANGE, 0.180, 0.246 - 0.001 * i, 0.085 + i * 0.0205, 0.0115, 0.042)
    art.text(WHITE, "PUISSANCE", DESIGNER, 0.042, 0.214, 0.198, length=0.25)
    for i in range(9):
        k = i / 8
        slash(art, ORANGE, 0.190 + 0.012 * k, 0.240, 0.505 + i * 0.0205, 0.0115 - 0.006 * k, 0.034 - 0.008 * k)
    art.text(ORANGE, "BABOU", DESIGNER, 0.022, 0.229, 0.70)
    art.save("puissance")


babou()
brise()
puissance()
