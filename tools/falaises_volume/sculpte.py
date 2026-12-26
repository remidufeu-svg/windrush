"""Falaises sculptées en volume (remi, 26 déc. 2026) : île de la Grotte plus petite, dessus en prairie, tunnel
irrégulier ; cap au nord de la mer intérieure ouvert pour y encastrer la base sous-marine.

  python3 tools/falaises_volume/sculpte.py DOSSIER

DOSSIER contient les grilles sorties par « applique.gd -- lire » (hgt, depth, map, splat, biome). Écrit au même
endroit les grilles retouchées et les maillages, que « applique.gd -- ecrire » range dans maps/bretagne.
Principe : une densité 3D (positive dans la roche) maillée à 1 m ; la grille de hauteur à 3,4 m du jeu, le relief
et les fonds en sont déduits, donc ce qu'on voit et ce qui arrête la planche coïncident.
Dépendances : numpy, scipy, scikit-image."""
import os, sys
import numpy as np
from scipy import ndimage as nd
from scipy.spatial import cKDTree
from skimage import measure

X0, Z0, PAS, LARG, HAUT = -1982.2, -1234.2, 3.4, 1167, 727
YB, YH = -9.0, 27.0                       # hauteurs du volume
# --- base sous-marine : mêmes valeurs que POS dans base_sous_marine.gd, cap 0
BASE = (-1122.0, 512.0)
DEMI_X, DEMI_Z, FOND_BASE = 41.5, 52.0, -4.6
TROU = (10.0, 6.0)                        # trou de bombe du toit (repère de la base)
SAILLIE = (4.0, 6.0)                      # béton qui dépasse de la falaise : moyenne, écart d'un coin à l'autre
# --- île de la Grotte : cœurs (x, z, rayon), hauteur de la prairie d'ouest en est
ILE = [(1448, -128, 38), (1492, -141, 50), (1551, -151, 56), (1611, -156, 57), (1652, -153, 46)]
PLAGE = (1464.0, -82.0)
# îlots des Arches : cœurs (x, z, rayon), sommet, passages (polyligne, demi-largeur, hauteur)
ILOTS = [
    ([(1197, -258, 23), (1211, -246, 19)], 11.0, [((1171, -278), (1200, -255), (1231, -228)), 7.5, 7.5]),
    ([(1352, -406, 14), (1362, -367, 20), (1370, -327, 24), (1371, -296, 29)], 13.0, [((1334, -308), (1368, -294), (1407, -277)), 8.0, 8.5]),
    ([(1504, -342, 20), (1532, -338, 29), (1557, -316, 21)], 15.0, [((1518, -378), (1527, -344), (1521, -302)), 8.5, 9.0]),
]
# tunnel : x, z, demi-largeur, hauteur de voûte
GROTTE = [(1628, -262, 17, 13), (1633, -228, 13, 11.5), (1640, -207, 9.5, 8.5), (1654, -189, 9, 8.5), (1656, -170, 15, 12.5),
          (1645, -153, 15, 13.5), (1641, -137, 9.5, 9), (1652, -121, 9, 8.5), (1662, -107, 13, 11), (1664, -88, 11, 10), (1669, -64, 16, 13)]
PUITS_JOUR = (1648.0, -162.0, 7.0)        # trou dans la voûte de la grande chambre
# fenêtre sur la mer, à l'est : elle éclaire le coude et sert de seconde sortie
FENETRE = [(1652, -126, 7, 7.5), (1672, -132, 6.5, 7), (1692, -129, 8, 9), (1716, -134, 12, 11)]
PILIER = (1636.5, -164.0, 2.6)


