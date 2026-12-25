class_name Rider
extends Node3D
## Planchiste de 1,80 m : combinaison néoprène noire, chaussons, gants, harnais ceinture avec
## barre d'écarteur et crochet. Segments rigides de longueur fixe orientés par cinématique
## inverse à deux os (genoux, coudes). Enfant de la planche, origine = origine planche.
## 17 MeshInstance3D + 1 nœud de corps, aucune allocation par image.

const G := preload("res://scripts/player/gear.gd")

const FOOT_H := 0.078       # cheville au-dessus de la semelle
const FOOT_FWD := 0.065     # centre du pied devant la cheville
const SHIN := 0.44
const THIGH := 0.45
const HIP_HALF := 0.09
const TORSO := 0.50         # bassin -> ligne d'épaules
const SHOULDER_HALF := 0.19
const UPPER_ARM := 0.30
const FOREARM := 0.27
const HAND := 0.085         # poignet -> centre de la prise
const HOOK_LOCAL := Vector3(0.0, 0.135, -0.205)   # crochet dans le repère du torse
const HEAD_CENTER := Vector3(0.0, 0.19, -0.01)  # centre de la tête dans le repère du cou
const EMPTY := []

const C_SUIT := Color(0.032, 0.032, 0.037)
const C_PANEL := Color(0.15, 0.155, 0.165)
const C_STRIPE := Color(0.12, 0.3, 0.55)
const C_SKIN := Color(0.84, 0.64, 0.52)
const C_HAIR := Color(0.2, 0.13, 0.08)
const C_GLASS := Color(0.04, 0.04, 0.05)
const C_SOLE := Color(0.2, 0.2, 0.21)
const C_HARNESS := Color(0.07, 0.07, 0.08)
const C_HARNESS_EDGE := Color(0.85, 0.32, 0.08)
const C_STEEL := Color(0.62, 0.64, 0.68)

var _body: Node3D
var _pelvis_mi: MeshInstance3D
var _fwd_prev := Vector3.ZERO   # sens du buste à l'image précédente (anti-bascule)
var _torso_mi: MeshInstance3D
var _head_mi: MeshInstance3D
var _thigh: Array[MeshInstance3D] = []
var _shin: Array[MeshInstance3D] = []
var _foot: Array[MeshInstance3D] = []
var _uarm: Array[MeshInstance3D] = []
var _farm: Array[MeshInstance3D] = []
var _hand: Array[MeshInstance3D] = []
var _line_a: MeshInstance3D
var _line_b: MeshInstance3D

# Entrées (repère planche).
var _side := 1.0
var _ff := G.FOOT_FRONT_SLOW
var _bf := G.FOOT_BACK_SLOW
var _fh := Vector3(-0.3, 1.45, 0.1)
var _bh := Vector3(-0.3, 1.5, 0.6)
var _hip_out := 0.0
var _hang := 0.0   # rappel sévère à grande vitesse
var _hooked := false
var _crouch := 0.0
var _back := 0.0  # saut : buste penché vers l'arrière de la planche (0..1)
var _tuck_d := 0.0  # saut : genoux groupés, la planche remonte de cette hauteur sous le bassin
var _deck := Transform3D.IDENTITY   # planche déplacée / inclinée sous les pieds (repère rider)
var _absorb := 0.0  # tangage de la planche (rad) que la jambe arrière amortit
var _ha := Vector3.ZERO
var _hb := Vector3.ZERO
var _fall_kind := ""
var _fall_t := 0.0
# Mèches de cheveux animées (ressort piloté par le vent apparent).
const HAIR_N := 92
const HAIR_SHELL := Vector3(0.083, 0.127, 0.109)
var _hair_mi: MeshInstance3D
var _hair_mesh: ImmediateMesh
var _hair_mat: StandardMaterial3D
var _strands: Array = []    # [{rest: PackedVector3Array, n: Vector3, len, w, d: Vector3, v: Vector3, ph}]
var _wind_src: Node = null
var _wind_checked := false
var _last_head := Vector3.ZERO
var _htime := 0.0


func _init() -> void:
	name = "Rider"
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mat.metallic_specular = 0.35
	mat.rim_enabled = true
	mat.rim = 0.25
	mat.rim_tint = 0.3
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_pelvis_mi = _part("Pelvis", _mesh_pelvis(), mat)
	_torso_mi = _part("Torso", _mesh_torso(), mat)
	_head_mi = _part("Head", _mesh_head(), mat)
	var thigh := _mesh_limb([Vector4(-0.03, 0.06, 0.06, 0.0), Vector4(0.0, 0.085, 0.085, 0.0),
			Vector4(0.12, 0.085, 0.09, 0.005), Vector4(0.3, 0.07, 0.072, 0.0),
			Vector4(0.42, 0.058, 0.06, 0.0), Vector4(0.47, 0.045, 0.045, 0.0)], 0.38, 1.0, true)
	var shin := _mesh_limb([Vector4(-0.03, 0.05, 0.05, 0.0), Vector4(0.0, 0.056, 0.058, 0.0),
			Vector4(0.1, 0.058, 0.064, 0.008), Vector4(0.25, 0.047, 0.05, 0.0),
			Vector4(0.4, 0.038, 0.04, 0.0), Vector4(0.46, 0.03, 0.03, 0.0)], -1.0, 0.07, true)
	var uarm := _mesh_limb([Vector4(-0.04, 0.035, 0.035, 0.0), Vector4(0.0, 0.055, 0.055, 0.0),
			Vector4(0.08, 0.05, 0.05, 0.0), Vector4(0.25, 0.042, 0.042, 0.0),
			Vector4(0.32, 0.03, 0.03, 0.0)], -1.0, 0.08, false)
	var farm := _mesh_limb([Vector4(-0.02, 0.035, 0.035, 0.0), Vector4(0.04, 0.043, 0.04, 0.0),
			Vector4(0.2, 0.033, 0.03, 0.0), Vector4(0.27, 0.027, 0.024, 0.0),
			Vector4(0.29, 0.02, 0.02, 0.0)], 0.24, 1.0, false)
	var hand := _mesh_hand()
	var foot := _mesh_foot()
	for i in 2:
		_thigh.append(_part("Thigh%d" % i, thigh, mat))
		_shin.append(_part("Shin%d" % i, shin, mat))
		_foot.append(_part("Foot%d" % i, foot, mat))
		_uarm.append(_part("UpperArm%d" % i, uarm, mat))
		_farm.append(_part("Forearm%d" % i, farm, mat))
		_hand.append(_part("Hand%d" % i, hand, mat))
	# Bout de harnais accroché : deux brins (cylindre unité étiré).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	G.loft(st, [Vector4(0.0, 0.0135, 0.0135, 0.0), Vector4(1.0, 0.0135, 0.0135, 0.0)], 8,
			Transform3D.IDENTITY, func(_y: float, _a: float) -> Color: return Color(0.13, 0.13, 0.14),
			Callable(), false)
	st.generate_normals()
	var line_mesh := st.commit()
	_line_a = MeshInstance3D.new()
	_line_a.mesh = line_mesh
	_line_a.material_override = mat
	_line_a.name = "LineA"
	add_child(_line_a)
	_line_b = MeshInstance3D.new()
	_line_b.mesh = line_mesh
	_line_b.material_override = mat
	_line_b.name = "LineB"
	add_child(_line_b)
	_line_a.visible = false
	_line_b.visible = false
	_build_hair()
	_solve()


