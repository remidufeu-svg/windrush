"""Bake de la map Porz Gwenn (WINDCHASERS) depuis le plan v5 validé.

Lit plan5.py (le plan 2D, unités de conception D, mètres jeu = 1,3 x D) et écrit, en mètres
du jeu, les données brutes que tools/porz_bake.gd (Godot) transforme en scène + ressources :
  hgt.bin    float32 [GH, GW]  hauteur du sol (m, 0 = niveau de la mer), pas 4 m
  splat.bin  uint8 [GH, GW, 4] granite, galets, lande, sable (somme 255)
  coast.bin  float32 [CH, CW, 3] distance signée à la côte (mer < 0), cap de la normale vers la
             terre, présence des vagues de bord ; pas 8 m
  map.bin    uint8 [CH, CW, 3] carte des prévisions
  shore.bin  float32 [GW, 2] rivage du continent (z) et part de plage, par colonne
  objects.json  décor, balisage, zones, spawns
Usage : python3 bake_porz.py <plan5.py> <dossier de sortie>
"""
import sys, os, json, math, random
import numpy as np
from scipy import ndimage

PLAN = sys.argv[1] if len(sys.argv) > 1 else "/home/user/pb/plan5.py"
OUT = sys.argv[2] if len(sys.argv) > 2 else "/tmp/proj/maps/porz_gwenn/src"
os.makedirs(OUT, exist_ok=True)
G = {"__name__": "plan"}
exec(open(PLAN).read(), G)
# remi 14 déc. : map réduite aux 2/3 (distances), maisons et rochers gardent leur taille.
F = 2.0 / 3.0
KS = G["K"]            # tailles (rochers, maisons) : inchangées
K = G["K"] * F         # positions et distances
S = G["S"]; PX0 = G["X0"]; PZ0 = G["Z0"]; PW = G["W"]; PH = G["H"]
land = G["land"]; sd = G["sd"] * K; depth = G["depth"]; bank = G["bank"]; estran = G["estran"]
beach = G["beach"]; NOISE = G["NOISE"]; NOISE2 = G["NOISE2"]; RIDGE = G["RIDGE"]; NOISE3 = G["NOISE3"]
XX = G["XX"] * K; ZZ = G["ZZ"] * K
def g2(p): return [round(float(p[0]) * K, 2), round(float(p[1]) * K, 2)]

# ---------------- grille du jeu ----------------
STEP = 4.0
GX0, GX1, GZ0, GZ1 = -1736.0, 1736.0, -2296.0, 1336.0
GW = int((GX1 - GX0) / STEP) + 1; GH = int((GZ1 - GZ0) / STEP) + 1
gx = GX0 + np.arange(GW) * STEP; gz = GZ0 + np.arange(GH) * STEP
# coordonnées pixel du plan (centre de pixel j <-> x = PX0*K + (j+0.5)*2)
def to_plan(xm, zm):
    return (zm / K - PZ0) / S - 0.5, (xm / K - PX0) / S - 0.5
GZZ, GXX = np.meshgrid(gz, gx, indexing="ij")
pi, pj = to_plan(GXX, GZZ)
def samp(a, order=1, mode="nearest"):
    return ndimage.map_coordinates(a.astype(np.float32), [pi, pj], order=order, mode=mode)
ZS = 1160.0 * F
south = GZZ > ZS   # au-delà du plan : terre (le plan s'arrête à z 1170 x F)

# ---------------- relief ----------------
rng = np.random.default_rng(12)
def gnoise(cell_m, seed):
    r = np.random.default_rng(seed)
    gw_, gh_ = int(GW * STEP / cell_m) + 3, int(GH * STEP / cell_m) + 3
    a = r.random((gh_, gw_)).astype(np.float32)
    return ndimage.zoom(a, (GH / (gh_ - 2), GW / (gw_ - 2)), order=3)[:GH, :GW] * 2 - 1
n_big = 0.6 * gnoise(700, 31) + 0.4 * gnoise(260, 32)
n_mid = gnoise(90, 33)
n_small = gnoise(26, 34)
n_ridge = 1 - np.abs(gnoise(60, 35))

