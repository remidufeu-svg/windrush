class_name Uphaul
extends Node3D
## Tire-veille (uphaul) : élastique gainé froncé, deux butées, sangle plate de prise, cordelettes
## tressées d'attache. Tendu entre la tête du wishbone (haut) et le pied de mât (bas), avec une
## physique simplifiée (cordon de Verlet) : légèrement mou, il fasèye avec la vitesse et ne
## traverse pas le fourreau du mât.
## Repère : celui du gréement (origine = pied de mât, +Y le long du mât, +Z vers l'arrière).

const UphaulBuild := preload("res://scripts/player/uphaul_build.gd")

const N := 16                      # noeuds de la physique
const SUB_DT := 1.0 / 120.0
const ITER := 6

const SHEATH_R := 0.0135           # rayon moyen de la gaine froncée
const CORD_R := 0.0038             # cordelette tressée
const TAPE_W := 0.026              # largeur de la sangle de prise
const TAPE_LEN := 0.19             # longueur de la sangle de prise (le long du brin)
const STOP_LEN := 0.040
const STOP_TOP_S := 0.075          # abscisse de la butée haute (m depuis le haut)
const STOP_BOT_S := 0.085          # distance de la butée basse au pied (m)
const FOOT_MAST_R := 0.0245       # boucle de cordelette au pied de mât (utilisée par sail_rig.gd)

## réglages
var slack := 0.012                 # longueur en plus de la distance entre les attaches (fraction)
var wind_k := 0.006               # poussée du vent apparent (+Z) : a = wind_k * v^2
var flutter_k := 0.09             # fasèyement latéral : a = flutter_k * v^2 * bruit
var damping := 1.6
var mast_clear := 0.006            # marge hors du fourreau
var ruffle := 1.0                  # 1 = froncé complet, 0 = gaine lisse
var lod := 0                       # 0 = joueur (maillage complet + logo), 1 = IA (maillage léger, sans logo)
var rebuild_period := 1.0 / 30.0   # pas de reconstruction du maillage (s)

var top_anchor := Vector3.ZERO     # attaches (repère du gréement)
var bottom_anchor := Vector3.ZERO
var down := Vector3.DOWN           # gravité vue du gréement
var speed := 0.0                   # vitesse (m/s), pilote le fasèyement
## Callable(y: float) -> Vector2 : (z de l'axe du mât, rayon du fourreau) à la hauteur y
var mast_fn: Callable = func(y: float) -> Vector2: return Vector2(1.05 * pow(clampf(y / 4.6, 0.0, 1.0), 2.9), 0.065)

var _p := PackedVector3Array()
var _q := PackedVector3Array()
var _rest := 0.1
var _t := 0.0
var _acc := 0.0
var _mi: MeshInstance3D
var _mat: StandardMaterial3D
const LOGO_LEN := 0.129                     # longueur du texte SHOTSAIL (Designer.otf, Label3D pixel_size 0.000465 = 12,9 cm)
var tape_mid := Transform3D.IDENTITY
var _tape_t := Vector3.DOWN     # repère de la sangle au milieu (pour la marque)
var min_clear := 9.0                     # plus petite distance corde-axe du mât moins le rayon (test)
var _length := 1.0
var _since := 0.0
var _built := PackedVector3Array()
var _label: Label3D
var async_build := true                   # 22 déc. : maillage construit dans un fil de travail (false = tout de suite, pour les bancs)
var _task := -1
var _job: RefCounted
var _job_since := 0.0
var _mats: Array[StandardMaterial3D] = []


