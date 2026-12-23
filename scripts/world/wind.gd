class_name Wind
extends RefCounted
## Champ de vent : vent moyen des réglages, risées et molles qui avancent avec le vent
## (la même texture sert au shader de la mer pour dessiner les risées), légère bascule de
## direction dans les risées, et dévente sous les reliefs au vent (falaise, caps).

const TILE := 900.0          # taille en mètres d'un motif de risées
const RES := 128

var img: Image
var tex: ImageTexture
var terrain: Terrain
var t := 0.0

func _init() -> void:
	var n := FastNoiseLite.new()
	n.seed = 4242
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 3
	n.fractal_gain = 0.45
	var raw := n.get_seamless_image(RES, RES, false, false, 0.15, true)
	img = Image.create(RES, RES, false, Image.FORMAT_RF)
	for y in RES:
		for x in RES:
			var v := raw.get_pixel(x, y).r
			# contraste : plaques franches de risée, zones de molle
			v = smoothstep(0.28, 0.78, v)
			img.set_pixel(x, y, Color(v, 0, 0))
	tex = ImageTexture.create_from_image(img)

## Décalage du motif : les risées avancent à la vitesse du vent.
func offset() -> Vector2:
	return Settings.wind_to_dir() * Settings.wind_ms() * 0.85 * t

func gust01(x: float, z: float) -> float:
	var p := (Vector2(x, z) - offset()) / TILE
	var u := fposmod(p.x, 1.0) * RES
	var v := fposmod(p.y, 1.0) * RES
	var i := int(u) % RES
	var j := int(v) % RES
	var i1 := (i + 1) % RES
	var j1 := (j + 1) % RES
	var fu := u - floorf(u)
	var fv := v - floorf(v)
	var a := img.get_pixel(i, j).r
	var b := img.get_pixel(i1, j).r
	var c := img.get_pixel(i, j1).r
	var d := img.get_pixel(i1, j1).r
	return lerpf(lerpf(a, b, fu), lerpf(c, d, fu), fv)

## Facteur de vent local par rapport au vent moyen (molle < 1 < risée).
func gust_factor(x: float, z: float) -> float:
	return _gust_k(gust01(x, z)) * (1.0 + PATCH_WIND * patch01(x, z))

## Risée et molle adoucies (remi 13 déc. : soit très surtoilé, soit on n'avance pas) :
## une risée ajoute au plus ~55 % de gust_pct (25 % -> ~+14 %), une molle retire au plus ~7 %.
## Une voile bien choisie reste jouable sur toute la session.
const GUST_SCALE := 0.55
static func _gust_k(g: float) -> float:
	var d := g * 2.0 - 1.0
	if d < 0.0:
		d *= 0.5
	# 23 déc. : par gros temps les rafales surprennent plus (+35 % d'écart à 35 nds)
	return 1.0 + Settings.gust_pct / 100.0 * GUST_SCALE * (1.0 + 0.35 * Settings.storm_k()) * d

func shelter(x: float, z: float, dir: Vector2) -> float:
	if terrain == null:
		return 1.0
	var s := 0.0
	for dist: float in [35.0, 80.0, 160.0, 280.0]:
		var p := Vector2(x, z) - dir * dist
		var h := terrain.height_fast(p.x, p.y)
		if h > 1.0:
			# remi 13 déc. : écart large / bord trop fort -> dévent léger (au plus 8 %)
			s = maxf(s, clampf(h / dist * 1.0, 0.0, 0.08))
	return 1.0 - s

## Effet venturi (remi 13 déc., zones sur la carte) : sur l'eau, terre des deux côtés en
## travers du vent (passe, goulet entre île et côte) -> le vent accélère un peu, au plus +6 %.
const VENTURI_MAX := 0.06
func venturi(x: float, z: float, dir: Vector2) -> float:
	if terrain == null or terrain.height_fast(x, z) > 0.0:
		return 1.0
	var n := dir.orthogonal()
	var dl := -1.0
	var dr := -1.0
	for dist: float in [60.0, 140.0, 260.0]:
		if dl < 0.0:
			var pl := Vector2(x, z) + n * dist
			if terrain.height_fast(pl.x, pl.y) > 1.0:
				dl = dist
		if dr < 0.0:
			var pr := Vector2(x, z) - n * dist
			if terrain.height_fast(pr.x, pr.y) > 1.0:
				dr = dist
	if dl < 0.0 or dr < 0.0:
		return 1.0
	return 1.0 + VENTURI_MAX * (1.0 - smoothstep(120.0, 520.0, dl + dr))

