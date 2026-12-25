"""Sons des zodiacs, synthèse complète (aucun enregistrement) : python tools/gen_zodiac_sons.py

Ecrit dans assets/sounds/zodiac/ :
  moteur_bas / moteur_moyen / moteur_haut : hors-bord 4 temps, 4 cylindres, en boucle aux régimes de RPMS ;
  coque : eau brassée par la carène et l'hélice, en boucle ;
  claque_1..3 (petits chocs), claque_4..6 (grosses réceptions) : boudins et fond de coque sur l'eau.
Tous les filtres passent par une FFT sur la boucle entière : ils sont circulaires, la boucle n'a pas de raccord.
Les régimes doivent rester ceux de RPM_LAYERS dans scripts/audio/zodiac_sound.gd."""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds", "zodiac")
RPMS = {"moteur_bas": 1100.0, "moteur_moyen": 2500.0, "moteur_haut": 4400.0}


def spectre(x, gain):
    """Filtre circulaire : gain(f) appliqué au spectre."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return np.fft.irfft(np.fft.rfft(x) * gain(np.maximum(f, 1.0)), len(x))


def bande(lo, hi, pente=2.0):
    return lambda f: 1.0 / np.sqrt((1.0 + (lo / f) ** (2 * pente)) * (1.0 + (f / hi) ** (2 * pente)))


def norme(x):
    return x / np.sqrt(np.mean(x ** 2))


def lent(rng, n, fmax):
    """Aléa lent et bouclé, écart type 1."""
    return norme(spectre(rng.standard_normal(n), lambda f: (f > 1.5 * SR / n) / (1.0 + (f / fmax) ** 4)))


# Courbes (Hz, dB) réglées sur les mesures d'un semi-rigide de 6,5 m en navigation : un ronflement plein et rond, porté par
# les quatre premiers ordres d'explosion, avec très peu d'aigus ; le reste est un grondement grave et irrégulier.
TIMBRE = [(20, -14), (40, -2), (72, 4), (145, 0), (290, 1), (435, -3), (580, -7), (725, -13), (870, -15), (1100, -21),
          (2000, -30), (4000, -40), (12000, -60)]
GRONDEMENT = [(20, -16), (40, -4), (70, 0), (180, -3), (350, -8), (700, -14), (1400, -22), (3000, -30), (6000, -36), (14000, -46)]


def courbe(pts):
    fx = np.log([p[0] for p in pts])
    return lambda f: 10.0 ** (np.interp(np.log(f), fx, [p[1] for p in pts]) / 20.0)


def corps(x):
    """Timbre du moteur ; les aigus traînent de quelques millisecondes, comme dans un vrai pot : pas de claquement sec."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    h = courbe(TIMBRE)(np.maximum(f, 1.0)) * np.exp(-1j * np.pi * 0.006 * f * f / 1000.0)
    return np.fft.irfft(np.fft.rfft(x) * h, len(x))


def moteur(rpm, seed):
    rng = np.random.default_rng(seed)
    cycles = int(round(6.0 * rpm / 120.0))            # un cycle 4 temps = 2 tours
    n = int(round(cycles * 120.0 / rpm * SR))
    charge = np.clip((rpm - 1000.0) / 3400.0, 0.0, 1.0)
    # le régime respire un peu : phase du vilebrequin légèrement irrégulière (en cycles)
    phase = cycles * np.arange(n) / n + 0.022 * lent(rng, n, 5.0)

    # explosions : 4 par cycle, une sur deux nettement plus forte (c'est ce qui donne le grain grave), chacune un peu différente
    gains = np.array([1.0, 0.56, 0.92, 0.50])
    k = np.floor(phase * 4.0).astype(int)
    u = phase * 4.0 - k
    alea = 1.0 + (0.24 - 0.12 * charge) * rng.standard_normal(cycles * 4)
    largeur = 0.0004 * rpm / 30.0                      # 0,4 ms, en fraction de l'intervalle entre deux explosions
    pulse = gains[k % 4] * alea[k % (cycles * 4)] * np.exp(-((u - 0.5) / largeur) ** 2)
    ton = norme(corps(pulse - pulse.mean()))
    ton = norme(ton * np.clip(1.0 + 0.13 * lent(rng, n, 9.0), 0.3, 1.7))

    # eau et échappement noyé : grondement irrégulier, un peu haché par les explosions
    hache = np.clip(1.0 + 0.5 * ton, 0.2, 2.5)
    grond = norme(spectre(rng.standard_normal(n), courbe(GRONDEMENT)) * hache)
    grond = norme(grond * np.clip(1.0 + 0.32 * lent(rng, n, 7.0), 0.2, 2.2))
    x = norme(ton + (1.35 - 0.70 * charge) * grond)
    x = 3.6 * np.tanh(x / 3.6)                         # crêtes arrondies : un moteur en marche a peu de pointes
    return norme(spectre(x, bande(30.0, 12000.0))) * 10 ** (-16.0 / 20.0)


