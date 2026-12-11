extends RefCounted
## Map DAKALA (inspirée de la lagune de Dakhla, sans la copier) : relief calculé par code.
## Repère commun aux deux maps : x vers l'est, z vers le sud, nord = -Z = la pleine mer.
##  - pleine mer au nord : houle bien formée qui déferle sur la plage nord de la flèche ;
##  - flèche de sable entre la mer et le lagon, avec la grande dune blanche au centre ;
##  - passe à l'est de la dune, qui relie la mer au lagon ;
##  - lagon turquoise au sud, très plat (clapot seulement), bancs de sable, îlot, et au
##    sud-est un estran d'algues vertes coupé de chenaux ;
##  - désert autour, mesas à sommet plat en gradins, caps de falaise qui ferment la baie.
## Taille volontairement réduite : lagon ~1,3 x 0,7 km, baie de mer ~1,6 km entre les caps.
## Script sans class_name (préchargé par Terrain) : pas de dépendance au cache des classes.

## Lagon : ellipse de base (centre, demi-axes), bords tordus par un bruit, + deux anses.
const LAG_C := Vector2(0.0, -380.0)
const LAG_R := Vector2(640.0, 360.0)
const LAG_DEPTH := 7.5           # fond du lagon (assez pour les IA et la régate, eau très claire)
const LAG_SHELF := 140.0         # largeur du talus entre la plage et le fond
## Anses : (x, z, rayon, fond max) : sud-ouest (anse sableuse), sud-est (estran d'algues).
const BAYS := [
	Vector4(-560.0, -40.0, 190.0, 3.2),
	Vector4(540.0, -40.0, 240.0, 0.15),
	Vector4(-1080.0, -60.0, 150.0, 2.2),
	Vector4(900.0, -430.0, 130.0, 2.6),
]
## Passe : axe x = PASS_X + ondulation, de la mer (PASS_Z0) au lagon (PASS_Z1).
const PASS_X := 430.0
const PASS_Z0 := -930.0
const PASS_Z1 := -700.0
const PASS_HALF := 62.0
const PASS_DEPTH := 5.4
## Grande dune blanche : centre, demi-longueur (est-ouest), pentes côté mer / côté lagon, hauteur.
const DUNE := Vector2(-40.0, -800.0)
const DUNE_H := 44.0
const DUNE_LEN := 330.0           # demi-longueur de l'arête
const DUNE_WIND := 3.2            # longueur de la face au vent / hauteur
const DUNE_LEE := 1.65            # longueur de la face d'avalanche / hauteur
## Îlot de sable et d'algues dans le lagon (x, z, demi-longueur, demi-largeur).
const ISLAND := Vector4(-300.0, -330.0, 120.0, 38.0)
## Bancs de sable dans le lagon (x, z, rayon, profondeur au sommet) : près des bords seulement.
const BANKS := [
	Vector4(-470.0, -560.0, 95.0, 0.7),
	Vector4(300.0, -620.0, 80.0, 0.9),
	Vector4(120.0, -120.0, 70.0, 0.8),
	Vector4(-180.0, -650.0, 60.0, 1.1),
]
## Lobes du lagon (x, z, demi-axe x, demi-axe z) : unis en douceur, rivage tordu par le bruit.
const LOBES := [
	Vector4(-640.0, -330.0, 380.0, 250.0),
	Vector4(-160.0, -410.0, 470.0, 255.0),
	Vector4(400.0, -360.0, 420.0, 280.0),
	Vector4(830.0, -250.0, 250.0, 190.0),
	Vector4(-1000.0, -230.0, 190.0, 150.0),
	Vector4(120.0, -150.0, 330.0, 170.0),
]
## Massif autour du lagon : centre, distance au rivage où les falaises commencent, hauteurs.
const MASSIF_C := Vector2(0.0, -330.0)
const MASSIF_D0 := 250.0          # distance moyenne entre le rivage du lagon et le pied des falaises
const MASSIF_H0 := 92.0           # hauteur des plateaux (m)
const MASSIF_H1 := 40.0           # + variation (plateaux de 90 à 150 m, plus hauts au loin)
## Mesas isolées : [x, z, demi-axe x, demi-axe z, hauteur, angle (rad), largeur des pentes, gradins].
const MESAS := [
	# caps qui ferment la baie : falaises qui tombent dans la mer
	[-1250.0, -1030.0, 330.0, 450.0, 82.0, 0.15, 60.0, 4.0],
	[1260.0, -1000.0, 300.0, 440.0, 72.0, -0.2, 55.0, 3.0],
	# buttes dans la plaine de sable entre le lagon et le massif
	[-430.0, 230.0, 75.0, 55.0, 48.0, 0.3, 30.0, 3.0],
	[420.0, 260.0, 55.0, 42.0, 36.0, 0.8, 24.0, 2.0],
	[1080.0, 160.0, 80.0, 62.0, 58.0, -0.4, 30.0, 3.0],
	[-1200.0, 120.0, 60.0, 80.0, 52.0, 0.1, 28.0, 3.0],
	# horizon : grandes tables lointaines
	[-2500.0, 600.0, 700.0, 520.0, 140.0, 0.1, 110.0, 5.0],
	[2500.0, 500.0, 620.0, 640.0, 130.0, -0.2, 100.0, 4.0],
	[0.0, 2300.0, 1400.0, 420.0, 150.0, 0.0, 120.0, 5.0],
	[-2600.0, -1000.0, 520.0, 600.0, 130.0, 0.0, 110.0, 4.0],
	[2600.0, -1100.0, 520.0, 620.0, 120.0, 0.0, 110.0, 4.0],
]

