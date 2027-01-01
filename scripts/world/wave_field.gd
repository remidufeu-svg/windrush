class_name WaveField
extends RefCounted
## Somme de vagues de Gerstner, calculée à l'identique ici (CPU, pour la planche et les bouées)
## et dans shaders/ocean.gdshader (GPU, pour l'affichage).
## Trois familles :
##  0 = houle du large (vient du nord-ouest, s'amortit sur les petits fonds) ;
##  1 = mer du vent ou clapot (suit le vent, croît avec le carré du vent) ;
##  2 = vagues de bord : la houle qui arrive sur les petits fonds. Réfractées, leurs crêtes
##      suivent le trait de côte (lissé) et elles arrivent face à la terre. Elles n'existent
##      que sur les fonds de moins de ~11 m (elles y relaient la houle du large), grossissent
##      en montant sur le fond puis cassent quand leur hauteur atteint ~0,8 fois la
##      profondeur (shore_sat) : la ligne de déferlement se place d'elle-même sur la barre,
##      le récif ou au bord selon leur taille ; au-delà, ce sont des rouleaux d'écume qui
##      s'aplatissent jusqu'à la plage. Crêtes courtes (des pics, pas des lignes de surf),
##      célérité d'eau peu profonde (SHORE_C). Pour elles dir.x = obliquité des crêtes.

const MAX_WAVES := 16
const G := 9.81
## Cambrure limite d'une composante de la mer du vent (A·k), groupes compris : le clapot
## plafonne au lieu de grossir en bosses arrondies (identique au shader).
const SAT_AK := 0.11
## Vagues de bord (14 déc.) : hauteur limite au déferlement (amplitude ≈ 0,42 x profondeur,
## soit H ≈ 0,84 d) et célérité d'eau peu profonde (√(g·3 m)). Identiques au shader.
const SHORE_GAMMA := 0.42
const SHORE_C := 5.42
## Lames de la tempête (rage) : longueur d'onde et amplitude moyenne (m) ; les séries montent à 1,5 fois.
const RAGE_L := [146.0, 95.0, 63.0, 260.0]
const RAGE_A := [5.6, 2.1, 0.8, 1.4]
var _cA := PackedFloat32Array([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0])
var _cS := PackedFloat32Array([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0])
var _cKx := PackedFloat32Array([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0])
var _cKz := PackedFloat32Array([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0])
var _cI := PackedInt32Array([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0])

var a_list := PackedVector4Array()   # dir.x, dir.z, longueur d'onde, amplitude
var b_list := PackedVector4Array()   # cambrure Q, phase, famille, célérité
var terrain: Terrain
var shore_on := true
var chop := 1.0          # échelle de la mer du vent (clapot) : < 1 = plan d'eau plus lisse
var swell_style := ""    # "jump" = houle régulière, courte et marquée, qui fait des tremplins
var surf := 1.0          # échelle des vagues de bord (mode VAGUE : > 1 = grosses déferlantes)
var swell_boost := 1.0   # STORM CHALLENGE : houle et vagues de bord grossies (1 = normal)
var swell_long := 1.0    # STORM CHALLENGE : houle encore plus longue (multiplie la longueur d'onde)
var giga := 0.0   # mode Nazaré : 0 = normal, 1 = houle géante en séries
## STORM (1er janv. 2027) : 0 = mer normale, 1 = tempête. Lames courtes, raides et croisées de 8 à 15 m de
## creux, au lieu d'une houle de 390 m si longue qu'on ne la voyait pas. Identique au shader (uniforme rage).
var rage := 0.0
var swell_zone := 1.0    # zone de houle régulière : échelle de l'amplitude (0 = pas de zone)
# Zone de houle régulière (22 déc., remi : « une zone sur chaque map avec de la houle régulière »).
# Deux trains de grande période et de direction fixe, sans groupes ni bruit, qui se superposent
# aux vagues habituelles dans une zone dégagée ; fondu doux à l'entrée et à la sortie, éteinte sur
# les petits fonds et dans le lagon. Calculée hors de la boucle des 16 vagues (coût quasi nul) ;
# identique au shader (uniformes sz_*).
var sz_a := Vector4(0.0, 0.0, 0.0, 1.0)     # centre x, z, demi-longueur (sens de la houle), demi-largeur ; z <= 0 : pas de zone
var sz_t0 := Vector4(0.0, 1.0, 80.0, 0.0)   # dir.x, dir.z, longueur d'onde, amplitude
var sz_t1 := Vector4(0.0, 1.0, 56.0, 0.0)
var sz_p := Vector4(0.7, 0.4, 0.6, 2.1)   # cambrure et phase du train 0, puis du train 1
var _szd0 := Vector2(0.0, 1.0)
var _szd1 := Vector2(0.0, 1.0)
var _szc0 := 10.0
var _szc1 := 8.0

## Zone de houle de la map en cours : centre x, z, demi-longueur (le long de la houle), demi-largeur.
## Choisie en eau profonde (> 12 m), loin des îlots ; z <= 0 : la map n'en a pas.
static func zone_def() -> Vector4:
	if Terrain.is_bretagne():
		return Terrain.PG_BRETAGNE.swell_zone()
	if Terrain.is_porz():
		return Vector4(-100.0, -1700.0, 380.0, 250.0)
	if Terrain.is_hookoka():
		# large de la barrière de récif (crête vers z -500), fonds de 25 à 30 m
		return Vector4(0.0, -1150.0, 380.0, 300.0)
	if Terrain.is_dakala():
		# nord du lagon, hors de l'abri : fonds de 12 à 20 m, la zone s'éteint sur les bancs plus au sud
		return Vector4(0.0, -1420.0, 230.0, 380.0)
	return Vector4(0.0, 0.0, 0.0, 1.0)

## Vague de surf du mode trailer (surf_wave.gd), absente en jeu.
var vague: RefCounted = null

var wind: Wind    # risées (mêmes plaques que gust_tex du shader) : elles creusent le clapot
var sea_dir := Vector2(1.0, 0.0)   # sens de la mer du vent (uniforme sea_dir du shader)

const BoatWake := preload("res://scripts/world/boat_wake.gd")
const TideDeck := preload("res://scripts/world/bretagne/tide_deck.gd")

var _br_ramp := false

## Bassins des deux ports de la Bretagne, derrière leurs digues : la houle n'y entre presque pas et le
## clapot y reste court. Rectangles à bord doux (bretagne.gd, port_basins) ; identique au shader (port_k).
static var ports: Array[Vector4] = Terrain.PG_BRETAGNE.port_basins()
const PORT_FADE := 40.0          # m entre le bassin et la pleine mer
const PORT_SWELL := 0.9          # part de la houle et des vagues de bord arrêtée
const PORT_CHOP := 0.75          # part du clapot arrêtée

