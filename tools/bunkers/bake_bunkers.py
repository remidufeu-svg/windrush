#!/usr/bin/env python3
"""Fabrique les blockhaus de la Bretagne (assets/bretagne/bunkers/*.glb).

Chaque forme est un volume (champ de distance) : murs, chambre, embrasure a redans, puis erosion des
aretes et cassures. Le maillage est simplifie, puis on pose les fers a beton sur les cassures.

  pip install numpy scipy scikit-image fast-simplification
  python3 tools/bunkers/bake_bunkers.py assets/bretagne/bunkers

Repere : metres, y = 0 au niveau du sol, avant (embrasure) vers -Z, fondations sous y = 0.
COLOR : r occlusion, g cassure (0 beton coffre, 1 granulats a nu), b proximite des fers (rouille),
a matiere (1 beton, 0 fer). Placement et materiau : scripts/world/bretagne/bunkers.gd.
"""
import json
import struct
import sys
from pathlib import Path

import fast_simplification
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates, zoom
from skimage.measure import marching_cubes

PAS = 0.11


class Volume:
    def __init__(self, lo, hi, graine):
        self.lo = np.array(lo, float)
        n = np.ceil((np.array(hi) - self.lo) / PAS).astype(int) + 1
        self.n = n
        ax = [self.lo[i] + PAS * np.arange(n[i]) for i in range(3)]
        self.x, self.y, self.z = np.meshgrid(*ax, indexing="ij", sparse=True)
        self.d = np.full(n, 9.0)
        self.rng = np.random.default_rng(graine)
        self.cassures = np.full(n, -9.0)

    def bruit(self, echelle):
        """Bruit lisse, environ -1 a 1, taille de motif en metres."""
        g = np.maximum(np.ceil(self.n * PAS / echelle).astype(int) + 3, 4)
        b = zoom(self.rng.uniform(-1, 1, g), self.n / (g - 2.0), order=3)
        return b[: self.n[0], : self.n[1], : self.n[2]]

    def boite(self, a, b):
        c, h = (np.array(a) + b) / 2, (np.array(b) - a) / 2
        q = [abs(p - c[i]) - h[i] for i, p in enumerate((self.x, self.y, self.z))]
        dehors = np.sqrt(sum(np.maximum(k, 0) ** 2 for k in q))
        return dehors + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0)

    def tube(self, x, z, r, y0, y1):
        return np.maximum(np.hypot(self.x - x, self.z - z) - r, abs(self.y - (y0 + y1) / 2) - (y1 - y0) / 2)

    def plan(self, n, c):
        n = np.array(n, float) / np.linalg.norm(n)
        return n[0] * self.x + n[1] * self.y + n[2] * self.z - c

    def plus(self, *f):
        for k in f:
            self.d = np.minimum(self.d, k)

    def moins(self, *f):
        for k in f:
            self.d = np.maximum(self.d, -k)

    def casser(self, f, rugueux=0.32):
        """Retire f avec une surface de rupture irreguliere."""
        f = f + rugueux * self.bruit(0.9) + 0.45 * rugueux * self.bruit(0.33)
        self.cassures = np.maximum(self.cassures, -f)
        self.d = np.maximum(self.d, -f)

    def user(self, force=1.0):
        """Aretes rongees par plaques, parois legerement ondulees."""
        doux = gaussian_filter(self.d, 0.26 / PAS)
        k = np.clip(0.55 + 0.9 * self.bruit(1.1) + 0.5 * self.bruit(0.4), 0.15, 2.2) * force
        recul = np.maximum(doux - self.d, 0) * k
        self.eclats = recul
        self.d = self.d + recul + 0.012 * self.bruit(1.6)

    def lire(self, champ, p):
        return map_coordinates(champ, ((p - self.lo) / PAS).T, order=1, mode="nearest")