static var _n4: FastNoiseLite
static var _n5: FastNoiseLite
static var _n1: FastNoiseLite
static var _n2: FastNoiseLite
static var _n3: FastNoiseLite

static func _noise() -> void:
	if _n1 != null:
		return
	_n1 = FastNoiseLite.new()
	_n1.seed = 101
	_n1.frequency = 0.004
	_n1.fractal_octaves = 3
	_n2 = FastNoiseLite.new()
	_n2.seed = 202
	_n2.frequency = 0.03
	_n2.fractal_octaves = 3
	_n3 = FastNoiseLite.new()
	_n3.seed = 303
	_n3.frequency = 0.012
	_n3.fractal_octaves = 2
	# massif : recoins du pied des falaises (basse fréquence) et couloirs (bruit le long du pourtour)
	_n4 = FastNoiseLite.new()
	_n4.seed = 404
	_n4.frequency = 0.0035
	_n4.fractal_octaves = 3
	_n5 = FastNoiseLite.new()
	_n5.seed = 505
	_n5.frequency = 0.006
	_n5.fractal_octaves = 2

## Plage nord de la flèche (côté mer) : z du trait de côte. Les caps la ramènent vers le nord.
static func ocean_z(x: float) -> float:
	_noise()
	var ax := absf(x)
	var z := -880.0 + _n1.get_noise_1d(x * 0.6 + 40.0) * 22.0
	# la dune bombe la flèche vers le large
	z -= 45.0 * exp(-pow((x - DUNE.x) / 260.0, 2.0))
	# caps : la côte remonte vers le nord le long des falaises
	z -= smoothstep(640.0, 980.0, ax) * 640.0
	return z

## Même trait, sans les petites ondulations (réfraction des vagues de bord).
static func ocean_z_smooth(x: float) -> float:
	_noise()
	var ax := absf(x)
	var z := -880.0 + _n1.get_noise_1d(x * 0.12 + 900.0) * 10.0
	z -= 45.0 * exp(-pow((x - DUNE.x) / 260.0, 2.0))
	z -= smoothstep(640.0, 980.0, ax) * 640.0
	return z