## 1 dans un bassin, 0 en mer.
static func port_k(x: float, z: float) -> float:
	var k := 0.0
	for r: Vector4 in ports:
		var dx := maxf(absf(x - r.x) - r.z, 0.0)
		var dz := maxf(absf(z - r.y) - r.w, 0.0)
		if dx < PORT_FADE and dz < PORT_FADE:
			k = maxf(k, 1.0 - smoothstep(0.0, PORT_FADE, sqrt(dx * dx + dz * dz)))
	return k

## Part gardée d'une famille de vagues au point (identique au shader).
func _port_damp(kind: float, x: float, z: float) -> float:
	if not _br_ramp:
		return 1.0
	return 1.0 - (PORT_CHOP if kind > 0.5 and kind < 1.5 else PORT_SWELL) * port_k(x, z)

func rebuild(wind_to: Vector2, wind_ms: float, swell_m: float) -> void:
	a_list.clear()
	b_list.clear()
	_br_ramp = Terrain.is_bretagne()
	swell_m *= swell_boost
	# Hookoka (map « crazy ») : grosse houle du large en permanence, gros shorebreak sur le
	# récif et dans les criques, même par beau temps
	var surf_k := surf
	if Terrain.is_hookoka() and giga <= 0.0:
		swell_m = maxf(swell_m, 2.0) * 1.5
		surf_k = surf * 1.8
	var wf := clampf(wind_ms / 10.0, 0.0, 2.5)
	var swell_dir := Vector2(0.3, 1.0).normalized()
	var sw := swell_m * (0.65 + 0.35 * wf)
	# par paliers (pas en continu, sinon toute la mer glisserait) : houle de tempête très longue
	var lm := (1.0 if swell_m < 1.8 else (1.7 if swell_m < 3.2 else 2.6)) * swell_long
	if swell_style == "jump":
		# Houle de saut (freestyle) : trains réguliers de ~45 m, crêtes un peu pointues,
		# légère modulation par une seconde composante proche (séries lisibles).
		_add(swell_dir, 46.0, 0.42 * swell_m, 0.62, 0.0, 0)
		_add(swell_dir.rotated(0.06), 39.0, 0.14 * swell_m, 0.5, 1.7, 0)
		_add(swell_dir.rotated(-0.1), 120.0, 0.12 * swell_m, 0.15, 0.9, 0)
	elif giga > 0.0:
		# Grosse houle de tempête (inspirée de Nazaré, en plus crédible) : houle longue
		# (≈ 16 s), séries de 8 à 12 m creux-crête, face lisse et raide, dos long et doux ;
		# les groupes de la famille 0 font les séries, la mer du vent hachée par-dessus.
		_add(swell_dir, 230.0, 4.4 * giga, 1.9, 0.0, 0)
		_add(swell_dir.rotated(0.07), 160.0, 1.5 * giga, 1.2, 1.1, 0)
		_add(swell_dir.rotated(-0.18), 95.0, 0.55 * giga, 0.8, 2.6, 0)
		_add(swell_dir.rotated(-0.2), 52.0, 0.4 + 0.25 * sw, 0.55, 2.1, 0)
	elif rage > 0.0:
		# tempête : la mer lève entre la houle et le vent. Un train principal raide (creux de 5 m dans les
		# accalmies, 12 m dans les séries), deux trains croisés qui dressent des pics et cassent les crêtes,
		# et une houle de fond lente qui porte le tout.
		var sd := (swell_dir * 0.45 + wind_to.normalized() * 0.55).normalized()
		_add(sd, RAGE_L[0], RAGE_A[0] * rage, 1.7, 0.0, 0)
		_add(sd.rotated(0.42), RAGE_L[1], RAGE_A[1] * rage, 1.1, 1.3, 0)
		_add(sd.rotated(-0.5), RAGE_L[2], RAGE_A[2] * rage, 0.7, 2.1, 0)
		_add(sd.rotated(-0.1), RAGE_L[3], RAGE_A[3] * rage, 0.5, 0.7, 0)
	else:
		_add(swell_dir, 110.0 * lm, 0.34 * sw * (1.0 + (lm - 1.0) * 0.5), 0.3, 0.0, 0)
		_add(swell_dir.rotated(0.16), 72.0 * lm, 0.22 * sw, 0.38, 1.3, 0)
		_add(swell_dir.rotated(-0.22), 46.0 * sqrt(lm), 0.13 * sw, 0.45, 2.1, 0)
		# houle de fond, très longue (≈ 13 à 16 s) et douce, seulement au large
		_add(swell_dir.rotated(0.05), 260.0 * sqrt(lm), 0.16 + 0.22 * sw, 0.12, 0.7, 0)
	# Mer du vent : 9 composantes tirées d'un spectre JONSWAP (fetch ~20 km), fréquences non
	# multiples entre elles, directions étalées sur ±40° autour du vent (plus large pour les
	# courtes). Hs ≈ 0,0039 V² (V en m/s), réparti selon le spectre.
	# Gros temps : le clapot ne grossit pas sans limite. Chaque composante plafonne à sa
	# cambrure limite (A·k ≤ SAT_AK, voir sat_amp) : au-delà, l'énergie en trop passe dans
	# une mer du vent longue (dixième composante, 2,2 fois le pic) qui fait la houle formée.
	sea_dir = wind_to.normalized()
	var U := maxf(wind_ms, 1.0)
	var wp := 22.0 * pow(G * G / (U * 20000.0), 1.0 / 3.0)
	var hs := 0.00386 * U * U * chop
	var ratios := [0.82, 0.97, 1.09, 1.23, 1.41, 1.63, 1.9, 2.24, 2.67]
	var dirs := [0.0, -0.17, 0.23, -0.4, 0.47, -0.6, 0.68, -0.3, 0.11]
	var amps: Array = []
	var sum2 := 0.0
	for i in ratios.size():
		var w: float = wp * ratios[i]
		var lo: float = wp * (ratios[i - 1] if i > 0 else ratios[0] * 0.88)
		var hi: float = wp * (ratios[i + 1] if i < ratios.size() - 1 else ratios[i] * 1.18)
		var dw := (hi - lo) * 0.5
		var sig := 0.07 if w <= wp else 0.09
		var r := exp(-pow(w - wp, 2.0) / (2.0 * sig * sig * wp * wp))
		var S := pow(w, -5.0) * exp(-1.25 * pow(wp / w, 4.0)) * pow(3.3, r)
		amps.append(sqrt(S * dw))
		sum2 += S * dw
	var norm := sqrt(hs * hs / 8.0 / maxf(sum2, 1e-9))
	# plafond de cambrure dès la construction (avec la marge des groupes ×2) ; l'énergie
	# retirée (½A²) est comptée pour la mer du vent longue
	var e_ex := 0.0
	for i in ratios.size():
		var w1: float = wp * ratios[i]
		var k1 := w1 * w1 / G
		var a0: float = amps[i] * norm
		var acap := SAT_AK * 0.5 / k1
		if a0 > acap:
			e_ex += 0.5 * (a0 * a0 - acap * acap)
			a0 = acap
		amps[i] = a0
	# mer du vent longue : née au-dessus de ~18 nœuds (houle formée par le gros temps), plus
	# l'énergie que le clapot ne peut plus porter
	var wl := wp * 0.67
	var kl := wl * wl / G
	var a_long := sqrt(maxf(2.0 * e_ex, 0.0) + pow(0.009 * maxf(U - 9.0, 0.0) * maxf(U - 9.0, 0.0) * chop, 2.0))
	a_long = minf(a_long, SAT_AK * 0.9 / kl)
	# crêtes : plus pointues quand le vent forcit (Q plus fort), sans jamais faire de boucle :
	# la somme Q·k·A reste sous ~0,85 même au cœur des groupes (plafonnés par sat_amp)
	var q_w := lerpf(0.55, 1.0, smoothstep(6.0, 15.0, U))
	var qka := q_w * minf(2.2 * a_long * kl, SAT_AK)
	for i in ratios.size():
		var w2: float = wp * ratios[i]
		qka += q_w * minf(2.2 * (w2 * w2 / G) * amps[i], SAT_AK)
	var qs := minf(1.0, 0.85 / maxf(qka, 1e-6)) * lerpf(1.0, 0.45, rage)   # les lames de tempête pincent déjà les crêtes
	for i in ratios.size():
		var w3: float = wp * ratios[i]
		var L := TAU * G / (w3 * w3)
		_add(wind_to.rotated(dirs[i]), L, amps[i], q_w * qs, fposmod(float(i) * 2.39996 + 0.4, TAU), 1)
	_add(wind_to.rotated(0.08), TAU / kl, a_long, q_w * qs, 1.9, 1)
	# Vagues de bord (14 déc., remi : « enlève les vagues type surf, il n'y a pas ça en
	# windsurf », « il n'y a pas de vraie vague qui déferle ») : plus de longs trains
	# réguliers sur 800 m ; la houle monte sur les petits fonds et casse (voir shore_sat).
	# Deux trains d'obliquités opposées qui se croisent : des pics, des sections qui ferment.
	var shore_amp := 0.3 + 0.5 * swell_m
	var sl := 1.0 + (surf_k - 1.0) * 0.2
	_add(Vector2(0.05, 1.0).normalized(), 40.0 * sl, 0.8 * shore_amp * surf_k, 0.85, 0.5, 2)
	b_list[b_list.size() - 1].w = SHORE_C
	_add(Vector2(-0.12, 1.0).normalized(), 29.0 * sl, 0.45 * shore_amp * lerpf(1.0, surf_k, 0.7), 0.8, 2.4, 2)
	b_list[b_list.size() - 1].w = SHORE_C * 0.96
	while a_list.size() < MAX_WAVES:
		_add(Vector2(1.0, 0.0), 10.0, 0.0, 0.0, 0.0, 1)
	_zone_rebuild(swell_dir, swell_m)

