extends Node3D
## Parc éolien offshore de Port Gwen (17 déc.) : 4 machines au large, d'après le modèle FBX de remi
## (Offshore_wind_turbine), réduit à l'échelle du jeu (x0,17 ; mât raccourci pour que le bas du rotor
## passe à 1,7 m de l'eau : on peut sauter entre les pales). Maillages décimés (assets/props/wind_turbine,
## 2 niveaux de détail, ~10 k triangles de près, ~1,3 k de loin), matériau PBR acier peint
## (shaders/wind_turbine.gdshader, Metal041 ambientCG). Préchargé par Props, sans class_name.
##
## - rotor face au vent (lacet lent), vitesse liée au vent du jeu (arrêt en tempête > 25 m/s) ;
## - mât et fondation = obstacles pour la planche (Props.obstacles) ;
## - crossing() : passage du joueur dans le plan du rotor, appelé par windsurfer.gd.

const DIR := "res://assets/props/wind_turbine/"
const SHADER := "res://shaders/wind_turbine.gdshader"
const RADIUS := 20.06            # rayon du rotor (m)
const HUB_Y := 21.998            # hauteur de l'axe du rotor au-dessus de la mer (m)
const HUB_Z := 0.762             # axe du rotor en avant du mât (m)
const PLANE_Z := 0.62            # plan des pales, le long de l'axe, depuis le moyeu (m)
const HUB_R := 0.9               # début de la pale (m)
const TILT := 0.0524             # inclinaison du rotor (3 deg)
const LOD_DIST := 420.0
const MAST_TOP := 22.0
const RIG_H := 4.6               # hauteur du gréement au-dessus de la planche
const RIDER_R := 2.0             # demi-largeur du planchiste + voile pour toucher une pale
const NEAR_MISS := 1.5           # une pale passe à moins de 1,5 m du gréement : bonus
const OMEGA_MAX := 1.5           # rad/s à plein régime
const COOLDOWN := 20.0           # s avant de re-valider la même machine

## Position (x, z) et phase de départ des pales (rad) des 4 machines : une file nord-sud équidistante
## (130 m), dans le chenal profond (20 m de fond) à ~1,7 km de la côte, hors des écueils.
const SPOTS := [
	[Vector2(0.0, -1855.0), 0.0],
	[Vector2(0.0, -1725.0), 1.9],
	[Vector2(0.0, -1595.0), 3.7],
	[Vector2(0.0, -1465.0), 5.2],
]

## Bouées spéciales jaunes (croix) qui entourent le site : Vector4(x, z, marque 8, variante).
static func buoys() -> Array:
	return [
		Vector4(-45.0, -1915.0, 8, 1), Vector4(45.0, -1915.0, 8, 2),
		Vector4(-70.0, -1660.0, 8, 2), Vector4(70.0, -1660.0, 8, 1),
		Vector4(-45.0, -1405.0, 8, 1), Vector4(45.0, -1405.0, 8, 2),
	]

## Pied des fondations pour les gerbes d'écume (rock_surf) : Vector4(x, z, rayon, sommet).
func foam_rocks() -> Array:
	var out: Array = []
	for s in spots():
		out.append(Vector4(s[0].x, s[0].y, 1.0, 3.9))
	return out

## demi-largeur de la pale (m) selon la distance au moyeu, pas de 2 m (relevé sur le maillage)
const CHORD := [0.40, 0.42, 0.44, 0.45, 0.45, 0.43, 0.40, 0.36, 0.30, 0.26, 0.22, 0.18, 0.12, 0.08]

## Machines de la map en cours : [position, phase].
static func spots() -> Array:
	return Terrain.PG_BRETAGNE.turbines() if Terrain.is_bretagne() else SPOTS

var turbines: Array = []         # [{pos, root, pivot, spin, theta, k, cd, prev}]
var omega := 0.0
var omega_target := 0.0
var yaw := 0.0
var _yaw_target := 0.0
var _dt := 0.016
var force_omega := -1.0          # banc : vitesse imposée (rad/s), < 0 = suit le vent
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}

# --- construction -----------------------------------------------------------

static func _mesh(key: String) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = load(DIR + "wt_%s.res" % key)
	return _meshes[key]