## Distance signée au bord du lagon (< 0 dedans), en mètres (approchée).
static func lagoon_sdf(x: float, z: float) -> float:
	_noise()
	# lagon : union douce de lobes, évalués sur des coordonnées tordues (pas d'ellipse régulière)
	var wx := x + _n1.get_noise_2d(x * 0.5 + 300.0, z * 0.5) * 110.0
	var wz := z + _n1.get_noise_2d(x * 0.5, z * 0.5 - 300.0) * 80.0
	var d := 1e9
	for lb: Vector4 in LOBES:
		var q := Vector2((wx - lb.x) / lb.z, (wz - lb.y) / lb.w)
		d = _smin(d, (q.length() - 1.0) * minf(lb.z, lb.w), 90.0)
	# rivage découpé : anses, petites pointes de sable
	d += _n1.get_noise_2d(x * 1.1, z * 1.1) * 34.0 + _n2.get_noise_2d(x * 0.2, z * 0.2) * 9.0
	for b: Vector4 in BAYS:
		var db := Vector2(x - b.x, z - b.y).length() - b.z + _n1.get_noise_2d(x * 1.3 + 70.0, z * 1.3) * 30.0
		d = _smin(d, db, 60.0)
	return d

## Axe de la passe à la cote z : (x du milieu, demi-largeur).
static func pass_axis(z: float) -> Vector2:
	var t := clampf((z - PASS_Z0) / (PASS_Z1 - PASS_Z0), 0.0, 1.0)
	return Vector2(PASS_X + sin(t * 2.6) * 45.0, PASS_HALF * (1.0 + 0.35 * t))

## Passe : distance signée aux bords du chenal (< 0 dedans).
static func pass_sdf(x: float, z: float) -> float:
	var t := clampf((z - PASS_Z0) / (PASS_Z1 - PASS_Z0), 0.0, 1.0)
	var cx := PASS_X + sin(t * 2.6) * 45.0
	var d := absf(x - cx) - PASS_HALF * (1.0 + 0.35 * t)
	# au-delà des deux bouts, le chenal s'ouvre dans la mer et dans le lagon
	# (élargi sur une courte distance seulement, puis fermé : sinon tout le sud serait en eau)
	if z < PASS_Z0:
		d = maxf(d - minf((PASS_Z0 - z) * 0.8, 70.0), (PASS_Z0 - 160.0) - z)
	if z > PASS_Z1:
		d = maxf(d - minf((z - PASS_Z1) * 0.8, 50.0), z - (PASS_Z1 + 160.0))
	return d

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func _smax(a: float, b: float, k: float) -> float:
	return -_smin(-a, -b, k)

## Mesa en gradins : 0 hors de l'emprise, hauteur du relief sinon.
## Profil en gradins (0..1) : replat, talus d'éboulis concave, paroi quasi verticale à arêtes
## vives, petite corniche en haut de chaque paroi. Hauteurs de gradins irrégulières (seed).
static func _terrace(q: float, nt: float, sd: float, wall: float = 0.12) -> float:
	q = clampf(q, 0.0, nt)
	var fl := floorf(q)
	var t := q - fl
	# poids de chaque gradin (épaisseurs de bancs inégales)
	var tot := 0.0
	var below := 0.0
	var cur := 0.0
	for i in int(nt):
		var w := 0.55 + 0.9 * fposmod(sin((float(i) + sd * 1.37) * 12.9898) * 43758.5453, 1.0)
		if i < int(fl):
			below += w
		elif i == int(fl):
			cur = w
		tot += w
	if fl >= nt:
		return 1.0
	# paroi linéaire (pas d'arrondi) sur la fin du gradin
	var wx := clampf((t - (1.0 - wall)) / wall, 0.0, 1.0)
	# talus d'éboulis au pied de la paroi : concave, monte à 22 % de la marche
	var sx := clampf((t - (1.0 - wall - 0.26)) / 0.26, 0.0, 1.0)
	var scree := sx * sx * 0.22
	var prof := scree + (1.0 - scree) * wx
	# corniche : léger rebord au sommet de la paroi précédente
	if fl >= 1.0:
		prof += (1.0 - smoothstep(0.0, 0.05, t)) * 0.035 * cur / maxf(cur, 0.01)
	return (below + cur * prof) / tot