## Zone de houle régulière : même sens que la houle du large (elle arrive face à la côte).
## Hors mode saut (déjà régulier partout) et houle géante.
func _zone_rebuild(swell_dir: Vector2, swell_m: float) -> void:
	var zd := zone_def()
	if zd.z <= 0.0 or swell_zone <= 0.0 or giga > 0.0 or rage > 0.0 or swell_style == "jump":
		sz_a = Vector4(0.0, 0.0, 0.0, 1.0)
		sz_t0.w = 0.0
		sz_t1.w = 0.0
		return
	sz_a = zd
	var a0 := (1.1 + 0.15 * clampf(swell_m, 0.0, 3.0)) * swell_zone
	_szd0 = swell_dir.normalized()
	_szd1 = swell_dir.rotated(0.07).normalized()
	sz_t0 = Vector4(_szd0.x, _szd0.y, 80.0, a0)
	sz_t1 = Vector4(_szd1.x, _szd1.y, 56.0, 0.22 * a0)
	_szc0 = sqrt(G * sz_t0.z / TAU)
	_szc1 = sqrt(G * sz_t1.z / TAU)

## Présence de la zone au point (0..1), identique au shader : ellipse à bord doux, éteinte sur
## les fonds de moins de ~10 m et dans le lagon.
func _sz_mask(p: Vector2, dep: float, lg: float) -> float:
	if sz_a.z <= 0.0 or sz_t0.w <= 0.0:
		return 0.0
	var q := p - Vector2(sz_a.x, sz_a.y)
	var r := Vector2(q.dot(_szd0) / sz_a.z, q.dot(Vector2(-_szd0.y, _szd0.x)) / sz_a.w).length()
	return (1.0 - smoothstep(0.5, 1.0, r)) * smoothstep(7.0, 14.0, dep) * (1.0 - lg)

## Hauteur de la zone seule au point (x, z) à l'instant t (pour les bancs et la carte).
func zone_mask_at(x: float, z: float) -> float:
	return _sz_mask(Vector2(x, z), _depth(x, z), _lagoon(x, z))

func _add(d: Vector2, L: float, A: float, Q: float, ph: float, kind: int) -> void:
	var k := TAU / L
	var c := sqrt(G / k)
	var dn := d.normalized()
	a_list.append(Vector4(dn.x, dn.y, L, A))
	b_list.append(Vector4(Q, ph, float(kind), c))

## Atténuation selon la profondeur, identique au shader.
## band : présence des vagues de bord (zone le long de la côte, largeur variable).
func kind_mask(kind: float, dep: float, band: float = 1.0) -> float:
	if kind < 0.5:
		if giga > 0.0:
			# houle géante : il faut du fond ; elle s'éteint avant que le creux ne touche le sol
			return smoothstep(5.0, 27.0, dep) * 0.97 + 0.03
		return clampf(dep / 10.0, 0.18, 1.0)
	if kind < 1.5:
		return clampf(dep / 6.0, 0.25, 1.0)
	if not shore_on:
		return 0.0
	return shore_depth_k(dep) * band

## Vagues de bord : présence selon le fond (identique au shader). Rien au-delà de ~11 m (la
## houle du large porte la mer), elles naissent vers 10 m et prennent ~40 % en montant sur
## le fond (effet de shoaling) ; ne dépasse jamais 1.
static func shore_depth_k(dep: float) -> float:
	return (1.0 - smoothstep(4.5, 11.0, dep)) * (0.72 + 0.28 * (1.0 - smoothstep(1.5, 6.0, dep)))