def normales(v, f, angle=38.0):
    """Normales lissees par face voisine de moins de `angle` degres ; sommets dedoubles aux aretes."""
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    aire = np.linalg.norm(fn, axis=1)
    ok = aire > 1e-9
    f, fn, aire = f[ok], fn[ok], aire[ok]
    u = fn / aire[:, None]
    voisins = [[] for _ in v]
    for i, t in enumerate(f):
        for s in t:
            voisins[s].append(i)
    seuil = np.cos(np.radians(angle))
    vus, vv, nn, ix = {}, [], [], []
    for i, t in enumerate(f):
        for s in t:
            k = np.array(voisins[s])
            m = fn[k][u[k] @ u[i] > seuil].sum(0)
            m /= np.linalg.norm(m) + 1e-12
            cle = (s, *np.round(m, 2))
            if cle not in vus:
                vus[cle] = len(vv)
                vv.append(s)
                nn.append(m)
            ix.append(vus[cle])
    return np.array(vv), np.array(nn), np.array(ix, dtype=np.uint32)


def fer(p, d, longueur, rng, r=0.017):
    """Une barre tordue a quatre pans."""
    n, pts = 5, [p - d * 0.25]
    courbe = rng.normal(0, 0.28, 3) + [0, -0.16, 0]
    for _ in range(n):
        d = d + courbe
        d /= np.linalg.norm(d)
        pts.append(pts[-1] + d * longueur / n)
    v, nm, ix = [], [], []
    for i, q in enumerate(pts):
        t = pts[min(i + 1, n)] - pts[max(i - 1, 0)]
        a = np.cross(t, [0.3, 1, 0.2])
        a /= np.linalg.norm(a) + 1e-9
        b = np.cross(t, a)
        b /= np.linalg.norm(b) + 1e-9
        for k in range(4):
            c = a * np.cos(k * np.pi / 2) + b * np.sin(k * np.pi / 2)
            v.append(q + c * r)
            nm.append(c)
            if i < n:
                e, g = i * 4 + k, i * 4 + (k + 1) % 4
                ix += [e, g, e + 4, g, g + 4, e + 4]
    return np.array(v), np.array(nm), np.array(ix, dtype=np.uint32)


def finir(vol, faces, fers):
    d = np.pad(vol.d, 1, constant_values=1.0)
    v, f, _, _ = marching_cubes(d, 0.0)
    v = (v - 1) * PAS + vol.lo
    v, f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.uint32), target_count=faces, agg=4)
    v = np.asarray(v, float)
    # sens des faces : vers l'exterieur (convention glTF, anti-horaire)
    volume = np.einsum("ij,ij->i", v[f[:, 0]], np.cross(v[f[:, 1]], v[f[:, 2]])).sum()
    if volume < 0:
        f = f[:, ::-1]
    src, n, ix = normales(v, f)
    p = v[src]
    # occlusion : le volume est-il proche dans la direction de la normale ?
    ao = np.zeros(len(p))
    poids = 0.0
    for k, pas in enumerate((0.25, 0.6, 1.2, 2.2)):
        w = 0.62 ** k
        ao += w * np.clip(vol.lire(vol.d, p + n * pas) / pas, 0, 1)
        poids += w
    ao = np.clip(ao / poids, 0, 1)
    casse = np.clip(1.0 - np.abs(vol.lire(vol.cassures, p)) / 0.16, 0, 1)
    casse = np.maximum(casse, np.clip((vol.lire(vol.eclats, p) - 0.07) / 0.07, 0, 1))
    franc = (np.abs(vol.lire(vol.cassures, p)) < 0.1) & (p[:, 1] > 0.3)
    rng = vol.rng
    V, N, I, ancres = [p], [n], [ix], []
    C = [np.stack([ao, casse, np.zeros(len(p)), np.ones(len(p))], 1)]
    dispo = np.flatnonzero(franc)
    total = len(p)
    for s in rng.choice(dispo, min(fers, len(dispo)), replace=False) if len(dispo) else []:
        # les barres suivent la trame du ferraillage, puis se tordent
        axe = np.eye(3)[np.argmax(np.abs(n[s]) + rng.uniform(0, 0.3, 3))] * 1.0
        axe *= np.sign(axe @ n[s]) or 1.0
        a, b, c = fer(p[s], axe + 0.25 * n[s], rng.uniform(0.35, 1.25), rng)
        V.append(a)
        N.append(b)
        I.append(c + total)
        C.append(np.tile([0.9, 0.0, 1.0, 0.0], (len(a), 1)))
        ancres.append(p[s])
        total += len(a)
    if ancres:
        q = np.array(ancres)
        prox = np.min(np.linalg.norm((p[:, None] - q[None]) * [1, 0.45, 1], axis=2), axis=1)
        C[0][:, 2] = np.clip(1 - prox / 0.7, 0, 1)
    return np.concatenate(V), np.concatenate(N), np.concatenate(C), np.concatenate(I)