static func _mesa(m: Array, x: float, z: float) -> float:
	var rx: float = m[2]
	var rz: float = m[3]
	var dx := x - float(m[0])
	var dz := z - float(m[1])
	var w: float = m[6]
	var pad := w * 1.2
	var ext := maxf(rx, rz) * 1.15 + pad
	if absf(dx) > ext or absf(dz) > ext:
		return -100.0
	var c := cos(float(m[5]))
	var s := sin(float(m[5]))
	var u := (dx * c - dz * s) / rx
	var v := (dx * s + dz * c) / rz
	# superellipse (plateau aux bords francs) au contour tordu
	var r := pow(pow(absf(u), 2.6) + pow(absf(v), 2.6), 1.0 / 2.6)
	r += _n3.get_noise_2d(x * 0.9, z * 0.9) * 0.09 + _n2.get_noise_2d(x * 0.35, z * 0.35) * 0.025
	var rr := minf(rx, rz)
	var s_raw := (1.0 - r) * rr / w
	if s_raw < -1.5:
		return -100.0
	var sc := clampf(s_raw, 0.0, 1.0)
	# gradins : replat puis paroi raide, N fois
	var nt: float = m[7]
	var q := sc * nt
	var f := _terrace(q, nt, float(m[0]) * 0.01 + float(m[1]) * 0.003, 0.14)
	var H: float = m[4]
	# éboulis au pied, en pente douce
	var apron := smoothstep(-1.4, 0.15, s_raw)
	var h := H * (0.84 * f + 0.16 * apron * apron)
	# dessus presque plat, légèrement bosselé
	h += _n2.get_noise_2d(x * 0.6, z * 0.6) * 0.6 * f
	return h

static func mesa_k(x: float, z: float) -> float:
	_noise()
	var k := 0.0
	for m: Array in MESAS:
		var h := _mesa(m, x, z)
		if h > 0.5:
			k = maxf(k, clampf(h / 6.0, 0.0, 1.0))
	var sl := lagoon_sdf(x, z)
	if sl > 120.0:
		var mm := massif(x, z, sl)
		if mm > 4.0:
			k = maxf(k, clampf((mm - 4.0) / 8.0, 0.0, 1.0) * (1.0 - _last_gul * 0.85))
	return k

## Grande dune : cône à arête courbe, versant doux côté mer, face d'avalanche côté lagon.
static func dune(x: float, z: float) -> float:
	# longue dune vive : arête sinueuse sur ~650 m, face au vent douce côté mer (nord),
	# face d'avalanche raide côté lagon (sud) qui plonge dans l'eau turquoise
	var u := x - DUNE.x
	var au := absf(u) / DUNE_LEN
	if au >= 1.0:
		return -100.0
	var vc := DUNE.y + 22.0 * sin(u / 95.0) + 26.0 * au * au   # arête en croissant ondulé
	var v := z - vc
	# hauteur le long de l'arête : deux sommets, cols entre les deux, bouts qui s'effacent
	var hk := 0.62 + 0.38 * pow(0.5 + 0.5 * cos(u / 105.0 - 0.6), 1.5)
	var hh := DUNE_H * hk * (1.0 - smoothstep(0.55, 1.0, au))
	if hh < 0.5:
		return -100.0
	var f: float
	if v < 0.0:
		var lw := hh * DUNE_WIND   # pente ~17° au vent
		if -v >= lw:
			return -100.0
		f = pow(1.0 - (-v) / lw, 1.35)
	else:
		var ll := hh * DUNE_LEE    # face d'avalanche ~31°
		if v >= ll:
			return -100.0
		var t := v / ll
		f = 1.0 - t * (0.7 + 0.3 * t)
	# crête vive mais pas en lame de couteau
	return hh * f * (1.0 - 0.04 * exp(-v * v / 9.0))