func _part(n: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = mat
	_body.add_child(mi)
	return mi


# ---------------------------------------------------------------------------
# Cheveux : ~90 mèches mi-longues de 3 segments (rubans), ressort amorti vers la pose « peignée en arrière »,
# soufflées par le vent apparent (Windsurfer.app_wind) ou, à défaut, par la vitesse de la tête.
# ---------------------------------------------------------------------------

func _shell_out(q: Vector3) -> Vector3:
	var r := q - HEAD_CENTER
	var k := Vector3(r.x / HAIR_SHELL.x, r.y / HAIR_SHELL.y, r.z / HAIR_SHELL.z).length()
	if k < 1.0 and k > 1e-4:
		r /= k
	return HEAD_CENTER + r


## Pose le point sur la coque des cheveux, décollé de `lift` mètres.
func _shell_snap(q: Vector3, lift: float) -> Vector3:
	var r := q - HEAD_CENTER
	var k := Vector3(r.x / HAIR_SHELL.x, r.y / HAIR_SHELL.y, r.z / HAIR_SHELL.z).length()
	if k < 1e-4:
		return q
	var on := r / k
	return HEAD_CENTER + on + on.normalized() * lift


func _build_hair() -> void:
	_hair_mat = StandardMaterial3D.new()
	_hair_mat.vertex_color_use_as_albedo = true
	_hair_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hair_mat.roughness = 0.75
	_hair_mat.metallic_specular = 0.3
	_hair_mesh = ImmediateMesh.new()
	_hair_mi = MeshInstance3D.new()
	_hair_mi.name = "Hair"
	_hair_mi.mesh = _hair_mesh
	_hair_mi.material_override = _hair_mat
	_hair_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head_mi.add_child(_hair_mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tries := 0
	while _strands.size() < HAIR_N and tries < 8000:
		tries += 1
		var a := rng.randf() * TAU
		var yn := rng.randf_range(-0.1, 0.97) if rng.randf() < 0.3 else rng.randf_range(0.3, 0.97)
		var p := _head_pt(yn, a)
		if _hair_line(p) < 0.9:
			continue
		var front := -p.z / maxf(0.001, Vector2(p.x, p.z).length())
		if yn < 0.3 and front > -0.2:
			continue      # mèches basses seulement derrière
		var root := HEAD_CENTER + p * 1.04
		var n := Vector3(p.x / (HEAD_R.x * HEAD_R.x), p.y / (HEAD_R.y * HEAD_R.y), p.z / (HEAD_R.z * HEAD_R.z)).normalized()
		var g := Vector3(rng.randf_range(-0.25, 0.25) + signf(p.x) * 0.25, -0.45, 1.0)
		if front > 0.55:   # mèches avant : relevées vers l'arrière, un peu en vrac
			g = Vector3(signf(p.x + 0.001) * 0.35 + rng.randf_range(-0.3, 0.3), 0.3, 1.0)
		var dir := (g - n * g.dot(n)).normalized()
		# cheveux mi-longs : 10 à 17 cm derrière, mèches avant plus courtes
		var L := rng.randf_range(0.10, 0.17) * (0.6 if front > 0.55 else 1.0)
		var rest := PackedVector3Array([root])
		var cur := root
		for i in 3:
			var ni := (cur - HEAD_CENTER).normalized()
			dir = (dir - ni * dir.dot(ni)).normalized()
			var nx := _shell_snap(cur + dir * (L / 3.0), 0.003 * (i + 1))
			dir = (nx - cur).normalized()
			cur = nx
			rest.append(cur)
		_strands.append({"rest": rest, "n": n, "len": L / 3.0, "w": rng.randf_range(0.015, 0.024),
				"d": Vector3.ZERO, "v": Vector3.ZERO, "ph": rng.randf() * TAU,
				"tone": rng.randf_range(-0.03, 0.03)})
	_draw_hair(0.0)


func _process(delta: float) -> void:
	# MeshyRider cache ces mèches (il a ses propres cheveux) : ne pas simuler pour rien
	# (c'était ~8 ms CPU par image avec 6 planchistes)
	if _hair_mi == null or not _hair_mi.is_visible_in_tree():
		return
	var dt := minf(delta, 1.0 / 30.0)
	_htime += dt
	var hx := _head_mi.global_transform
	if not _wind_checked:
		_wind_checked = true
		var n: Node = get_parent()
		for i in 4:
			if n == null:
				break
			if n.get("app_wind") is Vector3:
				_wind_src = n
				break
			n = n.get_parent()
	var w_world := Vector3.ZERO
	if _wind_src != null:
		w_world = _wind_src.get("app_wind")
	elif delta > 0.0 and _last_head != Vector3.ZERO:
		w_world = -(hx.origin - _last_head) / delta
	_last_head = hx.origin
	if _fall_kind == "water" or _fall_kind == "waterstart":
		w_world *= 0.15   # cheveux mouillés, collés
	var w := hx.basis.inverse() * w_world
	var ws := w.length()
	var k := clampf(ws / 11.0, 0.0, 1.0)
	var wdir := w / ws if ws > 0.01 else Vector3.ZERO
	for sd in _strands:
		var rest: PackedVector3Array = sd.rest
		var L3: float = sd.len * 3.0
		var tip_rest := rest[3] - rest[0]
		# le vent couche la mèche le long du crâne (direction tangente), pointe un peu soulevée
		var n0: Vector3 = sd.n
		var wt := wdir - n0 * wdir.dot(n0)
		var stream := (wt.normalized() if wt.length_squared() > 1e-4 else tip_rest.normalized()) + n0 * 0.12
		var target := tip_rest.lerp(stream.normalized() * L3, k * 0.8) - tip_rest
		var side := tip_rest.cross(sd.n).normalized()
		var ph: float = sd.ph
		target += side * (sin(_htime * (17.0 + ph) + ph) * 0.18 * L3 * k)
		target += (sd.n as Vector3) * (cos(_htime * (11.0 + ph * 0.7) + ph) * 0.08 * L3 * k)
		var acc: Vector3 = (target - sd.d) * 160.0 - (sd.v as Vector3) * 11.0
		sd.v = (sd.v as Vector3) + acc * dt
		sd.d = (sd.d as Vector3) + (sd.v as Vector3) * dt
	_draw_hair(k)


func _draw_hair(_k: float) -> void:
	_hair_mesh.clear_surfaces()
	_hair_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _hair_mat)
	var base := C_HAIR
	var tipc := Color(0.33, 0.23, 0.14)
	for sd in _strands:
		var rest: PackedVector3Array = sd.rest
		var d: Vector3 = sd.d
		var n: Vector3 = sd.n
		var seg: float = sd.len
		var pts: Array[Vector3] = [rest[0]]
		for i in range(1, 4):
			var q := rest[i] + d * pow(float(i) / 3.0, 1.5)
			var prev: Vector3 = pts[i - 1]
			q = prev + (q - prev).normalized() * seg
			var rq := q - HEAD_CENTER
			var lift := Vector3(rq.x / HAIR_SHELL.x, rq.y / HAIR_SHELL.y, rq.z / HAIR_SHELL.z).length() - 1.0
			q = _shell_snap(q, clampf(lift * 0.1, 0.002, 0.004 + 0.006 * float(i)))
			pts.append(q)
		var tone: float = sd.tone
		var wd: float = sd.w
		var lv: Array[Vector3] = []
		var rv: Array[Vector3] = []
		var cv: Array[Color] = []
		for i in 4:
			var tg: Vector3 = (pts[mini(i + 1, 3)] - pts[maxi(i - 1, 0)]).normalized()
			var sv := tg.cross(n)
			if sv.length_squared() < 1e-6:
				sv = Vector3.RIGHT
			sv = sv.normalized() * wd * 0.5 * (1.0 - 0.75 * float(i) / 3.0)
			lv.append(pts[i] - sv)
			rv.append(pts[i] + sv)
			var c := base.darkened(0.1).lerp(tipc, float(i) / 3.0 * 0.8)
			cv.append(Color(c.r + tone, c.g + tone * 0.8, c.b + tone * 0.5).srgb_to_linear())
		for i in 3:
			var quad := [[lv[i], cv[i]], [rv[i + 1], cv[i + 1]], [rv[i], cv[i]],
					[lv[i], cv[i]], [lv[i + 1], cv[i + 1]], [rv[i + 1], cv[i + 1]]]
			for vtx in quad:
				_hair_mesh.surface_set_normal(n)
				_hair_mesh.surface_set_color(vtx[1])
				_hair_mesh.surface_add_vertex(vtx[0])
	_hair_mesh.surface_end()


# ---------------------------------------------------------------------------
# Interface
# ---------------------------------------------------------------------------

func update_pose(p: Dictionary) -> void:
	_side = 1.0 if float(p.get("side", _side)) >= 0.0 else -1.0
	_ff = p.get("front_foot", _ff)
	_bf = p.get("back_foot", _bf)
	_fh = p.get("front_hand", _fh)
	_bh = p.get("back_hand", _bh)
	_hip_out = clampf(float(p.get("hip_out", _hip_out)), 0.0, 1.0)
	_hang = clampf(float(p.get("hang", 0.0)), 0.0, 1.0)
	_hooked = bool(p.get("hooked", _hooked))
	_crouch = clampf(float(p.get("crouch", _crouch)), 0.0, 1.0)
	_back = clampf(float(p.get("back_lean", 0.0)), 0.0, 1.0)
	_absorb = clampf(float(p.get("absorb", 0.0)), -0.1, 0.1)
	_tuck_d = clampf(float(p.get("tuck", 0.0)), 0.0, 0.5)
	_deck = p.get("deck", Transform3D.IDENTITY)
	var h: Array = p.get("harness", EMPTY)
	if h.size() >= 2:
		_ha = h[0]
		_hb = h[1]
	_solve()


func set_fall(kind: String, t: float) -> void:
	var changed := kind != _fall_kind or not is_equal_approx(t, _fall_t)
	_fall_kind = kind
	_fall_t = clampf(t, 0.0, 1.0)
	if changed:
		_solve()


func head_global() -> Vector3:
	var p := _head_mi.transform * HEAD_CENTER
	p = _body.transform * p
	if is_inside_tree():
		return global_transform * p
	return transform * p


# ---------------------------------------------------------------------------
# Résolution de la pose
# ---------------------------------------------------------------------------

func _solve() -> void:
	var s := _side
	var up := Vector3.UP
	var t := _fall_t
	var kind := _fall_kind
	var ff := _ff
	var bf := _bf
	var fh := _fh
	var bh := _bh
	var flat_f := 1.0
	var flat_b := 1.0
	# pied avant dans l'axe du strap avant (sangle en V, voir Gear._build_hardware)
	var fdir_f := Vector3(-s * 0.78, 0.0, -0.62).normalized()
	var fdir_b := Vector3(-s * 0.97, 0.0, -0.25).normalized()
	var body_xf := Transform3D.IDENTITY

	# planche inclinée sous le rider (wingfoil, F4 > PLANCHE) : les pieds suivent le pont
	var dup := up
	if kind == "":
		dup = _deck.basis.y
		fdir_f = _deck.basis * fdir_f
		fdir_b = _deck.basis * fdir_b

	# Pose normale. P = sortie au rappel (0 droit au-dessus de la planche, 1 planing au harnais).
	var P := _hip_out
	var af0 := ff + dup * FOOT_H - fdir_f * FOOT_FWD
	var ab0 := bf + dup * FOOT_H - fdir_b * FOOT_FWD
	var latn := af0 - ab0
	latn.y = 0.0
	latn = latn.normalized() if latn.length_squared() > 1e-6 else Vector3(0.0, 0.0, -1.0)
	var mid := (af0 + ab0) * 0.5
	# Hors planing : debout, bassin vers le pied arrière, jambe avant tendue, jambe arrière fléchie.
	var p_up := ab0.lerp(af0, 0.4) + Vector3(s * 0.1, 0.8 - 0.22 * _crouch, 0.0)
	var dfu := p_up + latn * HIP_HALF - af0
	p_up = af0 + dfu.normalized() * ((THIGH + SHIN) * 0.97) - latn * HIP_HALF
	# Planing : assis dans le harnais, bassin bas, au vent et vers le pied arrière ;
	# la jambe avant est tendue (95 %) et pousse sur le strap, la jambe arrière reste fléchie.
	# à grande vitesse : bassin bas et loin au vent, hors de la planche
	var p_pl := ab0 + Vector3(s * (0.2 + 0.25 * P + 0.26 * _hang), 0.43 - 0.1 * _crouch + 0.04 * _hang, -0.1)
	var dfr := p_pl + latn * HIP_HALF - af0
	p_pl = af0 + dfr.normalized() * ((THIGH + SHIN) * 0.93) - latn * HIP_HALF
	var pelvis := p_up.lerp(p_pl, smoothstep(0.0, 0.8, P))
	var lean := lerpf(0.06, 0.5, P) - 0.3 * _crouch + 0.3 * _hang * P
	var tup := Vector3(s * sin(lean), cos(lean), 0.0)
	if kind == "" and absf(_absorb) > 0.0:
		# la planche tangue sous le rider : le haut du corps reste stable dans le monde,
		# c'est la jambe arrière qui plie et se détend pour encaisser le clapot
		pelvis += Vector3(0.0, pelvis.z * _absorb, -pelvis.y * _absorb)
		tup = Basis(Vector3.RIGHT, -_absorb) * tup
	if _back > 0.0:
		# en l'air, on borde : le buste part en arrière, le bassin recule et descend
		tup = (tup + Vector3(0.0, 0.0, 0.75 * _back)).normalized()
		pelvis += Vector3(0.0, -0.08 * _back, 0.14 * _back)
	if _tuck_d > 0.0:
		# la planche est remontée sous lui : le bassin descend d'autant dans le repère planche
		pelvis.y -= _tuck_d
		tup = (tup + Vector3(0.0, 0.0, 0.25 * _tuck_d)).normalized()

	match kind:
		"water":
			# à la nage, au vent de la planche, sous le wishbone : la tête hors de l'eau, les bras
			# levés tiennent la voile au-dessus de l'eau, les jambes battent derrière
			var tm := Time.get_ticks_msec() * 0.001
			pelvis = _swim_pelvis(fh, bh, s, tm)
			var sc_t := (fh + bh) * 0.5 + Vector3(0.0, -0.45, 0.25)
			tup = (sc_t - pelvis).normalized()
			if tup.y < 0.55:
				tup = Vector3(tup.x, 0.55, tup.z).normalized()
			var kick := sin(tm * 5.5) * 0.14
			ff = pelvis + Vector3(-s * 0.12, -0.55, 0.6 + kick)
			bf = pelvis + Vector3(s * 0.12, -0.55, 0.6 - kick)
			fdir_f = Vector3(0.0, -0.5, 0.85).normalized()
			fdir_b = fdir_f
			flat_f = 0.0
			flat_b = 0.0
		"waterstart":
			# Dans l'eau au vent, pied arrière sur la planche, voile tenue au-dessus de la tête ;
			# la voile tire le planchiste qui remonte sur la planche puis pose le pied avant.
			var k := smoothstep(0.25, 0.95, t)
			var tm := Time.get_ticks_msec() * 0.001
			var pw := _swim_pelvis(fh, bh, s, tm).lerp(bf + Vector3(s * 0.55, -0.4, 0.15), smoothstep(0.0, 0.35, t))
			var uw := Vector3(s * 0.45, 0.88, 0.05).normalized()
			# le pied arrière remonte de l'eau sur la planche au début
			var bw := pw + Vector3(s * 0.12, -0.55, 0.6)
			bf = bw.lerp(bf, smoothstep(0.0, 0.3, t))
			flat_b = smoothstep(0.15, 0.3, t)
			pelvis = pw.lerp(pelvis, k)
			tup = uw.lerp(tup, k).normalized()
			var kf := smoothstep(0.45, 0.85, t)
			var dangle := pw + Vector3(-s * 0.1, -0.6, -0.35)
			ff = dangle.lerp(ff, kf)
			flat_f = kf
			fdir_f = Vector3(-s * 0.3, -0.6, -0.7).normalized().lerp(fdir_f, kf).normalized()
		"catapult":
			var e := t
			var m := Vector3(-s * 0.75, 0.0, -0.66).normalized()
			var pivot := (fh + bh) * 0.5
			var ang := 3.9 * smoothstep(0.0, 0.85, e)
			var rb := Basis(m.cross(up).normalized(), ang)
			var drop := m * (0.9 * e) + Vector3(0.0, -1.75 * e * e, 0.0)
			body_xf = Transform3D(rb, pivot + drop - rb * pivot)
			var rel := smoothstep(0.55, 0.8, e)
			var sc0 := pelvis + tup * TORSO
			fh = fh.lerp(sc0 + m * 0.35 + up * 0.45 + Vector3(0.0, 0.0, -0.15), rel)
			bh = bh.lerp(sc0 + m * 0.35 + up * 0.45 + Vector3(0.0, 0.0, 0.15), rel)
		"crash":
			# saut raté : corps libre (déplacé et tourné par Windsurfer._crash_update). Il lâche le
			# wishbone, bras écartés, jambes qui pendent à demi fléchies et battent dans l'eau.
			var rel := smoothstep(0.0, 0.08, t)
			var sc0 := pelvis + Vector3.UP * TORSO
			tup = tup.lerp(Vector3(0.0, 1.0, -0.12).normalized(), rel).normalized()
			fh = fh.lerp(sc0 + Vector3(-s * 0.18, -0.05, -0.5), rel)
			bh = bh.lerp(sc0 + Vector3(s * 0.18, -0.05, 0.5), rel)
			var kick := sin(t * 14.0) * 0.12
			ff = ff.lerp(pelvis + Vector3(-s * 0.12, -0.72, -0.2 + kick), rel)
			bf = bf.lerp(pelvis + Vector3(s * 0.12, -0.7, 0.22 - kick), rel)
			flat_f = 1.0 - rel
			flat_b = 1.0 - rel
		"back":
			var e := t
			var wdir := Vector3(s, 0.0, 0.2).normalized()
			var pivot := mid
			var ang := maxf(0.3, 1.5 - lean) * smoothstep(0.0, 1.0, e)
			var rb := Basis(up.cross(wdir).normalized(), ang)
			var drop := wdir * (0.25 * e) + Vector3(0.0, -0.25 * e * e, 0.0)
			body_xf = Transform3D(rb, pivot + drop - rb * pivot)
			var rel := smoothstep(0.15, 0.45, e)
			var sc0 := pelvis + tup * TORSO
			var fw := Vector3(-s, 0.0, 0.0)
			fh = fh.lerp(sc0 + fw * 0.45 + up * 0.2 + Vector3(0.0, 0.0, -0.18), rel)
			bh = bh.lerp(sc0 + fw * 0.45 + up * 0.25 + Vector3(0.0, 0.0, 0.18), rel)

	_body.transform = body_xf

	# Chevilles cibles.
	var af := ff + dup * (FOOT_H * flat_f) - fdir_f * FOOT_FWD
	var ab := bf + dup * (FOOT_H * flat_b) - fdir_b * FOOT_FWD
	var lat_p := af - ab
	lat_p.y = 0.0
	if lat_p.length_squared() < 1e-6:
		lat_p = Vector3(0.0, 0.0, -1.0)
	lat_p = lat_p.normalized()
	var reach_leg := (THIGH + SHIN) * 0.985
	var reach_arm := (UPPER_ARM + FOREARM) * 0.985

	# Contraintes : jambes atteignables (pieds sur la planche), puis bras -> torse.
	# Au harnais les bras sont presque tendus : les épaules reculent jusqu'à l'extension voulue.
	var ext := lerpf(0.8, 0.95, P) * (UPPER_ARM + FOREARM)
	# Au planing le bassin reste en place (jambe avant tendue) : c'est le buste qui s'incline.
	var push_k := 0.25 * (1.0 - 0.8 * P)
	if kind == "waterstart":
		push_k *= smoothstep(0.5, 0.95, t)
	for _it in 4:
		pelvis = _pull(pelvis + lat_p * HIP_HALF, af, reach_leg, flat_f) - lat_p * HIP_HALF
		pelvis = _pull(pelvis - lat_p * HIP_HALF, ab, reach_leg, flat_b) + lat_p * HIP_HALF
		var sc_in := pelvis + tup * TORSO
		var lat_in := _lat(fh, bh, tup)
		var corr := Vector3.ZERO
		var push := Vector3.ZERO
		for i in 2:
			var sh := sc_in + lat_in * (SHOULDER_HALF if i == 0 else -SHOULDER_HALF)
			var target := fh if i == 0 else bh
			var d := target - sh
			var dl := d.length()
			if dl < 1e-5:
				continue
			var arm := dl - HAND
			var excess := arm - reach_arm
			if excess > 0.0:
				push += d / dl * excess
			var err := arm - ext
			corr += d / dl * (err * (0.5 if err > 0.0 else 0.4 * P))
		if corr.length_squared() < 1e-8 and push == Vector3.ZERO:
			break
		tup = (sc_in + corr + push * 0.6 - pelvis).normalized()
		if tup.y < 0.3:
			tup.y = 0.3
			tup = tup.normalized()
		pelvis += push * push_k

	# Repères du torse et du bassin.
	var sc := pelvis + tup * TORSO
	var lat_s := _lat(fh, bh, tup)
	var hmid := (fh + bh) * 0.5
	var fwd := tup.cross(lat_s).normalized()
	# sens du buste : vers les mains. Quand les mains passent près du plan des épaules, le
	# signe du produit scalaire bascule d'une image à l'autre et le buste pivotait de 180°
	# (tremblement, remi 12 déc.) : dans cette zone on garde le sens de l'image précédente
	var dd := fwd.dot((hmid - sc).normalized())
	if dd < -0.15 or (dd < 0.15 and _fwd_prev != Vector3.ZERO and fwd.dot(_fwd_prev) < 0.0):
		fwd = -fwd
	_fwd_prev = fwd
	if kind == "":
		# buste et hanches tournés vers l'avant de la planche, pas seulement vers la voile
		fwd = (fwd + Vector3(0.0, 0.0, -0.55)).normalized()
	_place(_torso_mi, pelvis, sc, fwd)
	var pup := (up + tup).normalized()
	var pf := fwd + Vector3(-s * 0.55, 0.0, -0.45)
	_place(_pelvis_mi, pelvis, pelvis + pup, pf)

	# Tête : plus droite que le torse, regarde vers l'avant de la planche.
	var hup := (tup + up * 1.2).normalized()
	# regard dans le sens de la marche, à peine tourné vers la voile
	var look := Vector3(-s * 0.12, -0.05, -1.0)
	if kind == "water":
		look = Vector3(-s * 0.6, 0.0, -0.5)
	var neck := sc + tup * 0.015
	_place(_head_mi, neck, neck + hup, look)

	# Jambes.
	var pole_leg := fwd * 0.5 + Vector3(-s, 0.0, 0.0) * 0.5 + up * 0.15
	_leg(0, pelvis + lat_p * HIP_HALF, af, fdir_f, flat_f, pole_leg + lat_p * 0.3)
	_leg(1, pelvis - lat_p * HIP_HALF, ab, fdir_b, flat_b, pole_leg - lat_p * 0.1)

	# Bras : coudes vers le bas et vers l'arrière.
	var pole_arm := -tup * 0.6 - fwd * 0.45
	_arm(0, sc + lat_s * SHOULDER_HALF, fh, pole_arm + lat_s * 0.15, fwd)
	_arm(1, sc - lat_s * SHOULDER_HALF, bh, pole_arm - lat_s * 0.3, fwd)

	# Bout de harnais accroché : V du crochet aux deux attaches.
	var show_lines := _hooked and (kind == "" or kind == "catapult") and _ha != _hb
	_line_a.visible = show_lines
	_line_b.visible = show_lines
	if show_lines:
		var hook := body_xf * (_torso_mi.transform * HOOK_LOCAL)
		_stretch(_line_a, hook, _ha)
		_stretch(_line_b, hook, _hb)


## Bassin du nageur : sous les mains (qui tiennent le wishbone), un peu derrière, dans l'eau.
func _swim_pelvis(fh: Vector3, bh: Vector3, s: float, tm: float) -> Vector3:
	var hm := (fh + bh) * 0.5
	var x := clampf(hm.x, -1.5, 1.5)
	if absf(x) < 0.55:
		x = s * 0.55
	return Vector3(x + s * 0.1, -0.78 + sin(tm * 1.3) * 0.03, clampf(hm.z, -0.6, 1.2) + 0.35)


## Axe des épaules (vers la main avant), perpendiculaire au torse.
func _lat(fh: Vector3, bh: Vector3, tup: Vector3) -> Vector3:
	var l := fh - bh
	l -= tup * l.dot(tup)
	if l.length_squared() < 1e-6:
		return Vector3(0.0, 0.0, -1.0)
	return l.normalized()


## Rapproche le point `from` de `target` si la distance dépasse `reach` (pondéré par w).
func _pull(from: Vector3, target: Vector3, reach: float, w: float) -> Vector3:
	var d := from - target
	var dl := d.length()
	if dl <= reach or w <= 0.0 or dl < 1e-6:
		return from
	return from - d / dl * ((dl - reach) * w)


## IK deux os : renvoie l'articulation intermédiaire.
func _ik(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := target - root
	var dl := d.length()
	var dir := d / dl if dl > 1e-6 else Vector3.DOWN
	var dist := clampf(dl, absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var perp := pole - dir * pole.dot(dir)
	if perp.length_squared() < 1e-8:
		perp = Vector3.FORWARD - dir * dir.z
	perp = perp.normalized()
	return root + dir * (l1 * ca) + perp * (l1 * sqrt(1.0 - ca * ca))


func _leg(i: int, hip: Vector3, ankle_t: Vector3, fdir: Vector3, flat: float, pole: Vector3) -> void:
	var knee := _ik(hip, ankle_t, THIGH, SHIN, pole)
	var ankle := knee + (ankle_t - knee).normalized() * SHIN
	_place(_thigh[i], hip, knee, pole)
	_place(_shin[i], knee, ankle, pole)
	var shin_up := (knee - ankle).normalized()
	var fy := shin_up.lerp(_deck.basis.y if _fall_kind == "" else Vector3.UP, flat).normalized()
	_place_dir(_foot[i], ankle, fy, fdir)


func _arm(i: int, sh: Vector3, grip: Vector3, pole: Vector3, fwd: Vector3) -> void:
	var to_sh := sh - grip
	var wrist_t := grip + (to_sh.normalized() * HAND if to_sh.length_squared() > 1e-8 else Vector3.ZERO)
	var elbow := _ik(sh, wrist_t, UPPER_ARM, FOREARM, pole)
	var wrist := elbow + (wrist_t - elbow).normalized() * FOREARM
	_place(_uarm[i], sh, elbow, -pole)
	_place(_farm[i], elbow, wrist, -pole)
	var hd := grip - wrist
	if hd.length_squared() < 1e-6:
		hd = wrist - elbow
	_place(_hand[i], wrist, wrist + hd, fwd)


## Oriente un segment : +Y local de a vers b, avant (-Z local) vers `fwd`.
func _place(mi: MeshInstance3D, a: Vector3, b: Vector3, fwd: Vector3) -> void:
	var y := b - a
	if y.length_squared() < 1e-10:
		return
	_place_dir(mi, a, y.normalized(), fwd)


func _place_dir(mi: MeshInstance3D, origin: Vector3, y: Vector3, fwd: Vector3) -> void:
	var f := fwd - y * fwd.dot(y)
	if f.length_squared() < 1e-8:
		f = Vector3.FORWARD - y * y.z
		if f.length_squared() < 1e-8:
			f = Vector3.RIGHT
	var z := -f.normalized()
	var x := y.cross(z)
	mi.transform = Transform3D(Basis(x, y, z), origin)


## Étire le cylindre unité du bout de harnais entre a et b (repère du Rider).
func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var y := b - a
	var l := y.length()
	if l < 1e-5:
		mi.visible = false
		return
	var yn := y / l
	var ref := Vector3.RIGHT if absf(yn.x) < 0.9 else Vector3.FORWARD
	var x := ref.cross(yn).normalized()
	var z := x.cross(yn)
	mi.transform = Transform3D(Basis(x, y, z), a)


# ---------------------------------------------------------------------------
# Maillages (construits une fois)
# ---------------------------------------------------------------------------

func _commit(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	st.index()
	return st.commit()


## Membre le long de +Y. Empiècement gris à l'avant entre py0 et py1 (genou, épaule...).
func _mesh_limb(rings: Array, py0: float, py1: float, front_panel: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := func(y: float, a: float) -> Color:
		var inside := y > py0 and y < py1
		if inside and (not front_panel or sin(a) < -0.25):
			return C_PANEL
		return C_SUIT
	G.loft(st, rings, 10, Transform3D.IDENTITY, col, Callable(), true)
	return _commit(st)


func _mesh_pelvis() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector4(-0.13, 0.08, 0.07, 0.0), Vector4(-0.1, 0.145, 0.1, 0.0),
			Vector4(-0.04, 0.17, 0.11, 0.0), Vector4(0.03, 0.165, 0.11, 0.0),
			Vector4(0.09, 0.15, 0.1, 0.0), Vector4(0.13, 0.12, 0.08, 0.0)]
	var col := func(y: float, a: float) -> Color:
		return C_PANEL if (absf(cos(a)) > 0.88 and y > -0.08) else C_SUIT
	G.loft(st, rings, 14, Transform3D.IDENTITY, col, Callable(), true)
	return _commit(st)


func _mesh_torso() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector4(-0.06, 0.13, 0.095, 0.0), Vector4(0.0, 0.15, 0.105, 0.0),
			Vector4(0.1, 0.14, 0.095, 0.0), Vector4(0.2, 0.15, 0.1, -0.005),
			Vector4(0.3, 0.165, 0.11, -0.01), Vector4(0.38, 0.18, 0.11, -0.01),
			Vector4(0.45, 0.19, 0.1, 0.0), Vector4(0.5, 0.17, 0.085, 0.01),
			Vector4(0.535, 0.11, 0.065, 0.01), Vector4(0.56, 0.055, 0.05, 0.01)]
	var col := func(y: float, a: float) -> Color:
		if absf(cos(a)) > 0.86 and y > 0.05 and y < 0.45:
			return C_PANEL
		if y > 0.39 and y < 0.43 and sin(a) < -0.3:
			return C_STRIPE
		if y > 0.47:
			return C_PANEL
		return C_SUIT
	G.loft(st, rings, 14, Transform3D.IDENTITY, col, Callable(), true)
	# Harnais ceinture (bords à la couleur d'accent), plus haut dans le dos.
	var belt := [Vector4(0.055, 0.156, 0.113, 0.0), Vector4(0.075, 0.158, 0.114, 0.0),
			Vector4(0.2, 0.165, 0.116, -0.004), Vector4(0.225, 0.163, 0.114, -0.004)]
	var bcol := func(y: float, _a: float) -> Color:
		return C_HARNESS_EDGE if (y < 0.075 or y > 0.2) else C_HARNESS
	var brsc := func(_y: float, _a: float) -> float: return 1.0
	G.loft(st, belt, 14, Transform3D.IDENTITY, bcol, brsc, false)
	# Barre d'écarteur et crochet.
	var steel := func(_i: int, _a: float) -> Color: return C_STEEL
	# barre plaquée sur le ventre : ses extrémités touchent la ceinture
	var bar := PackedVector3Array([Vector3(-0.135, 0.12, -0.072), Vector3(-0.07, 0.12, -0.118),
			Vector3(0.07, 0.12, -0.118), Vector3(0.135, 0.12, -0.072)])
	var br := PackedVector2Array([Vector2(0.011, 0.011), Vector2(0.012, 0.012), Vector2(0.012, 0.012),
			Vector2(0.011, 0.011)])
	G.sweep(st, bar, br, Vector3.UP, 8, Transform3D.IDENTITY, steel, true)
	# sangles d'écarteur : de chaque bout de barre, elles repartent sur la ceinture vers le dos
	var web := func(_i: int, _a: float) -> Color: return C_HARNESS_EDGE
	for sx: float in [-1.0, 1.0]:
		var sp := PackedVector3Array([Vector3(sx * 0.135, 0.12, -0.072), Vector3(sx * 0.158, 0.12, -0.03),
				Vector3(sx * 0.165, 0.125, 0.02)])
		G.sweep(st, sp, PackedVector2Array([Vector2(0.006, 0.02), Vector2(0.006, 0.02), Vector2(0.006, 0.02)]),
				Vector3.UP, 6, Transform3D.IDENTITY, web, true)
	# plaque de crochet (rembourrée) au centre de la barre, contre le ventre
	var plate := PackedVector3Array([Vector3(-0.045, 0.12, -0.121), Vector3(0.045, 0.12, -0.121)])
	G.sweep(st, plate, PackedVector2Array([Vector2(0.008, 0.032), Vector2(0.008, 0.032)]),
			Vector3.FORWARD, 6, Transform3D.IDENTITY, func(_i: int, _a: float) -> Color: return C_HARNESS, true)
	var hook := PackedVector3Array([Vector3(0.0, 0.115, -0.128), Vector3(0.0, 0.1, -0.165),
			Vector3(0.0, 0.112, -0.2), Vector3(0.0, 0.14, -0.21), Vector3(0.0, 0.165, -0.2)])
	var hr := PackedVector2Array([Vector2(0.01, 0.01), Vector2(0.009, 0.009), Vector2(0.009, 0.009),
			Vector2(0.008, 0.008), Vector2(0.007, 0.007)])
	G.sweep(st, hook, hr, Vector3.RIGHT, 8, Transform3D.IDENTITY, steel, true)
	return _commit(st)


## Tête : cou (col de combinaison), crâne modelé (arcade, nez, pommettes, mâchoire, menton,
## lèvres), oreilles, yeux sombres, sourcils, teint varié, barbe de 3 jours, calotte de cheveux.
## Repère : +Y le long du cou, visage vers -Z. Tête ~0,23 m menton-sommet, yeux à mi-hauteur.
const HEAD_R := Vector3(0.075, 0.116, 0.098)
const C_BROW := Color(0.11, 0.075, 0.05)
const C_LIP := Color(0.6, 0.37, 0.34)
const C_STUBBLE := Color(0.33, 0.27, 0.24)
const C_EYE := Color(0.05, 0.035, 0.03)
const C_SCLERA := Color(0.58, 0.53, 0.49)

static func _gs(dx: float, dy: float, sx: float, sy: float) -> float:
	return exp(-(dx * dx) / (sx * sx) - (dy * dy) / (sy * sy))

## Point de la surface du visage (relatif au centre de la tête) pour une hauteur normalisée
## yn (-1 menton/dessous, +1 sommet) et un azimut a (sin a = -1 : face).
static func _head_pt(yn: float, a: float) -> Vector3:
	var f := pow(maxf(0.0, 1.0 - pow(yn, 2.3)), 1.0 / 2.3) if yn >= 0.0 else pow(maxf(0.0, 1.0 - pow(-yn, 2.4)), 1.0 / 2.4)
	var sa := sin(a)
	var zf := -pow(-sa, 0.82) if sa < 0.0 else sa
	var x := cos(a) * HEAD_R.x * f
	var y := yn * HEAD_R.y
	var z := zf * HEAD_R.z * f
	if z > 0.0:
		z *= 1.0 + 0.07 * smoothstep(-0.03, 0.07, y)                    # occiput
		z *= lerpf(1.0, 0.5, smoothstep(-0.02, -0.11, y))              # nuque rentrée
	else:
		x *= lerpf(1.0, 0.66, smoothstep(-0.015, -0.116, y) * (0.5 + 0.5 * -sa))   # mâchoire -> menton
	x *= 1.0 - 0.06 * _gs(absf(x) - 0.07, y - 0.035, 0.02, 0.025)       # tempes
	if z < 0.0:
		var fw := smoothstep(-0.02, -0.075, z)
		var ax := absf(x)
		var d := 0.0
		d -= 0.007 * _gs(x, y - 0.024, 0.05, 0.009)                    # arcade sourcilière
		d += 0.010 * _gs(ax - 0.032, y - 0.004, 0.016, 0.011)          # orbites
		var nose_w := lerpf(0.007, 0.014, smoothstep(0.012, -0.034, y))
		var nose_h := 0.003 + 0.021 * pow(smoothstep(0.016, -0.034, y), 1.3)
		nose_h *= 1.0 - smoothstep(-0.035, -0.047, y)
		d -= nose_h * exp(-(x * x) / (nose_w * nose_w))               # nez
		d -= 0.006 * _gs(ax - 0.014, y + 0.037, 0.007, 0.006)          # ailes du nez
		d -= 0.004 * _gs(ax - 0.05, y + 0.012, 0.017, 0.016)           # pommettes
		d += 0.003 * _gs(ax - 0.047, y + 0.048, 0.012, 0.014)          # joues creusées
		d -= 0.006 * _gs(x, y + 0.058, 0.026, 0.008)                   # lèvre supérieure
		d -= 0.005 * _gs(x, y + 0.072, 0.021, 0.006)                   # lèvre inférieure
		d += 0.003 * _gs(x, y + 0.065, 0.024, 0.0022)                  # commissure
		d -= 0.010 * _gs(x, y + 0.098, 0.022, 0.014)                   # menton
		z += d * fw
	return Vector3(x, y, z)

## Couleur de peau / pilosité au point p (relatif au centre).
static func _head_col(p: Vector3) -> Color:
	var x := p.x
	var y := p.y
	var z := p.z
	var ax := absf(x)
	var front := clampf(-z / maxf(0.001, Vector2(x, z).length()), -1.0, 1.0)
	var col := Color(0.79, 0.6, 0.49)
	col = col.lerp(Color(0.72, 0.52, 0.4), smoothstep(0.02, 0.07, y) * 0.5)          # front hâlé
	col = col.lerp(Color(0.82, 0.5, 0.42), _gs(ax - 0.046, y + 0.022, 0.02, 0.02) * 0.45)
	col = col.lerp(Color(0.8, 0.48, 0.42), _gs(x, y + 0.03, 0.01, 0.012) * 0.4)        # bout du nez
	var n := sin(x * 93.0 + y * 71.0) * sin(y * 117.0 - z * 83.0) + 0.5 * sin(x * 211.0 - y * 157.0 + z * 61.0)
	col = col.darkened(0.035 * n)
	col = col.darkened(0.16 * _gs(ax - 0.032, y - 0.004, 0.019, 0.014) * float(z < 0.0))   # orbites
	# lèvres
	var lip := maxf(_gs(x, y + 0.059, 0.022, 0.006), _gs(x, y + 0.071, 0.019, 0.005)) * float(z < 0.0)
	col = col.lerp(C_LIP, lip * 0.85)
	# barbe de 3 jours : mâchoire, menton, moustache, joues basses
	var beard := smoothstep(-0.03, -0.05, y) * smoothstep(0.03, -0.01, z)
	beard = maxf(beard, _gs(x, y + 0.05, 0.026, 0.005) * float(z < 0.0))
	beard *= (1.0 - lip) * (1.0 - _gs(x, y + 0.035, 0.016, 0.012))
	beard *= 0.88 + 0.12 * sin(x * 400.0) * sin(y * 380.0 + z * 300.0)
	col = col.lerp(C_STUBBLE, clampf(beard, 0.0, 1.0) * 0.36)
	# sourcils
	if z < 0.0 and ax > 0.01 and ax < 0.054:
		var u := (ax - 0.01) / 0.044
		var yb := 0.021 + 0.007 * sin(PI * minf(1.0, u * 1.2))
		var th := lerpf(0.0065, 0.0035, u)
		var bw := 1.0 - smoothstep(th * 0.2, th * 1.5, absf(y - yb))
		col = col.lerp(C_BROW, bw * 0.8)
	# cheveux (calotte) : ligne frontale haute, pattes devant les oreilles, nuque basse
	var hl := _hair_y(front, x, z)   # pattes
	var hw := smoothstep(hl - 0.011, hl + 0.011, y)
	return col.lerp(C_HAIR, hw)

## Hauteur de la ligne des cheveux selon l'orientation (front = 1 face, -1 nuque).
static func _hair_y(front: float, x: float, z: float) -> float:
	var hl := 0.05 - 0.012 * _gs(absf(x) - 0.04, 0.0, 0.015, 1.0) * float(z < 0.0)   # golfes
	hl = lerpf(hl, -0.018, _gs(front - 0.2, 0.0, 0.06, 1.0))      # pattes
	hl = lerpf(hl, 0.03, _gs(front + 0.02, 0.0, 0.11, 1.0))       # au-dessus de l'oreille
	hl = lerpf(hl, -0.025, _gs(front + 0.32, 0.0, 0.14, 1.0))     # derrière l'oreille
	hl = lerpf(hl, -0.075, smoothstep(-0.45, -0.75, front))       # nuque
	hl += 0.004 * sin(x * 260.0 + z * 190.0) + 0.003 * sin(x * 530.0 - z * 410.0)
	return hl

static func _hair_line(p: Vector3) -> float:
	var front := clampf(-p.z / maxf(0.001, Vector2(p.x, p.z).length()), -1.0, 1.0)
	var hl := _hair_y(front, p.x, p.z)
	return smoothstep(hl - 0.006, hl + 0.008, p.y)

func _mesh_head() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := HEAD_CENTER
	# Cou : col de combinaison puis peau.
	var collar := func(_y: float, _a: float) -> Color: return C_SUIT
	G.loft(st, [Vector4(-0.02, 0.058, 0.056, 0.012), Vector4(0.045, 0.054, 0.052, 0.012),
			Vector4(0.068, 0.051, 0.049, 0.012)], 14, Transform3D.IDENTITY, collar, Callable(), true)
	var neckc := func(_y: float, _a: float) -> Color: return Color(0.66, 0.48, 0.38).srgb_to_linear()
	G.loft(st, [Vector4(0.06, 0.047, 0.045, 0.014), Vector4(0.12, 0.046, 0.046, 0.016),
			Vector4(0.17, 0.042, 0.042, 0.02)], 14, Transform3D.IDENTITY, neckc, Callable(), false)
	# Crâne et visage : grille resserrée sur la face.
	var nu := 84
	var nv := 80
	var grid: Array[PackedVector3Array] = []
	var cols: Array[PackedColorArray] = []
	for iv in nv + 1:
		var th := PI * (1.0 - float(iv) / nv)           # du dessous (iv=0) vers le sommet
		var yn := cos(th)
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for iu in nu + 1:
			var sgn := 2.0 * float(iu % nu) / nu - 1.0
			var a := PI * 1.5 + PI * sgn * (0.42 + 0.58 * sgn * sgn)
			var p := _head_pt(yn, a)
			crow.append(_head_col(p).srgb_to_linear())
			var hv := _hair_line(p)
			p += Vector3(p.x * 0.07, 0.004 + maxf(p.y, 0.0) * 0.05, p.z * 0.06) * hv   # volume des cheveux
			row.append(c + p)
		grid.append(row)
		cols.append(crow)
	for iv in nv:
		var ra := grid[iv]
		var rb := grid[iv + 1]
		var ca := cols[iv]
		var cb := cols[iv + 1]
		for j in nu:
			st.set_color(cb[j + 1]); st.add_vertex(rb[j + 1])
			st.set_color(cb[j]); st.add_vertex(rb[j])
			st.set_color(ca[j]); st.add_vertex(ra[j])
			st.set_color(cb[j + 1]); st.add_vertex(rb[j + 1])
			st.set_color(ca[j]); st.add_vertex(ra[j])
			st.set_color(ca[j + 1]); st.add_vertex(ra[j + 1])
	# Oreilles : pavillon aplati, décollé vers l'arrière, entre l'arcade et la base du nez.
	var earc := func(y: float, a: float) -> Color:
		return (Color(0.74, 0.5, 0.41) if cos(a) * signf(y + 1.0) > -0.3 else Color(0.6, 0.4, 0.33)).srgb_to_linear()
	for sd in [-1.0, 1.0]:
		var bx := Basis(Vector3(0, 0, 1), -sd * 0.18) * Basis(Vector3(0, 1, 0), sd * 0.35)
		var ex := Transform3D(bx, c + Vector3(sd * 0.071, -0.006, 0.014))
		var ear := [Vector4(-0.034, 0.004, 0.007, 0.002), Vector4(-0.026, 0.009, 0.013, 0.0),
				Vector4(-0.008, 0.011, 0.018, 0.0), Vector4(0.012, 0.011, 0.02, 0.003),
				Vector4(0.027, 0.009, 0.016, 0.005), Vector4(0.035, 0.003, 0.008, 0.005)]
		var esc := func(_y: float, a: float) -> float: return 1.0 if cos(a) * sd > 0.0 else 0.55
		G.loft(st, ear, 10, ex, earc, esc, true)
	# Yeux : globes sombres (iris presque noir), un peu de blanc sur les côtés.
	for sd in [-1.0, 1.0]:
		var e0 := c + _head_pt(0.035, PI * 1.5 + sd * 0.36) + Vector3(0.0, -0.001, 0.0095)
		var segs := 10
		var rr := 0.0115
		for i in segs:
			for j in segs:
				var q := []
				for k in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
					var th2 := PI * float(k[0]) / segs
					var ph := TAU * float(k[1]) / segs
					q.append(Vector3(sin(th2) * cos(ph), cos(th2), sin(th2) * sin(ph)))
				for t in [[0, 1, 2], [0, 2, 3]]:
					for m in t:
						var dn: Vector3 = q[m]
						var irid := smoothstep(0.3, 0.6, -dn.z)
						var ec := C_SCLERA.lerp(C_EYE, irid)
						ec = ec.lerp(Color(0.12, 0.08, 0.06), smoothstep(0.12, 0.25, dn.y))      # cils
						ec = ec.lerp(Color(0.66, 0.48, 0.4), smoothstep(0.3, 0.42, dn.y))       # paupière
						ec = ec.lerp(Color(0.62, 0.46, 0.39), smoothstep(-0.45, -0.6, dn.y))    # paupière basse
						st.set_color(ec.srgb_to_linear())
						st.add_vertex(e0 + dn * rr)
	return _commit(st)


func _mesh_hand() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector4(-0.01, 0.026, 0.02, 0.0), Vector4(0.02, 0.04, 0.024, 0.0),
			Vector4(0.06, 0.047, 0.03, 0.004), Vector4(0.1, 0.042, 0.032, 0.008),
			Vector4(0.125, 0.02, 0.02, 0.01)]
	var col := func(y: float, a: float) -> Color:
		return C_PANEL if (sin(a) > 0.4 and y > 0.02) else Color(0.06, 0.06, 0.065)
	G.loft(st, rings, 10, Transform3D.IDENTITY, col, Callable(), true)
	return _commit(st)


## Chausson : construit le long de +Y (talon -> orteils) puis tourné : orteils vers -Z,
## semelle à y ≈ -0.08 sous la cheville (origine).
func _mesh_foot() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xf := Transform3D(Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0)),
			Vector3(0.0, 0.0, 0.07))
	var rings := [Vector4(0.0, 0.03, 0.03, -0.045), Vector4(0.02, 0.042, 0.045, -0.035),
			Vector4(0.07, 0.045, 0.07, -0.01), Vector4(0.12, 0.048, 0.05, -0.03),
			Vector4(0.18, 0.05, 0.035, -0.045), Vector4(0.24, 0.045, 0.025, -0.055),
			Vector4(0.27, 0.03, 0.018, -0.06), Vector4(0.285, 0.012, 0.01, -0.065)]
	var col := func(y: float, a: float) -> Color:
		if sin(a) < -0.65:
			return C_SOLE
		if y > 0.05 and y < 0.09:
			return C_PANEL
		return C_SUIT
	G.loft(st, rings, 12, xf, col, Callable(), true)
	return _commit(st)
