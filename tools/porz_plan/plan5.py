"""Plan v4 de la map Porz Gwenn (inspirée de Port-Blanc).
Unités de conception D ; mètres du jeu = K * D. Sortie : PNG + données compactes pour Figma."""
import math, random, json
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from skimage import measure
from shapely.geometry import Polygon, Point, LineString

K = 1.3                     # mètres par unité de conception
X0, X1, Z0, Z1 = -2000.0, 2000.0, -2650.0, 900.0
S = 2.0 / K                 # unités par pixel -> 1 px = 2 m
W = int((X1 - X0) / S); H = int((Z1 - Z0) / S)
LIM = 2400 / K              # limite jouable ±2400 m
FD = "/mnt/project-files/windsurf/lot3/assets/fonts/"
def F(sz, w="SemiBold"): return ImageFont.truetype(FD + f"BarlowCondensed-{w}.ttf", sz)
def FBI(sz): return ImageFont.truetype(FD + "BarlowCondensed-BoldItalic.ttf", sz)
def P(x, z): return ((x - X0) / S, (z - Z0) / S)
def M(x, z): return (int(round(x * K / 10) * 10), int(round(z * K / 10) * 10))  # coord jeu en m

xs = X0 + (np.arange(W) + 0.5) * S
zs = Z0 + (np.arange(H) + 0.5) * S
XX, ZZ = np.meshgrid(xs, zs)

def vnoise(cell, seed):
    r = np.random.default_rng(seed)
    gw, gh = int(W / cell) + 3, int(H / cell) + 3
    a = r.random((gh, gw)).astype(np.float32)
    im = Image.fromarray(a, "F").resize((int(gw * cell), int(gh * cell)), Image.BICUBIC)
    return np.asarray(im)[:H, :W] * 2 - 1
NOISE = 0.5 * vnoise(90, 1) + 0.3 * vnoise(34, 2) + 0.2 * vnoise(12, 3)
NOISE3 = vnoise(5, 9)
RIDGE = 1 - np.abs(vnoise(20, 21))      # crêtes pour la côte rocheuse
NOISE2 = 0.6 * vnoise(150, 4) + 0.4 * vnoise(45, 5)