static func dune_k(x: float, z: float) -> float:
	return clampf(dune(x, z) / 8.0, 0.0, 1.0)

## Hauteur du sol (m, 0 = niveau de la mer).
static func height(x: float, z: float) -> float:
	_noise()
	var ax := absf(x)
	var n := _n1.get_noise_2d(x, z)
	var n2 := _n2.get_noise_2d(x, z)
	# désert : plateau bas et ondulé qui monte doucement vers le sud et sur les côtés
	var land := 2.4 + n * 3.0 + n2 * 0.5 + smoothstep(80.0, 1100.0, z) * 9.0 + smoothstep(700.0, 1700.0, ax) * 8.0
	# petites dunes en barres sur la flèche et le désert
	land += maxf(0.0, _n3.get_noise_2d(x * 1.6 + z * 0.5, z * 0.6)) * 4.0
	# --- mer : plage nord de la flèche
	var ds := z - ocean_z(x)
	var sea: float
	if ds < 0.0:
		sea = maxf(-0.35 + ds * 0.021 - ds * ds * 0.000016, -32.0)
	else:
		sea = ds * 0.045 if ds < 55.0 else 2.48 + (ds - 55.0) * 0.11
	# --- lagon
	var sl := lagoon_sdf(x, z)
	var lag: float
	if sl < 0.0:
		var inn := -sl
		lag = -LAG_DEPTH * smoothstep(0.0, LAG_SHELF, inn)
		# grandes rides du fond (sable) et quelques creux
		lag += (n2 * 0.12 + _n3.get_noise_2d(x * 0.5, z * 2.2) * 0.5) * smoothstep(0.0, 60.0, inn)
		# anses : fond limité (estran du sud-est presque à sec, chenaux qui le découpent)
		for b: Vector4 in BAYS:
			var dbk := Vector2(x - b.x, z - b.y).length() / b.z
			if dbk < 1.35:
				var cap := -b.w - 0.25 * n2
				if b.w < 1.0:
					# chenaux qui serpentent dans l'estran
					var ch := 1.0 - smoothstep(0.04, 0.12, absf(_n3.get_noise_2d(x * 0.9 + 200.0, z * 0.9)))
					cap -= ch * 1.9
				lag = maxf(lag, lerpf(lag, cap, 1.0 - smoothstep(0.75, 1.35, dbk)))
		for bk: Vector4 in BANKS:
			var db := Vector2(x - bk.x, z - bk.y).length() / bk.z
			if db < 1.0:
				lag = maxf(lag, lerpf(lag, -bk.w + n2 * 0.2, smoothstep(0.0, 0.7, 1.0 - db)))
	else:
		lag = sl * 0.032 if sl < 70.0 else 2.24 + (sl - 70.0) * 0.06
	# --- passe
	var sp := pass_sdf(x, z)
	var pas: float
	if sp < 0.0:
		pas = -PASS_DEPTH * smoothstep(0.0, 38.0, -sp)
	else:
		pas = sp * 0.05 if sp < 40.0 else 2.0 + (sp - 40.0) * 0.08
	var h := minf(land, _smin(sea, _smin(lag, pas, 2.5), 2.5))
	# îlot du lagon
	var iu := (x - ISLAND.x) / ISLAND.z
	var iv := (z - ISLAND.y) / ISLAND.w
	var ir := sqrt(iu * iu + iv * iv) + n2 * 0.15
	if ir < 1.6:
		h = maxf(h, lerpf(-2.0, 0.9 + n2 * 0.4, smoothstep(1.6, 0.6, ir)))
	# dune et mesas
	var du := dune(x, z)
	if du > -50.0:
		h = _smax(h, du + n2 * 0.25, 6.0)
	for m: Array in MESAS:
		var mh := _mesa(m, x, z)
		if mh > -50.0:
			h = _smax(h, mh, 4.0)
	if sl > 120.0:
		var mm := massif(x, z, sl)
		if mm > -50.0:
			h = _smax(h, mm, 3.0)
	return h

