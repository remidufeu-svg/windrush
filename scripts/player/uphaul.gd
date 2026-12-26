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
var _h := SUB_DT                   # sous-pas en cours
const LUT_TOP := 4.6
const LUT_INV := 100.0             # points par mètre
var _lut_z := PackedFloat32Array()
var _lut_r := PackedFloat32Array()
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


## Avance la physique de dt secondes (sous-pas fixes) ; le maillage n'est refait que si un point a
## bougé de plus de 1,5 mm et au plus tous les `rebuild_period` (force = true : tout de suite).
func step(dt: float, rebuild := true, force := false) -> void:
	_poll()
	# perfs (26 déc.) : brin des adversaires en sous-pas deux fois plus longs, vus de plus de 5 m
	var h := SUB_DT if lod == 0 else SUB_DT * 2.0
	if h != _h:
		_h = h
		_q = _p.duplicate()
	_acc += minf(dt, 0.05)
	_since += dt
	while _acc >= h:
		_acc -= h
		_substep(h)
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


## perfs (26 déc.) : calcul en variables locales et fourreau lu dans une table au centimètre (_mast_table) ;
## l'ancienne version appelait mast_fn 84 fois par sous-pas, soit 1 ms par gréement et par image.
func _substep(h: float) -> void:
	if _lut_z.is_empty():
		_mast_table()
	_t += h
	var p := _p
	var q := _q
	var lut_z := _lut_z
	var lut_r := _lut_r
	var v2 := speed * speed
	var fl_freq := 3.0 + 0.55 * speed
	var h2 := h * h
	var keep := maxf(1.0 - damping * h, 0.0)
	var a0 := (down * 9.81 * 0.35 + Vector3(0.0, 0.0, wind_k * v2)) * h2   # élastique léger : gravité très réduite ; le vent apparent plaque le brin sur le mât
	var fk := flutter_k * v2 * h2
	var ph0 := _t * fl_freq * TAU * 0.35
	var last := N - 1
	for i in range(1, last):
		var x := p[i]
		var ph := ph0 + float(i) * 1.9
		var pz := ph * 0.83 + 3.1
		var fx := 0.55 * sin(ph) + 0.3 * sin(ph * 2.31 + 1.7) + 0.15 * sin(ph * 4.77 + 0.4)
		var fz := 0.55 * sin(pz) + 0.3 * sin(pz * 2.31 + 1.7) + 0.15 * sin(pz * 4.77 + 0.4)
		p[i] = x + (x - q[i]) * keep + a0 + Vector3(fx, 0.0, fz * 0.5) * (fk * (0.5 + 0.5 * sin(float(i) * 0.9)))
		q[i] = x
	p[0] = top_anchor
	p[last] = bottom_anchor
	q[0] = top_anchor
	q[last] = bottom_anchor
	for _it in ITER:
		# longueur : la gaine ne se comprime pas mais s'étire un peu, correction moitié-moitié (attaches fixes)
		var prev := p[0]
		for i in last:
			var nxt := p[i + 1]
			var d := nxt - prev
			var l := d.length()
			if l >= 1e-6:
				var c := d * ((l - _rest) / l)
				if i == 0:
					nxt -= c
				elif i == last - 1:
					prev += c
				else:
					c *= 0.5
					prev += c
					nxt -= c
				p[i] = prev
			prev = nxt
			p[i + 1] = nxt
		# raideur de flexion douce (la gaine n'est pas un fil)
		prev = p[0]
		var cur := p[1]
		for i in range(1, last):
			var nx := p[i + 1]
			cur = cur.lerp((prev + nx) * 0.5, 0.03)
			p[i] = cur
			prev = cur
			cur = nx
		# hors du fourreau du mât (cylindre incliné suivant le cintre)
		for i in range(1, last):
			var pt := p[i]
			var u := clampf(pt.y, 0.0, LUT_TOP) * LUT_INV
			var k := int(u)
			var f := u - k
			var az := lut_z[k] + (lut_z[k + 1] - lut_z[k]) * f
			var rmin := lut_r[k] + (lut_r[k + 1] - lut_r[k]) * f + mast_clear
			var dz := pt.z - az
			var dl := sqrt(pt.x * pt.x + dz * dz)
			if dl < rmin:
				if dl < 1e-5:
					p[i] = Vector3(0.0, pt.y, az - rmin)
				else:
					var g := rmin / dl
					p[i] = Vector3(pt.x * g, pt.y, az + dz * g)
	_p = p
	_q = q


## Axe du mât et rayon du fourreau tous les centimètres. À refaire si la voile change (mast_changed).
func _mast_table() -> void:
	var n := int(LUT_TOP * LUT_INV) + 2
	_lut_z.resize(n)
	_lut_r.resize(n)
	for k in n:
		var m: Vector2 = mast_fn.call(k / LUT_INV)
		_lut_z[k] = m.x
		_lut_r[k] = m.y


func mast_changed() -> void:
	_lut_z.clear()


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