def glb(chemin, nom, v, n, c, ix):
    col = np.round(c * 255).astype(np.uint8)
    blocs = [v.astype("<f4").tobytes(), n.astype("<f4").tobytes(), col.tobytes(), ix.astype("<u4").tobytes()]
    vues, brut = [], b""
    for i, b in enumerate(blocs):
        vues.append({"buffer": 0, "byteOffset": len(brut), "byteLength": len(b), "target": 34963 if i == 3 else 34962})
        brut += b + b"\0" * (-len(b) % 4)
    doc = {
        "asset": {"version": "2.0", "generator": "bake_bunkers.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": nom}],
        "meshes": [{"name": nom, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(brut)}],
        "bufferViews": vues,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(v), "type": "VEC3",
             "min": v.astype("<f4").min(0).tolist(), "max": v.astype("<f4").max(0).tolist()},
            {"bufferView": 1, "componentType": 5126, "count": len(v), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5121, "normalized": True, "count": len(v), "type": "VEC4"},
            {"bufferView": 3, "componentType": 5125, "count": len(ix), "type": "SCALAR"},
        ],
    }
    j = json.dumps(doc).encode()
    j += b" " * (-len(j) % 4)
    with open(chemin, "wb") as s:
        s.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(brut)))
        s.write(struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(brut), b"BIN\0") + brut)


def casemate():
    """Casemate a canon : embrasure a redans, toit debordant, murs en aile."""
    m = Volume((-7.6, -2.6, -7.4), (7.6, 5.2, 6.8), 11)
    m.plus(m.boite((-5.6, -2.5, -4.2), (5.6, 4.0, 5.6)), m.boite((-6.0, 3.1, -4.9), (6.0, 4.35, 6.0)))
    m.plus(m.boite((-2.6, 4.2, 0.2), (2.8, 4.9, 4.6)))
    for s in (-1, 1):
        aile = m.boite((min(s * 5.0, s * 6.3), -2.5, -7.0), (max(s * 5.0, s * 6.3), 3.4, -3.6))
        m.plus(np.maximum(aile, m.plan((0, 1, -0.52), 4.35)))
    m.moins(m.boite((-3.0, 0.5, -9), (3.0, 3.1, -4.0)), m.boite((-2.4, 0.75, -9), (2.4, 2.75, -3.3)),
            m.boite((-1.8, 1.0, -9), (1.8, 2.45, -2.6)), m.boite((-1.2, 1.2, -9), (1.2, 2.2, -1.5)))
    m.moins(m.boite((-3.6, 0.0, -1.8), (3.6, 2.7, 3.6)), m.boite((1.9, 0.0, 2.0), (3.0, 2.05, 9)))
    m.moins(m.tube(-3.9, 1.5, 0.16, 3.0, 9), m.boite((-4.9, 1.3, 5.2), (-4.0, 2.0, 9)))
    m.casser(m.plan((-0.75, -0.3, 0.62), -6.9))
    m.casser(m.plan((0.9, -0.75, 0.55), -8.75))
    m.user()
    return finir(m, 15000, 34)