## Vitesse du vent (m/s) au point, direction vers laquelle il souffle.
func at(x: float, z: float) -> Vector2:
	var g := gust01(x, z)
	var dir := Settings.wind_to_dir().rotated((g - 0.5) * 0.22)
	var speed := Settings.wind_ms() * _gust_k(g) * (1.0 + PATCH_WIND * patch01(x, z))
	return dir * speed * shelter(x, z, dir) * venturi(x, z, dir)

# --- Rafales visibles (remi 14 déc.) ----------------------------------------------------------
## Plaques de rafale franches : zones sombres (eau hachée de petites rides) de 60 à 230 m qui
## descendent le vent à 85 % de sa vitesse. Dedans, le vent forcit (PATCH_WIND) et la planche
## reçoit une poussée (windsurfer.gd, PATCH_PUSH) : il faut lire le plan d'eau et aller les
## chercher. Les mêmes plaques sont dessinées par ocean.gdshader (uniforms gp_a / gp_b) :
## ce qu'on voit sombre sur l'eau, c'est là où il y a du vent.
## Elles naissent au vent du point suivi (caméra) et le traversent.
const PATCH_N := 8
const PATCH_WIND := 0.16       # vent +16 % au cœur d'une rafale
const PATCH_CORE := 0.45       # r (rayon normalisé) en dessous duquel on est au cœur
var gp_a := PackedVector4Array()   # (centre x, centre z, demi-longueur, demi-largeur)
var gp_b := PackedVector4Array()   # (intensité 0-1 avec fondu, axe x, axe z, 0)
var _gp_age := PackedFloat32Array()
var _gp_life := PackedFloat32Array()
var _gp_str := PackedFloat32Array()
var _gp_rot := PackedFloat32Array()
var _gp_seed := PackedFloat32Array()
var _gp_t := -1.0
var _gp_focus := Vector2.ZERO
var _gp_rng := RandomNumberGenerator.new()

## Avance les rafales jusqu'au temps t (appelé chaque image par Ocean.tick avec la caméra).
func tick_patches(now: float, focus: Vector2) -> void:
	if gp_a.size() != PATCH_N:
		gp_a.resize(PATCH_N)
		gp_b.resize(PATCH_N)
		_gp_age.resize(PATCH_N)
		_gp_life.resize(PATCH_N)
		_gp_str.resize(PATCH_N)
		_gp_rot.resize(PATCH_N)
		_gp_seed.resize(PATCH_N)
		_gp_rng.seed = 9137
		_gp_t = -1.0
	var dt := now - _gp_t
	# premier appel, temps remis à zéro (nouvelle session) ou téléportation : on resème autour
	if _gp_t < 0.0 or dt < 0.0 or dt > 5.0 or focus.distance_to(_gp_focus) > 700.0:
		_gp_t = now
		_gp_focus = focus
		for i in PATCH_N:
			_gp_spawn(i, focus, true)
		_gp_write()
		return
	_gp_t = now
	_gp_focus = focus
	if dt <= 0.0:
		return
	var wdir := Settings.wind_to_dir()
	var drift := wdir * Settings.wind_ms() * 0.85 * dt
	var side := wdir.orthogonal()
	for i in PATCH_N:
		var a := gp_a[i]
		a.x += drift.x
		a.y += drift.y
		gp_a[i] = a
		_gp_age[i] += dt
		var d := Vector2(a.x, a.y) - focus
		var along := d.dot(wdir)
		if _gp_age[i] > _gp_life[i] or along > 420.0 or along < -1100.0 or absf(d.dot(side)) > 700.0:
			_gp_spawn(i, focus, false)
	_gp_write()