## Vagues de bord : hauteur limitée par le fond (identique au shader). Tant que la vague est
## petite devant la profondeur, elle passe intacte ; près de la limite (A ≈ SHORE_GAMMA·d)
## elle casse et ne peut plus grossir ; plus près du bord, le rouleau s'aplatit avec le fond.
static func shore_sat(A: float, dep: float) -> float:
	var c := SHORE_GAMMA * maxf(dep, 0.02)
	return A / sqrt(1.0 + (A / c) * (A / c))

## Vagues de bord : rapport amplitude libre / amplitude limite (> ~0,9 = la vague casse).
static func shore_ratio(A: float, dep: float) -> float:
	return A / (SHORE_GAMMA * maxf(dep, 0.02))

## Champ de zone, calculé une fois par point (identique au shader) :
## x = hauteur locale, y = biais de direction (gauche/droite du vent), z = risée 0..1.
func zone(p: Vector2, t: float) -> Vector3:
	var z1 := _vn(p.x / 380.0 + 5.3 + t * 0.004, p.y / 380.0 + 1.7)
	var z2 := _vn(p.x / 520.0 + 11.1, p.y / 520.0 + 8.9 - t * 0.003)
	var g := wind.gust01(p.x, p.y) if wind else 0.5
	return Vector3(z1, z2, g)

## Groupes de vagues (identique au shader) : chaque composante est modulée par un bruit lent
## qui voyage à sa vitesse de groupe (séries de grosses vagues puis accalmies) ; la mer du
## vent varie en plus selon la zone (hauteur, direction dominante) et se creuse dans les risées.
func grp(p: Vector2, a: Vector4, b: Vector4, t: float, zn: Vector3) -> float:
	if b.z > 1.5:
		return 1.0
	var along := a.x * p.x + a.y * p.y
	var perp := a.x * p.y - a.y * p.x
	var cgt := b.w * 0.5 * t
	var sd := b.y * 7.0
	if b.z < 0.5 and rage > 0.0:
		return rage_grp(along - cgt, perp, a.z, sd)
	if b.z < 0.5:
		var n := _vn((along - cgt) / (a.z * 7.0) + sd, perp / (a.z * 5.0) + sd * 0.37)
		return 0.35 + 1.25 * smoothstep(0.2, 0.85, n)
	var n1 := _vn((along - cgt) / (a.z * 5.0) + sd, perp / (a.z * 3.0) + sd * 0.61)
	var g := 0.3 + 1.35 * smoothstep(0.15, 0.85, n1)
	var side := clampf((sea_dir.x * a.y - sea_dir.y * a.x) / 0.6, -1.0, 1.0)
	g *= (0.65 + 0.7 * zn.x) * (1.0 + 0.7 * (zn.y * 2.0 - 1.0) * side)
	var gust_amt := Settings.gust_pct / 100.0 if Settings else 0.25
	return g * (1.0 + 0.6 * gust_amt * (2.0 * zn.z - 1.0))

## Plafond doux de l'amplitude locale d'une composante du clapot (A·k ≤ SAT_AK), identique au shader.
static func sat_amp(A: float, k: float) -> float:
	var c := SAT_AK / k
	return A / sqrt(1.0 + (A / c) * (A / c))

func _depth(x: float, z: float) -> float:
	return terrain.depth_at(x, z) if terrain else 30.0

## Part de lagon (map Dakala) : 0 au large et sur Frénétrat.
func _lagoon(x: float, z: float) -> float:
	return terrain.lagoon_at(x, z) if terrain else 0.0

## Part d'une famille gardée dans le lagon (identique au shader).
static func _lag_k(kind: float, lg: float) -> float:
	return lerpf(1.0, 0.38, lg) if (kind > 0.5 and kind < 1.5) else 1.0 - lg

## Vector3(distance à la côte, cap de la normale vers la terre, présence) ; cf. Terrain.coast_at.
func _coast(x: float, z: float) -> Vector3:
	return terrain.coast_at(x, z) if terrain else Vector3(-1000.0, PI * 0.5, 0.0)

## Vecteur d'onde unitaire (≈) de la vague i au point p : constant pour la houle et le clapot,
## orienté vers la côte pour les vagues de bord.
func _kdir(a: Vector4, kind: float, co: Vector3) -> Vector2:
	if kind < 1.5:
		return Vector2(a.x, a.y)
	return Vector2(cos(co.y), sin(co.y)) * a.y + Vector2(a.x, 0.0)

## Houle longue du large (> 150 m) : s'éteint sur les fonds de moins de ~25 m (identique au shader).
func _deep_k(a: Vector4, b: Vector4, dep: float) -> float:
	if b.z > 0.5 or giga > 0.0 or rage > 0.0 or a.z < 150.0:
		return 1.0
	return smoothstep(8.0, 30.0, dep)

## Hachage en entiers (identique au shader) : 0..1. Jamais de hachage à virgule ici : le processeur calcule en
## double et la carte en simple précision, le résultat basculait de 0,999 à 0,0005 dans 1 case sur 150.
func _h2(i: float, j: float) -> float:
	var a := posmod(int(i), 289)
	a = (34 * a + 1) * a % 289 + posmod(int(j), 289)
	return float((34 * a + 1) * a % 289) / 288.0

## Bruit de valeur lissé (identique au shader). Perfs : les 4 hachages de _h2 sont écrits en ligne.
func _vn(x: float, y: float) -> float:
	var i := floorf(x)
	var j := floorf(y)
	var fx := x - i
	var fy := y - j
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a0 := posmod(int(i), 289)
	var a1 := posmod(int(i) + 1, 289)
	var b0 := posmod(int(j), 289)
	var b1 := posmod(int(j) + 1, 289)
	a0 = (34 * a0 + 1) * a0 % 289
	a1 = (34 * a1 + 1) * a1 % 289
	var c := a0 + b0
	var h00 := float((34 * c + 1) * c % 289)
	c = a1 + b0
	var h10 := float((34 * c + 1) * c % 289)
	c = a0 + b1
	var h01 := float((34 * c + 1) * c % 289)
	c = a1 + b1
	var h11 := float((34 * c + 1) * c % 289)
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fy) / 288.0