def pas(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bruit(forme, maille, graine):
    """Bruit lisse dans [-1, 1], une valeur tirée tous les « maille » points."""
    maille = np.broadcast_to(maille, len(forme))
    r = np.random.default_rng(graine)
    n = [int(np.ceil(f / m)) + 4 for f, m in zip(forme, maille)]
    a = r.uniform(-1, 1, n).astype(np.float32)
    for ax, (f, m) in enumerate(zip(forme, maille)):
        t = np.arange(f) / m + 1.0
        i = t.astype(int)
        u = (t - i).astype(np.float32)
        w = [(1 - u) ** 3 / 6, (3 * u ** 3 - 6 * u ** 2 + 4) / 6, (-3 * u ** 3 + 3 * u ** 2 + 3 * u + 1) / 6, u ** 3 / 6]
        s = [1] * len(forme)
        s[ax] = f
        a = sum(np.take(a, i - 1 + k, axis=ax) * w[k].reshape(s) for k in range(4))
    return np.clip(a * 2.0, -1, 1)


def lit(g, x, z):
    return nd.map_coordinates(g, [(z - Z0) / PAS, (x - X0) / PAS], order=1, mode="nearest")


def grille(boite):
    x0, x1, z0, z1 = boite
    return np.meshgrid(np.arange(x0, x1 + 1.0), np.arange(z0, z1 + 1.0))       # [z, x]


def coeurs(x, z, l, k=14.0):
    """Distance signée (positive dedans) à une réunion fondue de disques."""
    return k * np.log(sum(np.exp((r - np.hypot(x - a, z - b)) / k) for a, b, r in l))


def ligne(x, z, pts):
    """Distance à une polyligne ; rend aussi les attributs interpolés au point le plus proche."""
    best = np.full(x.shape, 1e9)
    att = np.zeros(x.shape + (len(pts[0]) - 2,))
    for p, q in zip(pts[:-1], pts[1:]):
        dx, dz = q[0] - p[0], q[1] - p[1]
        t = np.clip(((x - p[0]) * dx + (z - p[1]) * dz) / (dx * dx + dz * dz), 0, 1)
        d = np.hypot(x - p[0] - t * dx, z - p[1] - t * dz)
        m = d < best
        best = np.where(m, d, best)
        ts = pas(0, 1, t)
        for i in range(att.shape[-1]):
            att[..., i] = np.where(m, p[2 + i] + (q[2 + i] - p[2 + i]) * ts, att[..., i])
    return best, att


def doux_min(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def galerie(x, z, y, pts, fond, n):
    """Creux d'une galerie : largeur et voûte changent, une paroi avance quand l'autre recule."""
    d, a = ligne(x, z, pts)
    d, w, hv = d[None], a[..., 0][None], a[..., 1][None]
    w = w + 2.6 * n[0]
    hv = hv + 2.4 * n[1]
    # voûte en ogive dissymétrique : profil de superellipse, étroit en haut par endroits
    e = 2.3 + 0.7 * n[2]
    yy = np.maximum(y, 0.0)
    r = (np.clip(d / np.maximum(w, 1.0), 0, 9) ** e + np.clip(yy / np.maximum(hv, 1.0), 0, 9) ** e) ** (1.0 / e)
    creux = (r - 1.0) * np.minimum(w, hv) + 1.5 * n[3] + 0.7 * n[4]
    # passage toujours libre pour un gréement de 5 m
    libre = np.maximum(d - 6.0, y - 7.0)
    return np.maximum(np.minimum(creux, libre), fond - y)


def roche(boite, graine):
    x, z = grille(boite)
    y = np.arange(YB, YH + 1.0)[:, None, None]
    forme = (y.shape[0],) + x.shape
    b = lambda m, g: bruit(forme, m, graine + g)
    return x, z, y, forme, b


def maille(dens, x, z, D, haut, dossier, nom, mask=None):
    """Isosurface : on ne garde que les parois et une bande de 19 m sur le dessus, le relief fait le reste."""
    v, f, _, _ = measure.marching_cubes(np.pad(dens, 1, constant_values=-1.0).astype(np.float32), 0.0)
    v -= 1.0
    X, Y, Z = v[:, 2] + x[0, 0], v[:, 0] + YB, v[:, 1] + z[0, 0]
    c2 = [v[:, 1], v[:, 2]]
    dv = nd.map_coordinates(D, c2, order=1, mode="nearest")
    hv = nd.map_coordinates(haut, c2, order=1, mode="nearest")
    dessus = Y > hv - 1.5
    # normales : gradient de la densité lissée
    dl = nd.gaussian_filter(np.pad(dens, 1, mode="edge").astype(np.float32), 0.7)
    g = np.stack([-nd.map_coordinates(np.gradient(dl, axis=a), (v + 1.0).T, order=1, mode="nearest") for a in (2, 0, 1)], 1)
    g /= np.linalg.norm(g, axis=1, keepdims=True) + 1e-9
    # occlusion : part d'air autour du point
    air = nd.gaussian_filter((dens < 0).astype(np.float32), 3.0)
    occ = np.clip(nd.map_coordinates(air, v.T, order=1, mode="nearest") / 0.46, 0.22, 1.0)
    # blocs : cellules de Voronoï aplaties, joints sombres entre elles
    r = np.random.default_rng(5)
    e = np.array([7.0, 3.6, 7.0])
    lo, hi = np.array([X.min(), Y.min(), Z.min()]) / e - 1, np.array([X.max(), Y.max(), Z.max()]) / e + 1
    gr = np.stack(np.meshgrid(*[np.arange(a, b) for a, b in zip(lo, hi)], indexing="ij"), -1).reshape(-1, 3)
    gr += r.uniform(-0.45, 0.45, gr.shape)
    q = np.stack([X, Y, Z], 1) / e
    dd, ii = cKDTree(gr).query(q, k=2)
    joint = (1.0 - pas(0.02, 0.13, dd[:, 1] - dd[:, 0])) * 0.75
    ton = r.uniform(0.25, 0.75, len(gr))[ii[:, 0]]
    Y = Y - np.where(dessus, 0.5 * pas(11.0, 18.0, dv), 0.0)          # bord de la bande glissé sous le relief
    garde = ~(dessus & (dv > 19.0)) & (Y > YB + 1.2)
    bx = (X > x[0, 0] + 0.6) & (X < x[0, -1] - 0.6) & (Z > z[0, 0] + 0.6) & (Z < z[-1, 0] - 0.6)
    garde &= bx
    if mask is not None:
        garde &= nd.map_coordinates(mask.astype(np.float32), c2, order=1, mode="nearest") > 0.5
    f = f[garde[f].all(1)]
    P = np.stack([X, Y, Z], 1).astype("<f4")
    # sens des faces : celui des normales
    t = P[f]
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    if (n * g[f[:, 0]]).sum(1).mean() > 0:                              # Godot : faces dans le sens horaire
        f = f[:, ::-1]
    C = np.stack([joint, ton, occ, np.ones_like(occ)], 1).astype("<f4")
    # morceaux de 96 m
    ctr = P[f].mean(1)
    cle = np.floor(ctr[:, 0] / 96.0).astype(int) * 1000 + np.floor(ctr[:, 2] / 96.0).astype(int)
    k = 0
    for c in np.unique(cle):
        fs = f[cle == c]
        u, inv = np.unique(fs, return_inverse=True)
        if len(fs) < 40:
            continue
        with open(os.path.join(dossier, "m_%s_%02d.bin" % (nom, k)), "wb") as s:
            np.array([len(u), fs.size], "<i4").tofile(s)
            P[u].tofile(s)
            g[u].astype("<f4").tofile(s)
            C[u].tofile(s)
            inv.reshape(-1).astype("<i4").tofile(s)
        k += 1
    print(nom, k, "morceaux", len(f), "triangles")


def colonnes(dens, haut):
    """Par colonne : roche pleine du fond au sommet (D = distance au vide), sol au niveau de l'eau."""
    ys = np.arange(YB, YH + 1.0)
    sol = dens > 0
    plein = np.ones(dens.shape[1:], bool)
    for k, y in enumerate(ys):
        plein &= sol[k] | (y < -4.0) | (y > haut - 1.6)
    D = nd.distance_transform_edt(plein).astype(np.float32)
    i0 = int(0.0 - YB)
    # sommet de la roche continue au-dessus de l'eau ; sinon plus haut solide sous l'eau
    mer = ~(sol[i0] | sol[i0 + 1])
    h = np.full(dens.shape[1:], YB, np.float32)
    for k in range(i0 + 1):
        a = np.where(sol[k] & ~sol[min(k + 1, len(ys) - 1)], ys[k] + dens[k] / (dens[k] - dens[k + 1] - 1e-9), h)
        h = np.maximum(h, np.where(sol[k], a, h))
    haut_c = np.zeros(dens.shape[1:], np.float32)
    ouvert = np.ones(dens.shape[1:], bool)
    for k in range(i0, len(ys) - 1):
        fin = sol[k] & ~sol[k + 1] & ouvert & (k >= i0)
        haut_c = np.where(fin, ys[k] + dens[k] / (dens[k] - dens[k + 1] + 1e-9), haut_c)
        ouvert &= ~fin
    return D, np.where(mer, np.minimum(h, -0.6), haut_c), mer


def laplace(h, libre, n=4000):
    """Fond de mer continu là où l'ancienne île disparaît."""
    lib = libre.copy()
    ind = nd.distance_transform_edt(lib, return_distances=False, return_indices=True)
    a = h[tuple(ind)].copy()
    for _ in range(n):
        m = 0.25 * (np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1))
        a[lib] = m[lib]
    return a


# ================================================================== île de la Grotte et îlots des Arches

BOITE_G = (1130.0, 1752.0, -476.0, -16.0)


def zone_grotte(X, Z):
    """Cellules de la grille refaites : toute l'ancienne île et ses îlots, sauf les voisins de l'ouest."""
    a = (X > 1091) & (X < 1738) & (Z > -342) & (Z < -22) & ~((X < 1119) & (Z > -99))
    return a | ((X > 1158) & (X < 1641) & (Z > -469) & (Z <= -342))


def prairie(x, z, dos):
    """Dos d'herbe lisse : bas et doux vers la plage au sud-ouest, haut au-dessus de la grotte, bords inégaux."""
    n = bruit(x.shape, 60, 31) * 1.3 + bruit(x.shape, 26, 32) * 0.3
    bord = 5.5 + 9.5 * pas(1470, 1620, x) + 2.6 * bruit(x.shape, 30, 33) + 1.6 * bruit(x.shape, 13, 34)
    coeur = 11.5 + 6.5 * pas(1440, 1600, x) + n
    return bord + (coeur - bord) * pas(-2.0, 34.0, dos)


def grotte(fond):
    x, z, y, forme, b = roche(BOITE_G, 100)
    c2 = 10.0 * bruit(x.shape, 32, 1) + 6.0 * bruit(x.shape, 14, 2) + 2.5 * bruit(x.shape, 7, 3)
    # failles : entailles étroites qui rentrent dans la prairie
    c2 -= 9.0 * np.exp(-(bruit(x.shape, 24, 4) / 0.07) ** 2) * pas(-0.2, 0.3, bruit(x.shape, 45, 5))
    d = coeurs(x, z, ILE) + c2
    haut = prairie(x, z, d)
    for l, s, _ in ILOTS:
        e = coeurs(x, z, l, 9.0) + 0.75 * c2
        hs = s - 5.0 + 3.0 * bruit(x.shape, 16, 40) + 1.2 * bruit(x.shape, 7, 41) + 6.0 * pas(0, 20, e) - 0.05 * np.hypot(x - l[-1][0], z - l[-1][1])
        haut = np.where(e > d, hs, haut)
        d = np.maximum(d, e)
    # parois : ressauts, surplombs et fissures ; pied d'éboulis qui déborde sous l'eau
    vires = 2.2 * b((3.2, 26, 26), 10)
    p = d[None] + 3.8 * b((11, 13, 13), 11) + vires + 1.7 * b(5, 12) + 0.7 * b(2.6, 13)
    p = p + np.clip(3.5 - y, 0, 12) * (1.3 + 0.9 * bruit(x.shape, 22, 14)[None])
    # raideur : à-pic ici, pan incliné là
    p = np.where(p > 0, p, p * 0.8) * (0.42 + 0.6 * pas(-0.45, 0.25, bruit(x.shape, 38, 15)))[None]
    dens = doux_min(p, haut[None] - y, 2.6)
    # grotte
    n = [b((40, 11, 11), 20), b((40, 13, 13), 21), b((40, 24, 24), 22), b((5, 6, 6), 23), b((2.8, 3.2, 3.2), 24)]
    fg = -6.4
    creux = np.minimum(galerie(x, z, y, GROTTE, fg, n), galerie(x, z, y, FENETRE, fg, n))
    dp = np.hypot(x - PUITS_JOUR[0], z - PUITS_JOUR[1])[None]
    creux = np.minimum(creux, np.maximum(dp - PUITS_JOUR[2] - 1.6 * n[3] - 0.12 * (y - 10.0), 4.0 - y))
    creux = np.maximum(creux, PILIER[2] + 0.9 * n[3] + 0.10 * np.abs(y - 4.0) - np.hypot(x - PILIER[0], z - PILIER[1])[None])
    dens = np.minimum(dens, creux)
    for _, _, (pts, w, hv) in ILOTS:
        dens = np.minimum(dens, galerie(x, z, y, [(a, c, w, hv) for a, c in pts], fg, n))
    # rien ne flotte : seuls les blocs reliés au fond restent
    dens[0] = np.maximum(dens[0], 0.5)
    lab, _ = nd.label(dens > 0)
    dens = np.where((dens > 0) & (lab != lab[0, 0, 0]), -0.3, dens)
    return x, z, dens, haut


# ================================================================== brèche de la base sous-marine

BOITE_B = (-1240.0, -1004.0, 392.0, 636.0)


def baie(x, z):
    """Distance au vide (négative dedans) : emprise de la base, puis deux criques qui s'évasent."""
    u, v = x - BASE[0], z - BASE[1]
    n = 5.0 * bruit(x.shape, 20, 51) + 2.5 * bruit(x.shape, 9, 52)
    bloc = np.maximum(np.abs(u) - DEMI_X + 0.9, np.abs(v) - DEMI_Z)
    a = np.abs(v) - DEMI_Z + SAILLIE[0] + SAILLIE[1] * np.tanh(u / 25) * np.tanh(v / 25)   # devant la falaise
    large = 41.5 + 0.55 * np.clip(a, 0, 60) + 0.012 * np.clip(a, 0, 60) ** 2
    cr = np.maximum(np.abs(u) - large + n * pas(0, 14, a), -a)
    return np.minimum(bloc, cr), a, u


def cap_base(h):
    x, z, y, forme, b = roche(BOITE_B, 300)
    d, a, u = baie(x, z)
    sol = lit(h, x, z)
    # la falaise serre la base, juste sous son toit (17 m), plus haute par endroits
    pres = np.hypot(np.maximum(np.abs(u) - DEMI_X, 0), np.maximum(a, 0))
    cible = 13.6 + 2.0 * np.exp(-pres / 14.0) + 3.0 * bruit(x.shape, 26, 60) + 1.0 * bruit(x.shape, 9, 62) + 0.0032 * pres ** 2
    haut = np.where(sol > 0.3, doux_min(sol, cible, 3.0), sol)
    haut = np.where((sol > 0.3) & (pres < 30.0), np.maximum(haut, sol + (cible - sol) * (1.0 - pas(0.0, 30.0, pres))), haut)
    haut = nd.gaussian_filter(haut, 1.5)
    r = 1.0 * pas(0, 6, a)                                                  # ni bruit ni ressaut contre le béton
    p = d[None] + r * (2.4 * b((9, 12, 12), 11) + 2.0 * b((3.2, 24, 24), 10) + 1.2 * b(5, 12) + 0.5 * b(2.6, 13))
    p = p + r * np.clip(3.0 - y, 0, 12) * 0.9
    # la roche enveloppe les coins sans jamais mordre sur les couloirs
    libre = np.maximum(np.abs(u) - DEMI_X - 0.5 - 0.12 * np.clip(np.abs(z - BASE[1]) - DEMI_Z, 0, 60), DEMI_Z - 3.0 - np.abs(z - BASE[1]))
    p = np.minimum(p, libre[None])
    dens = doux_min(p * 0.8, haut[None] - y, 2.0)
    # terre et herbe ont repris le toit, par langues ; restent à nu les façades, le trou de bombe et des plaques de dalle
    langue = np.minimum(DEMI_Z - 8.0 - np.abs(z - BASE[1]) + 6.0 * bruit(x.shape, 13, 61), np.hypot(u - TROU[0], z - BASE[1] - TROU[1]) - 10.0)
    langue = np.minimum(langue, DEMI_X + 5.0 - np.abs(u))
    langue = np.minimum(langue, 14.0 * (bruit(x.shape, 15, 64) + 0.55 + 1.2 * pas(18, 38, np.abs(u))))
    talus = np.minimum(np.minimum(y - 11.5, 17.0 + 2.6 * pas(0, 7, langue)[None] + 0.5 * bruit(x.shape, 7, 62)[None] - y), langue[None] * 0.7)
    dens = np.maximum(dens, talus)
    return x, z, dens, haut, d, sol


def main():
    dos = sys.argv[1]
    lis = lambda n, t, c: np.fromfile(os.path.join(dos, n + ".bin"), t).reshape(c)
    h = lis("hgt", "<f4", (HAUT, LARG))
    X, Z = np.meshgrid(X0 + PAS * np.arange(LARG), Z0 + PAS * np.arange(HAUT))
    h1, rel = h.copy(), np.zeros_like(h)                                    # rel : hauteur du maillage de relief
    D4 = np.full_like(h, 99.0)
    # --- grotte
    zg = zone_grotte(X, Z)
    fond = laplace(h, zg & (h > -9.0))
    # au moins 7 m d'eau, sans marche au bord de la zone refaite
    fond = np.minimum(fond, np.maximum(-7.0, fond - 0.08 * PAS * nd.distance_transform_edt(zg)))
    x, z, dens, haut = grotte(fond)
    D, sol, mer = colonnes(dens, haut)
    maille(dens, x, z, D, haut, dos, "grotte")
    i, j = np.where((X >= BOITE_G[0]) & (X <= BOITE_G[1]) & (Z >= BOITE_G[2]) & (Z <= BOITE_G[3]) & zg)
    ix, iz = (X[i, j] - BOITE_G[0]).astype(int), (Z[i, j] - BOITE_G[2]).astype(int)
    h1[zg] = fond[zg]
    s = sol[iz, ix]
    # sous le bas du volume, le pied de roche descend en talus jusqu'au vrai fond
    bas = np.full_like(h, -99.0)
    bas[i, j] = np.minimum(s, -1.0)
    bas[bas < YB + 0.6] = -99.0
    dist, (pi, pj) = nd.distance_transform_edt(bas < -98.0, return_indices=True)
    bas = np.where(bas < -98.0, bas[pi, pj] - 0.7 * PAS * dist, bas)
    h1[i, j] = np.where(s > 0, s, np.maximum(fond[i, j], bas[i, j]))
    D4[zg] = 0.0
    D4[i, j] = D[iz, ix]
    # sable au sud-ouest
    # croissant : bord ondulé, dessus en petites bosses, plus long vers l'est
    dx, dz = X - PLAGE[0], Z - PLAGE[1]
    r = np.hypot(dx * np.where(dx > 0, 0.50, 0.85), dz * 1.25 + 0.006 * dx * dx)
    r += 5.0 * np.sin(X * 0.071 + 0.8) + 3.5 * np.sin(X * 0.163 + Z * 0.09) + 2.0 * np.sin(Z * 0.21 - X * 0.05)
    bosse = 0.35 * np.sin(X * 0.19 + Z * 0.11) + 0.3 * np.sin(Z * 0.27 - X * 0.13 + 2.0)
    sable = 2.3 - 0.11 * np.maximum(r - 4.0, 0) + bosse * np.clip(1.4 - r / 24.0, 0, 1)
    ps = zg & (sable > h1) & (sable > -7.0) & (Z > -106)
    h1[ps] = sable[ps]
    # --- base
    x, z, dens, haut, d, s0 = cap_base(h)
    D, sol, mer = colonnes(dens, haut)
    refait = ((d < 20.0) | (np.abs(haut - s0) > 0.25)) & (s0 > -3.5)
    maille(dens, x, z, D, haut, dos, "base", refait)
    nd.binary_erosion(refait, iterations=2).astype("u1").tofile(os.path.join(dos, "coupe.bin"))   # anciennes parois à ôter
    zb = (X >= BOITE_B[0]) & (X <= BOITE_B[1]) & (Z >= BOITE_B[2]) & (Z <= BOITE_B[3])
    i, j = np.where(zb)
    ix, iz = (X[i, j] - BOITE_B[0]).astype(int), (Z[i, j] - BOITE_B[2]).astype(int)
    H4 = haut[iz, ix]
    s = sol[iz, ix]
    a = np.abs(Z[i, j] - BASE[1]) - DEMI_Z
    h1[i, j] = np.where(s > 0, np.maximum(s, 0.4), np.minimum(h[i, j], -1.6))
    h1[i, j] = np.where(d[iz, ix] > 3.0, H4, h1[i, j])
    D4[i, j] = np.where(h[i, j] > 0, D[iz, ix], 99.0)
    # chenal dragué des deux côtés jusqu'à l'eau profonde
    ax, az = np.abs(X - BASE[0]), np.abs(Z - BASE[1]) - DEMI_Z
    lw = 41.0 + 0.10 * np.clip(az, 0, 200)
    cote = np.maximum(ax - lw, np.maximum(az - 200.0, 0) * 0.5)
    dr = np.minimum(FOND_BASE + 0.16 * np.maximum(cote, 0), 0.0)
    m = (h1 < 0.0) & (cote < 26.0) & (az < 260.0) | (ax < DEMI_X - 0.5) & (az <= 0.0)
    h1[m] = np.minimum(h1[m], dr[m])
    h1.astype("<f4").tofile(os.path.join(dos, "hgt1.bin"))
    # relief : prairie au cœur, caché dans la roche près des parois, fond dans l'eau
    rel = h1.copy()
    c = D4 < 99.0
    pente = c & (h1 > 0)
    rel[pente] = np.maximum(h1 - 0.35 * (1.0 - pas(11.0, 16.0, D4)) - 2.6 * np.maximum(11.0 - D4, 0.0), -5.5)[pente]
    rel[ps] = h1[ps]
    m = (ax < DEMI_X + 5.0) & (az < 3.0)
    rel[m & (ax >= DEMI_X - 0.5)] = -5.5
    rel[m & (ax < DEMI_X - 0.5)] = FOND_BASE
    rel.astype("<f4").tofile(os.path.join(dos, "rel1.bin"))
    D4.astype("<f4").tofile(os.path.join(dos, "vide.bin"))
    zone = zg | zb | (np.abs(h1 - h) > 0.01)
    zg.astype("u1").tofile(os.path.join(dos, "zone_ile.bin"))
    zone.astype("u1").tofile(os.path.join(dos, "zone.bin"))
    # --- mer : fond, distance à la côte, vagues de bord, cap de la côte
    dep = lis("depth", "<f4", (364, 584, 4)).copy()
    def cote_sd(g):
        t = g > 0.35
        return np.where(t, nd.distance_transform_edt(t), -nd.distance_transform_edt(~t)) * PAS
    s0, s1 = cote_sd(h), cote_sd(h1)
    s1 = nd.gaussian_filter(s1, 0.8)
    ch = np.abs(s1 - nd.gaussian_filter(s0, 0.8)) > 0.8
    g = np.clip(s1, -160, 200)[::2, ::2]
    gz, gx = np.gradient(nd.gaussian_filter(s1, 1.5))
    an = np.arctan2(gz, gx)[::2, ::2]
    ch = ch[::2, ::2][:364, :584]
    dep[..., 0] = h1[::2, ::2][:364, :584]
    dep[..., 1] = np.where(ch, g[:364, :584], dep[..., 1])
    dep[..., 2] = np.where(ch, pas(-95, -35, g[:364, :584]), dep[..., 2])
    dep[..., 3] = np.where(ch, an[:364, :584], dep[..., 3])
    # pas de vagues de bord dans la base ni dans le tunnel : eau d'abri
    xc, zc = X[::2, ::2][:364, :584], Z[::2, ::2][:364, :584]
    abri = 1.0 - pas(0.0, 40.0, np.maximum(np.abs(xc - BASE[0]) - 44, np.abs(zc - BASE[1]) - 72))
    abri = np.maximum(abri, 1.0 - pas(14.0, 26.0, ligne(xc, zc, [p for p in GROTTE[1:-1]])[0]))
    dep[..., 2] *= 1.0 - abri
    dep.astype("<f4").tofile(os.path.join(dos, "depth1.bin"))
    # --- matières du sol (r granit, g galets, b lande, a sable) et paysage
    sp = lis("splat", "u1", (HAUT, LARG, 4)).astype(np.float32) / 255
    gz, gx = np.gradient(np.where(rel < -5, np.nan, rel), PAS)
    pe = np.nan_to_num(np.hypot(gx, gz), nan=0.0)
    nb = bruit(h.shape, 5, 70)
    T = np.zeros_like(sp)
    T[..., 2] = 1.0
    ro = np.clip(pas(0.45, 0.8, pe), 0, 1)
    T[..., 0], T[..., 2] = ro, 1 - ro
    ilot = zg & (h1 > 0) & ((Z < -246) | (X < 1326))
    T[ilot] = np.stack([pas(-0.2, 0.5, nb)] + [0 * nb] + [1 - pas(-0.2, 0.5, nb)] + [0 * nb], -1)[ilot]
    voute = zg & (h1 <= 0) & (nd.distance_transform_edt(~(zg & (h1 > 5.0))) < 5.0) & (np.hypot(X - 1650, Z + 150) < 62)
    voute |= (np.abs(X - BASE[0]) < DEMI_X + 4) & (np.abs(Z - BASE[1]) < DEMI_Z - 2)
    T[(h1 <= 0.0) & ~voute] = (0.25, 0, 0, 0.75)
    T[(h1 > 0.0) & (h1 < 5.5) & (D4 < 9.0)] = (1, 0, 0, 0)               # pied des parois : roche nue
    T[ps & (h1 > -3)] = (0, 0, 0, 1)
    zs = (zg | voute | zb & (d.shape[0] > 0) & ((h1 > h + 0.5) | (h1 < 0) & (h > -0.5)))
    w = nd.gaussian_filter(zs.astype(np.float32), 0.7)[..., None]
    sp = sp * (1 - w) + T * w
    (np.clip(sp, 0, 1) * 255 + 0.5).astype("u1").tofile(os.path.join(dos, "splat1.bin"))
    # --- vignette de la carte : couleurs de l'ancienne, reprises par hauteur
    mp = lis("map", "<f4", (364, 584, 4)).copy()
    hc0, hc1 = h[::2, ::2][:364, :584], dep[..., 0]
    q = np.abs(hc1 - hc0) > 0.3
    bins = np.linspace(-45, 40, 171)
    k0 = np.digitize(hc0, bins)
    pal = np.stack([[np.median(mp[k0 == b, c]) if (k0 == b).sum() > 3 else np.nan for b in range(172)] for c in range(3)], 1)
    ok = ~np.isnan(pal[:, 0])
    pal = np.stack([np.interp(np.arange(172), np.where(ok)[0], pal[ok, c]) for c in range(3)], 1)
    mp[q, :3] = pal[np.digitize(hc1, bins)][q]
    mp.astype("<f4").tofile(os.path.join(dos, "map1.bin"))
    # contrôle : largeur libre du tunnel et des passages, sur la grille du jeu
    for nom, pts in [("grotte", GROTTE), ("fenêtre", FENETRE[1:-1])] + [("arche", [(a, c, 0) for a, c in i[2][0]]) for i in ILOTS]:
        t = np.concatenate([np.linspace(p[:2], q[:2], 12) for p, q in zip(pts[:-1], pts[1:])])
        o = [nd.distance_transform_edt(h1 < -1.0)[int(round((b - Z0) / PAS)), int(round((a - X0) / PAS))] * 2 * PAS for a, b in t]
        print(nom, "largeur libre mini %.0f m, fond %.1f" % (min(o), lit(h1, t[:, 0], t[:, 1]).max()))
    print("terre de l'île : %.1f ha avant, %.1f ha après" % ((h[zg] > 0).sum() * PAS ** 2 / 1e4, (h1[zg] > 0).sum() * PAS ** 2 / 1e4))


if __name__ == "__main__":
    main()