func _init() -> void:
	name = "Uphaul"
	for k in ["sheath", "ribbon", "cord", "rubber"]:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.metallic = 0.0
		m.roughness = 1.0
		var base := "res://assets/uphaul/%s_" % k
		if ResourceLoader.exists(base + "albedo.png"):
			m.albedo_texture = load(base + "albedo.png")
			m.normal_enabled = true
			m.normal_texture = load(base + "normal.png")
			m.normal_scale = 2.6
			m.roughness_texture = load(base + "rough.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		else:
			m.albedo_color = Color(0.05, 0.05, 0.055)
			m.roughness = 0.8
		# 21 déc. : noir sur mât noir = invisible en jeu (remi) -> gaine et cordelette en gris clair, ruban noir
		if k == "sheath":
			m.albedo_color = Color(2.7, 2.65, 2.55)
		elif k == "cord":
			m.albedo_color = Color(2.4, 2.4, 2.4)
		m.rim_enabled = true
		m.rim = 0.1
		m.rim_tint = 0.4
		_mats.append(m)
	_mat = _mats[0]
	_mi = MeshInstance3D.new()
	_mi.name = "UphaulMesh"
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)


## Place les attaches et remet la corde au repos (arc doux vers l'avant, côté -Z).
func reset(top: Vector3, bottom: Vector3) -> void:
	top_anchor = top
	bottom_anchor = bottom
	_length = top.distance_to(bottom) * (1.0 + slack)
	_rest = _length / float(N - 1)
	_p.resize(N)
	_q.resize(N)
	var bow := sqrt(maxf(0.375 * _length * (_length - top.distance_to(bottom)), 0.0))
	for i in N:
		var u := float(i) / float(N - 1)
		var c := top.lerp(bottom, u) + Vector3(0.0, 0.0, -bow * 4.0 * u * (1.0 - u))
		_p[i] = c
		_q[i] = c
	rebuild_mesh()


func set_anchors(top: Vector3, bottom: Vector3) -> void:
	top_anchor = top
	bottom_anchor = bottom


func _noise(x: float) -> float:
	return 0.55 * sin(x) + 0.3 * sin(x * 2.31 + 1.7) + 0.15 * sin(x * 4.77 + 0.4)


## Avance la physique de dt secondes (sous-pas fixes) ; le maillage n'est refait que si un point a
## bougé de plus de 1,5 mm et au plus tous les `rebuild_period` (force = true : tout de suite).
func step(dt: float, rebuild := true, force := false) -> void:
	_poll()
	_acc += minf(dt, 0.05)
	_since += dt
	while _acc >= SUB_DT:
		_acc -= SUB_DT
		_substep(SUB_DT)
	if not rebuild:
		return
	if force or (_since >= maxf(rebuild_period, 0.05) and _moved()):   # 22 dec : 20 Hz max (le fil principal ne paie que l'envoi du maillage)
		rebuild_mesh(force)


func _moved() -> bool:
	if _built.size() != N:
		return true
	for i in N:
		if _p[i].distance_squared_to(_built[i]) > 2.25e-6:
			return true
	return false


func _substep(h: float) -> void:
	_t += h
	var v2 := speed * speed
	var fl_freq := 3.0 + 0.55 * speed
	for i in range(1, N - 1):
		var x := _p[i]
		var vel := (x - _q[i]) * maxf(1.0 - damping * h, 0.0)
		var a := down * 9.81 * 0.35                      # élastique léger : gravité très réduite
		a += Vector3(0.0, 0.0, wind_k * v2)                # le vent apparent plaque le brin sur le mât
		var ph := _t * fl_freq * TAU * 0.35 + float(i) * 1.9
		var fx := _noise(ph)
		var fz := _noise(ph * 0.83 + 3.1)
		a += Vector3(fx, 0.0, fz * 0.5) * flutter_k * v2 * (0.5 + 0.5 * sin(float(i) * 0.9))
		_q[i] = x
		_p[i] = x + vel + a * h * h
	_p[0] = top_anchor
	_p[N - 1] = bottom_anchor
	_q[0] = top_anchor
	_q[N - 1] = bottom_anchor
	for _it in ITER:
		for i in N - 1:
			var d := _p[i + 1] - _p[i]
			var l := d.length()
			if l < 1e-6:
				continue
			var k := (l - _rest) / l
			# la gaine ne se comprime pas mais s'étire un peu : correction moitié-moitié
			var w0 := 0.0 if i == 0 else 0.5
			var w1 := 0.0 if i == N - 2 else 0.5
			if i == 0:
				w1 = 1.0
			if i == N - 2:
				w0 = 1.0
			_p[i] += d * k * w0
			_p[i + 1] -= d * k * w1
		# raideur de flexion douce (la gaine n'est pas un fil)
		for i in range(1, N - 1):
			var mid := (_p[i - 1] + _p[i + 1]) * 0.5
			_p[i] = _p[i].lerp(mid, 0.03)
		for i in range(1, N - 1):
			_p[i] = _collide(_p[i])