## Vagues de bord : chaque crête a sa vie. Vector2(enveloppe d'amplitude, avance en m).
## L'enveloppe voyage avec la vague : une crête est plus ou moins épaisse le long de sa
## longueur et s'éteint par endroits (elle a une fin) ; l'avance décale des tronçons entiers
## de crête, qui arrivent plus tôt ou plus tard.
func _shore_env(a: Vector4, b: Vector4, p: Vector2, co: Vector3, t: float) -> Vector2:
	var sd := b.y * 13.0
	var travel := a.y * co.x + a.x * p.x - b.w * t
	var env := smoothstep(0.26, 0.72, _vn(p.x / 42.0 + sd, travel / 55.0)) * 1.35
	var off := (_vn(p.x / 110.0 + sd, 7.3 + t * 0.015) - 0.5) * 18.0
	return Vector2(env, off)

## Phase spatiale (m) : position le long du sens de propagation.
func _ph(a: Vector4, kind: float, p: Vector2, co: Vector3) -> float:
	if kind < 1.5:
		return a.x * p.x + a.y * p.y
	return a.y * co.x + a.x * p.x

## Le creux ne descend jamais jusqu'au fond : réduction commune de toutes les vagues (identique au shader).
func _bottom_k(amp_sum: float, dep: float) -> float:
	return minf(1.0, maxf(dep - 0.15, 0.0) * 0.85 / maxf(amp_sum, 0.0001))

func _disp(p: Vector2, t: float) -> Vector2:
	var r := _sum(p, t, true)
	return Vector2(r.x, r.y)

## Vector4(hauteur, dh/dx, dh/dz, crête 0..1)
## Perfs (12 déc.) : les modulations de chaque composante (groupes, zones, risées, enveloppe
## des vagues de bord, fond, lagon) sont calculées une seule fois, au point demandé, puis
## reprises pour la somme au point déplacé (décalage de Gerstner < 1 m, bruits de 14 m et
## plus : écart de l'ordre du mm). Avant, deux passes complètes : ~150 us par appel.
func sample(x: float, z: float, t: float) -> Vector4:
	if rage > 0.0:
		return _finish(x, z, _sample_rage(x, z, t), t)
	var p := Vector2(x, z)
	var dep := _depth(p.x, p.y)
	var co := _coast(p.x, p.y)
	var zn := zone(p, t)
	var gust_amt := Settings.gust_pct / 100.0 if Settings else 0.25
	var gz_zone := 0.65 + 0.7 * zn.x
	var gz_side := 0.7 * (zn.y * 2.0 - 1.0)
	var gz_gust := 1.0 + 0.6 * gust_amt * (2.0 * zn.z - 1.0)
	var km0 := (smoothstep(5.0, 27.0, dep) * 0.97 + 0.03) if giga > 0.0 else clampf(dep / 10.0, 0.18, 1.0)
	var km1 := clampf(dep / 6.0, 0.25, 1.0)
	var km2 := 0.0
	if shore_on:
		km2 = shore_depth_k(dep) * co.z
	var lg := _lagoon(p.x, p.y)
	if lg > 0.0:
		km0 *= 1.0 - lg
		km1 *= lerpf(1.0, 0.38, lg)
		km2 *= 1.0 - lg
	# zone de houle régulière : la houle du large et le clapot s'effacent en partie (sz_damp du shader)
	var zm := _sz_mask(p, dep, lg)
	if zm > 0.0:
		km0 *= 1.0 - 0.85 * zm
		km1 *= 1.0 - 0.45 * zm
	var pk := port_k(p.x, p.y) if _br_ramp else 0.0
	if pk > 0.0:
		km0 *= 1.0 - PORT_SWELL * pk
		km1 *= 1.0 - PORT_CHOP * pk
		km2 *= 1.0 - PORT_SWELL * pk
	var vk: float = vague.calm(p.x, p.y, t) if vague != null else 1.0
	var deep := 1.0 if giga > 0.0 else smoothstep(8.0, 30.0, dep)
	var sdx := cos(co.y)
	var sdz := sin(co.y)
	var n := 0
	var amp_sum := 0.0
	# 1re passe : amplitude locale de chaque composante + déplacement horizontal
	var dx := 0.0
	var dz := 0.0
	for i in MAX_WAVES:
		var a := a_list[i]
		if a.w <= 0.0:
			continue
		var b := b_list[i]
		var A := a.w
		var kdx := a.x
		var kdz := a.y
		var ph := 0.0
		var se_off := 0.0
		if b.z > 1.5:
			if km2 <= 0.0:
				continue
			var se := _shore_env(a, b, p, co, t)
			A = shore_sat(A * km2 * se.x, dep)
			se_off = se.y
			kdx = sdx * a.y + a.x
			kdz = sdz * a.y
		else:
			var along := a.x * p.x + a.y * p.y
			var perp := a.x * p.y - a.y * p.x
			var cgt := b.w * 0.5 * t
			var sd := b.y * 7.0
			if b.z < 0.5:
				A *= km0 * (0.35 + 1.25 * smoothstep(0.2, 0.85, _vn((along - cgt) / (a.z * 7.0) + sd, perp / (a.z * 5.0) + sd * 0.37)))
				if a.z >= 150.0:
					A *= deep
			else:
				var g := 0.3 + 1.35 * smoothstep(0.15, 0.85, _vn((along - cgt) / (a.z * 5.0) + sd, perp / (a.z * 3.0) + sd * 0.61))
				var side := clampf((sea_dir.x * a.y - sea_dir.y * a.x) / 0.6, -1.0, 1.0)
				A = sat_amp(A * km1 * g * gz_zone * (1.0 + gz_side * side) * gz_gust, TAU / a.z)
		A *= vk
		amp_sum += A
		_cA[n] = A
		_cI[n] = i
		_cS[n] = se_off
		_cKx[n] = kdx
		_cKz[n] = kdz
		n += 1
		var k := TAU / a.z
		if b.z > 1.5:
			ph = a.y * co.x + a.x * p.x
		else:
			ph = a.x * p.x + a.y * p.y
		var cc := cos(k * (ph + se_off) - b.w * k * t + b.y) * b.x * A
		dx += kdx * cc
		dz += kdz * cc
	var zA0 := 0.0
	var zA1 := 0.0
	if zm > 0.0:
		zA0 = sz_t0.w * zm
		zA1 = sz_t1.w * zm
		amp_sum += zA0 + zA1
		var zk0 := TAU / sz_t0.z
		var zk1 := TAU / sz_t1.z
		var zc0 := cos(zk0 * (_szd0.dot(p) - _szc0 * t) + sz_p.y) * sz_p.x * zA0
		var zc1 := cos(zk1 * (_szd1.dot(p) - _szc1 * t) + sz_p.w) * sz_p.z * zA1
		dx += _szd0.x * zc0 + _szd1.x * zc1
		dz += _szd0.y * zc0 + _szd1.y * zc1
	var bk := _bottom_k(amp_sum, dep)
	# 2e passe : somme au point déplacé, avec les amplitudes de la 1re
	var px := p.x - dx * bk
	var pz := p.y - dz * bk
	# houle géante, très cambrée : une seule correction laissait la planche à 40 cm et
	# plus de l'eau dessinée
	if giga > 0.0:
		var q2 := _refine(p.x, p.y, px, pz, t, n, bk, co.x, km2 > 0.0)
		px = q2.x
		pz = q2.y
	var cox := co.x
	if km2 > 0.0:
		cox = _coast(px, pz).x
	var h := 0.0
	var gx := 0.0
	var gzz := 0.0
	var crest := 0.0
	for c in n:
		var i := _cI[c]
		var a := a_list[i]
		var b := b_list[i]
		var A := _cA[c]
		var ph := 0.0
		if b.z > 1.5:
			ph = a.y * cox + a.x * px
		else:
			ph = a.x * px + a.y * pz
		var k := TAU / a.z
		var th := k * (ph + _cS[c]) - b.w * k * t + b.y
		var s := sin(th)
		var cs := cos(th)
		h += A * s
		gx += A * k * _cKx[c] * cs
		gzz += A * k * _cKz[c] * cs
		crest += b.x * A * k * s
	if zm > 0.0:
		var zq := Vector2(px, pz)
		var zk0b := TAU / sz_t0.z
		var zk1b := TAU / sz_t1.z
		var zth0 := zk0b * (_szd0.dot(zq) - _szc0 * t) + sz_p.y
		var zth1 := zk1b * (_szd1.dot(zq) - _szc1 * t) + sz_p.w
		h += zA0 * sin(zth0) + zA1 * sin(zth1)
		var zg0 := zA0 * zk0b * cos(zth0)
		var zg1 := zA1 * zk1b * cos(zth1)
		gx += _szd0.x * zg0 + _szd1.x * zg1
		gzz += _szd0.y * zg0 + _szd1.y * zg1
		crest += sz_p.x * zA0 * zk0b * sin(zth0) + sz_p.z * zA1 * zk1b * sin(zth1)
	return _finish(x, z, Vector4(h, gx, gzz, crest) * bk, t)