def seg_dist(px, pz, a, b):
    ax, az = a; bx, bz = b; dx, dz = bx - ax, bz - az
    t = np.clip(((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz), 0, 1)
    return np.hypot(px - (ax + t * dx), pz - (az + t * dz))
# ---------------- côte du continent ----------------
COAST = [(-2150, 230), (-1980, 190), (-1880, 80), (-1830, 30), (-1770, 90), (-1700, 190), (-1620, 230), (-1540, 160),
         (-1490, 60), (-1440, 40), (-1380, 110), (-1300, 150), (-1220, 120), (-1150, 60), (-1080, 10), (-1010, -40),
         (-950, -30), (-890, 40), (-840, 130), (-770, 200), (-690, 215), (-620, 150), (-580, 80), (-530, 95), (-470, 170),
         (-380, 215), (-250, 230), (-100, 235), (40, 215), (140, 200), (210, 175), (255, 120), (290, 65), (330, 85),
         (390, 135), (450, 220), (520, 330), (610, 430), (720, 485), (830, 470), (900, 400), (940, 300), (990, 235),
         (1050, 215), (1120, 250), (1200, 245), (1280, 215), (1360, 195), (1450, 180), (1540, 175), (1620, 170),
         (1680, 210), (1740, 300), (1800, 340), (1870, 300), (1910, 210), (1960, 130), (2010, 150), (2070, 230), (2200, 260)]
from scipy.interpolate import PchipInterpolator
cx_ = np.array([c[0] for c in COAST], float); cz_ = np.array([c[1] for c in COAST], float)
xx_s = np.linspace(X0 - 60, X1 + 60, 2400)
sh = PchipInterpolator(cx_, cz_)(np.clip(xx_s, cx_[0], cx_[-1]))
rn_ = np.random.default_rng(21)
for wl_, am_ in ((260, 14), (110, 8), (45, 4)):   # irrégularités le long du rivage
    kn_ = np.interp(xx_s, np.arange(X0 - 400, X1 + 400, wl_), rn_.standard_normal(len(np.arange(X0 - 400, X1 + 400, wl_))))
    sh = sh + kn_ * am_
kk = np.exp(-np.linspace(-2, 2, 9) ** 2); kk /= kk.sum()
sh = np.convolve(np.pad(sh, 4, mode="edge"), kk, "valid")
SHORE_Z = np.interp(xs, xx_s, sh)
sd_main = SHORE_Z[None, :] - ZZ

def ell(cx, cz, rx, rz, ang=0.0):
    a = math.radians(ang)
    u = (XX - cx) * math.cos(a) + (ZZ - cz) * math.sin(a)
    v = -(XX - cx) * math.sin(a) + (ZZ - cz) * math.cos(a)
    q = np.sqrt((u / rx) ** 2 + (v / rz) ** 2)
    return (q - 1.0) * min(rx, rz)

SG0 = (250, -930); SGK = 0.72; SGD = (40, -110)
def TG(x, z): return (SG0[0] + (x - SG0[0]) * SGK + SGD[0], SG0[1] + (z - SG0[1]) * SGK + SGD[1])
def TGL(parts): return [TG(p[0], p[1]) + (p[2] * SGK, p[3] * SGK, p[4]) for p in parts]
# îles : plus de lobes, contours découpés
ISLANDS = {
    "Saint-Gildas": [(250, -930, 300, 200, -15), (-20, -770, 160, 95, 30), (320, -1180, 190, 105, 5), (-90, -1120, 130, 50, -35),
                     (560, -820, 85, 115, 10), (40, -1270, 80, 45, 0), (130, -1080, 120, 60, 60), (430, -1060, 90, 60, -30),
                     (-160, -980, 70, 35, -60), (450, -700, 70, 40, 20)],
    "Roc'h Hir": [(-900, -2250, 42, 26, 20), (-860, -2230, 18, 12, 0)],
    "Sept Têtes": [(700, -2160, 34, 22, 0), (770, -2130, 20, 14, 30), (650, -2120, 14, 10, 0)],
    "Enez Bihan": [(1500, -2060, 48, 30, -15)],
    "Karreg Du": [(-1500, -2420, 26, 18, 0)],
    "Milieu": [(960, -900, 210, 125, -30), (1110, -1080, 105, 80, 0), (820, -770, 80, 40, -50), (1150, -880, 60, 35, 30)],
    "Levrettes": [(560, -1560, 140, 75, 10), (440, -1530, 60, 30, -20)],
    "Illiec": [(1030, -1600, 140, 75, -5), (1150, -1550, 60, 35, 30)],
    "Enez Illiec": [(1420, -1560, 160, 95, 0), (1550, -1480, 70, 40, 40)],
    "Coz Castel": [(1340, -780, 85, 62, 20)],
    "Marquer": [(1190, -80, 215, 90, 35), (1050, -170, 70, 35, 60)],
    "Moutons": [(1000, 120, 60, 42, 0)],
    "Château": [(-930, -860, 140, 95, 25), (-820, -930, 60, 35, -40), (-1030, -780, 55, 30, 10)],
    "Château-Neuf": [(-1060, -1060, 105, 70, -10), (-1150, -1110, 40, 25, 30)],
    "La Pointe": [(-1060, -1400, 72, 48, 0)],
    "Femmes": [(-1220, -430, 165, 110, -20), (-1060, -340, 85, 50, 10), (-1330, -520, 60, 35, 40)],
    "aux Femmes": [(-560, -70, 65, 42, 15)],
    "Phare": [(-380, -1440, 45, 32, 20)],
}
# formes de base : contours dessinés à la main (caps, anses, presqu'îles), plus d'ellipses
POLYS = {
    "Saint-Gildas": [(-70, -1115), (-10, -1165), (70, -1175), (125, -1225), (165, -1300), (230, -1335), (290, -1305), (315, -1230),
                     (370, -1205), (420, -1255), (465, -1320), (535, -1310), (560, -1240), (615, -1190), (695, -1160), (720, -1120),
                     (650, -1105), (575, -1070), (535, -1000), (480, -945), (405, -915), (350, -870), (280, -860), (200, -878),
                     (150, -905), (115, -965), (55, -1010), (-5, -1055), (-75, -1085)],
    "Milieu": [(780, -760), (840, -830), (825, -905), (900, -960), (955, -1050), (1040, -1130), (1120, -1155), (1170, -1090), (1125, -1020),
               (1180, -950), (1170, -880), (1100, -860), (1050, -800), (980, -835), (930, -760), (860, -740)],
    "Levrettes": [(430, -1520), (480, -1585), (560, -1625), (650, -1605), (705, -1550), (650, -1520), (600, -1545), (560, -1500), (500, -1515)],
    "Illiec": [(900, -1590), (960, -1655), (1060, -1665), (1170, -1605), (1205, -1540), (1130, -1550), (1080, -1585), (1000, -1550), (940, -1565)],
    "Enez Illiec": [(1270, -1560), (1340, -1640), (1450, -1660), (1560, -1600), (1620, -1480), (1550, -1460), (1490, -1520), (1420, -1490), (1350, -1525)],
    "Coz Castel": [(1270, -760), (1300, -835), (1380, -845), (1420, -780), (1370, -720), (1320, -745)],
    "Marquer": [(1000, -200), (1060, -205), (1120, -140), (1220, -105), (1350, 0), (1385, 45), (1300, 30), (1200, -10), (1150, -45), (1080, -90), (1020, -130)],
    "Moutons": [(950, 100), (1000, 70), (1060, 110), (1030, 160), (980, 150)],
    "Château": [(-1070, -790), (-1000, -760), (-930, -795), (-850, -800), (-800, -880), (-760, -955), (-840, -960), (-900, -930), (-960, -950), (-1010, -900), (-1060, -860)],
    "Château-Neuf": [(-1190, -1110), (-1120, -1150), (-1040, -1120), (-960, -1060), (-1000, -1010), (-1080, -1020), (-1150, -1060)],
    "La Pointe": [(-1130, -1400), (-1080, -1450), (-1000, -1430), (-990, -1370), (-1050, -1360)],
    "Femmes": [(-1390, -540), (-1320, -560), (-1260, -510), (-1180, -545), (-1100, -470), (-1000, -370), (-1010, -300), (-1100, -335),
               (-1160, -310), (-1240, -350), (-1320, -340), (-1370, -400), (-1340, -460)],
    "aux Femmes": [(-620, -60), (-580, -110), (-500, -90), (-510, -40), (-570, -30)],
    "Phare": [(-420, -1440), (-390, -1470), (-340, -1450), (-350, -1415), (-395, -1415)],
}
from scipy import ndimage
pm = Image.new("L", (W, H), 0); pd_ = ImageDraw.Draw(pm)
for nm, pl in POLYS.items():
    pd_.polygon([P(*p) for p in pl], fill=255)
pm = np.asarray(pm) > 0
isl_sd = (ndimage.distance_transform_edt(~pm) - ndimage.distance_transform_edt(pm)) * S
for nm, parts in ISLANDS.items():
    if nm in POLYS: continue
    for p in parts:
        isl_sd = np.minimum(isl_sd, ell(*p))
ISLANDS = {nm: [(sum(p[0] for p in pl) / len(pl), sum(p[1] for p in pl) / len(pl))] for nm, pl in POLYS.items()} | ISLANDS
sd = np.minimum(sd_main, isl_sd)
# côte de granit découpée : bruit fort + crêtes + petit bruit
sd = sd + NOISE * 22 + RIDGE * 12 - 6 + NOISE3 * 6
land = sd < 0
# sillons : langues de galets et sable épais, courbes douces, évasées aux deux bouts (façon tombolo)
def spline(pts, n=200):
    P_ = np.array(pts, float); P_ = np.vstack([2 * P_[0] - P_[1], P_, 2 * P_[-1] - P_[-2]]); out = []
    for i in range(1, len(P_) - 2):
        p0, p1, p2, p3 = P_[i - 1], P_[i], P_[i + 1], P_[i + 2]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(P_[-2]); return np.array(out)
# (nom, points, largeur aux bouts, largeur au milieu, position de la brèche 0..1 ou None)
BANKS = [("Sillon des Femmes", [(-1070, -360), (-1010, -260), (-1000, -150), (-1040, -60), (-1060, 20)], 60, 17, 0.47),
         ("Sillon du Château", [(-990, -930), (-1030, -985), (-1080, -1030)], 38, 14, None),
         ("Sillon de Marquer", [(1120, -60), (1080, 40), (1110, 140), (1160, 240)], 55, 16, 0.5),
         ("Sillon des Moutons", [(1000, 150), (980, 200), (1000, 240)], 34, 13, None)]
bank_sd = np.full_like(XX, 1e9); GAPS = []
for nm_, pl, w_end, w_mid, gap in BANKS:
    cv = spline(pl); nn = len(cv); tt = np.linspace(0, 1, nn)
    ww = w_mid + (w_end - w_mid) * (np.abs(tt - 0.5) * 2) ** 2.5
    if gap is not None:
        ww = ww * (1 - np.exp(-((tt - gap) / 0.07) ** 2) * 1.3)
        gi = int(gap * (nn - 1)); GAPS.append((cv[gi][0], cv[gi][1], nm_))
    x0_, x1_ = cv[:, 0].min() - 80, cv[:, 0].max() + 80; z0_, z1_ = cv[:, 1].min() - 80, cv[:, 1].max() + 80
    j0, j1 = int((x0_ - X0) / S), int((x1_ - X0) / S) + 1; i0_, i1_ = int((z0_ - Z0) / S), int((z1_ - Z0) / S) + 1
    sub_x, sub_z = XX[i0_:i1_, j0:j1], ZZ[i0_:i1_, j0:j1]; best = np.full(sub_x.shape, 1e9)
    for k_ in range(0, nn, 2):
        best = np.minimum(best, np.hypot(sub_x - cv[k_, 0], sub_z - cv[k_, 1]) - ww[k_])
    bank_sd[i0_:i1_, j0:j1] = np.minimum(bank_sd[i0_:i1_, j0:j1], best)
bank_sd = bank_sd + NOISE * 1.5
bank = (bank_sd < 0) & ~land
# raccord doux : on adoucit le contact sillon / terre (union lisse)
kb = 30.0
hb = np.clip(0.5 + 0.5 * (bank_sd - sd) / kb, 0, 1)
blend = bank_sd * (1 - hb) + sd * hb - kb * hb * (1 - hb)
fillet = (blend < 0) & ~land & (sd < 45) & (bank_sd < 45)
bank |= fillet
for gx_, gz_, _ in GAPS: bank &= np.hypot(XX - gx_, ZZ - gz_) > 34
land |= bank

# ---------------- profondeurs (navigable partout : >= 1,2 m) ----------------
open_n = np.clip((-ZZ - 650) / 850, 0, 1)
open_w = np.clip((-XX - 750) / 600, 0, 1) * np.clip((-ZZ + 200) / 600, 0, 1)
open_e = np.clip((XX - 1550) / 500, 0, 1) * np.clip((-ZZ + 100) / 800, 0, 1)
far = np.clip((-ZZ - 1700) / 900, 0, 1)
base = 3.5 + 18 * np.clip(np.maximum.reduce([open_n, open_w, open_e]), 0, 1) ** 1.3 + 9 * far
depth = np.minimum(base, 1.2 + np.maximum(sd, 0) * 0.05) + NOISE2 * 0.7
def soft_min(region_sd, val, edge=40):
    global depth
    w = np.clip(1 - region_sd / edge, 0, 1); depth = depth * (1 - w) + np.minimum(depth, val) * w
def soft_max(region_sd, val, edge=40):
    global depth
    w = np.clip(1 - region_sd / edge, 0, 1); depth = depth * (1 - w) + np.maximum(depth, val) * w
SHALLOW = [(820, 250, 200, 130, 20), (760, -430, 170, 90, 25), (1250, -560, 200, 120, 10), (1400, -300, 160, 110, 0),
           (1250, -1300, 200, 120, 0), (850, -1360, 140, 90, 0), (-1000, -200, 90, 240, 25), (-1260, -640, 160, 110, 0),
           (-1020, -990, 110, 170, 20), TG(-120, -1060) + (70, 120, -10), (300, -1380, 170, 80, 0)]
for e in SHALLOW:
    soft_min(ell(*e) + NOISE * 35, 1.4, 70)
SHOAL = [(-1200, -880, 150, 300, 10), (-1180, -1430, 150, 140, 0), (560, -1730, 190, 85, 0)]
for e in SHOAL:
    soft_min(ell(*e) + NOISE * 30, 2.2, 140)
HEADS = [(-250, -2050), (1100, -2300), (250, -2250)]
for hx_, hz_ in HEADS: soft_min(ell(hx_, hz_, 30, 22) + NOISE * 10, 1.4, 60)
CHANNEL = [(1500, -1950), (1150, -1400), (820, -1180), (670, -980), (640, -720), (560, -480), (420, -300), (340, 60)]
cd = np.full_like(XX, 1e9)
for i in range(len(CHANNEL) - 1):
    cd = np.minimum(cd, seg_dist(XX, ZZ, CHANNEL[i], CHANNEL[i + 1]))
soft_max(cd - 45, 5.0, 50)
soft_min(bank_sd - 25, 1.3, 90)
# estrans : fonds de criques qui découvrent à marée basse (sable humide, 1,2 m à pleine mer)
ESTRANS = [(-760, 160, 120, 55, 0), (720, 400, 170, 70, 10), (1780, 270, 90, 50, 0), (-1640, 170, 90, 45, 0),
           (-1840, 120, 50, 30, 0), (1130, 215, 60, 25, 0), (-90, 200, 200, 25, 0), (300, -1220, 60, 40, 0), (500, -1250, 45, 35, 0)]
est_sd = np.full_like(XX, 1e9)
for e in ESTRANS: est_sd = np.minimum(est_sd, ell(*e) + NOISE * 30)
estran = (est_sd < 0) & ~land & (sd < 140)
soft_min(est_sd, 1.2, 40)
depth = np.where(land, 0, np.maximum(depth, 1.2))

# relief des terres
elev = np.where(land, np.clip(-sd * 0.11 + NOISE2 * 3 + NOISE * 2, 0, 40), 0)
elev = np.where(land, np.maximum(elev, 0.3), 0)
elev[bank] = 1.0

# ---------------- rendu raster ----------------
def ramp(v, stops):
    out = np.zeros(v.shape + (3,), np.float32)
    ks = [s[0] for s in stops]
    for c in range(3):
        out[..., c] = np.interp(v, ks, [s[1][c] for s in stops])
    return out
DSTOPS = [(1.2, (178, 214, 204)), (1.6, (150, 204, 202)), (2.5, (112, 182, 196)), (4.5, (78, 150, 182)),
          (8, (52, 118, 160)), (14, (36, 88, 136)), (22, (24, 62, 106)), (30, (16, 44, 82))]
water = ramp(depth, DSTOPS)
iso = np.zeros_like(depth, bool)
for lv in (2, 5, 10, 15, 25):
    m = depth > lv
    iso |= m ^ np.roll(m, 1, 0) | m ^ np.roll(m, 1, 1)
water[iso & ~land] *= 0.84
TSTOPS = [(0, (168, 150, 138)), (3, (168, 150, 138)), (3.01, (150, 156, 104)), (8, (138, 154, 98)), (8.01, (112, 138, 82)),
          (14, (104, 130, 76)), (14.01, (92, 118, 70)), (40, (78, 102, 60))]
landc = ramp(elev, TSTOPS)
BEACH = [(-30, 195, 300, 45, 0), (-1250, 105, 200, 40, 0), (700, 470, 150, 40, 20), (930, 340, 60, 50, 0),
         (-30, -690, 90, 35, 30), (330, -1270, 120, 30, 0), (-560, -40, 60, 25, 0), (1060, -820, 80, 30, -30),
         (-1100, -330, 70, 30, 10), (1250, 15, 90, 30, 35)]
beach = np.zeros_like(land)
for b in BEACH: beach |= ell(*b) < 0
beach &= land & (elev < 4)
gal = np.asarray(Image.fromarray((np.random.default_rng(5).random((H, W)) * 255).astype(np.uint8)))
landc[beach] = (226, 210, 168)
sp = beach & (gal > 150); landc[sp] = (186, 178, 162)
sp = beach & (gal > 215); landc[sp] = (150, 144, 134)
landc[bank] = (232, 222, 196); sp = bank & (gal > 190); landc[sp] = (196, 186, 166)
topo = np.zeros_like(land)
water[estran] = water[estran] * 0.18 + np.array((206, 192, 150)) * 0.82
rip = estran & ((np.sin(XX * 0.09 + ZZ * 0.05 + NOISE * 6) > 0.82))
water[rip] = water[rip] * 0.6 + np.array((110, 160, 170)) * 0.4
for lv in (3, 8, 14, 20, 28):
    m = elev > lv
    topo |= (m ^ np.roll(m, 1, 0) | m ^ np.roll(m, 1, 1)) & land
landc[topo] *= 0.8
img = np.where(land[..., None], landc, water)
edge = land ^ np.roll(land, 1, 0) | land ^ np.roll(land, 1, 1)
img[edge] = (70, 60, 56)
im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
d = ImageDraw.Draw(im, "RGBA")
def L(pts): return [P(*p) for p in pts]
def onland(x, z, margin=0):
    i = int((z - Z0) / S); j = int((x - X0) / S)
    return 0 <= i < H and 0 <= j < W and land[i, j] and sd[i, j] < -margin
def depth_at(x, z):
    i = int((z - Z0) / S); j = int((x - X0) / S)
    return depth[min(max(i, 0), H - 1), min(max(j, 0), W - 1)]

# zones (polygones en unités D)
NAV = [(-850, -1150), (-350, -1300), (-60, -1300), (40, -1100), (60, -880), (250, -700), (480, -620),
       (600, -400), (330, -60), (-420, -90), (-780, -200), (-860, -560)]
def organic(pts, seed, amp=35, n=14):
    # contour fermé lissé (Catmull-Rom) + ondulations, pour des zones moins géométriques
    P_ = np.array(pts, float); m = len(P_); out = []; rg_ = np.random.default_rng(seed)
    ph = rg_.uniform(0, 6.28, 3)
    for i in range(m):
        p0, p1, p2, p3 = P_[(i - 1) % m], P_[i], P_[(i + 1) % m], P_[(i + 2) % m]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out = np.array(out); N = len(out); k = np.arange(N) / N * 2 * math.pi
    tg = np.roll(out, -1, 0) - np.roll(out, 1, 0); nr = np.stack([tg[:, 1], -tg[:, 0]], 1); nr /= np.linalg.norm(nr, axis=1)[:, None] + 1e-9
    wob = amp * (0.55 * np.sin(k * 5 + ph[0]) + 0.3 * np.sin(k * 11 + ph[1]) + 0.15 * np.sin(k * 23 + ph[2]))
    out = out + nr * wob[:, None]
    return [(float(a), float(b)) for a, b in out]
WAVE = organic([(-1640, -1900), (-1420, -1960), (-1180, -1880), (-1020, -1700), (-1060, -1520), (-1180, -1380), (-1120, -1180),
                (-1170, -960), (-1110, -760), (-1210, -610), (-1430, -500), (-1600, -620), (-1560, -900), (-1660, -1200), (-1590, -1500), (-1680, -1720)], 4, 30)
WAVE3 = organic([(340, -1800), (520, -1850), (760, -1820), (820, -1720), (700, -1650), (520, -1670), (380, -1680)], 7, 14)
# couloir de vitesse incliné : cap 75° (largue avec le vent de NW), 1,2 km de chaque côté du centre
SPC = (0, -2320); SPD = (math.sin(math.radians(75)), -math.cos(math.radians(75))); SPH = 1200; SPW = 35
SPN = (-SPD[1], SPD[0])
SPEED = [(SPC[0] + SPD[0] * a_ * SPH + SPN[0] * b_ * SPW, SPC[1] + SPD[1] * a_ * SPH + SPN[1] * b_ * SPW) for a_, b_ in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
WAVE2 = organic([(-1060, -250), (-900, -180), (-860, -60), (-930, 20), (-1080, -20), (-1110, -140)], 9, 10)
FLAT = [(560, -660), (760, -560), (1080, -650), (1250, -420), (1050, -260), (700, -120), (520, -330)]
OPEN = [(-LIM, -2640), (LIM, -2640), (LIM, -300), (1700, -700), (1650, -1350), (1300, -1750), (900, -1870), (300, -1870),
        (-200, -1600), (-700, -1600), (-1000, -2000), (-LIM, -2000)]
nav_poly, flat_poly = Polygon(NAV).buffer(20), Polygon(FLAT).buffer(20)
MOOR = (190, -240, 170, 115)
# 3 mouillages : Port-Blanc (principal), Saint-Gildas (abri sud de l'île), anse de Pellinec
MOORS = [("Port-Blanc", (190, -240, 150, 95, -20), 14), ("Saint-Gildas", (330, -780, 95, 55, 10), 6), ("Pellinec", (720, 255, 85, 50, 15), 5)]
def moor_poly(e):
    cx, cz, rx, rz, an = e; a = math.radians(an)
    return [(cx + rx * math.cos(t) * math.cos(a) - rz * math.sin(t) * math.sin(a), cz + rx * math.cos(t) * math.sin(a) + rz * math.sin(t) * math.cos(a)) for t in np.linspace(0, 2 * math.pi, 40)[:-1]]
MOOR_POLYS = [moor_poly(e) for _, e, _ in MOORS]

# ---------------- rochers : moins nombreux, jamais au milieu du plan d'eau ----------------
rocks = []   # (x, z, taille, à fleur d'eau ?, graine, granit clair)
def cluster(cx, cz, rad, n, seed, smin=4, smax=13, sub=0.35):
    r = random.Random(seed)
    for _ in range(n):
        a = r.uniform(0, 2 * math.pi); dd = rad * math.sqrt(r.random())
        rocks.append((cx + math.cos(a) * dd, cz + math.sin(a) * dd, r.uniform(smin, smax), r.random() < sub, r.random(), False))
CL = [(-1060, -1400, 170, 20), (-1050, -1150, 130, 12), (-900, -720, 120, 10), (-1350, -550, 160, 16), (-1000, -250, 130, 10),
      TG(-150, -1250) + (110, 8), TG(120, -1400) + (110, 7), (600, -1440, 130, 10), (900, -1260, 120, 8), (1250, -1350, 160, 12),
      (1400, -1100, 150, 10), (1380, -900, 110, 8), (1350, -640, 140, 8), (1450, -250, 140, 8), (1400, 50, 130, 8),
      (-1550, -1000, 140, 10), (-1600, -300, 110, 8), (-1350, 0, 100, 6), (-450, -1000, 100, 6), (-700, -1250, 120, 6),
      (1700, -1500, 160, 10), (-1600, -1700, 160, 10), (-160, -560, 25, 3), (380, -1700, 120, 6)]
for i, c in enumerate(CL): cluster(*c, seed=100 + i)
# Les Échines : courte crête de 3 rangées au pied est de l'île du Château (hors baie)
for row in range(3):
    for k in range(6):
        x = -760 + k * 22 + row * 10; z = -980 + k * 34 - row * 26
        rocks.append((x, z, 7, row == 1, 0.1 * k + row, False))
# chaos de granite : gros blocs dont la taille croît vers l'île du Château
rg = random.Random(77)
for k in range(34):
    t = k / 33
    bx = -640 + (-760 + 640) * t + rg.uniform(-45, 45) * (0.5 + t)
    bz = -40 + (-700 + 40) * t + rg.uniform(-30, 30)
    rocks.append((bx, bz, 9 + 26 * t ** 1.2, False, rg.random(), True))
def bigcluster(cx, cz, rad, n, seed, smin=8, smax=22):
    r = random.Random(seed)
    for _ in range(n):
        a = r.uniform(0, 2 * math.pi); dd = rad * math.sqrt(r.random())
        rocks.append((cx + math.cos(a) * dd, cz + math.sin(a) * dd, r.uniform(smin, smax), False, r.random(), True))
BIGS = [(-1830, 30, 70, 9), (-1490, 55, 60, 7), (-1010, -45, 55, 6), (-580, 75, 45, 5), (285, 60, 40, 5),
        (710, -1125, 60, 8), (-70, -1110, 50, 6), (470, -1325, 45, 5), (1385, 45, 55, 6), (1960, 120, 70, 9),
        (900, 395, 45, 5), (1610, -1480, 70, 8), (1120, -1160, 55, 6), (-1000, -1440, 50, 6), (560, -1630, 50, 6),
        (-1390, -545, 55, 6), (1300, -840, 40, 5), (-760, -960, 45, 5)]
for i, c in enumerate(BIGS): bigcluster(*c, seed=300 + i)
# aiguilles de granit le long du bord de mer est de Pradanod
for (x, z, s) in [(-700, 40, 14), (-660, 70, 11), (-610, 95, 12), (-520, 120, 9)]:
    rocks.append((x, z, s, False, s / 7, True))
keep = []
for r in rocks:
    x, z, s, sub, sdv, big = r
    i = int((z - Z0) / S); j = int((x - X0) / S)
    if not (0 <= i < H and 0 <= j < W): continue
    if land[i, j] and not (big and sd[i, j] > -35 and not bank[i, j]): continue
    if cd[i, j] < 70: continue
    pt = Point(x, z)
    if not big and (nav_poly.contains(pt) or flat_poly.contains(pt)) and not (abs(x + 160) < 40 and abs(z + 560) < 40):
        continue
    if any(((x - e[0]) / e[2]) ** 2 + ((z - e[1]) / e[3]) ** 2 < 1.3 for _, e, _ in MOORS): continue
    keep.append(r)
rocks = keep
def rock_poly(x, z, s, seed, n=8):
    r = random.Random(int(seed * 1e6) + int(x * 7 + z * 13))
    pts = []
    for i in range(n):
        a = i / n * 2 * math.pi + r.uniform(-0.3, 0.3); rad = s * r.uniform(0.55, 1.1)
        pts.append((x + math.cos(a) * rad, z + math.sin(a) * rad * 0.8))
    return pts

# ---------------- bâti : quelques maisons, grand hôtel, chapelle sur le rocher ----------------
rr = random.Random(7)
houses = []
for x in np.arange(-1300, 620, 120):
    if rr.random() < 0.45: continue
    z = float(np.interp(x, xs, SHORE_Z)) + 75 + rr.uniform(-8, 8)
    if onland(x, z, 15) and not (-60 < x < 260): houses.append((x, z, rr.uniform(0, 180), rr.uniform(12, 18), rr.uniform(8, 11)))
for _ in range(200):
    x = rr.uniform(240, 480); z = float(np.interp(x, xs, SHORE_Z)) + rr.uniform(55, 190)
    if onland(x, z, 20) and all(math.hypot(x - a, z - b) > 24 for a, b, *_ in houses) and len(houses) < 30:
        houses.append((x, z, rr.uniform(0, 180), rr.uniform(12, 18), rr.uniform(8, 11)))
for (x, z) in [TG(150, -830), TG(190, -850), TG(215, -815)]:
    houses.append((x, z, rr.uniform(0, 180), 14, 9))
SHORE_AT = lambda x: float(np.interp(x, xs, SHORE_Z))
HOTEL = (110, SHORE_AT(110) + 55, 105, 30)              # x, z, longueur, largeur (D)
CHAPEL_ROCK = (235, SHORE_AT(235) + 4)                 # gros rocher sur le rivage
ROAD = [(x, SHORE_AT(x) + 30) for x in np.arange(-1000, 560, 40)]  # boulevard de la mer seulement

# cales : partent de la terre et descendent jusqu'à 1,5 m d'eau
def cale(x0, z0, dx, dz):
    ln = math.hypot(dx, dz); dx, dz = dx / ln, dz / ln
    x, z = x0, z0
    while onland(x, z): x += dx * 4; z += dz * 4
    start = (x - dx * 30, z - dz * 30)
    n_ = 0
    while (depth_at(x, z) < 1.5 or onland(x, z)) and n_ < 25: x += dx * 4; z += dz * 4; n_ += 1
    return start, (x + dx * 10, z + dz * 10)
CALES = [("Cale de Port-Blanc", cale(330, 200, 0, -1)), ("Cale de Pradanod", cale(-880, 60, 0, -1)),
         ("Cale de St-Gildas", cale(*TG(150, -760), 0, 1)), ("Cale de Pellinec", cale(760, 560, -0.25, -1))]

# balisage
LIGHTHOUSE = (-380, -1440)
CASTLE = (-940, -865)
CARDINALS = [("N", 560, -1880), ("N", 250, -2320), ("S", 250, -2180), ("W", -1560, -960), ("S", -860, -640), ("E", 1560, -230), ("N", -1060, -1560), ("E", 1500, -1050)]
DANGERS = [(-150, -1260), (-450, -1010), (1150, -470), (120, -1420), (-250, -2050), (1100, -2300)]
METEO = (-150, -2560)
SPEED_BUOYS = [(SPC[0] + SPD[0] * a_ + SPN[0] * b_ * SPW, SPC[1] + SPD[1] * a_ + SPN[1] * b_ * SPW) for a_ in np.arange(-SPH, SPH + 1, 2 * SPH / 12) for b_ in (-1, 1)]

# sauts
JUMPS = [(1, "Rampe du Dolmen", TG(-110, -700)), (2, "Les Échines", (-690, -920)), (3, "Roc'h Louet", (-160, -560)),
         (4, "Cale du Château", (-820, -760)), (5, "Barre de Pradanod", (-900, -60)), (6, "Bosses du Chenal", (640, -650)),
         (7, "L'Épave", (60, -430)), (8, "Arche de La Pointe", (-1120, -1310)), (9, "Mur des Levrettes", (560, -1745)),
         (10, "Banc de Pellinec", (560, 220)), (11, "Goulet du Milieu", (1180, -960)), (12, "Dalle de Coz Castel", (1250, -700)),
         (13, "Chaos de granite", (-760, -420)), (14, "Brèche des Femmes", (GAPS[0][0] - 75, GAPS[0][1])), (15, "Brèche de Marquer", (GAPS[1][0] - 75, GAPS[1][1])), (16, "Toull ar Mor (falaise percée)", (1450, 120))]
CLIFF = [(1280, 220), (1360, 195), (1450, 180), (1540, 175), (1620, 168)]
CAVE = (1450, 178)
FREE_SPAWN = (-300, -330); STORM_SPAWN = (-1500, -1750)
RACE = [(-480, -560), (-170, -650)]
RACE_MARKS = [(-650, -1300), (230, -1560), (-20, -490), (120, -540)]
RACE_PATH = [(-325, -605), (-650, -1300), (-300, -1490), (230, -1560), (-170, -1250), (50, -515), (-325, -605)]

# ---------------- dessin raster ----------------
def dashed(pts, col, w=4, dash=16, gap=11):
    pp = L(pts)
    for i in range(len(pp) - 1):
        (ax, ay), (bx, by) = pp[i], pp[i + 1]
        ln = math.hypot(bx - ax, by - ay); t = 0
        while t < ln:
            t2 = min(t + dash, ln)
            d.line([(ax + (bx - ax) * t / ln, ay + (by - ay) * t / ln), (ax + (bx - ax) * t2 / ln, ay + (by - ay) * t2 / ln)], fill=col, width=w)
            t += dash + gap
ZCOL = {"open": (40, 90, 200), "nav": (40, 110, 230), "wave": (235, 110, 20), "flat": (20, 170, 150), "moor": (120, 60, 170), "speed": (200, 20, 60)}
def zone(poly, key, op):
    d.polygon(L(poly), fill=ZCOL[key] + (op,)); dashed(poly + [poly[0]], ZCOL[key] + (255,), 4)
zone(OPEN, "open", 16); zone(NAV, "nav", 30); zone(WAVE, "wave", 34); zone(WAVE2, "wave", 34); zone(WAVE3, "wave", 34); zone(SPEED, "speed", 40); zone(FLAT, "flat", 30)
for mp in MOOR_POLYS: zone(mp, "moor", 26)
# crêtes de vagues (houle NW sur les hauts-fonds)
crests = []
rw = random.Random(11); ux_, uz_ = 1 / math.sqrt(2), -1 / math.sqrt(2)
for _ in range(60):
    cx0 = rw.uniform(-1630, -1050); cz0 = rw.uniform(-1940, -520)
    if onland(cx0, cz0) or depth_at(cx0, cz0) > 5: continue
    ln = rw.uniform(40, 90)
    crests.append([(cx0 - ux_ * ln + uz_ * 6, cz0 - uz_ * ln), (cx0, cz0 - 8), (cx0 + ux_ * ln, cz0 + uz_ * ln + 6)])
for k_ in range(3):
    crests.append([(-1080 + k_ * 20, -230 - k_ * 40), (-980 + k_ * 20, -150 - k_ * 40), (-900 + k_ * 20, -80 - k_ * 40)])
for k_ in range(4):
    for j_ in range(3):
        bx_ = 400 + j_ * 140 + k_ * 12; bz_ = -1790 + k_ * 35
        crests.append([(bx_ - 55, bz_ + 18), (bx_, bz_ - 4), (bx_ + 55, bz_ + 12)])
for c in crests: d.line(L(c), fill=(255, 255, 255, 235), width=4, joint="curve")
# route du bord de mer
d.line(L(ROAD), fill=(120, 110, 100), width=8, joint="curve"); d.line(L(ROAD), fill=(236, 230, 214), width=5, joint="curve")
# maisons
def rect_pts(x, z, a, w_, h_):
    a = math.radians(a); out = []
    for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        u, v = sx * w_ / 2, sz * h_ / 2
        out.append((x + u * math.cos(a) - v * math.sin(a), z + u * math.sin(a) + v * math.cos(a)))
    return out
ROOFS = [(92, 96, 104), (84, 88, 98), (236, 232, 224)]
for k, (x, z, a, w_, h_) in enumerate(houses):
    d.polygon(L(rect_pts(x, z, a, w_, h_)), fill=ROOFS[k % 3], outline=(50, 50, 55))
hx, hz, hl, hw = HOTEL
d.polygon(L(rect_pts(hx, hz, 0, hl, hw)), fill=(84, 90, 100), outline=(30, 30, 30))
d.polygon(L(rect_pts(hx, hz + hw * 0.32, 0, hl, hw * 0.36)), fill=(245, 243, 236))
# rochers
for (x, z, s, sub, sdv, big) in rocks:
    if sub:
        a, b = P(x, z); d.line([(a - 4, b), (a + 4, b)], fill=(40, 40, 50), width=2); d.line([(a, b - 4), (a, b + 4)], fill=(40, 40, 50), width=2)
    else:
        d.polygon(L(rock_poly(x, z, s, sdv)), fill=(196, 172, 156) if big else (150, 128, 122), outline=(52, 44, 44))
# rocher de la chapelle + chapelle
cxr, czr = CHAPEL_ROCK
d.polygon(L(rock_poly(cxr, czr, 44, 0.42, 10)), fill=(196, 172, 156), outline=(52, 44, 44))
a, b = P(cxr, czr); d.rectangle([a - 9, b - 7, a + 9, b + 7], fill=(236, 230, 220), outline=(30, 30, 30), width=2); d.polygon([(a - 9, b - 7), (a, b - 13), (a + 9, b - 7)], fill=(84, 88, 98), outline=(30, 30, 30)); d.line([(a, b - 24), (a, b - 13)], fill=(30, 30, 30), width=3); d.line([(a - 5, b - 19), (a + 5, b - 19)], fill=(30, 30, 30), width=3)
# château simplifié
a, b = P(*CASTLE); s_ = 12
d.rectangle([a - s_, b - s_, a + s_, b + s_], fill=(150, 140, 130), outline=(30, 30, 30), width=2)
for ox, oy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
    d.ellipse([a + ox * s_ - 5, b + oy * s_ - 5, a + ox * s_ + 5, b + oy * s_ + 5], fill=(120, 110, 100), outline=(30, 30, 30))
# cales
for nm, (p0, p1) in CALES:
    d.line([P(*p0), P(*p1)], fill=(25, 25, 25), width=10); d.line([P(*p0), P(*p1)], fill=(200, 200, 195), width=5)
# chenal + latérales
dashed(CHANNEL, (20, 30, 60, 220), 3, 12, 9)
LATS = []
for i in range(1, len(CHANNEL) - 1):
    (ax, az), (bx, bz) = CHANNEL[i - 1], CHANNEL[i + 1]
    dx, dz = bx - ax, bz - az; ln = math.hypot(dx, dz); nx, nz = -dz / ln, dx / ln
    x, z = CHANNEL[i]
    LATS.append(("R", x + nx * 55, z + nz * 55)); LATS.append(("G", x - nx * 55, z - nz * 55))
for t, x, z in LATS:
    a, b = P(x, z)
    if t == "R": d.rectangle([a - 5, b - 7, a + 5, b + 7], fill=(210, 30, 30), outline=(255, 255, 255))
    else: d.polygon([(a, b - 8), (a + 7, b + 6), (a - 7, b + 6)], fill=(20, 150, 60), outline=(255, 255, 255))
def cardinal(t, x, z):
    a, b = P(x, z)
    d.rectangle([a - 6, b - 9, a + 6, b + 9], fill=(250, 210, 0), outline=(0, 0, 0))
    if t in "NS": d.rectangle([a - 6, b - 9, a + 6, b] if t == "N" else [a - 6, b, a + 6, b + 9], fill=(0, 0, 0))
    else: d.rectangle([a - 6, b - 3, a + 6, b + 3], fill=(0, 0, 0) if t == "W" else (250, 210, 0));
    if t == "E": d.rectangle([a - 6, b - 9, a + 6, b - 4], fill=(0, 0, 0)); d.rectangle([a - 6, b + 4, a + 6, b + 9], fill=(0, 0, 0))
    up = lambda yy: [(a, yy - 6), (a + 5, yy), (a - 5, yy)]; dn = lambda yy: [(a, yy + 6), (a + 5, yy), (a - 5, yy)]
    tops = {"N": [up(b - 17), up(b - 11)], "S": [dn(b - 17), dn(b - 11)], "E": [up(b - 19), dn(b - 13)], "W": [dn(b - 19), up(b - 13)]}[t]
    for tri in tops: d.polygon(tri, fill=(0, 0, 0))
    d.text((a + 10, b - 4), t, font=FBI(20), fill=(0, 0, 0), anchor="lm", stroke_width=2, stroke_fill=(255, 255, 255))
for c in CARDINALS: cardinal(*c)
for (x, z) in DANGERS:
    a, b = P(x, z)
    d.rectangle([a - 5, b - 9, a + 5, b + 9], fill=(0, 0, 0)); d.rectangle([a - 5, b - 3, a + 5, b + 3], fill=(210, 30, 30))
    d.ellipse([a - 3, b - 19, a + 3, b - 13], fill=(0, 0, 0)); d.ellipse([a - 3, b - 27, a + 3, b - 21], fill=(0, 0, 0))
# phare
a, b = P(*LIGHTHOUSE)
for r_, c_ in ((26, (255, 240, 120, 90)), (16, (255, 240, 120, 140))): d.ellipse([a - r_, b - r_, a + r_, b + r_], fill=c_)
d.ellipse([a - 8, b - 8, a + 8, b + 8], fill=(255, 255, 255), outline=(200, 20, 30), width=4); d.ellipse([a - 3, b - 3, a + 3, b + 3], fill=(200, 20, 30))
# bateaux
rb = random.Random(3); boats = []
for _, (mx0, mz0, mrx, mrz, man), nb in MOORS:
    got = 0
    for _ in range(400):
        if got >= nb: break
        t = rb.uniform(0, 2 * math.pi); r_ = math.sqrt(rb.random()) * 0.82; a0 = math.radians(man)
        u, v = mrx * r_ * math.cos(t), mrz * r_ * math.sin(t)
        x = mx0 + u * math.cos(a0) - v * math.sin(a0); z = mz0 + u * math.sin(a0) + v * math.cos(a0)
        if cd[int((z - Z0) / S), int((x - X0) / S)] < 45 or onland(x, z, -15): continue
        if any(math.hypot(x - bx, z - bz) < 30 for bx, bz in boats): continue   # ~40 m entre bateaux
        boats.append((x, z)); got += 1
for (x, z) in boats:
    a, b = P(x, z); hd = math.radians(225); ux, uz = math.cos(hd), math.sin(hd); L_ = 8
    d.polygon([(a + ux * L_, b + uz * L_), (a - ux * L_ - uz * 3, b - uz * L_ + ux * 3), (a - ux * L_ + uz * 3, b - uz * L_ - ux * 3)], fill=(250, 250, 250), outline=(40, 40, 60))
# ---------------- décor demandé par remi + marée ----------------
DEC = {"path": [], "poly": [], "dot": [], "line": []}   # repris par l'export Figma (calque 24)
# sémaphore sur le point le plus haut de la pointe est
reg = (XX > 1600) & (XX < 1830) & (ZZ > 200) & (ZZ < 450) & land & ~bank
ii_, jj_ = np.unravel_index(np.argmax(np.where(reg, elev, -1)), elev.shape)
SEMAPHORE = (float(XX[ii_, jj_]), float(ZZ[ii_, jj_]))
# sentier des douaniers : haut de falaise, un peu en retrait du rivage
SENTIER = [[(x, SHORE_AT(x) + 22) for x in np.arange(1000, 2380, 25)], [(x, SHORE_AT(x) + 22) for x in np.arange(-2330, -1060, 25)]]
GARDE = (1700, SHORE_AT(1700) + 45)
# parc à huîtres sur l'estran de Pellinec : rangées de tables
HUITRES = []
for r_ in range(5):
    for k_ in range(7):
        x_, z_ = 640 + k_ * 26 + r_ * 6, 370 + r_ * 16
        i_, j_ = int((z_ - Z0) / S), int((x_ - X0) / S)
        if estran[i_, j_] and not land[i_, j_]: HUITRES.append((x_, z_))
# pêcherie en pierre : barrage en V dans la crique ouest
PECHERIE = [(-1700, 140), (-1650, 100), (-1600, 145)]
PECHERIE2 = [(-800, 140), (-760, 110), (-715, 145)]
# ponton flottant au mouillage principal (accès depuis la cale de Port-Blanc)
PONTON = [(330, 70), (300, -40), (255, -120)]
DOIGTS = [((300 - 5 * k, -20 - 25 * k), (330 - 5 * k, -25 - 25 * k)) for k in range(4)]
# casiers et bouées de pêche, autour des rochers hors zone de nav
rcas = random.Random(41); CASIERS = []
for cx_, cz_ in [(-560, -70), (1340, -780), (1250, 0), (-1060, -1400), (1500, -1300), (-1350, -600), (560, -1560), (1450, 100), (-1500, 20)]:
    for _ in range(4):
        x_, z_ = cx_ + rcas.uniform(-110, 110), cz_ + rcas.uniform(-90, 90)
        if not onland(x_, z_) and not nav_poly.contains(Point(x_, z_)) and cd[int((z_ - Z0) / S), int((x_ - X0) / S)] > 60: CASIERS.append((x_, z_))
# marée : passages qui ferment à basse mer
TIDE_CLOSED = [("Brèche des Femmes", tuple(GAPS[0][:2])), ("Brèche de Marquer", tuple(GAPS[1][:2])), ("Passage des Moutons", (1035, 225)),
               ("Sillon du Château", (-1035, -985))]
for pl in SENTIER:
    dashed(pl, (110, 70, 40, 255), 3, 8, 6); DEC["path"].append(pl)
a, b = P(*GARDE); d.rectangle([a - 7, b - 5, a + 7, b + 5], fill=(236, 230, 220), outline=(30, 30, 30)); d.polygon([(a - 7, b - 5), (a, b - 11), (a + 7, b - 5)], fill=(84, 88, 98))
a, b = P(*SEMAPHORE); d.rectangle([a - 8, b - 8, a + 8, b + 8], fill=(236, 230, 220), outline=(30, 30, 30), width=2); d.line([(a, b - 8), (a, b - 34)], fill=(30, 30, 30), width=3)
d.line([(a - 12, b - 26), (a + 12, b - 26)], fill=(30, 30, 30), width=3); d.polygon([(a, b - 34), (a + 12, b - 30), (a, b - 26)], fill=(200, 20, 60))
for (x_, z_) in HUITRES:
    a, b = P(x_, z_); d.rectangle([a - 4, b - 1, a + 4, b + 2], fill=(70, 60, 50))
for pl in (PECHERIE, PECHERIE2):
    d.line(L(pl), fill=(90, 80, 74), width=6, joint="curve"); d.line(L(pl), fill=(170, 160, 150), width=3, joint="curve")
d.line(L(PONTON), fill=(90, 60, 40), width=6); d.line(L(PONTON), fill=(200, 170, 120), width=3)
for p0, p1 in DOIGTS: d.line([P(*p0), P(*p1)], fill=(200, 170, 120), width=3)
for (x_, z_) in CASIERS:
    a, b = P(x_, z_); d.ellipse([a - 3, b - 3, a + 3, b + 3], fill=(255, 90, 0), outline=(0, 0, 0)); d.line([(a, b - 3), (a, b - 9)], fill=(0, 0, 0), width=1)
for nm_, (x_, z_) in TIDE_CLOSED:
    a, b = P(x_, z_)
    for k_ in range(-2, 3): d.line([(a - 14 + k_ * 5, b + 10), (a + 4 + k_ * 5, b - 10)], fill=(200, 20, 60, 230), width=2)
    d.text((a + 16, b + 2), "BM", font=FBI(18), fill=(200, 20, 60), anchor="lm", stroke_width=2, stroke_fill=(255, 255, 255))
# falaise percée : hachures + grotte qui traverse
for i_ in range(len(CLIFF) - 1):
    (ax_, az_), (bx_, bz_) = CLIFF[i_], CLIFF[i_ + 1]
    for t_ in np.linspace(0, 1, 9):
        x_, z_ = ax_ + (bx_ - ax_) * t_, az_ + (bz_ - az_) * t_
        a, b = P(x_, z_ + 8); d.line([(a, b), (a, b + 12)], fill=(60, 50, 46), width=3)
d.line(L(CLIFF), fill=(60, 50, 46), width=5)
a, b = P(*CAVE); d.ellipse([a - 15, b - 6, a + 15, b + 14], fill=(18, 22, 30), outline=(240, 240, 240), width=2)
a2, b2 = P(CAVE[0], CAVE[1] + 70); d.line([(a, b + 14), (a2, b2)], fill=(18, 22, 30), width=6)
d.ellipse([a2 - 10, b2 - 7, a2 + 10, b2 + 7], fill=(40, 90, 130), outline=(240, 240, 240), width=2)
# épave, arche, dolmen
a, b = P(90, -440); d.polygon([(a - 22, b + 6), (a + 19, b - 7), (a + 25, b - 1), (a - 16, b + 12)], fill=(90, 60, 40), outline=(20, 20, 20))
a, b = P(-1080, -1330); d.arc([a - 16, b - 16, a + 16, b + 16], 180, 360, fill=(40, 30, 30), width=6)
a, b = P(*TG(-40, -760)); d.rectangle([a - 6, b - 4, a + 6, b + 4], fill=(60, 60, 60))
# sauts, départs, course, baignade
for n, nm, (x, z) in JUMPS:
    a, b = P(x, z); d.ellipse([a - 18, b - 18, a + 18, b + 18], fill=(250, 205, 20), outline=(30, 30, 30), width=3)
    d.text((a, b + 1), str(n), font=FBI(24), fill=(20, 20, 20), anchor="mm")
def spawn(x, z, label, hd):
    a, b = P(x, z); h = math.radians(hd); ux, uz = math.cos(h), math.sin(h)
    d.polygon([(a + ux * 24, b + uz * 24), (a - ux * 14 - uz * 14, b - uz * 14 + ux * 14), (a - ux * 14 + uz * 14, b - uz * 14 - ux * 14)], fill=(200, 20, 60), outline=(255, 255, 255), width=2)
    d.text((a, b + 34), label, font=FBI(26), fill=(200, 20, 60), anchor="mm", stroke_width=3, stroke_fill=(255, 255, 255))
spawn(*FREE_SPAWN, "DÉPART LIBRE", 240); spawn(*STORM_SPAWN, "DÉPART STORM", 220)
dashed(RACE_PATH, (200, 20, 60, 230), 3, 10, 8)
for i_ in range(len(RACE_PATH) - 1):
    (ax_, az_), (bx_, bz_) = RACE_PATH[i_], RACE_PATH[i_ + 1]; mx_, mz_ = (ax_ + bx_) / 2, (az_ + bz_) / 2
    ln_ = math.hypot(bx_ - ax_, bz_ - az_); ux3, uz3 = (bx_ - ax_) / ln_, (bz_ - az_) / ln_
    a, b = P(mx_, mz_); d.polygon([(a + ux3 * 12, b + uz3 * 12), (a - ux3 * 6 - uz3 * 8, b - uz3 * 6 + ux3 * 8), (a - ux3 * 6 + uz3 * 8, b - uz3 * 6 - ux3 * 8)], fill=(200, 20, 60))
d.line(L(RACE), fill=(200, 20, 60), width=4)
for i_, p in enumerate(RACE_MARKS):
    a, b = P(*p); d.text((a + 14, b - 14), ["M1 au vent", "M2", "porte", "porte"][i_], font=FBI(20), fill=(200, 20, 60), anchor="lm", stroke_width=3, stroke_fill=(255, 255, 255))
for p in SPEED_BUOYS:
    a, b = P(*p); d.ellipse([a - 5, b - 5, a + 5, b + 5], fill=(255, 140, 0), outline=(0, 0, 0))
a, b = P(*METEO); d.ellipse([a - 13, b - 13, a + 13, b + 13], fill=(250, 210, 0), outline=(0, 0, 0), width=3); d.line([(a, b - 13), (a, b - 28)], fill=(0, 0, 0), width=3); d.text((a + 18, b), "bouée météo", font=FBI(20), fill=(20, 20, 20), anchor="lm", stroke_width=3, stroke_fill=(255, 255, 255))
for p in RACE + RACE_MARKS:
    a, b = P(*p); d.ellipse([a - 7, b - 7, a + 7, b + 7], fill=(255, 140, 0), outline=(0, 0, 0))
SWIM = [(x, 95) for x in np.arange(-260, 0, 70)]
for p in SWIM:
    a, b = P(*p); d.ellipse([a - 4, b - 4, a + 4, b + 4], fill=(255, 220, 0), outline=(0, 0, 0))
# noms
NAMES = [("ÎLE SAINT-GILDAS", TG(260, -960), 34), ("ÎLE DU MILIEU", (950, -900), 28), ("ÎLE MARQUER", (1190, -80), 24),
         ("Île aux Moutons", (905, 140), 20), ("ÎLE DES LEVRETTES", (560, -1470), 24), ("Île Illiec", (1030, -1680), 22),
         ("Enez Illiec", (1420, -1650), 22), ("Coz Castel", (1340, -860), 20), ("ÎLE DU CHÂTEAU", (-930, -780), 24),
         ("château", (-940, -830), 18), ("Château-Neuf", (-1060, -1140), 20), ("La Pointe", (-1060, -1470), 20),
         ("ÎLE DES FEMMES", (-1220, -430), 24), ("plateau des Femmes", (-1250, -1060), 20), ("Île aux Femmes", (-560, -130), 20),
         ("PRADANOD", (-900, 140), 24), ("PLAGE DE PORT-BLANC", (-90, 250), 26), ("GRAND HÔTEL", (110, 315), 24),
         ("chapelle sur le rocher", (300, 230), 20), ("ANSE DE PELLINEC", (760, 580), 24), ("FALAISE DE TOULL AR MOR", (1450, 300), 22), ("Sillon des Femmes", (-910, -260), 18), ("Sillon de Marquer", (1230, 120), 18), ("estran", (720, 380), 18), ("estran", (-760, 150), 18), ("PORZ GWENN (village)", (60, 450), 30),
         ("Dolmen", TG(-40, -720), 18), ("hameau", TG(190, -770), 18), ("Roc'h Hir", (-900, -2310), 20), ("Les Sept Têtes", (710, -2210), 20), ("Enez Bihan", (1500, -2120), 20), ("Karreg Du", (-1500, -2470), 18), ("PHARE DE L'ENTRÉE", (-380, -1520), 24),
         ("chaos de granite (blocs de plus en plus gros vers le Château)", (-560, -360), 18), ("boulevard de la mer", (-500, 250), 18), ("sémaphore", (SEMAPHORE[0], SEMAPHORE[1] + 45), 18), ("maison de garde", (GARDE[0], GARDE[1] + 32), 16), ("sentier des douaniers", (2050, SHORE_AT(2050) + 70), 16), ("parc à huîtres", (720, 470), 16), ("pêcherie", (-1650, 200), 16), ("ponton", (380, -60), 16)]
for nm, (x, z), sz in NAMES:
    a, b = P(x, z); d.text((a, b), nm, font=FBI(sz), fill=(25, 25, 25), anchor="mm", stroke_width=3, stroke_fill=(250, 248, 240))
ZLAB = [("LE LARGE  -  zone hors baie, sans limite proche", (-200, -1980), 40, ZCOL["open"]), ("COULOIR DE VITESSE (incliné, bouées tous les 250 m)", (500, -2560), 26, ZCOL["speed"]), ("VAGUE DU LARGE\n(haut-fond des Levrettes)", (980, -1760), 26, ZCOL["wave"]), ("BAIE  -  ZONE DE NAV", (-560, -620), 34, ZCOL["nav"]),
        ("ZONE DE\nVAGUES", (-1420, -1250), 34, ZCOL["wave"]), ("PLAN D'EAU ABRITÉ\n(flat, freestyle)", (960, -560), 28, ZCOL["flat"]),
        ("MOUILLAGE", (190, -110), 28, (90, 40, 140)), ("mouillage", (330, -700), 22, (90, 40, 140)), ("mouillage", (720, 180), 22, (90, 40, 140)), ("CHENAL", (800, -1150), 28, (20, 30, 60)), ("DÉPART RACE", (-330, -520), 22, (200, 20, 60)), ("PARCOURS RACE", (-560, -1400), 22, (200, 20, 60))]
for t, (x, z), sz, col in ZLAB:
    a, b = P(x, z); d.text((a, b), t, font=FBI(sz), fill=col, anchor="mm", stroke_width=3, stroke_fill=(255, 255, 255), align="center")
# limite jouable
d.rectangle([P(-LIM, Z0)[0], 1, P(LIM, Z0)[0], H - 2], outline=(30, 30, 30, 200), width=3)
for gx in range(-2000, 2001, 1000):
    a, _ = P(gx / K, 0); d.line([(a, 0), (a, 14)], fill=(0, 0, 0), width=2); d.text((a + 4, 15), f"x {gx} m", font=F(18), fill=(0, 0, 0))
for gz in range(-3000, 1001, 1000):
    _, b = P(0, gz / K); d.line([(0, b), (14, b)], fill=(0, 0, 0), width=2); d.text((16, b - 10), f"z {gz} m", font=F(18), fill=(0, 0, 0))
# échelle + rose
a, b = P(-1950, 840)
d.rectangle([a - 8, b - 40, a + 1000 / 2 + 70, b + 12], fill=(250, 248, 240, 220))
for k in range(5):
    d.rectangle([a + k * 100, b - 6, a + (k + 1) * 100, b], fill=(20, 20, 20) if k % 2 == 0 else (250, 250, 250), outline=(20, 20, 20))
d.text((a, b - 10), "0", font=F(20), fill=(0, 0, 0), anchor="mb"); d.text((a + 500, b - 10), "1 km", font=F(20), fill=(0, 0, 0), anchor="mb")
cxr2, czr2 = P(1850, 720); R = 70
d.ellipse([cxr2 - R, czr2 - R, cxr2 + R, czr2 + R], fill=(250, 248, 240, 220), outline=(20, 20, 20), width=3)
d.polygon([(cxr2, czr2 - R + 5), (cxr2 - 10, czr2), (cxr2 + 10, czr2)], fill=(20, 20, 20))
d.text((cxr2, czr2 - R - 16), "N", font=FBI(28), fill=(20, 20, 20), anchor="mm")
hh = math.radians(300 - 90); fx, fz = math.cos(hh), math.sin(hh)
p0 = (cxr2 + fx * 58, czr2 + fz * 58); p1 = (cxr2 - fx * 54, czr2 - fz * 54)
d.line([p0, p1], fill=(40, 110, 230), width=8)
d.polygon([(p1[0] - fx * 22, p1[1] - fz * 22), (p1[0] - fz * 13, p1[1] + fx * 13), (p1[0] + fz * 13, p1[1] - fx * 13)], fill=(40, 110, 230))
d.text((cxr2, czr2 + R + 18), "VENT NW", font=FBI(26), fill=(40, 110, 230), anchor="mm", stroke_width=3, stroke_fill=(255, 255, 255))
im.save("/home/user/pb/v5_map.png")
print("map", W, H, "rocks", len(rocks), "houses", len(houses), "cales", [(c[0], [M(*p) for p in c[1]]) for c in CALES])
