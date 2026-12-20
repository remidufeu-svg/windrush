extends RefCounted
## Map HOOKOKA : spot de vagues tropical (inspiré des côtes nord des îles volcaniques, sans
## copier un lieu réel). Nord = -Z = le large. Petite plage dorée au fond d'une anse, côte de
## basses falaises vertes et de bancs de lave noire hérissés de rochers pointus, barrière de
## récif à ~330 m sur toute la longueur de la côte (deux passes), grand fond au-delà.
## Au loin à l'ouest, de l'autre côté de la baie, une grande montagne volcanique verte
## (maillage à part, voir far_height).

## Criques de sable doré, de tailles différentes, séparées par des pointes de lave :
## (centre x, demi-largeur, renfoncement vers la terre en m).
const COVES := [Vector3(-40.0, 95.0, 45.0), Vector3(-470.0, 45.0, 30.0), Vector3(250.0, 60.0, 35.0),
	Vector3(520.0, 28.0, 22.0), Vector3(-1080.0, 70.0, 40.0), Vector3(1020.0, 40.0, 28.0), Vector3(-230.0, 22.0, 18.0)]
const COVE_X := -40.0
## Pointes : (x, avancée vers le large en m, largeur).
const POINTS := [Vector3(-780.0, 270.0, 260.0), Vector3(720.0, 210.0, 230.0), Vector3(-1350.0, 120.0, 200.0), Vector3(1300.0, 160.0, 220.0)]
## Barrière de récif : distance au trait de côte lissé, profondeur du plateau.
const REEF_OFF := 330.0
const REEF_TOP := 1.7
## Passes dans le récif : (x, demi-largeur).
const GAPS := [Vector2(-300.0, 45.0), Vector2(430.0, 50.0)]
## Montagne lointaine (de l'autre côté de la baie) : centre, rayon, hauteur.
const FAR_C := Vector2(-4300.0, -2900.0)
const FAR_R := 2600.0
const FAR_H := 850.0
## nombre de grandes cannelures (crêtes/ravines) sur le tour de la chaîne lointaine
const FLUTES := 30.0

static var _n1: FastNoiseLite
static var _n2: FastNoiseLite
static var _n3: FastNoiseLite
static var _nr: FastNoiseLite

static func _noise() -> void:
	if _n1 != null:
		return
	_n1 = FastNoiseLite.new()
	_n1.seed = 611
	_n1.frequency = 0.004
	_n1.fractal_octaves = 3
	_n2 = FastNoiseLite.new()
	_n2.seed = 622
	_n2.frequency = 0.035
	_n2.fractal_octaves = 3
	_n3 = FastNoiseLite.new()
	_n3.seed = 633
	_n3.frequency = 0.012
	_n3.fractal_octaves = 3
	# arêtes de la montagne lointaine (bruit en crêtes)
	_nr = FastNoiseLite.new()
	_nr.seed = 644
	_nr.frequency = 0.0011
	_nr.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_nr.fractal_octaves = 3

static func _g(x: float, c: float, w: float) -> float:
	return exp(-pow((x - c) / w, 2.0))

## Part de plage (1 au fond de l'anse, 0 sur la côte rocheuse).
static func beach_k(x: float) -> float:
	var k := 0.0
	for c: Vector3 in COVES:
		k = maxf(k, 1.0 - smoothstep(c.y * 0.6, c.y * 1.2, absf(x - c.x)))
	return k

## Renfoncement des criques dans le trait de côte (m vers la terre).
static func _cove_in(x: float) -> float:
	var s := 0.0
	for c: Vector3 in COVES:
		s = maxf(s, c.z * _g(x, c.x, c.y * 0.9))
	return s

## Trait de côte lissé (forme générale de la baie : anse, pointes, côte qui recule aux bords).
static func shore_smooth_z(x: float) -> float:
	_noise()
	var z := _cove_in(x) - 40.0
	for p: Vector3 in POINTS:
		z -= p.y * _g(x, p.x, p.z)
	z += smoothstep(1500.0, 2300.0, absf(x)) * 380.0
	z += _n1.get_noise_1d(x * 0.15 + 300.0) * 18.0
	return z

## Trait de côte réel : criques et petites pointes de lave sur la partie rocheuse.
static func shore_z(x: float) -> float:
	_noise()
	var rk := 1.0 - beach_k(x)
	var cut := _n1.get_noise_1d(x * 0.9 + 40.0) * 30.0 + _n2.get_noise_1d(x * 0.35 + 9.0) * 14.0 + _n3.get_noise_1d(x * 2.2) * 8.0
	return shore_smooth_z(x) + cut * rk