## Ce qui s'ajoute aux vagues : sillages des bateaux, tremplins.
func _finish(x: float, z: float, zres: Vector4, t: float) -> Vector4:
	if BoatWake._live != 0:   # vagues des ferries et des zodiacs (rampes)
		var bb := BoatWake.bump(x, z)
		zres.x += bb.x
		zres.y += bb.y
		zres.z += bb.z
	if _br_ramp:   # tremplin de l'épave (Bretagne)
		zres = Terrain.PG_BRETAGNE.ramp(x, z, zres)
	if vague != null:
		zres = vague.add(x, z, t, zres)
	if TideDeck.deck != null:   # rampes du parcours TIDE BULL
		return TideDeck.lift(x, z, zres)
	return zres

## Séries de la tempête (identique au shader) : plus serrées que la houle normale et sans vraie accalmie.
func rage_grp(along: float, perp: float, L: float, sd: float) -> float:
	return 0.6 + 0.9 * smoothstep(0.2, 0.8, _vn(along / (L * 4.5) + sd, perp / (L * 2.6) + sd * 0.37))

## sample() pendant la tempête. Les lames déplacent l'eau de 10 m et plus à l'horizontale : une seule
## correction de Gerstner laissait la planche à plus d'un mètre de l'eau dessinée. On cherche donc le point
## du maillage qui arrive en (x, z) avec les lames (RAGE_IT tours, trois fois), puis on y ajoute clapot et
## vagues de bord. La pente tient compte du pincement des crêtes (jacobien), comme dans le shader.
const RAGE_IT := 3
func _rage_solve(x: float, z: float, qx: float, qz: float, t: float, big: int, bk: float) -> Vector2:
	for it in RAGE_IT:
		var dx := 0.0
		var dz := 0.0
		for c in big:
			var a := a_list[_cI[c]]
			var b := b_list[_cI[c]]
			var cc := cos(TAU / a.z * (a.x * qx + a.y * qz - b.w * t) + b.y) * b.x * _cA[c] * bk
			dx += a.x * cc
			dz += a.y * cc
		qx = x - dx
		qz = z - dz
	return Vector2(qx, qz)

## Point du maillage qui arrive en (x, z), toutes vagues comprises, amplitudes déjà calculées (_cA).
const REFINE_IT := 4
func _refine(x: float, z: float, qx: float, qz: float, t: float, n: int, bk: float, cox: float, shore: bool) -> Vector2:
	for it in REFINE_IT:
		var dx := 0.0
		var dz := 0.0
		if shore:
			cox = _coast(qx, qz).x
		for c in n:
			var a := a_list[_cI[c]]
			var b := b_list[_cI[c]]
			var kx := a.x
			var kz := a.y
			var ph := a.x * qx + a.y * qz
			if b.z > 1.5:
				ph = a.y * cox + a.x * qx + _cS[c]
				kx = _cKx[c]
				kz = _cKz[c]
			var cc := cos(TAU / a.z * (ph - b.w * t) + b.y) * b.x * _cA[c] * bk
			dx += kx * cc
			dz += kz * cc
		qx = x - dx
		qz = z - dz
	return Vector2(qx, qz)

