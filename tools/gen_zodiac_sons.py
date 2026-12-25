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
RPMS = {"moteur_bas": 1100.0, "moteur_moyen": 3000.0, "moteur_haut": 5200.0}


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


def moteur(rpm, seed):
    rng = np.random.default_rng(seed)
    cycles = int(round(5.0 * rpm / 120.0))            # un cycle 4 temps = 2 tours
    n = int(round(cycles * 120.0 / rpm * SR))
    # le régime respire un peu : phase du vilebrequin légèrement irrégulière
    t = np.arange(n) / n
    phase = cycles * t + 0.018 * lent(rng, n, 5.0)     # en cycles
    charge = np.clip((rpm - 1000.0) / 4200.0, 0.0, 1.0)

    # explosions : 4 par cycle, cylindres un peu inégaux, chacune un peu différente
    gains = np.array([1.0, 0.84, 0.95, 0.78])
    cales = np.array([0.0, 0.006, -0.004, 0.008])
    k = np.floor(phase * 4.0).astype(int)
    u = phase * 4.0 - k
    ev = rng.standard_normal(cycles * 4)
    alea = 1.0 + (0.20 - 0.10 * charge) * ev
    g = gains[k % 4] * alea[k % (cycles * 4)]
    dec = u - 0.12 - 4.0 * cales[k % 4]
    # bouffée d'échappement : montée raide, détente puis légère dépression
    pulse = g * (np.exp(-(np.where(dec < 0, dec / 0.02, dec / 0.10)) ** 2) - 0.42 * np.exp(-((u - 0.62) / 0.2) ** 2))
    pulse -= pulse.mean()

    # résonances fixes : pot, embase, capot (les bosses ne bougent pas avec le régime)
    def corps(f):
        s = 0.25 * bande(45.0, 700.0, 1.0)(f)
        for fr, q, a in [(118, 1.6, 0.36), (235, 2.2, 0.62), (430, 2.6, 1.15), (780, 2.8, 1.2), (1350, 2.6, 0.9), (2400, 2.2, 0.5)]:
            s = s + a / np.sqrt(1.0 + (q * (f / fr - fr / f)) ** 2)
        return s * bande(38.0, 5200.0)(f)
    ton = norme(spectre(pulse, corps))
    ton = norme(np.tanh(ton * 0.75))

    # souffle d'admission et d'échappement, haché par les explosions
    souffle = norme(spectre(rng.standard_normal(n), bande(420.0, 2600.0, 1.4)))
    souffle = norme(souffle * (0.35 + np.clip(pulse / pulse.max(), 0.0, 1.0)))
    # échappement sous l'eau : bouillonnement grave et irrégulier
    bulle = norme(spectre(rng.standard_normal(n), bande(70.0, 360.0, 1.6)))
    bulle = norme(bulle * np.clip(1.0 + 0.55 * lent(rng, n, 14.0), 0.1, 3.0))
    # pignons de l'embase : sifflement discret, flou, jamais un ton pur
    pign = np.zeros(n)
    for dents, a in [(13, 1.0), (26, 0.45)]:
        pign += a * np.sin(2 * np.pi * (dents * 2 * phase + 0.35 * lent(rng, n, 30.0)))
    pign = norme(pign * np.clip(1.0 + 0.5 * lent(rng, n, 9.0), 0.1, 3.0))

    x = ton + (0.20 + 0.16 * charge) * souffle + (0.62 - 0.30 * charge) * bulle + 0.045 * charge * pign
    x *= 1.0 + 0.07 * lent(rng, n, 6.0)
    x = spectre(x, bande(32.0, 9000.0, 2.0))
    return norme(x) * 10 ** (-17.0 / 20.0)


def coque(seed):
    rng = np.random.default_rng(seed)
    n = SR * 7
    fond = norme(spectre(rng.standard_normal(n), lambda f: bande(260.0, 3800.0, 1.0)(f) * (500.0 / f) ** 0.45))
    fond *= np.clip(1.0 + 0.28 * lent(rng, n, 5.0), 0.2, 2.5)
    # paquets d'eau : bouffées courtes au hasard, graves ou claires
    pak = np.zeros(n)
    for _ in range(75):
        m = int(SR * rng.uniform(0.06, 0.24))
        env = np.linspace(0, 1, m) ** 0.6 * np.exp(-np.linspace(0, 6, m))
        b = spectre(rng.standard_normal(m), bande(rng.uniform(150, 700), rng.uniform(1200, 5000), 1.2))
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
