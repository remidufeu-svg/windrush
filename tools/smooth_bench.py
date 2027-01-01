#!/usr/bin/env python3
"""Lit les fichiers de tools/smooth_bench.gd : amplitude par bande de fréquence.
usage : smooth_bench.py avant.csv [apres.csv]
lent = 0,2 à 1,5 Hz (mouvement ample), moyen = 1,5 à 3 Hz, vib = plus de 3 Hz (tremblement)."""
import sys, csv
import numpy as np

COLS = ["pl_tang", "pl_roul", "pl_y", "gr_x", "gr_z", "gr_h", "bassin_x", "bassin_y", "bassin_z",
        "tete_x", "tete_y", "tete_z", "genou_av_y", "genou_ar_y", "main_y", "cam_x", "cam_y", "cam_z",
        "cam_lacet", "cam_tang", "cam_roul", "fov", "hor_px", "mot_x", "mot_y", "cata_pre"]

def load(p):
    with open(p) as f:
        rows = list(csv.DictReader(f))
    t = np.array([float(r["t"]) for r in rows])
    d = {c: np.array([float(r[c]) for r in rows]) for c in COLS}
    return t, d, rows

def bands(t, x, fs=120.0):
    # rééchantillonné à pas fixe (les images du mode « reel » sont irrégulières)
    tu = np.arange(t[0], t[-1], 1.0 / fs)
    xu = np.interp(tu, t, x)
    xu = xu - np.polyval(np.polyfit(tu, xu, 1), tu)
    X = np.fft.rfft(xu * np.hanning(len(xu)))
    f = np.fft.rfftfreq(len(xu), 1.0 / fs)
    p = np.abs(X) ** 2
    k = 2.0 / (np.sum(np.hanning(len(xu)) ** 2) * len(xu))
    def rms(a, b):
        return float(np.sqrt(np.sum(p[(f >= a) & (f < b)]) * k))
    # saut d'une image à l'autre, après retrait de la pente : ce qui se lit comme une saccade
    dx = np.diff(x)
    jerk = float(np.percentile(np.abs(np.diff(dx)), 95)) if len(dx) > 2 else 0.0
    return rms(0.2, 1.5), rms(1.5, 3.0), rms(3.0, 60.0), jerk

def main():
    files = sys.argv[1:]
    res = []
    for p in files:
        t, d, rows = load(p)
        res.append({c: bands(t, d[c]) for c in COLS})
        print("%s : %d images, %.1f nds en moyenne" % (p, len(t), np.mean([float(r["nds"]) for r in rows])))
    print("%-11s" % "" + "".join("  | %-31s" % p.split("/")[-1][:31] for p in files))
    print("%-11s" % "signal" + "".join("  | %7s %7s %7s %7s" % ("lent", "moyen", "vib", "saut95") for _ in files))
    for c in COLS:
        print("%-11s" % c + "".join("  | %7.3f %7.3f %7.3f %7.3f" % r[c] for r in res))

main()
