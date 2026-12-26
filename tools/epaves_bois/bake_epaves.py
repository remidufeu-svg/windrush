#!/usr/bin/env python3
"""Fabrique les épaves de thoniers en bois de la Bretagne (assets/bretagne/epaves_bois/*.glb).

Chaque coque est construite comme un vrai bateau : quille, membrures, bordés planche par planche (épais,
avec leurs manques et leurs bouts cassés), pont, lisse, mât, timonerie.

  pip install numpy scipy scikit-image fast-simplification
  python3 tools/epaves_bois/bake_epaves.py assets/bretagne/epaves_bois

Repère : mètres, y = 0 sous la quille au milieu, étrave vers -Z.
COLOR : r occlusion, g peinture restante, b teinte de la planche, a matière et sens du fil
(0 fer rouillé, 0.5 bois en travers, 0.75 bois debout, 1 bois en long).
Placement et obstacles : scripts/world/bretagne/epaves_bois.gd ; ce programme affiche les gabarits à y reporter.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bunkers"))
import bake_bunkers as bk  # noqa: E402

FER, TRAVERS, DEBOUT, LONG = 0.0, 0.5, 0.75, 1.0


class Coque:
    def __init__(self, graine, l=21.0, b=6.0, d=4.3, manque=0.08, coupe=9.0, trous=(), pont=0.6,
                 timonerie=False, mat=5.0, mat_couche=False, lisse=0.8, membrures=0.12):
        self.r = np.random.default_rng(graine)
        self.l, self.b, self.d = l, b, d
        self.manque, self.coupe, self.trous = manque, coupe, trous
        self.v, self.n, self.c, self.ix = [], [], [], []
        self.total = 0
        self.phase = self.r.uniform(0, 6.28, 4)
        self.quille()
        self.bordes()
        self.membrures(membrures)
        if pont > 0:
            self.pont(pont)
        if lisse > 0:
            self.lisse(lisse)
        if timonerie:
            self.timonerie()
        self.greement(mat, mat_couche)

    # --- formes
    def livet(self, u):
        return self.d * (1 + 0.32 * max(-u, 0) ** 2.2 + 0.13 * max(u, 0) ** 2)

    def fond(self, u):
        a = max(-u - 0.78, 0) / 0.22
        p = max(u - 0.66, 0) / 0.34
        return self.d * (0.34 * a ** 2.2 + 0.66 * p ** 1.6)

    def large(self, u):
        if u < 0:
            return self.b / 2 * max(1 - (-u) ** 3.0, 0) ** 0.8 + 0.05
        return self.b / 2 * (1 - 0.42 * u ** 2.6)

    def peau(self, u, v, s, dehors=0.0):
        p = 0.36 + 0.5 * abs(u) ** 3
        x = self.large(u) * max(v, 0.0) ** p
        y = self.fond(u) + (self.livet(u) - self.fond(u)) * v
        return np.array([s * (x + dehors), y, u * self.l / 2 * (1 + 0.035 * v * (1 if u > 0 else 1.5) * abs(u) ** 6)])

    def haut(self, u, s):
        """Hauteur (0 à 1) où la coque est cassée : arrachement irrégulier."""
        z = u * self.l / 2
        f = self.phase
        k = 0.10 * np.sin(z * 0.9 + f[0] + s) + 0.07 * np.sin(z * 2.3 + f[1] * s) + 0.04 * np.sin(z * 5.1 + f[2])
        return self.coupe + k

    # --- pièces
    def ajoute(self, v, n, ix, ao, peint, teinte, mat):
        v = np.array(v, float)
        k = len(v)
        ao = np.broadcast_to(np.asarray(ao, float), k)
        peint = np.broadcast_to(np.asarray(peint, float), k)
        self.v.append(v)
        self.n.append(np.array(n, float))
        self.c.append(np.stack([ao, peint, np.full(k, teinte), np.full(k, mat)], 1))
        self.ix.append(np.array(ix, np.uint32) + self.total)
        self.total += k

    def quad(self, a, b, c, d, vers, ao, peint, teinte, mat):
        n = np.cross(b - a, d - a) + np.cross(d - c, b - c)
        n /= np.linalg.norm(n) + 1e-9
        ix = [0, 1, 2, 0, 2, 3]
        if n @ vers < 0:
            n, ix = -n, [0, 2, 1, 0, 3, 2]
        self.ajoute([a, b, c, d], [n] * 4, ix, ao, peint, teinte, mat)

    def poutre(self, p, q, w, h, mat, ao=0.8, teinte=None, peint=0.0, haut=(0, 1, 0)):
        """Pièce droite de section w x h entre p et q."""
        p, q = np.array(p, float), np.array(q, float)
        t = q - p
        t /= np.linalg.norm(t) + 1e-9
        a = np.cross(t, haut)
        if np.linalg.norm(a) < 0.05:
            a = np.cross(t, (1, 0, 0))
        a /= np.linalg.norm(a)
        b = np.cross(a, t)
        teinte = self.r.uniform() if teinte is None else teinte
        coin = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
        P = [p + a * i + b * j for i, j in coin]
        Q = [q + a * i + b * j for i, j in coin]
        for i in range(4):
            j = (i + 1) % 4
            m = (P[i] + P[j]) / 2 - p
            self.quad(P[i], P[j], Q[j], Q[i], m, ao, peint, teinte, mat)
        self.quad(*P, -t, ao, 0, teinte, mat)
        self.quad(*Q, t, ao, 0, teinte, mat)

    def tube(self, p, q, r0, r1, mat, n=8, ao=0.9):
        p, q = np.array(p, float), np.array(q, float)
        t = (q - p) / np.linalg.norm(q - p)
        a = np.cross(t, (0.31, 0.2, 0.93))
        a /= np.linalg.norm(a)
        b = np.cross(t, a)
        te = self.r.uniform()
        v, nn, ix = [], [], []
        for i in range(n):
            w = i * 2 * np.pi / n
            d = a * np.cos(w) + b * np.sin(w)
            v += [p + d * r0, q + d * r1 + t * self.r.uniform(-0.12, 0.12)]
            nn += [d, d]
            j = (i + 1) % n
            ix += [2 * i, 2 * i + 1, 2 * j, 2 * j, 2 * i + 1, 2 * j + 1]
        f = v[0] - v[1]
        if np.cross(v[1] - v[0], v[2] - v[0]) @ (nn[0] + nn[2]) < 0 or f is None:
            ix = [k for t3 in np.reshape(ix, (-1, 3)) for k in (t3[0], t3[2], t3[1])]
        self.ajoute(v, nn, ix, ao, 0, te, mat)
        bout = [v[2 * i + 1] for i in range(n)]
        ix = [k for i in range(1, n - 1) for k in (0, i, i + 1)]
        if np.cross(bout[1] - bout[0], bout[2] - bout[0]) @ t < 0:
            ix = [k for t3 in np.reshape(ix, (-1, 3)) for k in (t3[0], t3[2], t3[1])]
        self.ajoute(bout, [t] * n, ix, ao, 0, te, mat)

    def quille(self):
        us = np.linspace(-1, 1, 25)
        pts = [np.array([0, self.fond(u) - 0.08, u * self.l / 2 * (1 + (0.02 if u in (-1, 1) else 0))]) for u in us]
        for a, b in zip(pts, pts[1:]):
            self.poutre(a, b, 0.26, 0.34, LONG, 0.6, 0.3)
        # étrave et étambot
        h = min(self.coupe + (0.25 if self.coupe > 0.5 else 0.06), 1.06)
        for u, k in ((-1, h), (0.68, min(h, 0.8))):
            a, b = self.peau(u, 0.0, 0), self.peau(u, k, 0)
            a[0] = b[0] = 0
            self.poutre(a, b, 0.24, 0.42, DEBOUT, 0.8, 0.35, haut=(0, 0, 1))

    def bordes(self, nv=13, nu=34, ep=0.07):
        us = np.linspace(-1, 1, nu + 1)
        vs = np.linspace(0.02, 1, nv + 1)
        for s in (-1, 1):
            la = np.ones((nv, nu), bool)
            te = np.zeros((nv, nu))
            for j in range(nv):
                i = -int(self.r.integers(0, 6))
                while i < nu:
                    k = int(self.r.integers(6, 12))
                    absent = self.r.uniform() < self.manque * (0.4 + 1.6 * (j / nv) ** 1.5) and 0 < j < nv - 1
                    la[j, max(i, 0):i + k] = not absent
                    te[j, max(i, 0):i + k] = self.r.uniform()
                    i += k
                for i in range(nu):
                    u, v = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
                    if v > self.haut(u, s):
                        la[j, i] = False
                    for cote, cu, cv, ru, rv in self.trous:
                        if cote == s and ((u - cu) / ru) ** 2 + ((v - cv) / rv) ** 2 < 1 + 0.5 * self.r.uniform(-1, 1):
                            la[j, i] = False
            for j in range(nv):
                for i in range(nu):
                    if not la[j, i]:
                        continue
                    u0, u1 = us[i], us[i + 1]
                    v0, v1 = vs[j] + 0.0035, vs[j + 1] - 0.0035
                    # un bout cassé ne s'arrête pas droit
                    fin = i + 1 >= nu or not la[j, i + 1]
                    deb = i == 0 or not la[j, i - 1]
                    ua, ub = u0, u0
                    uc, ud = u1, u1
                    if fin and i + 1 < nu:
                        uc, ud = u1 + self.r.uniform(-0.02, 0.03), u1 + self.r.uniform(-0.02, 0.03)
                    if deb and i > 0:
                        ua, ub = u0 + self.r.uniform(-0.03, 0.02), u0 + self.r.uniform(-0.03, 0.02)
                    jeu = 0.035 * te[j, i] * (te[j, i] > 0.8) + (0.045 if j == nv - 2 else 0.0)
                    E = [self.peau(ua, v0, s, jeu + ep), self.peau(ub, v1, s, jeu + ep), self.peau(uc, v1, s, jeu + ep), self.peau(ud, v0, s, jeu + ep)]
                    D = [self.peau(ua, v0, s, jeu), self.peau(ub, v1, s, jeu), self.peau(uc, v1, s, jeu), self.peau(ud, v0, s, jeu)]
                    vers = np.array([s, -0.15, 0.0])
                    pe = 1.0
                    base = 0.72 + 0.28 * v0
                    self.quad(*E, vers, base, pe, te[j, i], LONG)
                    creux = 0.18 + 0.5 * v0 ** 2
                    self.quad(*D, -vers, creux, 0.0, te[j, i], LONG)
                    self.quad(E[1], D[1], D[2], E[2], np.array([0, 1.0, 0]), 0.45, 0.2, te[j, i], LONG)
                    if j == 0 or not la[j - 1, i]:
                        self.quad(E[0], D[0], D[3], E[3], np.array([0, -1.0, 0]), 0.4, 0.0, te[j, i], LONG)
                    if fin:
                        self.quad(E[2], D[2], D[3], E[3], np.array([0, 0, 1.0]), 0.6, 0.0, te[j, i], DEBOUT)
                    if deb:
                        self.quad(E[0], D[0], D[1], E[1], np.array([0, 0, -1.0]), 0.6, 0.0, te[j, i], DEBOUT)
        # tableau arrière
        for v in np.linspace(0.04, 0.96, 9):
            if v < self.haut(1, 0) and self.r.uniform() > self.manque:
                a, b = self.peau(1, v, -1), self.peau(1, v, 1)
                self.poutre(a, b, 0.07, (self.livet(1) - self.fond(1)) / 9 * 0.94, TRAVERS, 0.8, peint=0.8)

    def membrures(self, casse):
        for z in np.arange(-self.l / 2 + 0.9, self.l / 2 - 0.3, 0.62):
            u = z / (self.l / 2)
            for s in (-1, 1):
                h = min(self.haut(u, s) + self.r.uniform(-0.05, 0.28 if self.coupe > 0.5 else 0.1), 1.0 + (0.0 if self.r.uniform() < 0.7 else 0.08))
                if self.r.uniform() < casse:
                    h *= self.r.uniform(0.35, 0.8)
                vs = np.linspace(0.0, h, 7)
                te = self.r.uniform()
                for a, b in zip(vs, vs[1:]):
                    p, q = self.peau(u, a, s, -0.09), self.peau(u, b, s, -0.09)
                    p[2] = q[2] = z
                    self.poutre(p, q, 0.13, 0.17, DEBOUT, 0.3 + 0.6 * b ** 1.5, te, haut=(s, 0.2, 0))
            # varangue
            if self.fond(u) < 0.4 * self.d:
                p, q = self.peau(u, 0.12, -1), self.peau(u, 0.12, 1)
                self.poutre(p, q, 0.13, 0.22, TRAVERS, 0.25)

    def pont(self, part):
        f = self.phase
        for z in np.arange(-self.l / 2 + 1.8, self.l / 2 - 0.6, 1.24):
            u = z / (self.l / 2)
            y = self.livet(u) - 0.62
            w = self.large(u) - 0.05
            if self.r.uniform() < 0.85:
                self.poutre((-w, y - 0.14, z), (w * (1 if self.r.uniform() < 0.8 else 0.2), y - 0.14 - self.r.uniform(0, 0.1), z), 0.16, 0.18, TRAVERS, 0.45)
        zs = np.arange(-self.l / 2 + 1.4, self.l / 2 - 0.4, 1.24)
        for x in np.arange(-self.b / 2, self.b / 2, 0.24):
            for a, b in zip(zs, zs[1:]):
                u = (a + b) / self.l
                if abs(x + 0.12) > self.large(u) - 0.1:
                    continue
                k = 0.5 + 0.3 * np.sin(a * 0.7 + f[0] + x) + 0.3 * np.sin(x * 1.4 + f[1] - a * 0.35)
                if k > part + self.r.uniform(-0.15, 0.15):
                    continue
                y0, y1 = self.livet(2 * a / self.l) - 0.6, self.livet(2 * b / self.l) - 0.6
                bx = self.r.uniform(-0.01, 0.01)
                self.poutre((x + 0.12 + bx, y0, a), (x + 0.12, y1 - (0.35 if self.r.uniform() < 0.05 else 0), b + self.r.uniform(-0.02, 0.0)), 0.222, 0.055, LONG, 0.85)

    def lisse(self, part):
        us = np.linspace(-0.97, 0.99, 22)
        for s in (-1, 1):
            for a, b in zip(us, us[1:]):
                if self.haut(a, s) < 1.0 or self.r.uniform() > part:
                    continue
                self.poutre(self.peau(a, 1.0, s) + [0, 0.05, 0], self.peau(b, 1.0, s) + [0, 0.05, 0], 0.26, 0.09, LONG, 1.0, peint=0.7)

    def timonerie(self):
        z0, z1, w, h = 0.24 * self.l, 0.24 * self.l + 2.5, 1.05, 2.15
        y = self.livet(0.5) - 0.62
        for s in (-1, 1):
            for z in np.arange(z0, z1, 0.25):
                fen = z0 + 0.45 < z < z1 - 0.5
                for a, b in (((0, 1.05), (1.7, h)) if fen else ((0, h),)):
                    if self.r.uniform() > 0.1:
                        self.poutre((s * w, y + a, z + 0.125), (s * w, y + b, z + 0.125), 0.05, 0.24, DEBOUT, 0.85, peint=0.9, haut=(0, 0, 1))
        for z, porte in ((z0, False), (z1, True)):
            for x in np.arange(-w, w - 0.1, 0.262):
                milieu = abs(x + 0.13) < 0.42
                if porte and milieu:
                    continue
                for a, b in (((0, 1.05), (1.7, h)) if not porte and abs(x + 0.13) < 0.85 and abs(x + 0.13) > 0.1 else ((0, h),)):
                    self.poutre((x + 0.13, y + a, z), (x + 0.13, y + b, z), 0.25, 0.05, DEBOUT, 0.85, peint=0.9, haut=(0, 0, 1))
        for x in np.arange(-w - 0.2, w + 0.2, 0.25):
            if self.r.uniform() > 0.18:
                self.poutre((x + 0.125, y + h + 0.05, z0 - 0.25), (x + 0.125, y + h + 0.05, z1 + 0.2), 0.24, 0.05, LONG, 1.0, peint=0.5)

    def greement(self, mat, couche):
        y = self.fond(-0.2) + 0.4
        z = -0.2 * self.l / 2
        if mat > 0:
            self.tube((0, y, z), (0.25, self.d + mat, z + 0.35), 0.17, 0.13, DEBOUT)
        if couche:
            self.tube((-self.b * 0.35, self.d * min(self.coupe, 1) + 0.15, z + 1.0), (self.b * 0.95, self.d * 0.55, z + 7.5), 0.16, 0.09, LONG)
        # treuil et moteur rouillés
        yp = self.livet(-0.1) - 0.45 if self.coupe > 1 else self.d * 0.22
        self.tube((-0.75, yp + 0.25, z + 1.6), (0.75, yp + 0.25, z + 1.6), 0.26, 0.26, FER, 10)
        for x in (-0.8, 0.8):
            self.tube((x - 0.05, yp + 0.25, z + 1.6), (x + 0.05, yp + 0.25, z + 1.6), 0.46, 0.46, FER, 12)
        self.poutre((0, self.d * 0.26, 0.2 * self.l), (0, self.d * 0.26, 0.2 * self.l + 1.9), 0.8, 0.95, FER, 0.4)

    def fini(self):
        return np.concatenate(self.v), np.concatenate(self.n), np.concatenate(self.c), np.concatenate(self.ix)


FORMES = {
    "dundee": dict(graine=3, manque=0.10, trous=((1, -0.1, 0.62, 0.17, 0.2), (-1, 0.45, 0.5, 0.12, 0.16)), mat=3.6, pont=0.55),
    "chalutier": dict(graine=8, l=19.0, b=6.0, manque=0.06, trous=((-1, -0.55, 0.6, 0.16, 0.22),), timonerie=True, mat=2.2, pont=0.75),
    "carcasse": dict(graine=14, l=22.0, manque=0.42, coupe=0.74, pont=0.0, lisse=0.0, mat=0.0, mat_couche=True, membrures=0.2,
                     trous=((1, 0.1, 0.5, 0.3, 0.25), (-1, -0.3, 0.6, 0.25, 0.25))),
    "basse": dict(graine=21, l=17.0, b=5.4, d=3.6, manque=0.2, coupe=0.42, pont=0.0, lisse=0.0, mat=0.0, membrures=0.5),
}

if __name__ == "__main__":
    dossier = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/bretagne/epaves_bois")
    dossier.mkdir(parents=True, exist_ok=True)
    for nom, k in FORMES.items():
        q = Coque(**k)
        v, n, c, ix = q.fini()
        # dessus et demi-largeur par tiers (sans mât ni timonerie) pour les obstacles
        g = []
        for a, b in ((-0.5, -0.2), (-0.2, 0.2), (0.2, 0.5)):
            m = (v[:, 2] > a * q.l) & (v[:, 2] < b * q.l) & (c[:, 3] == LONG) & (v[:, 1] < q.livet(-1) + 0.3)
            g.append((round(float(np.percentile(v[m, 1], 99)), 2), round(float(np.percentile(abs(v[m, 0]), 96)), 2)))
        bk.glb(dossier / f"{nom}.glb", nom, v, n, c, ix)
        print(nom, len(v), "sommets,", len(ix) // 3, "triangles, L", q.l, "D", q.d, "gabarit", g)