func _gp_spawn(i: int, focus: Vector2, scatter: bool) -> void:
	var r := _gp_rng
	var wdir := Settings.wind_to_dir()
	var side := wdir.orthogonal()
	# au vent du point suivi, pour qu'elles arrivent sur lui ; au début, réparties tout autour
	var along := r.randf_range(-480.0, 260.0) if scatter else r.randf_range(-620.0, -260.0)
	var lat := r.randf_range(-420.0, 420.0)
	var c := focus + wdir * along + side * lat
	# remi 14 déc. soir : plus grandes, irrégulières et variées (pas des pâtés ronds)
	var hl := r.randf_range(90.0, 210.0)
	gp_a[i] = Vector4(c.x, c.y, hl, hl * r.randf_range(0.38, 0.85))
	_gp_life[i] = r.randf_range(55.0, 110.0)
	_gp_age[i] = r.randf_range(0.0, _gp_life[i] * 0.6) if scatter else 0.0
	_gp_str[i] = r.randf_range(0.75, 1.0)
	_gp_rot[i] = r.randf_range(-0.35, 0.35)
	_gp_seed[i] = r.randf()

func _gp_write() -> void:
	var wdir := Settings.wind_to_dir()
	for i in PATCH_N:
		var life := _gp_life[i]
		var age := _gp_age[i]
		var fade := smoothstep(0.0, 8.0, age) * smoothstep(0.0, 10.0, life - age)
		var ax := wdir.rotated(_gp_rot[i])
		gp_b[i] = Vector4(_gp_str[i] * fade, ax.x, ax.y, _gp_seed[i])

## Présence d'une rafale au point : 0 dehors, 1 au cœur d'une rafale franche.
## Même forme que patch_at() dans ocean.gdshader (sans la dentelle du bord).
func patch01(x: float, z: float) -> float:
	var m := 0.0
	for i in gp_a.size():
		var b := gp_b[i]
		if b.x < 0.01:
			continue
		var a := gp_a[i]
		var dx := x - a.x
		var dz := z - a.y
		var al := dx * b.y + dz * b.z
		var pe := -dx * b.z + dz * b.y
		# bord d'attaque (sous le vent) plus net que la traîne
		var hl := a.z * (0.85 if al > 0.0 else 1.0)
		var u := al / hl
		var v := pe / a.w
		var rr := sqrt(u * u + v * v)
		if rr > 2.0:
			continue
		rr /= patch_lobes(b.w, atan2(v, u))
		if rr < 1.0:
			m = maxf(m, smoothstep(1.0, PATCH_CORE, rr) * b.x)
	return m

## Contour patatoïde : rayon relatif selon l'angle (5 harmoniques tirées de la graine 0-1).
## Identique à patch_lobes() de ocean.gdshader.
static func patch_lobes(s: float, th: float) -> float:
	var tau := TAU
	var f := 1.0
	f += (0.12 + 0.12 * fposmod(s * 2.3, 1.0)) * cos(th + tau * fposmod(s * 3.71, 1.0))
	f += (0.10 + 0.14 * fposmod(s * 4.1, 1.0)) * cos(2.0 * th + tau * fposmod(s * 5.13, 1.0))
	f += (0.07 + 0.10 * fposmod(s * 6.7, 1.0)) * cos(3.0 * th + tau * fposmod(s * 9.37, 1.0))
	f += 0.06 * cos(4.0 * th + tau * fposmod(s * 11.3, 1.0))
	f += 0.04 * cos(6.0 * th + tau * fposmod(s * 13.9, 1.0))
	return maxf(f, 0.3)

## Rafale la plus proche (centre, distance au bord) dans un rayon : pour l'annonce HUD et les IA.
func nearest_patch(x: float, z: float, radius: float) -> Dictionary:
	var best := {}
	var bd := radius
	for i in gp_a.size():
		var b := gp_b[i]
		if b.x < 0.4:
			continue
		var a := gp_a[i]
		var c := Vector2(a.x, a.y)
		var dd := c.distance_to(Vector2(x, z)) - a.w
		if dd < bd:
			bd = dd
			best = {"c": c, "d": maxf(dd, 0.0), "k": b.x}
	return best