def coque(seed):
    rng = np.random.default_rng(seed)
    n = SR * 7
    fond = norme(spectre(rng.standard_normal(n), lambda f: bande(180.0, 3200.0, 1.0)(f) * (500.0 / f) ** 0.8))
    fond *= np.clip(1.0 + 0.28 * lent(rng, n, 5.0), 0.2, 2.5)
    # paquets d'eau : bouffées courtes au hasard, graves ou claires
    pak = np.zeros(n)
    for _ in range(75):
        m = int(SR * rng.uniform(0.06, 0.24))
        env = np.linspace(0, 1, m) ** 0.6 * np.exp(-np.linspace(0, 6, m))
        b = spectre(rng.standard_normal(m), bande(rng.uniform(150, 700), rng.uniform(900, 3200), 1.2))
        pak[(np.arange(m) + rng.integers(n)) % n] += norme(b) * env / env.max() * rng.uniform(0.3, 1.0)
    grave = norme(spectre(rng.standard_normal(n), bande(55.0, 190.0, 1.6))) * np.clip(1.0 + 0.5 * lent(rng, n, 4.0), 0.1, 3.0)
    return norme(fond + 1.1 * pak + 0.45 * grave) * 10 ** (-18.0 / 20.0)


def claque(seed, gros):
    rng = np.random.default_rng(seed)
    n = int(SR * (1.25 if gros else 0.7))
    t = np.arange(n) / SR
    att = 1.0 - np.exp(-t / 0.0025)
    # boudins gonflés : coup sourd dont la hauteur retombe, vite amorti
    f0 = rng.uniform(62, 74) if gros else rng.uniform(82, 104)
    ph = 2 * np.pi * np.cumsum(f0 * (1.0 + 0.9 * np.exp(-t / 0.022))) / SR
    coup = np.sin(ph) * np.exp(-t / (0.085 if gros else 0.05))
    # fond rigide : quelques modes courts
    fond = sum(a * np.sin(2 * np.pi * f * rng.uniform(0.94, 1.06) * t + rng.uniform(0, 6)) * np.exp(-t / d)
               for f, a, d in [(178, 0.42, 0.045), (291, 0.26, 0.032), (463, 0.14, 0.02)])
    # l'eau : choc plat, puis gerbe qui s'ouvre et retombe
    def bruit(lo, hi):
        return norme(spectre(rng.standard_normal(n), bande(lo, hi, 1.2)))
    plat = bruit(180, 1700) * np.exp(-t / 0.035)
    td = 0.27 if gros else 0.13
    gerbe = bruit(500, 5200) * (1.0 - np.exp(-t / 0.03)) * np.exp(-t / td)
    gerbe *= np.clip(1.0 + 0.5 * lent(rng, n, 22.0), 0.1, 3.0)
    x = att * (1.0 * coup + fond + 0.38 * plat + (0.24 if gros else 0.17) * gerbe)
    x *= np.minimum(1.0, (n - np.arange(n)) / (0.12 * SR))
    return x / np.abs(x).max() * 0.85


def ecrit(nom, x):
    pic = np.abs(x).max()
    if pic > 0.97:
        raise SystemExit("%s sature (%.2f)" % (nom, pic))
    with wave.open(os.path.join(OUT, nom + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print("%-14s %.2f s  crête %.2f" % (nom, len(x) / SR, pic))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for i, (nom, rpm) in enumerate(RPMS.items()):
        ecrit(nom, moteur(rpm, 31 + i))
    ecrit("coque", coque(51))
    for i in range(6):
        ecrit("claque_%d" % (i + 1), claque(71 + i, i >= 3))