static func _tex(name: String, srgb: bool) -> Texture2D:
	var path := DIR + "pbr/%s.jpg" % name
	var img := Image.new()
	# image brute : mipmaps générés (pas d'import nécessaire)
	if img.load(ProjectSettings.globalize_path(path)) == OK:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(path):
		return load(path)
	return null

static func _mat(mode: int, base: Color, metal: float, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("base_col", base)
	m.set_shader_parameter("paint_metal", metal)
	m.set_shader_parameter("paint_rough", rough)
	m.set_shader_parameter("blade_r", RADIUS)
	var ok := true
	for k in ["paint_normal", "paint_rough", "rust_color", "rust_normal", "rust_rough", "mid_color"]:
		if not _mats.has("tex_" + k):
			_mats["tex_" + k] = _tex(k, k == "rust_color" or k == "mid_color")
		if _mats["tex_" + k] == null:
			ok = false
	if ok:
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("paint_n", _mats["tex_paint_normal"])
		m.set_shader_parameter("paint_r", _mats["tex_paint_rough"])
		m.set_shader_parameter("rust_c", _mats["tex_rust_color"])
		m.set_shader_parameter("rust_n", _mats["tex_rust_normal"])
		m.set_shader_parameter("rust_r", _mats["tex_rust_rough"])
		m.set_shader_parameter("mid_c", _mats["tex_mid_color"])
	return m

static func _materials() -> Dictionary:
	if _mats.has("tower"):
		return _mats
	_mats["tower"] = _mat(0, Color(0.80, 0.82, 0.83), 0.35, 0.45)
	_mats["found"] = _mat(1, Color(0.93, 0.68, 0.04), 0.35, 0.55)
	_mats["nac"] = _mat(2, Color(0.86, 0.87, 0.88), 0.30, 0.40)
	_mats["blades"] = _mat(3, Color(0.92, 0.93, 0.94), 0.05, 0.30)
	_mats["rhub"] = _mat(4, Color(0.84, 0.85, 0.86), 0.30, 0.40)
	_mats["lights"] = _mat(5, Color(0.4, 0.02, 0.02), 0.0, 0.4)
	return _mats

func _part(parent: Node3D, key: String, mat_key: String) -> void:
	var mats := _materials()
	for L in 2:
		var k := "%s%d" % [key, L]
		if mat_key == "lights" and L == 1:
			break
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh(k if mat_key != "lights" else "lights")
		mi.material_override = mats[mat_key]
		mi.name = k
		if mat_key != "lights":
			if L == 0:
				mi.visibility_range_end = LOD_DIST
				mi.visibility_range_end_margin = 30.0
			else:
				mi.visibility_range_begin = LOD_DIST
				mi.visibility_range_begin_margin = 30.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

func build(wind_from: Vector2) -> void:
	yaw = atan2(wind_from.x, wind_from.y)
	_yaw_target = yaw
	for s in spots():
		var root := Node3D.new()
		root.position = Vector3(s[0].x, 0.0, s[0].y)
		root.rotation.y = yaw
		add_child(root)
		_part(root, "tower", "tower")
		_part(root, "found", "found")
		_part(root, "nac", "nac")
		_part(root, "lights", "lights")
		var pivot := Node3D.new()
		pivot.position = Vector3(0.0, HUB_Y, HUB_Z)
		pivot.rotation.x = -TILT
		root.add_child(pivot)
		var spin := Node3D.new()
		pivot.add_child(spin)
		_part(spin, "blades", "blades")
		_part(spin, "rhub", "rhub")
		turbines.append({"pos": s[0], "root": root, "pivot": pivot, "spin": spin, "theta": float(s[1]),
			"k": 1.0 + 0.05 * sin(float(s[1]) * 3.0), "cd": 0.0, "prev": Vector3.INF})

## Obstacles pour la planche (format Props.obstacles) : le mât et la fondation.
func obstacles() -> Array:
	var out: Array = []
	for s in spots():
		var p: Vector2 = s[0]
		out.append([p, p + Vector2(0.01, 0.0), 0.7, MAST_TOP, "Contre le mât !"])
	return out

# --- animation --------------------------------------------------------------

## Vitesse de rotation (rad/s) pour un vent de v m/s : démarre vers 3 m/s, plein régime vers 12,
## s'arrête (pales mises en drapeau) au-delà de 25 m/s.
static func omega_for_wind(v: float) -> float:
	var w := 0.12 + (OMEGA_MAX - 0.12) * smoothstep(2.5, 12.0, v)
	w *= 1.0 - smoothstep(22.0, 27.0, v)
	if v < 1.5:
		w = 0.0
	return w

func _process(delta: float) -> void:
	if turbines.is_empty() or not is_visible_in_tree():
		return
	_dt = delta
	var wf: Vector2 = Settings.wind_from_dir()
	_yaw_target = atan2(wf.x, wf.y)
	yaw = lerp_angle(yaw, _yaw_target, clampf(delta * 0.35, 0.0, 1.0))
	var tgt := omega_for_wind(Settings.wind_ms()) if force_omega < 0.0 else force_omega
	omega = lerpf(omega, tgt, clampf(delta * 0.6, 0.0, 1.0)) if force_omega < 0.0 else tgt
	for t in turbines:
		t.theta = fmod(float(t.theta) + omega * float(t.k) * delta, TAU * 3.0)
		(t.root as Node3D).rotation.y = yaw
		# vue de face (côté vent) le rotor tourne dans le sens des aiguilles d'une montre
		(t.spin as Node3D).rotation.z = -float(t.theta)
		t.cd = maxf(float(t.cd) - delta, 0.0)

# --- passage du joueur dans le rotor ---------------------------------------

## Distance de (x, y) (plan du rotor, repère du pivot) à la pale la plus proche, moins sa
## demi-largeur : < 0 = dedans. Renvoie aussi si le point est dans le disque.
func _clearance(x: float, y: float, theta: float) -> float:
	var best := 1e9
	for k in 3:
		var a := PI * 0.5 - theta + float(k) * TAU / 3.0
		var dx := cos(a)
		var dy := sin(a)
		var along := x * dx + y * dy
		var s := clampf(along, HUB_R, RADIUS)
		var px := x - dx * s
		var py := y - dy * s
		var hw: float = CHORD[clampi(int(s * 0.5), 0, CHORD.size() - 1)]
		best = minf(best, sqrt(px * px + py * py) - hw)
	return best

## prev/cur : positions de la planche à l'image précédente et à celle-ci. Renvoie {} s'il n'y a
## pas de franchissement, sinon {idx, hit (bool), through (bool dans le disque), margin (m)}.
func crossing(prev: Vector3, cur: Vector3) -> Dictionary:
	if prev.x > 1e8 or prev.distance_squared_to(cur) > 900.0:
		return {}
	for i in turbines.size():
		var t: Dictionary = turbines[i]
		var tp: Vector2 = t.pos
		if absf(cur.x - tp.x) > 60.0 or absf(cur.z - tp.y) > 60.0:
			continue
		var inv: Transform3D = (t.pivot as Node3D).global_transform.affine_inverse()
		var a0 := (inv * (prev + Vector3(0.0, RIG_H * 0.5, 0.0))).z - PLANE_Z
		var a1 := (inv * (cur + Vector3(0.0, RIG_H * 0.5, 0.0))).z - PLANE_Z
		if a0 * a1 > 0.0 or a0 == a1:
			continue
		var u := clampf(a0 / (a0 - a1), 0.0, 1.0)
		var q := prev.lerp(cur, u)
		# angle des pales à cet instant (le rotor a tourné depuis)
		var th := float(t.theta) - omega * float(t.k) * _dt * (1.0 - u)
		var through := false
		var clear := 1e9
		for h in [0.2, 1.2, 2.3, 3.4, RIG_H]:
			var lp: Vector3 = inv * (q + Vector3(0.0, h, 0.0))
			if sqrt(lp.x * lp.x + lp.y * lp.y) < RADIUS - 0.6:
				through = true
			if sqrt(lp.x * lp.x + lp.y * lp.y) < RADIUS + RIDER_R + 1.0:
				clear = minf(clear, _clearance(lp.x, lp.y, th))
		if clear > 1e8:
			continue
		var margin := clear - RIDER_R
		return {"idx": i, "hit": margin < 0.0, "through": through, "margin": margin}
	return {}

## Prend/rend le délai de re-validation d'une machine.
func cooldown_ready(i: int) -> bool:
	return float(turbines[i].cd) <= 0.0

func start_cooldown(i: int, s: float = COOLDOWN) -> void:
	turbines[i].cd = s