## z de la crête du récif à l'abscisse x.
static func reef_z(x: float) -> float:
	return shore_smooth_z(x) - REEF_OFF + _n1.get_noise_1d(x * 0.5 + 77.0) * 45.0

## 1 dans une passe du récif.
static func gap_k(x: float) -> float:
	var k := 0.0
	for g: Vector2 in GAPS:
		k = maxf(k, 1.0 - smoothstep(g.y * 0.6, g.y * 1.15, absf(x - g.x)))
	return k

static func height(x: float, z: float) -> float:
	_noise()
	var sz := shore_z(x)
	var d := z - sz                     # > 0 à terre
	var bk := beach_k(x)
	var n2 := _n2.get_noise_2d(x, z)
	var n3 := _n3.get_noise_2d(x, z)
	# --- fond : intérieur du récif (4 à 8 m, bancs de sable et dalles), récif, grand fond
	var inner := -0.35 + d * lerpf(0.05, 0.035, bk)
	inner = maxf(inner, -7.5 + n3 * 1.5)
	# banc de lave au pied des falaises, presque à fleur d'eau, très découpé
	var rk := 1.0 - bk
	if d > -45.0 and d < 2.0:
		var bench := -0.5 + n2 * 0.9 + _n2.get_noise_2d(x * 3.1, z * 3.1) * 0.5
		inner = lerpf(inner, maxf(inner, bench), rk * smoothstep(-45.0, -25.0, d))
	var dr := z - reef_z(x)              # < 0 côté large
	var gk := gap_k(x)
	var top := -REEF_TOP + n2 * 0.6 + _n2.get_noise_2d(x * 2.7 + 50.0, z * 2.7) * 0.45
	top = lerpf(top, -7.0, gk)
	# crête du récif : tombant raide côté large, plateau qui descend doucement vers la côte
	var reef := top - smoothstep(18.0, 60.0, -dr) * 20.0 - maxf(0.0, -dr - 60.0) * 0.03 - maxf(0.0, dr - 22.0) * 0.06
	var sea := maxf(inner, reef) if dr > -18.0 else reef
	sea = maxf(sea, -32.0 + n3 * 2.0)
	# --- terre : plage puis dune herbeuse, ou basse falaise verte sur un plateau qui monte
	var beach := d * 0.042
	if d > 45.0:
		beach = 1.9 + (d - 45.0) * 0.16
	beach = minf(beach, 12.0 + smoothstep(140.0, 600.0, d) * 30.0)
	var cliff_h := 11.0 + 8.0 * (0.5 + 0.5 * _n1.get_noise_1d(x * 1.4 + 500.0)) + 6.0 * _g(x, -780.0, 220.0)
	var cliff := cliff_h * smoothstep(1.0, 9.0, d + n2 * 2.5) + smoothstep(40.0, 700.0, d) * 38.0
	cliff += n3 * 2.5 * smoothstep(10.0, 40.0, d)
	var land := lerpf(cliff, beach, bk)
	# vallon qui descend vers l'anse
	land -= 9.0 * _g(x, COVE_X + 10.0, 45.0) * smoothstep(60.0, 250.0, d) * (1.0 - smoothstep(500.0, 900.0, d))
	var h := lerpf(sea, land, smoothstep(-3.0, 3.0, d))
	# au large, loin à l'ouest et à l'est : grands fonds (la montagne est un maillage à part)
	h = lerpf(h, -35.0, smoothstep(1800.0, 2600.0, absf(x)) * smoothstep(-200.0, -800.0, z))
	return h

## Part de roche volcanique noire (falaises, banc de lave, récif).
static func rock_k(x: float, z: float) -> float:
	_noise()
	var d := z - shore_z(x)
	var rk := 1.0 - beach_k(x)
	var k := rk * (1.0 - smoothstep(6.0, 14.0, d)) * smoothstep(-70.0, -30.0, d)
	var dr := absf(z - reef_z(x))
	k = maxf(k, (1.0 - smoothstep(25.0, 60.0, dr)) * (1.0 - gap_k(x)))
	return clampf(k + _n2.get_noise_2d(x * 1.5, z * 1.5) * 0.2, 0.0, 1.0)