## Zones vertes (algues sur l'estran et les bords du lagon, végétation rase à terre) : 0..1.
## Par plaques, jamais partout.
static func green(x: float, z: float) -> float:
	_noise()
	var patchy := smoothstep(-0.05, 0.35, _n3.get_noise_2d(x * 0.7 + 500.0, z * 1.8))
	var g := 0.0
	# estran du sud-est : herbier d'algues presque continu
	var b: Vector4 = BAYS[1]
	g = maxf(g, (1.0 - smoothstep(0.7, 1.2, Vector2(x - b.x, z - b.y).length() / b.z)) * (0.55 + 0.45 * patchy))
	# îlot : prés salés
	var iu := (x - ISLAND.x) / (ISLAND.z * 1.35)
	var iv := (z - ISLAND.y) / (ISLAND.w * 1.6)
	g = maxf(g, (1.0 - smoothstep(0.6, 1.0, sqrt(iu * iu + iv * iv))) * (0.5 + 0.5 * patchy))
	# taches d'algues sur le talus du lagon (peu profond), côté ouest et sud
	var sl := lagoon_sdf(x, z)
	var shelf := (1.0 - smoothstep(40.0, 110.0, -sl)) * smoothstep(-6.0, 4.0, -sl)
	var side := smoothstep(-100.0, -350.0, x) + smoothstep(-260.0, -60.0, z) * 0.6
	g = maxf(g, shelf * clampf(side, 0.0, 1.0) * smoothstep(0.15, 0.55, patchy))
	# végétation rase au sud du lagon (bande de 40 à 160 m derrière la plage), par endroits
	var veg := smoothstep(30.0, 60.0, sl) * (1.0 - smoothstep(150.0, 260.0, sl)) * smoothstep(-80.0, 140.0, z)
	g = maxf(g, veg * smoothstep(0.25, 0.6, _n3.get_noise_2d(x * 0.9 - 300.0, z * 0.9)) * 0.85)
	return clampf(g, 0.0, 1.0)

## Lagon (pour la mer) : x = 1 dans le lagon et la passe (ni houle ni vagues de bord, petit
## clapot), 0 au large ; y = clarté de l'eau (1 = eau cristalline turquoise).
static func lagoon_mask(x: float, z: float) -> Vector2:
	var oz := ocean_z_smooth(x)
	var k := smoothstep(oz + 15.0, oz + 175.0, z)
	# à l'est et à l'ouest des caps, c'est de la mer (au nord des falaises)
	k *= 1.0 - smoothstep(1250.0, 1400.0, absf(x))
	var clear := maxf(k, 0.55)
	return Vector2(k, clear)

## Plage du lagon (sud) : z du rivage à l'abscisse x (repère des bouées des IA, de la mise à l'eau).
## Table calculée une fois (le rivage est tordu par le bruit), puis interpolée.
static var _shore_tab := PackedFloat32Array()
static var _last_gul := 0.0
const SHORE_X0 := -1100.0
const SHORE_DX := 20.0
static func shore_z(x: float) -> float:
	if _shore_tab.is_empty():
		for i in 111:
			var xx := SHORE_X0 + i * SHORE_DX
			var z := -380.0
			if lagoon_sdf(xx, z) > 0.0:
				_shore_tab.append(_shore_tab[i - 1] if i > 0 else -100.0)
				continue
			while z < 400.0 and lagoon_sdf(xx, z) < 0.0:
				z += 4.0
			_shore_tab.append(z)
	var u := clampf((x - SHORE_X0) / SHORE_DX, 0.0, 109.999)
	var i := int(u)
	return lerpf(_shore_tab[i], _shore_tab[i + 1], u - i)

