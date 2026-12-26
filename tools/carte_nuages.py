"""Fabrique assets/textures/sky/carte_nuages.png, la carte météo des nuages (uniform cloud_noise).

Rouge : le bruit d'origine (FastNoiseLite : graine 3, fréquence 0,008, 5 octaves, 512 x 512, sans
raccord). Vert : le même, réparti : on retire 80 % de sa moyenne locale (texels de 1,7 km à l'échelle
du ciel) puis on lui rend son contraste, pour qu'un gros paquet ne reste pas d'un seul côté.

Usage : python3 tools/carte_nuages.py bruit.png
(bruit.png : image de FastNoiseLite.get_seamless_image(512, 512) avec les réglages ci-dessus)
"""
import os
import sys

import numpy as np
from PIL import Image

BLOC = 32      # texels du bruit par texel de la moyenne locale
PART = 0.8     # part de la moyenne locale retirée

src = np.asarray(Image.open(sys.argv[1]).convert("L")).astype(float) / 255.0
n = src.shape[0]
m = n // BLOC
low = src.reshape(m, BLOC, m, BLOC).mean((1, 3))
c = (np.arange(n) + 0.5) / BLOC - 0.5
i = np.floor(c).astype(int)
f = c - i
rows = low[i % m] * (1 - f)[:, None] + low[(i + 1) % m] * f[:, None]
low = rows[:, i % m] * (1 - f) + rows[:, (i + 1) % m] * f
bal = src - PART * low
bal = (bal - bal.mean()) * src.std() / bal.std() + src.mean()
g = np.clip(bal, 0.0, 1.0)
out = np.stack([src, g, np.zeros_like(src)], -1)
dst = os.path.join(os.path.dirname(__file__), "../assets/textures/sky/carte_nuages.png")
Image.fromarray((out * 255.0 + 0.5).astype(np.uint8)).save(dst)
print("moyenne %.3f -> %.3f, contraste %.3f -> %.3f" % (src.mean(), g.mean(), src.std(), g.std()))