def observatoire():
    """Poste d'observation : avant arrondi, fente sous une dalle a deux gradins."""
    m = Volume((-4.9, -2.6, -5.0), (4.9, 4.4, 5.6), 23)
    m.plus(m.tube(0, -0.4, 3.7, -2.5, 2.9), m.boite((-3.7, -2.5, -0.4), (3.7, 2.9, 4.6)))
    m.plus(m.tube(0, -0.4, 4.15, 2.1, 3.05), m.boite((-4.0, 2.1, -0.4), (4.0, 3.05, 4.9)), m.tube(0, 0.2, 2.5, 2.9, 3.7))
    m.moins(m.tube(0, -0.4, 2.3, 0.0, 2.1), m.boite((-2.3, 0.0, -0.4), (2.3, 2.1, 3.2)))
    fente = np.maximum(m.tube(0, -0.4, 9, 1.35, 1.95), m.plan((0, 0, 1), 0.15))
    pilier = m.tube(0, -3.2, 0.42, -3, 4)
    m.moins(np.maximum(fente, -pilier))
    m.moins(m.boite((-1.9, 0.0, 2.6), (-0.9, 1.95, 9)))
    m.casser(m.plan((-0.95, -0.7, 0.35), -5.05))
    m.user()
    return finir(m, 11000, 20)


def tobrouk():
    """Petit poste enterre a ouverture ronde (Ringstand)."""
    m = Volume((-2.9, -2.3, -2.7), (2.9, 1.9, 4.2), 37)
    m.plus(m.boite((-2.2, -2.2, -2.0), (2.2, 1.15, 3.5)), m.tube(0, -0.3, 1.35, 0.5, 1.45))
    m.moins(m.tube(0, -0.3, 0.8, -0.6, 9), m.boite((-1.3, -1.2, -1.2), (1.3, 0.55, 2.0)), m.boite((0.5, -1.2, 1.4), (1.5, 9, 9)))
    m.casser(m.plan((0.85, -0.7, 0.75), -2.95), 0.22)
    m.user(0.9)
    return finir(m, 6500, 9)


def ruine():
    """Abri eventre : un angle parti, la chambre ouverte, un pan de dalle au sol."""
    m = Volume((-7.2, -2.6, -5.2), (6.0, 4.6, 5.4), 52)
    m.plus(m.boite((-4.6, -2.5, -3.8), (4.8, 3.6, 4.4)), m.boite((-4.9, 2.7, -4.2), (5.1, 3.85, 4.7)))
    m.moins(m.boite((-3.0, 0.1, -2.2), (3.2, 2.4, 2.8)), m.boite((1.5, 0.1, -9), (2.7, 2.1, 0)))
    m.moins(m.boite((-1.6, 1.0, -9), (0.2, 1.7, -1)))
    m.casser(m.plan((0.8, -0.5, 0.6), -2.6), 0.42)
    pan = np.maximum(np.maximum(abs(m.plan((0.42, 0.9, 0.12), -1.75)) - 0.48, abs(m.z - 0.6) - 2.3 - 0.4 * m.bruit(1.0)),
                     abs(m.x + 5.0) - 1.5 - 0.35 * m.bruit(0.8))
    m.plus(pan)
    m.cassures = np.maximum(m.cassures, np.maximum(abs(m.z - 0.6) - 2.3, abs(m.x + 5.0) - 1.5) * (pan < 0.5) - 9.0 * (pan >= 0.5))
    m.user(1.1)
    return finir(m, 13000, 46)


if __name__ == "__main__":
    dossier = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/bretagne/bunkers")
    dossier.mkdir(parents=True, exist_ok=True)
    for forme in (casemate, observatoire, tobrouk, ruine):
        v, n, c, ix = forme()
        glb(dossier / f"{forme.__name__}.glb", forme.__name__, v, n, c, ix)
        print(forme.__name__, len(v), "sommets,", len(ix) // 3, "triangles, de", v.min(0).round(2), "a", v.max(0).round(2))