## Massif de falaises autour du lagon (ouest, sud, est) : plateaux en gradins de 105 à 175 m,
## pied tordu (renfoncements, cirques), couloirs qui descendent vers le lagon avec un cône de
## sable à leur débouché. -100 hors du massif.
static func massif(x: float, z: float, sl: float) -> float:
	# pas de massif au nord du lagon (flèche de sable, dune, mer) sauf aux deux bouts
	var ax := absf(x)
	var fn := maxf(smoothstep(-760.0, -520.0, z), smoothstep(1000.0, 1250.0, ax))
	if fn <= 0.0:
		return -100.0
	var rel := Vector2(x - MASSIF_C.x, z - MASSIF_C.y)
	var ang := atan2(rel.x, rel.y)
	# pied des falaises : avance et recule le long du pourtour (renfoncements, éperons)
	var d0 := MASSIF_D0 + _n4.get_noise_1d(ang * 260.0) * 170.0 + _n5.get_noise_2d(x * 0.6, z * 0.6) * 40.0
	var s := (sl - d0) / 50.0          # 0 au pied, 1 en haut de la première paroi
	if s < -2.5:
		return -100.0
	# couloirs : lignes où le bruit (le long du pourtour) passe par zéro, qui serpentent vers l'extérieur
	var cn := _n5.get_noise_2d(ang * 520.0, sl * 0.35)
	var cw := lerpf(0.11, 0.05, smoothstep(0.0, 6.0, s))      # plus larges au débouché
	var gul := 1.0 - smoothstep(cw * 0.5, cw, absf(cn))
	_last_gul = gul
	var n2 := _n2.get_noise_2d(x, z)
	# plateau : plus haut en s'éloignant du lagon, ondulé
	var top := MASSIF_H0 + MASSIF_H1 * (0.5 + 0.5 * _n4.get_noise_2d(x * 0.8 + 900.0, z * 0.8)) + smoothstep(400.0, 1400.0, sl) * 20.0
	# gradins : parois quasi verticales, talus d'éboulis, corniches ; les bancs varient le long
	# du pourtour (un gradin s'efface ou s'élargit) mais restent horizontaux
	var nt := 4.0
	var q := clampf(s, 0.0, 6.0) / 6.0 * nt + _n4.get_noise_2d(x * 1.3 + 300.0, z * 1.3) * 0.35
	var f := _terrace(q, nt, 3.0, 0.1)
	# éboulis au pied
	var apron := smoothstep(-2.5, 0.2, s)
	var h := top * (0.88 * f + 0.12 * apron * apron)
	# couloir : creusé jusqu'au sable, fond qui remonte doucement vers l'intérieur
	h = lerpf(h, 3.0 + maxf(0.0, s) * 4.0, gul * 0.92)
	# dessus bosselé, parois nettes (le bruit ne déforme que les replats)
	h += (n2 * 1.6 + _n3.get_noise_2d(x * 2.0, z * 2.0) * 1.2) * f
	return h * fn + (fn - 1.0) * 10.0

## Massif : part de roche (0 sable, 1 paroi) pour la couleur.
static func massif_k(x: float, z: float) -> float:
	var h := massif(x, z, lagoon_sdf(x, z))
	return clampf((h - 4.0) / 8.0, 0.0, 1.0)

## Largeur de la zone de vagues de bord sur la plage nord (m).
static func surf_width(x: float, z: float) -> float:
	_noise()
	var n := _n3.get_noise_1d(x * 0.2 + 77.0)
	return lerpf(170.0, 380.0, smoothstep(-0.4, 0.4, n)) + _n2.get_noise_2d(x * 0.25 + 70.0, z * 0.25) * 50.0