## Herbe (hautes herbes vertes et jaunies sur le plateau et en haut de plage).
static func grass_k(x: float, z: float) -> float:
	_noise()
	var d := z - shore_z(x)
	var bk := beach_k(x)
	var on_land := smoothstep(lerpf(8.0, 42.0, bk), lerpf(14.0, 62.0, bk), d)
	return clampf(on_land * (0.75 + 0.35 * _n3.get_noise_2d(x * 2.0, z * 2.0)), 0.0, 1.0)

## Sable doré (plage, fond de l'anse, plaques de sable entre les dalles).
static func sand_k(x: float, z: float) -> float:
	_noise()
	var d := z - shore_z(x)
	var bk := beach_k(x)
	var k := bk * (1.0 - smoothstep(40.0, 62.0, d + _n2.get_noise_1d(x * 2.0) * 8.0))
	var dr := z - reef_z(x)
	if dr > 30.0 and d < -20.0:
		k = maxf(k, smoothstep(0.1, 0.45, _n3.get_noise_2d(x * 1.3 + 200.0, z * 1.3)) * 0.85)
	return k

## Largeur de la zone des vagues de bord : elles naissent au-delà du récif.
static func surf_width(x: float, z: float) -> float:
	_noise()
	return REEF_OFF + 170.0 + _n2.get_noise_2d(x * 0.2 + 70.0, z * 0.2) * 40.0

## Montagne lointaine : hauteur (maillage à part, fond de décor). Grande île volcanique
## érodée : arêtes tranchantes, vallées profondes, pente qui plonge dans la mer.
static func far_height(x: float, z: float) -> float:
	_noise()
	var q := Vector2(x - FAR_C.x, z - FAR_C.y)
	# chaîne allongée en travers de la vue (du nord-ouest au sud-ouest du spot) : plusieurs
	# sommets, arêtes tranchantes et vallées profondes, comme une vieille île volcanique érodée
	var u := q.rotated(0.49)
	var along := u.x / 3900.0
	var across := u.y / 1700.0
	var r := Vector2(along, across).length() + _n1.get_noise_2d(x * 0.08, z * 0.08) * 0.1
	var body := maxf(0.0, 1.0 - r)
	var shape := pow(body, 0.5)
	var peaks := 0.0
	for pk: Vector3 in [Vector3(-0.45, 0.05, 1.0), Vector3(0.12, -0.08, 0.82), Vector3(0.55, 0.1, 0.62), Vector3(-0.8, 0.0, 0.45)]:
		peaks = maxf(peaks, pk.z * exp(-(pow((along - pk.x) / 0.32, 2.0) + pow((across - pk.y) / 0.55, 2.0))))
	var ridges := _nr.get_noise_2d(x, z) * 0.5 + 0.5
	var h := FAR_H * (0.35 * shape + 0.75 * peaks * body) * (0.78 + 0.25 * ridges)
	h += _n1.get_noise_2d(x * 0.3, z * 0.3) * 30.0 * body
	# falaises de bord de mer (pali) : le pied monte d'un coup au lieu d'une plaine basse
	h += smoothstep(0.0, 0.07, body) * (45.0 + 35.0 * _n1.get_noise_2d(x * 0.5 + 900.0, z * 0.5))
	# cannelures façon Na Pali : crêtes en lame et ravines en V qui descendent la pente,
	# à peu près rayonnantes autour de la chaîne, tordues par le bruit ; plus de 6 pas de maillage
	# (40 m) entre deux crêtes, sinon elles se réduisent à des dents
	var th := atan2(across, along)
	# espacement irrégulier : bruit lent (cannelures serrées par endroits, larges ailleurs)
	# + petit bruit qui fait serpenter les ravines
	var warp := _n1.get_noise_2d(x * 0.1 + 300.0, z * 0.1) * 3.5 + _n1.get_noise_2d(x * 0.35, z * 0.35) * 0.35
	var f1 := th * FLUTES / TAU + warp + r * 2.5
	var t1 := absf(fposmod(f1, 1.0) - 0.5) * 2.0
	# profondeur propre à chaque ravine (change au passage d'une crête, là où cut = 0)
	var gk := 0.45 + 0.75 * (_n2.get_noise_1d(floorf(f1) * 13.7) * 0.5 + 0.5)
	var cut := gk * pow(1.0 - t1, 0.7)
	var fw := smoothstep(0.02, 0.2, body) * (1.0 - smoothstep(0.5, 0.75, body))
	h -= cut * fw * clampf(h * 0.5, 0.0, 340.0)
	# enfoncée dans l'eau : on ne voit que le haut des falaises, comme une île au large
	return h - smoothstep(0.02, -0.12, 1.0 - r) * 90.0 - 38.0