func _sample_rage(x: float, z: float, t: float) -> Vector4:
	var p := Vector2(x, z)
	var dep := _depth(x, z)
	var co := _coast(x, z)
	var pk := port_k(x, z) if _br_ramp else 0.0
	var lg := _lagoon(x, z)
	var km0 := clampf(dep / 10.0, 0.18, 1.0) * (1.0 - lg) * (1.0 - PORT_SWELL * pk)
	var km1 := clampf(dep / 6.0, 0.25, 1.0) * lerpf(1.0, 0.38, lg) * (1.0 - PORT_CHOP * pk)
	var km2 := shore_depth_k(dep) * co.z * (1.0 - lg) * (1.0 - PORT_SWELL * pk) if shore_on else 0.0
	var amp_sum := 0.0
	var n := 0
	# lames : point du maillage qui vient ici ; leur amplitude (les séries) se lit à ce point, comme dans le shader
	for i in MAX_WAVES:
		if a_list[i].w > 0.0 and b_list[i].z < 0.5:
			_cI[n] = i
			n += 1
	var big := n
	var qx := x
	var qz := z
	var bk0 := 1.0
	for pass_i in 2:
		amp_sum = 0.0
		for c in big:
			var a := a_list[_cI[c]]
			var b := b_list[_cI[c]]
			_cA[c] = shore_sat(a.w * km0 * rage_grp(a.x * qx + a.y * qz - b.w * 0.5 * t, a.x * qz - a.y * qx, a.z, b.y * 7.0), dep)
			amp_sum += _cA[c]
		bk0 = _bottom_k(amp_sum, dep)
		var qq := _rage_solve(x, z, qx, qz, t, big, bk0)
		qx = qq.x
		qz = qq.y
	# clapot et vagues de bord, autour de ce point
	var zn := zone(Vector2(qx, qz), t)
	var gust_amt := Settings.gust_pct / 100.0 if Settings else 0.25
	var gz := (0.65 + 0.7 * zn.x) * (1.0 + 0.6 * gust_amt * (2.0 * zn.z - 1.0))
	var gz_side := 0.7 * (zn.y * 2.0 - 1.0)
	var q := Vector2(qx, qz)
	if km2 > 0.0:
		co = _coast(qx, qz)
	var sx := 0.0
	var sz := 0.0
	for i in MAX_WAVES:
		var a := a_list[i]
		var b := b_list[i]
		if a.w <= 0.0 or b.z < 0.5:
			continue
		var A := a.w
		var k := TAU / a.z
		var kd := Vector2(a.x, a.y)
		var ph := 0.0
		if b.z > 1.5:
			if km2 <= 0.0:
				continue
			var se := _shore_env(a, b, q, co, t)
			A = shore_sat(A * km2 * se.x, dep)
			ph = a.y * co.x + a.x * qx + se.y
			kd = Vector2(cos(co.y), sin(co.y)) * a.y + Vector2(a.x, 0.0)
			_cS[n] = se.y
		else:
			var along := a.x * qx + a.y * qz
			var perp := a.x * qz - a.y * qx
			var sd := b.y * 7.0
			var g := 0.3 + 1.35 * smoothstep(0.15, 0.85, _vn((along - b.w * 0.5 * t) / (a.z * 5.0) + sd, perp / (a.z * 3.0) + sd * 0.61))
			var side := clampf((sea_dir.x * a.y - sea_dir.y * a.x) / 0.6, -1.0, 1.0)
			A = sat_amp(A * km1 * g * gz * (1.0 + gz_side * side), k)
			ph = along
			_cS[n] = 0.0
		amp_sum += A
		_cA[n] = A
		_cI[n] = i
		_cKx[n] = kd.x
		_cKz[n] = kd.y
		n += 1
		var cc := cos(k * (ph - b.w * t) + b.y) * b.x * A
		sx += kd.x * cc
		sz += kd.y * cc
	var bk := _bottom_k(amp_sum, dep)
	# le clapot décale encore ce point : on recale les lames dessus
	var q2 := _rage_solve(x - sx * bk, z - sz * bk, qx - sx * bk, qz - sz * bk, t, big, bk)
	qx = q2.x
	qz = q2.y
	if km2 > 0.0:
		co = _coast(qx, qz)
	var h := 0.0
	var gx := 0.0
	var gz2 := 0.0
	var crest := 0.0
	var jxx := 1.0
	var jzz := 1.0
	var jxz := 0.0
	for c in n:
		var a := a_list[_cI[c]]
		var b := b_list[_cI[c]]
		var A := _cA[c] * bk
		var k := TAU / a.z
		var ph := a.x * qx + a.y * qz
		var kx := a.x
		var kz := a.y
		if c >= big:
			kx = _cKx[c]
			kz = _cKz[c]
			if b.z > 1.5:
				ph = a.y * co.x + a.x * qx + _cS[c]
		var th := k * (ph - b.w * t) + b.y
		var s := sin(th)
		var cs := A * k * cos(th)
		h += A * s
		gx += kx * cs
		gz2 += kz * cs
		var pinch := b.x * A * k * s
		crest += pinch
		if c < big:
			jxx -= pinch * kx * kx
			jzz -= pinch * kz * kz
			jxz -= pinch * kx * kz
	var det := maxf(jxx * jzz - jxz * jxz, RAGE_JMIN)
	return Vector4(h, (gx * jzz - gz2 * jxz) / det, (gz2 * jxx - gx * jxz) / det, crest)

## Pincement le plus fort pris en compte dans la pente (crête au bord de casser), identique au shader.
const RAGE_JMIN := 0.38

## Version d'origine en deux passes complètes (gardée pour comparer : tools/wbench).
func sample_ref(x: float, z: float, t: float) -> Vector4:
	var p := Vector2(x, z)
	p -= _disp(p, t)
	return _sum(p, t, false)