## Pousse un point hors du fourreau du mât (cylindre incliné suivant le cintre).
func _collide(pt: Vector3) -> Vector3:
	var yy := clampf(pt.y, 0.0, 4.6)
	var m: Vector2 = mast_fn.call(yy)
	var axis := Vector3(0.0, pt.y, m.x)
	var d := Vector2(pt.x - axis.x, pt.z - axis.z)
	var rmin := m.y + mast_clear
	var dl := d.length()
	if dl < rmin:
		if dl < 1e-5:
			d = Vector2(0.0, -1.0)
			dl = 1.0
		d = d / dl * rmin
		return Vector3(axis.x + d.x, pt.y, axis.z + d.y)
	return pt


func nodes() -> PackedVector3Array:
	return _p


## Plus petite distance (axe du mât) moins le rayon du fourreau : doit rester >= 0.
func measure_clearance() -> float:
	var best := 9.0
	for i in N:
		var m: Vector2 = mast_fn.call(clampf(_p[i].y, 0.0, 4.6))
		var d := Vector2(_p[i].x, _p[i].z - m.x).length() - m.y
		best = minf(best, d)
	min_clear = minf(min_clear, best)
	return best


# ---------------------------------------------------------------------------
# Maillage (construit par uphaul_build.gd, dans un fil de travail)
# ---------------------------------------------------------------------------

## Demande une reconstruction du maillage. Normalement dans un fil de travail (le résultat arrive
## à l'image suivante) : une reconstruction coûtait 46 ms sur le fil principal. Si une construction
## tourne déjà, on n'en lance pas une autre (le prochain pas de reconstruction reprendra l'état courant).
## sync = true : tout de suite, sur le fil principal (bancs, tests).
func rebuild_mesh(sync := false) -> void:
	if _p.size() != N:
		return
	if _task != -1:
		if not sync:
			return
		_finish_job(true)
	_since = 0.0
	_built = _p.duplicate()
	var b := UphaulBuild.new()
	b.p = _p.duplicate()
	b.lod = lod
	b.ruffle = ruffle
	b.bottom_anchor = bottom_anchor
	if sync or not async_build:
		b.run()
		_apply(b)
		return
	_job = b
	_task = WorkerThreadPool.add_task(b.run, false, "uphaul_mesh")


func _poll() -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		_finish_job(false)


func _finish_job(_wait: bool) -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var b := _job
	_job = null
	if b != null:
		_apply(b)


func _apply(b: RefCounted) -> void:
	if b.arrays.size() != 4:
		return
	var mesh := ArrayMesh.new()
	for i in 4:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.arrays[i])
		mesh.surface_set_material(i, _mats[i])
	_mi.mesh = mesh
	tape_mid = b.tape_mid
	_tape_t = b.tape_t
	_place_logo()


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_job = null


func _place_logo() -> void:
	if _label == null:
		_label = Label3D.new()
		_label.name = "UphaulLogo"
		_label.text = "SHOTSAIL"
		_label.font_size = 48
		_label.pixel_size = 0.000465
		_label.offset = Vector2(0.0, -4.0)
		_label.outline_size = 0
		_label.shaded = true
		_label.double_sided = false
		_label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		_label.modulate = Color(0.92, 0.93, 0.95)
		_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ResourceLoader.exists("res://assets/fonts/Designer.otf"):
			_label.font = load("res://assets/fonts/Designer.otf")
		add_child(_label)
	_label.visible = lod == 0
	_label.transform = Transform3D(tape_mid.basis, tape_mid.origin + tape_mid.basis.z * 0.0048)