sdm = samp(sd)                                  # > 0 en mer, < 0 à terre (m)
sdm = np.where(south, np.minimum(sdm, -(GZZ - ZS) - 300.0), sdm)
dep = samp(depth)
lnd = sdm < 0
bankg = samp(bank.astype(np.float32)) > 0.5
beachg = samp(ndimage.binary_dilation(beach, iterations=6).astype(np.float32)) > 0.5
estg = samp(estran.astype(np.float32)) > 0.5
# plages / anses de sable ou galets : rivage en pente douce
soft = beachg | bankg | estg | (samp(ndimage.binary_dilation(estran, iterations=12).astype(np.float32)) > 0.5)
soft = ndimage.binary_dilation(soft, iterations=3)

dl = np.maximum(-sdm, 0.0)                      # distance dans les terres
# plateau : 10 à 32 m, bosselé ; pointe du sémaphore plus haute
plat = 13 + 7 * n_big + 3 * n_mid
SEM = g2(G["SEMAPHORE"])
plat += 20 * np.exp(-((GXX - SEM[0]) ** 2 + (GZZ - SEM[1]) ** 2) / (2 * 140.0 ** 2))
# falaise de Toull ar Mor : plateau haut et paroi raide
CLIFF = [g2(p) for p in G["CLIFF"]]
cl_d = np.full(GXX.shape, 1e9, np.float32)
for i in range(len(CLIFF) - 1):
    a, b = np.array(CLIFF[i]), np.array(CLIFF[i + 1])
    ab = b - a; t = np.clip(((GXX - a[0]) * ab[0] + (GZZ - a[1]) * ab[1]) / (ab @ ab), 0, 1)
    cl_d = np.minimum(cl_d, np.hypot(GXX - (a[0] + t * ab[0]), GZZ - (a[1] + t * ab[1])))