## Perfs : somme des vagues au point p, tout en ligne (mêmes calculs que kind_mask, grp, _deep_k,
## _ph, _kdir et le shader ; les appels de fonction par vague coûtaient plus que les calculs).
## disp_only : Vector4(dx, dz, 0, 0) (déplacement horizontal) ; sinon Vector4(h, dh/dx, dh/dz, crête).
func _sum(p: Vector2, t: float, disp_only: bool) -> Vector4:
	var dep := _depth(p.x, p.y)
	var co := _coast(p.x, p.y)
	var zn := zone(p, t)
	var gust_amt := Settings.gust_pct / 100.0 if Settings else 0.25
	var gz_zone := 0.65 + 0.7 * zn.x
	var gz_side := 0.7 * (zn.y * 2.0 - 1.0)
	var gz_gust := 1.0 + 0.6 * gust_amt * (2.0 * zn.z - 1.0)
	var km0 := (smoothstep(5.0, 27.0, dep) * 0.97 + 0.03) if giga > 0.0 else clampf(dep / 10.0, 0.18, 1.0)
	var km1 := clampf(dep / 6.0, 0.25, 1.0)
	var km2 := 0.0
	if shore_on:
		km2 = shore_depth_k(dep) * co.z
	# Dakala : dans le lagon, ni houle ni vagues de bord, petit clapot (identique au shader)
	var lg := _lagoon(p.x, p.y)
	if lg > 0.0:
		km0 *= 1.0 - lg
		km1 *= lerpf(1.0, 0.38, lg)
		km2 *= 1.0 - lg
	var zm := _sz_mask(p, dep, lg)
	if zm > 0.0:
		km0 *= 1.0 - 0.85 * zm
		km1 *= 1.0 - 0.45 * zm
	var pk := port_k(p.x, p.y) if _br_ramp else 0.0
	if pk > 0.0:
		km0 *= 1.0 - PORT_SWELL * pk
		km1 *= 1.0 - PORT_CHOP * pk
		km2 *= 1.0 - PORT_SWELL * pk
	var deep := 1.0 if giga > 0.0 else smoothstep(8.0, 30.0, dep)
	var shore_dir := Vector2(cos(co.y), sin(co.y))
	var h := 0.0
	var gx := 0.0
	var gzz := 0.0
	var crest := 0.0
	var amp_sum := 0.0
	for i in MAX_WAVES:
		var a := a_list[i]
		if a.w <= 0.0:
			continue
		var b := b_list[i]
		var A := a.w
		var kdx := a.x
		var kdz := a.y
		var ph := 0.0
		var se_off := 0.0
		if b.z > 1.5:
			# vagues de bord : nulles hors de leur zone, on saute
			if km2 <= 0.0:
				continue
			var se := _shore_env(a, b, p, co, t)
			A = shore_sat(A * km2 * se.x, dep)
			se_off = se.y
			ph = a.y * co.x + a.x * p.x
			kdx = shore_dir.x * a.y + a.x
			kdz = shore_dir.y * a.y
		else:
			var along := a.x * p.x + a.y * p.y
			var perp := a.x * p.y - a.y * p.x
			var cgt := b.w * 0.5 * t
			var sd := b.y * 7.0
			ph = along
			if b.z < 0.5:
				A *= km0 * (0.35 + 1.25 * smoothstep(0.2, 0.85, _vn((along - cgt) / (a.z * 7.0) + sd, perp / (a.z * 5.0) + sd * 0.37)))
				if a.z >= 150.0:
					A *= deep
			else:
				var g := 0.3 + 1.35 * smoothstep(0.15, 0.85, _vn((along - cgt) / (a.z * 5.0) + sd, perp / (a.z * 3.0) + sd * 0.61))
				var side := clampf((sea_dir.x * a.y - sea_dir.y * a.x) / 0.6, -1.0, 1.0)
				A = sat_amp(A * km1 * g * gz_zone * (1.0 + gz_side * side) * gz_gust, TAU / a.z)
		amp_sum += A
		var k := TAU / a.z
		var th := k * (ph + se_off) - b.w * k * t + b.y
		var c := cos(th)
		if disp_only:
			var cc := c * b.x * A
			gx += kdx * cc
			gzz += kdz * cc
		else:
			var s := sin(th)
			h += A * s
			gx += A * k * kdx * c
			gzz += A * k * kdz * c
			crest += b.x * A * k * s
	if zm > 0.0:
		var zA0 := sz_t0.w * zm
		var zA1 := sz_t1.w * zm
		amp_sum += zA0 + zA1
		var zth0 := TAU / sz_t0.z * (_szd0.dot(p) - _szc0 * t) + sz_p.y
		var zth1 := TAU / sz_t1.z * (_szd1.dot(p) - _szc1 * t) + sz_p.w
		if disp_only:
			var zc0 := cos(zth0) * sz_p.x * zA0
			var zc1 := cos(zth1) * sz_p.z * zA1
			gx += _szd0.x * zc0 + _szd1.x * zc1
			gzz += _szd0.y * zc0 + _szd1.y * zc1
		else:
			var zk0 := TAU / sz_t0.z
			var zk1 := TAU / sz_t1.z
			h += zA0 * sin(zth0) + zA1 * sin(zth1)
			var zg0 := zA0 * zk0 * cos(zth0)
			var zg1 := zA1 * zk1 * cos(zth1)
			gx += _szd0.x * zg0 + _szd1.x * zg1
			gzz += _szd0.y * zg0 + _szd1.y * zg1
			crest += sz_p.x * zA0 * zk0 * sin(zth0) + sz_p.z * zA1 * zk1 * sin(zth1)
	return Vector4(gx, gzz, 0.0, 0.0) * _bottom_k(amp_sum, dep) if disp_only else Vector4(h, gx, gzz, crest) * _bottom_k(amp_sum, dep)

func height(x: float, z: float, t: float) -> float:
	return sample(x, z, t).x

## Phase de la plus grande vague d'une famille au point (x, z) : Vector4(sin, cos, amplitude locale, groupe).
## Sert aux gerbes des déferlantes (récifs, houle géante, bord) ; même calcul que le shader.
func phase_of(kind: int, x: float, z: float, t: float) -> Vector4:
	var best := -1
	var ba := 0.0
	for i in MAX_WAVES:
		var b := b_list[i]
		if int(b.z + 0.5) == kind and a_list[i].w > ba:
			ba = a_list[i].w
			best = i
	if best < 0:
		return Vector4.ZERO
	var a := a_list[best]
	var b2 := b_list[best]
	var p := Vector2(x, z)
	var co := _coast(x, z)
	var k := TAU / a.z
	var se := _shore_env(a, b2, p, co, t) if b2.z > 1.5 else Vector2(1.0, 0.0)
	var th := k * (_ph(a, b2.z, p, co) + se.y) - b2.w * k * t + b2.y
	var g := grp(p, a, b2, t, zone(p, t)) * se.x
	var dp := _depth(x, z)
	var amp := a.w * kind_mask(b2.z, dp, co.z) * _lag_k(b2.z, _lagoon(x, z)) * _port_damp(b2.z, x, z) * g * _deep_k(a, b2, dp)
	if kind == 1:
		amp = sat_amp(amp, k)
	elif kind == 2 or rage > 0.0:
		amp = shore_sat(amp, dp)
	return Vector4(sin(th), cos(th), amp, g)

## Vagues de bord au point : rapport de déferlement de la plus grande (0 = rien, > ~0,9 = elle
## casse ici, > ~2 = rouleau d'écume près du bord). Sert aux gerbes (breaker_spray).
func shore_break(x: float, z: float, t: float) -> float:
	var best := -1
	var ba := 0.0
	for i in MAX_WAVES:
		if int(b_list[i].z + 0.5) == 2 and a_list[i].w > ba:
			ba = a_list[i].w
			best = i
	if best < 0 or not shore_on:
		return 0.0
	var a := a_list[best]
	var co := _coast(x, z)
	var dp := _depth(x, z)
	var se := _shore_env(a, b_list[best], Vector2(x, z), co, t)
	return shore_ratio(a.w * kind_mask(2.0, dp, co.z) * _lag_k(2.0, _lagoon(x, z)) * _port_damp(2.0, x, z) * se.x, dp)

## Sens de déplacement de la plus grande vague d'une famille. Pour les vagues de bord,
## donner le point (x, z) : elles arrivent face à la côte, leur sens dépend de l'endroit.
func dir_of(kind: int, x: float = 0.0, z: float = 0.0) -> Vector2:
	var ba := 0.0
	var d := Vector2(0, 1)
	var best := -1
	for i in MAX_WAVES:
		if int(b_list[i].z + 0.5) == kind and a_list[i].w > ba:
			ba = a_list[i].w
			best = i
			d = Vector2(a_list[i].x, a_list[i].y)
	if kind == 2 and best >= 0:
		d = _kdir(a_list[best], 2.0, _coast(x, z)).normalized()
	return d

func depth(x: float, z: float) -> float:
	return _depth(x, z)