cliffk = np.clip(1 - (cl_d - 60) / 120, 0, 1)
plat = np.maximum(plat, 26 * cliffk + plat * (1 - cliffk))
plat = np.clip(plat, 7, 44)
L = np.where(soft, 80.0, 42.0) * (1 - cliffk * 0.9) + 2.0
h_land = plat * (1 - np.exp(-dl / L))
# plages : pente douce jusqu'à une petite dune / un cordon, puis le terrain derrière
h_beach = 0.045 * dl + np.maximum(dl - 55, 0) * 0.12
h_land = np.where(soft & ~bankg, np.minimum(h_land, h_beach), h_land)
# sillons de galets : dos arrondi ~1,5 m
h_land = np.where(bankg, np.minimum(h_land, 0.25 + 0.11 * dl), h_land)
# granite : bosses et dalles sur les épaules rocheuses (pas sur les plages)
rocky_sh = (~soft) & (dl < 70)
h_land += np.where(rocky_sh, (n_ridge * 3.5 + n_small * 1.2) * np.clip(dl / 8, 0, 1), 0)
h_land += np.where(lnd & ~soft, n_small * 0.8 + n_mid * 1.2, 0) * np.clip(dl / 30, 0, 1)
# bosses rocheuses (îles surtout) : buttes de 3 à 10 m qui percent la lande ; leurs sommets
# reçoivent des têtes de granit dans porz_bake.gd (obj["tors"])
lab, nl = ndimage.label(lnd)
sizes = ndimage.sum(np.ones_like(lab), lab, index=np.arange(1, nl + 1))
mainland = lab == (int(np.argmax(sizes)) + 1)
rngk = np.random.default_rng(11)
knoll = np.zeros_like(h_land)
TORS = []
for msk, every in ((lnd & ~soft & ~mainland & (dl > 10), 420), (lnd & ~soft & mainland & (dl > 25) & (dl < 260), 2600)):
    cand = np.argwhere(msk)
    if len(cand) == 0: continue
    pick = cand[rngk.choice(len(cand), size=max(1, len(cand) // every), replace=False)]
    for (i, j) in pick:
        r = rngk.uniform(16, 46); a = rngk.uniform(3.0, 9.0) * (1.0 if every < 1000 else 0.7)
        rr = int(r * 2.2 / STEP) + 1
        i0, i1, j0, j1 = max(i - rr, 0), min(i + rr, GH), max(j - rr, 0), min(j + rr, GW)
        d2 = ((GXX[i0:i1, j0:j1] - GXX[i, j]) ** 2 + (GZZ[i0:i1, j0:j1] - GZZ[i, j]) ** 2) / (r * r)
        knoll[i0:i1, j0:j1] = np.maximum(knoll[i0:i1, j0:j1], a * np.exp(-d2) ** 0.8)
        TORS.append([round(float(GXX[i, j]), 1), round(float(GZZ[i, j]), 1), round(float(r), 1), round(float(a), 1)])
h_land += knoll * np.clip(dl / 14, 0, 1) * (1 - cliffk)
h_land = np.maximum(h_land, 0.15)
# mer : fond du plan, raccordé au rivage par une rampe (douce sur les plages, raide sur le granite)
ds = np.maximum(sdm, 0.0)
ramp = np.where(soft, 0.04, 0.16) * ds + np.where(soft, 0.0, 0.4)
h_sea = -np.minimum(dep, ramp)
h_sea = np.where(sdm > 1.0, np.minimum(h_sea, -0.05), h_sea)
# fond qui se creuse loin des côtes au nord du plan (z < -3400 : 30 m)
h_sea += (n_mid * 0.25 + n_small * 0.15) * np.clip(ds / 40, 0, 1)
hgt = np.where(lnd, h_land, h_sea)

# fonds remontés sous les rochers (les sondes des IA et du placement de la régate les voient)
rocks = G["rocks"]
for (x, z, s, sub, sdv, big) in rocks:
    xm, zm, r = x * K, z * K, s * KS
    j0 = int((xm - r * 2 - GX0) / STEP); j1 = int((xm + r * 2 - GX0) / STEP) + 2
    i0 = int((zm - r * 2 - GZ0) / STEP); i1 = int((zm + r * 2 - GZ0) / STEP) + 2
    if j1 < 0 or i1 < 0 or j0 >= GW or i0 >= GH: continue
    j0, i0 = max(j0, 0), max(i0, 0)
    sub_ = hgt[i0:i1, j0:j1]
    d_ = np.hypot(GXX[i0:i1, j0:j1] - xm, GZZ[i0:i1, j0:j1] - zm) / (r * 1.5)
    top = -1.3 if not big else -0.9
    hgt[i0:i1, j0:j1] = np.maximum(sub_, top - 3.5 * np.clip(d_, 0, 1) ** 2 * (d_ < 1) - 99 * (d_ >= 1))

# sauts : petits hauts-fonds (2 m) où la houle lève une rampe
JUMPS = [(n, nm, g2(p)) for n, nm, p in G["JUMPS"]]
for n, nm, (xm, zm) in JUMPS:
    d_ = np.hypot(GXX - xm, (GZZ - zm) * 1.6) / 34.0
    m = (d_ < 1.5) & ~lnd
    hgt[m] = np.maximum(hgt[m], -(2.0 + 2.5 * np.clip(d_[m], 0, 1.5) ** 2))

# grotte de Toull ar Mor : fente d'eau qui entre dans la falaise (l'arche est un objet du décor)
CAVE = g2(G["CAVE"])
cv_u = np.abs(GXX - CAVE[0]); cv_v = GZZ - CAVE[1]
slot = (cv_u < 9 + 3 * (cv_v < 0)) & (cv_v > -60) & (cv_v < 46)
hgt[slot] = np.minimum(hgt[slot], -2.2 - 0.8 * np.clip(-cv_v[slot] / 60, 0, 1))
lnd_final = hgt > 0.0

# ---------------- textures du sol (splat) ----------------
gy, gxg = np.gradient(hgt, STEP)
slope = np.hypot(gxg, gy)
galk = (samp(G["gal"].astype(np.float32)) / 255.0)
w_gran = np.clip((slope - 0.35) / 0.35, 0, 1) + np.where(rocky_sh, np.clip(1 - dl / 40, 0, 1) * 0.8, 0)
w_gran += np.where(lnd & ~soft, np.clip(n_ridge - 0.55, 0, 1) * 3 * np.clip(dl / 20, 0, 1), 0)
w_gran += np.where(~lnd & ~soft, np.clip(1 - ds / 60, 0, 1) * 0.9 + np.clip(n_mid, 0, 1) * 0.4, 0)
w_gal = np.where(bankg, 1.0, 0) + np.where(soft & (galk > 0.55) & (hgt > -1.5) & (hgt < 3), 0.8, 0)
w_gal += np.where(~soft & (np.abs(hgt) < 1.2), 0.5, 0)
w_lande = np.where(lnd, np.clip((hgt - 2.0) / 3.0, 0, 1) * (1 - np.clip((slope - 0.45) / 0.3, 0, 1)), 0)
w_sand = np.where(soft & ~bankg, 1.0, 0) + np.where(~lnd, 0.6, 0) + np.where(estg, 1.5, 0)
w_lande = np.where(soft & (hgt < 4), w_lande * 0.3, w_lande)
# fond marin : algues (laminaires) partout, sable clair seulement devant les plages.
# Sous l'eau le canal B (lande) sert de « fond d'algues » dans terrain_porz.
dsoft = ndimage.distance_transform_edt(~soft) * STEP
sandy = np.clip(1.0 - (dsoft - 25.0) / 70.0, 0, 1)
w_sand = np.where(~lnd, w_sand - 0.6 + 0.9 * sandy, w_sand)
w_lande = np.where(~lnd, w_lande + 0.9 * (1.0 - sandy), w_lande)
wsum = w_gran + w_gal + w_lande + w_sand + 1e-4
splat = np.stack([w_gran, w_gal, w_lande, w_sand], -1) / wsum[..., None]
splat = ndimage.uniform_filter(splat, size=(3, 3, 1))
splat = (splat / splat.sum(-1, keepdims=True) * 255).round().astype(np.uint8)

# ---------------- côte (pas 8 m) pour la mer et les vagues de bord ----------------
CST = 8.0
CW = int((GX1 - GX0) / CST) + 1; CH = int((GZ1 - GZ0) / CST) + 1
sub_l = lnd_final[::2, ::2][:CH, :CW]
sm = ndimage.gaussian_filter(sub_l.astype(np.float32), 2.0) > 0.5
dist = (ndimage.distance_transform_edt(sm) - ndimage.distance_transform_edt(~sm)) * CST
dist = ndimage.gaussian_filter(dist, 1.2)
dz_, dx_ = np.gradient(dist)
ang = np.arctan2(dz_, dx_)
ang = np.where(np.hypot(dx_, dz_) < 1e-3, math.pi / 2, ang)
cz = GZ0 + np.arange(CH) * CST; cx = GX0 + np.arange(CW) * CST
CZZ, CXX = np.meshgrid(cz, cx, indexing="ij")
# exposition à la houle du NO : terres rencontrées en remontant vers le large
expo = np.ones_like(dist)
ux, uz = -0.7071, -0.7071
acc = np.zeros_like(dist)
for k in range(1, 40):
    sh = ndimage.shift(sm.astype(np.float32), (-uz * k * 2, -ux * k * 2), order=0, mode="constant", cval=0)
    acc = np.maximum(acc, sh * (1 - k / 45))
expo = 1 - acc * 0.75
w_band = 35 + 70 * expo
band = 1 - np.clip((-dist - w_band * 0.55) / (w_band * 0.45), 0, 1)
band = np.where(dist > 0, 1.0, band)
from PIL import Image as _I, ImageDraw as _D
def poly_mask(poly):
    im_ = _I.new("L", (CW, CH), 0)
    _D.Draw(im_).polygon([((p[0] * K - GX0) / CST, (p[1] * K - GZ0) / CST) for p in poly], fill=255)
    return np.asarray(im_) > 0
for wp in (G["WAVE"], G["WAVE2"], G["WAVE3"]):
    m = ndimage.gaussian_filter(poly_mask(wp).astype(np.float32), 3)
    band = np.maximum(band, np.clip(m * 1.4, 0, 1))
for n, nm, (xm, zm) in JUMPS:
    band = np.maximum(band, np.exp(-((CXX - xm) ** 2 + (CZZ - zm) ** 2) / (2 * 45.0 ** 2)))
band *= 1 - np.clip((CZZ - 1100) / 50, 0, 1) * 0   # (rien au sud)
coast = np.stack([dist, ang, band], -1).astype(np.float32)

# ---------------- carte des prévisions ----------------
mimg = G["img"]
cpi, cpj = to_plan(CXX, CZZ)
mp = np.stack([ndimage.map_coordinates(mimg[..., c].astype(np.float32), [cpi, cpj], order=1, mode="nearest") for c in range(3)], -1)
mp[CZZ > ZS] = (120, 140, 84)
mapc = np.clip(mp, 0, 255).astype(np.uint8)

# ---------------- rivage du continent ----------------
lab, nl = ndimage.label(lnd_final)
main_lab = lab[-1, GW // 2]
mainland = lab == main_lab
shore = np.zeros((GW, 2), np.float32)
for j in range(GW):
    col = np.nonzero(mainland[:, j])[0]
    zz = gz[col[0]] if len(col) else 200.0
    shore[j, 0] = zz
    i0 = int((zz - GZ0) / STEP)
    shore[j, 1] = float(soft[min(max(i0, 0), GH - 1), j])
shore[:, 0] = ndimage.gaussian_filter1d(shore[:, 0], 3)
shore[:, 1] = ndimage.gaussian_filter1d(shore[:, 1], 6)

# ---------------- objets (mètres du jeu) ----------------
def hat(x, z):
    j = min(max(int(round((x - GX0) / STEP)), 0), GW - 1); i = min(max(int(round((z - GZ0) / STEP)), 0), GH - 1)
    return float(hgt[i, j])
TG = G["TG"]
obj = {}
obj["rocks"] = [[round(x * K, 2), round(z * K, 2), round(s * KS, 2), bool(sub), round(float(sdv), 4), bool(big)] for (x, z, s, sub, sdv, big) in rocks]
obj["houses"] = [[*g2((x, z)), round(float(a), 1), round(w * KS, 2), round(d * KS, 2)] for (x, z, a, w, d) in G["houses"]]
hx, hz, hl, hw = G["HOTEL"]; obj["hotel"] = [*g2((hx, hz)), hl * KS, hw * KS]
obj["chapel"] = g2(G["CHAPEL_ROCK"])
obj["castle"] = g2(G["CASTLE"])
obj["lighthouse"] = g2(G["LIGHTHOUSE"])
obj["semaphore"] = SEM
obj["garde"] = g2(G["GARDE"])
obj["cave"] = CAVE
obj["cales"] = [[nm, g2(p0), g2(p1)] for nm, (p0, p1) in G["CALES"]]
obj["ponton"] = [g2(p) for p in G["PONTON"]]
obj["doigts"] = [[g2(a), g2(b)] for a, b in G["DOIGTS"]]
obj["boats"] = [g2(p) for p in G["boats"]]
obj["casiers"] = [g2(p) for p in G["CASIERS"]]
obj["huitres"] = [g2(p) for p in G["HUITRES"]]
obj["pecheries"] = [[g2(p) for p in G["PECHERIE"]], [g2(p) for p in G["PECHERIE2"]]]
obj["road"] = [g2(p) for p in G["ROAD"]]
obj["sentier"] = [[g2(p) for p in pl] for pl in G["SENTIER"]]
KIND = {"N": 1, "E": 2, "S": 3, "W": 4}
bea = [[*g2((x, z)), KIND[t]] for t, x, z in G["CARDINALS"]]
bea += [[*g2(p), 0] for p in G["DANGERS"]]
bea += [[*g2((x, z)), 5 if t == "R" else 6] for t, x, z in G["LATS"]]
obj["beacons"] = bea
obj["meteo"] = g2(G["METEO"])
obj["swim"] = [g2(p) for p in G["SWIM"]]
obj["jumps"] = [[n, nm, p] for n, nm, p in JUMPS]
obj["free_spawn"] = g2(G["FREE_SPAWN"]); obj["storm_spawn"] = g2(G["STORM_SPAWN"])
obj["bounds"] = [round(-2400 * F), round(-3300 * F), round(4800 * F), round(3900 * F)]      # x, z, largeur, hauteur (Rect2)
obj["ai_box"] = [round(v * F) for v in (-1700, -1900, 3000, 1650)]
# zone où race.gd cherche un parcours selon le vent : la baie et le large devant l'entrée
obj["race_area"] = [[round(a * F), round(b * F)] for a, b in ((-420, -1250), (-2200, -3000), (1900, -500))]
obj["tide_closed"] = [[nm, g2(p)] for nm, p in G["TIDE_CLOSED"]]
# récifs pour l'évitement (x, z, rayon, profondeur) : groupes de rochers
from scipy.cluster.vq import kmeans2
pts = np.array([[r[0], r[1]] for r in obj["rocks"]])
cent, labl = kmeans2(pts, 60, seed=3, minit="++")
reefs = []
for k in range(len(cent)):
    m = labl == k
    if not m.any(): continue
    rad = float(np.max(np.hypot(pts[m, 0] - cent[k, 0], pts[m, 1] - cent[k, 1]))) + 15
    reefs.append([round(float(cent[k, 0]), 1), round(float(cent[k, 1]), 1), round(min(rad, 160), 1), 0.5])
obj["reefs"] = reefs
NM = G["NAMES"]
PL = [("Port Gwen", (190, -40)), ("Saint-Gildas", TG(260, -960)), ("île du Milieu", (950, -900)), ("île Marquer", (1190, -80)),
      ("les Levrettes", (560, -1470)), ("Illiec", (1150, -1650)), ("île du Château", (-930, -780)), ("île des Femmes", (-1220, -430)),
      ("Pradanod", (-900, 120)), ("Pellinec", (760, 560)), ("Toull ar Mor", (1450, 280)), ("le phare", (-380, -1500)),
      ("zone de vagues", (-1420, -1250))]
obj["places"] = [[nm, g2(p)] for nm, p in PL]
obj["tors"] = TORS
obj["isl_names"] = [[nm, g2(p)] for nm, p, sz in NM]
# repères ajoutés au plan (positions de conception = mètres v5 / 1,3)
obj["sema2"] = g2((-1932.0 / 1.3, 324.0 / 1.3))
obj["phare_vert"] = g2((516.0 / 1.3, 400.0 / 1.3))
obj["stage"] = g2((-1340.0 / 1.3, -1088.0 / 1.3))
obj["scale"] = F
obj["grid"] = {"x0": GX0, "z0": GZ0, "step": STEP, "w": GW, "h": GH, "cstep": CST, "cw": CW, "ch": CH}

hgt.astype(np.float32).tofile(f"{OUT}/hgt.bin")
splat.tofile(f"{OUT}/splat.bin")
coast.tofile(f"{OUT}/coast.bin")
mapc.tofile(f"{OUT}/map.bin")
shore.tofile(f"{OUT}/shore.bin")
json.dump(obj, open(f"{OUT}/objects.json", "w"), ensure_ascii=False, indent=0)
print("grid", GW, GH, "coast", CW, CH, "h", float(hgt.min()), float(hgt.max()), "rocks", len(rocks), "reefs", len(reefs))
# aperçu
from PIL import Image
hs = np.clip((hgt + 30) / 75 * 255, 0, 255).astype(np.uint8)
Image.fromarray(hs[::2, ::2]).save(f"{OUT}/../preview_h.png")
Image.fromarray(splat[::2, ::2, :3]).save(f"{OUT}/../preview_splat.png")
Image.fromarray((band[..., None] * 255 * np.array([1, 1, 1])).astype(np.uint8)).save(f"{OUT}/../preview_band.png")
