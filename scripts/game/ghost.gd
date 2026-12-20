extends Node3D
## Fantôme : rejoue le meilleur run du joueur en RACE (par parcours) et en VITESSE (500 m).
## Créé par progress.gd. Enregistre le planchiste 10 fois par seconde pendant une tentative, et
## garde la tentative si elle bat le fantôme enregistré (user://ghosts/<clé>.ghost).
##
## Repère : les points sont stockés dans le repère du parcours (origine = ligne de départ ou
## porte du couloir, axe = vent ou couloir, côté du premier bord), donc le fantôme suit le
## parcours même si le vent a tourné ou si le parcours est en miroir.
## Points par échantillon : planche (centre, nez, dessus), voile (amure, tête, point d'écoute),
## tête du planchiste. Le fantôme est une copie figée du vrai matériel du joueur (planche, gréement,
## voile) et du perso (pose cuite une fois), en translucide, recalée sur ces points : aucune physique,
## aucun calcul de voile ni d'IK, juste trois transformations par image.
## Au choix au lancement d'une course (Course normale / Course fantôme : progress.gd, ghost_on).

const DIR := "user://ghosts/"
const STEP := 0.1               # s entre deux échantillons
const NP := 9                   # points par échantillon (enregistrement)
const STRIDE := 1 + NP * 3      # t + points
const NP_V1 := 7                # anciens fantômes : sans l'eau sous la planche
## Points 7 et 8 (v2) : eau sous le centre de la planche et bout de la normale de l'eau. À la
## lecture, la trace horizontale est gardée mais la hauteur et l'assiette suivent les vagues
## actuelles (les vagues ne sont plus les mêmes qu'à l'enregistrement).
const HOLD_S := 2.5             # le fantôme reste visible après son arrivée
const COL := Color(0.72, 0.88, 1.0)
const SIDE_HYST := 0.08         # m : changement de côté du rider (amure) avec hystérésis
const LEAN_MAX := 0.6           # rad : inclinaison max du perso vers la tête enregistrée
const MS_TO_KTS := 1.0 / 0.514444

var main: Node
var enabled := true             # réglé par progress.gd (option Fantôme)

# tentative en cours
var _key := ""                  # "race_<parcours>" ou "speed"
var _kind := ""                 # race, speed
var _rec := PackedFloat32Array()
var _rec_on := false
var _next_t := -1e9
var _o := Vector2.ZERO          # origine du repère
var _ex := Vector2(1, 0)        # axe du repère
var _m := 1.0                   # miroir latéral (côté du premier bord)

# fantôme chargé
var _g := PackedFloat32Array()
var _g_end := 0.0
var _g_score := 0.0             # temps (course, plus petit = mieux) ou moyenne nds (vitesse)
var _g_key := ""
var _gnp := NP                  # points par échantillon du fantôme chargé
var _gst := STRIDE
var _clock := 0.0
var _own_clock := false
var _ptr := 0
var _shown := false

var _label: Label3D
var _mat: ShaderMaterial
# copie figée du joueur : planche (+ perso) dans le repère de la planche, gréement dans le repère
# de la voile (amure, tête, point d'écoute)
var _board_root: Node3D
var _rider_root: Node3D
var _sail_root: Node3D
var _snap_key := ""
var _snap_planing := false      # copie refaite une fois au planing (pose du perso plus belle)
var _h0_head := Vector3.ZERO    # tête du perso dans le repère de la planche, à la copie
var _s0_side := 1.0             # côté du perso à la copie (+1 = x local positif)
var _side := 1.0
var _pivot := Vector3(0, 0.1, 0.2)

# suivi des modes
var _race_phase := ""
var _race_cd := 0.0
var _sr_phase := ""
var _sr_runs := 0

const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(0.72, 0.88, 1.0);
uniform float fade = 1.0;
void fragment() {
	float fr = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	fr = fr * fr;
	ALBEDO = col * (0.55 + 0.45 * fr) + vec3(0.25) * fr;
	ALPHA = (0.2 + 0.45 * fr) * fade;
}
"""

func _ready() -> void:
	var sh := Shader.new()
	sh.code = GHOST_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("col", Vector3(COL.r, COL.g, COL.b))
	_board_root = Node3D.new()
	_board_root.top_level = true
	add_child(_board_root)
	_rider_root = Node3D.new()
	_board_root.add_child(_rider_root)
	_sail_root = Node3D.new()
	_sail_root.top_level = true
	add_child(_sail_root)
	_label = Label3D.new()
	_label.top_level = true
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0009
	_label.font = UITheme.font_hud(2)
	_label.font_size = 26
	_label.outline_size = 6
	_label.outline_modulate = Color(0, 0.02, 0.06, 0.55)
	_label.modulate = Color(1, 1, 1, 0.85)
	_label.no_depth_test = true
	add_child(_label)
	_show(false)

func _show(on: bool) -> void:
	_shown = on
	_board_root.visible = on
	_sail_root.visible = on
	_label.visible = on

# --- Boucle ----------------------------------------------------------------------

func tick(delta: float, playing: bool) -> void:
	if main == null:
		return
	if main.mode == "menu" or main.mode == "setup":
		_stop_rec()
		_race_phase = ""
		_sr_phase = ""
		_key = ""
		_show(false)
		return
	if not playing:
		return
	var dt := minf(delta, 0.05)
	if main.mode == "race" and main.race.active:
		_tick_race(dt)
	elif main.disc != null and main.disc.is_active() and main.disc.id == "speed":
		_tick_speed(dt)
	else:
		_stop_rec()
		_show(false)
		_race_phase = ""
		_sr_phase = ""
		_key = ""
		return
	_draw_ghost()

# --- Course ------------------------------------------------------------------------

func _tick_race(dt: float) -> void:
	var r = main.race
	var ph: String = r.phase
	# nouvelle tentative : départ ou recommencer (le compte à rebours repart)
	if ph == "prep" and (_race_phase != "prep" or r.countdown > _race_cd + 0.5):
		var hs: Array = r.headings
		var ex: Vector2 = (r._t as Vector2).normalized()
		var m := 1.0
		if not hs.is_empty():
			var lat := (hs[0] as Vector2).dot(Vector2(-ex.y, ex.x))
			m = -1.0 if lat < -0.05 else 1.0
		_begin("race", "race_" + str(r._course_key()), r.start_c, ex, m)
	_race_cd = r.countdown
	var t: float = -r.countdown if ph == "prep" else r.elapsed
	if _rec_on and ph != "finished":
		_sample(t)
	if ph == "finished" and _race_phase != "finished" and _rec_on:
		_sample(r.elapsed, true)
		_end(r.elapsed, r.elapsed < _g_score or _g_score <= 0.0 or _g_key != _key)
	_race_phase = ph
	# lecture : même horloge que la course ; après l'arrivée du joueur, horloge propre
	if ph == "finished":
		_clock += dt
	else:
		_clock = t

# --- Vitesse 500 m -----------------------------------------------------------------

func _tick_speed(dt: float) -> void:
	var sr = main.disc.speed
	var ph: String = sr.phase
	var ex: Vector2 = (sr.dir as Vector2).normalized()
	# repère du couloir (replacé à chaque départ de la discipline) ; côté du couloir par rapport
	# au vent : le fantôme garde sa voile du bon côté
	var to: Vector2 = Settings.wind_to_dir()
	var m := 1.0 if Vector2(-ex.y, ex.x).dot(to) >= 0.0 else -1.0
	_o = sr.a
	_ex = ex
	_m = m
	if _key != "speed":
		# entrée dans le mode : le fantôme attend à la porte de départ
		_kind = "speed"
		_key = "speed"
		_clock = 0.0
		_own_clock = false
		if _g_key != _key:
			_load(_key)
	if ph == "run" and _sr_phase != "run":
		_begin("speed", "speed", sr.a, ex, m)
		_sr_runs = sr.runs
		_own_clock = false
	if ph == "run":
		_clock = sr.t_run
		if _rec_on:
			_sample(sr.t_run)
	else:
		if _rec_on:
			if sr.runs > _sr_runs:
				# run terminé : moyenne meilleure que le fantôme ?
				var avg: float = sr.last_avg
				_sample(sr.t_run, true)
				_end(avg, avg > _g_score or _g_key != _key)
			else:
				_stop_rec()
			_own_clock = true
		if _own_clock:
			# après le run du joueur, le fantôme finit le sien puis revient attendre à la porte
			_clock += dt
			if _clock > _g_end + HOLD_S:
				_own_clock = false
				_clock = 0.0
		else:
			_clock = 0.0
	_sr_phase = ph
	_sr_runs = sr.runs

# --- Enregistrement --------------------------------------------------------------------

func _begin(kind: String, key: String, o: Vector2, ex: Vector2, m: float) -> void:
	_kind = kind
	_key = key
	_o = o
	_ex = ex
	_m = m
	_rec = PackedFloat32Array()
	_rec_on = true
	_next_t = -1e9
	_ptr = 0
	if _g_key != key:
		_load(key)

func _stop_rec() -> void:
	_rec_on = false
	_rec = PackedFloat32Array()

## score : temps de course (s) ou moyenne (nds). better : à garder.
func _end(score: float, better: bool) -> void:
	_rec_on = false
	if better and _rec.size() >= STRIDE * 5:
		_g = _rec
		_gnp = NP
		_gst = STRIDE
		_g_end = _rec[_rec.size() - STRIDE]
		_g_score = score
		_g_key = _key
		_save(_key)
		if main.hud != null and _kind == "race":
			main.hud.notify("Fantôme enregistré", "info")
		elif main.hud != null:
			main.hud.notify("Fantôme enregistré", "info")
	_rec = PackedFloat32Array()

func _sample(t: float, force: bool = false) -> void:
	if t < _next_t and not force:
		return
	_next_t = t + STEP
	var p = main.player
	if p == null or p.hull == null or p.rig == null:
		return
	var hb: Transform3D = p.hull.global_transform
	var pts: Array = [hb.origin, hb * Vector3(0, 0, -1.25), hb * Vector3(0, 0.6, 0)]
	var tri: PackedVector3Array = p.rig.sail_tri()
	for q in tri:
		pts.append(q)
	var head: Vector3 = hb * Vector3(0, 1.7, 0.3)
	if p.rider != null and p.rider.has_method("head_global"):
		head = p.rider.head_global()
	pts.append(head)
	# eau sous la planche et sa normale (au moment de l'enregistrement)
	var ws = p.get("_last_ws")
	var wv: Vector4 = ws if ws is Vector4 else main.waves.sample(hb.origin.x, hb.origin.z, main.time_s)
	var wp := Vector3(hb.origin.x, wv.x, hb.origin.z)
	pts.append(wp)
	pts.append(wp + Vector3(-wv.y, 1.0, -wv.z).normalized())
	_rec.append(t)
	for q in pts:
		var l := _to_local(q)
		_rec.append(l.x)
		_rec.append(l.y)
		_rec.append(l.z)

func _to_local(q: Vector3) -> Vector3:
	var d := Vector2(q.x, q.z) - _o
	var ey := Vector2(-_ex.y, _ex.x)
	return Vector3(d.dot(_ex), q.y, d.dot(ey) * _m)

func _to_world(l: Vector3) -> Vector3:
	var ey := Vector2(-_ex.y, _ex.x)
	var w := _o + _ex * l.x + ey * (l.z * _m)
	return Vector3(w.x, l.y, w.y)

# --- Fichiers -----------------------------------------------------------------------

static func _path(key: String) -> String:
	return DIR + key.validate_filename() + ".ghost"

func _save(key: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(_path(key), FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"v": 2, "score": _g_score, "stride": _gst, "data": _g,
		"date": Time.get_datetime_string_from_system()})
	f.close()

func _load(key: String) -> void:
	_g = PackedFloat32Array()
	_g_end = 0.0
	_g_score = 0.0
	_g_key = key
	var path := _path(key)
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var d = f.get_var()
	f.close()
	if not (d is Dictionary):
		return
	var st := int(d.get("stride", 0))
	if st != STRIDE and st != 1 + NP_V1 * 3:
		return
	var data = d.get("data")
	if not (data is PackedFloat32Array) or data.size() < st * 2:
		return
	_g = data
	_gst = st
	@warning_ignore("integer_division")
	_gnp = (st - 1) / 3
	_g_end = _g[_g.size() - st]
	_g_score = float(d.get("score", 0.0))

## Meilleur fantôme enregistré pour une clé (menu) : {score, date} ou {}.
static func info(key: String) -> Dictionary:
	var path := _path(key)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	f.close()
	return d if d is Dictionary else {}

# --- Lecture et dessin ----------------------------------------------------------------

func _pt(i: int, k: int) -> Vector3:
	var b := i * _gst + 1 + k * 3
	return Vector3(_g[b], _g[b + 1], _g[b + 2])

func _frame_at(t: float) -> Array:
	@warning_ignore("integer_division")
	var n := _g.size() / _gst
	if n < 2:
		return []
	t = clampf(t, _g[0], _g_end)
	_ptr = clampi(_ptr, 0, n - 2)
	while _ptr > 0 and _g[_ptr * _gst] > t:
		_ptr -= 1
	while _ptr < n - 2 and _g[(_ptr + 1) * _gst] <= t:
		_ptr += 1
	var t0 := _g[_ptr * _gst]
	var t1 := _g[(_ptr + 1) * _gst]
	var k := clampf((t - t0) / maxf(t1 - t0, 1e-4), 0.0, 1.0)
	var out: Array = []
	for j in _gnp:
		out.append(_to_world(_pt(_ptr, j).lerp(_pt(_ptr + 1, j), k)))
	return out

## Temps du fantôme à une distance donnée le long du couloir (écart en vitesse).
func _ghost_time_at_u(u: float) -> float:
	@warning_ignore("integer_division")
	var n := _g.size() / _gst
	for i in range(1, n):
		var u1 := _g[i * _gst + 1]
		if u1 >= u:
			var u0 := _g[(i - 1) * _gst + 1]
			var k := clampf((u - u0) / maxf(u1 - u0, 1e-4), 0.0, 1.0)
			return lerpf(_g[(i - 1) * _gst], _g[i * _gst], k)
	return -1.0

func _draw_ghost() -> void:
	var want := enabled and _loaded_ok() and _g_key == _key and _clock <= _g_end + HOLD_S \
		and _clock >= _g[0] - 0.01
	if not want:
		if _shown:
			_show(false)
		return
	_ensure_snapshot()
	if _snap_key == "":
		return
	var f := _frame_at(_clock)
	if f.is_empty():
		_show(false)
		return
	_fit_waves(f)
	# fondu à la fin
	var a := 1.0 - clampf((_clock - _g_end) / HOLD_S, 0.0, 1.0)
	_mat.set_shader_parameter("fade", a)
	var bt := _board_frame(f[0], f[1], f[2])
	# côté du perso (amure) : la tête enregistrée dit de quel côté de la planche il se tient
	var hl: Vector3 = bt.affine_inverse() * (f[6] as Vector3)
	if hl.x > SIDE_HYST:
		_side = 1.0
	elif hl.x < -SIDE_HYST:
		_side = -1.0
	var mirror := _side != _s0_side
	if mirror:
		bt.basis = bt.basis * Basis.from_scale(Vector3(-1, 1, 1))
		hl.x = -hl.x
	_board_root.global_transform = bt
	# perso : pivote autour des pieds pour que sa tête suive la tête enregistrée
	var v0 := _h0_head - _pivot
	var v1 := hl - _pivot
	var ax := v0.cross(v1)
	if ax.length() > 1e-4 and v0.length() > 0.3 and v1.length() > 0.3:
		var ang := minf(v0.angle_to(v1), LEAN_MAX)
		var rb := Basis(ax.normalized(), ang)
		_rider_root.transform = Transform3D(rb, _pivot - rb * _pivot)
	else:
		_rider_root.transform = Transform3D.IDENTITY
	# gréement : repère amure / tête / point d'écoute (creux de l'autre côté si miroir)
	var st := _sail_frame(f[3], f[4], f[5])
	if mirror:
		st.basis = st.basis * Basis.from_scale(Vector3(1, 1, -1))
	_sail_root.global_transform = st
	if not _shown:
		_show(true)
	_label.global_position = (f[6] as Vector3) + Vector3(0, 0.7, 0)
	_label.modulate = Color(1, 1, 1, 0.85 * a)
	_label.text = _label_text()

## Recale le fantôme sur les vagues actuelles : même trace horizontale, hauteur au-dessus de
## l'eau et assiette par rapport à l'eau conservées (un saut reste un saut). Une lecture de
## WaveField par image.
func _fit_waves(f: Array) -> void:
	if main.get("waves") == null:
		return
	var c: Vector3 = f[0]
	var w_rec: float
	var n0: Vector3
	if f.size() >= 9:
		w_rec = (f[7] as Vector3).y
		n0 = ((f[8] as Vector3) - (f[7] as Vector3)).normalized()
	else:
		# ancien fantôme : planche supposée posée sur l'eau, dessus de planche = normale
		w_rec = c.y
		n0 = ((f[2] as Vector3) - c).normalized()
	var ws: Vector4 = main.waves.sample(c.x, c.z, float(main.time_s))
	var n1 := Vector3(-ws.y, 1.0, -ws.z).normalized()
	var dy := ws.x - w_rec
	# en l'air, l'assiette ne suit plus l'eau
	var k := 1.0 - smoothstep(0.4, 2.0, c.y - w_rec)
	var q := Quaternion.IDENTITY
	if n0.dot(n1) < 0.99999 and k > 0.0:
		q = Quaternion.IDENTITY.slerp(Quaternion(n0, n1), k)
	for i in f.size():
		var pt: Vector3 = f[i]
		f[i] = c + q * (pt - c) + Vector3(0.0, dy, 0.0)

## Repère de la planche depuis centre / nez / dessus (= transform du hull du joueur).
static func _board_frame(o: Vector3, nose: Vector3, upp: Vector3) -> Transform3D:
	var fw := (nose - o).normalized()
	var up := upp - o
	up = (up - fw * up.dot(fw)).normalized()
	var rt := fw.cross(up).normalized()
	return Transform3D(Basis(rt, up, -fw), o)

## Repère de la voile : y le long du mât, x vers le point d'écoute, origine à l'amure.
static func _sail_frame(tack: Vector3, head: Vector3, clew: Vector3) -> Transform3D:
	var y := (head - tack).normalized()
	var x := clew - tack
	x = (x - y * x.dot(y)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), tack)

## Copie figée du matériel et du perso du joueur (une fois par équipement, refaite une fois au
## planing pour la pose). Maillages statiques partagés, voile et perso copiés (la voile du joueur
## est reconstruite chaque image, le perso est cuit depuis son squelette).
func _ensure_snapshot() -> void:
	var p = main.player
	if p == null or p.hull == null or p.rig == null:
		return
	var key := "%d_%d" % [p.board.get_instance_id() if p.board else 0, p.rig.get_instance_id()]
	var planed: bool = float(p.planing) > 0.6 and bool(p.hooked)
	if key == _snap_key and (_snap_planing or not planed):
		return
	if key != _snap_key:
		_snap_planing = false
	if planed:
		_snap_planing = true
	_snap_key = key
	for r: Node3D in [_rider_root, _sail_root]:
		for c in r.get_children():
			c.queue_free()
	for c in _board_root.get_children():
		if c != _rider_root:
			c.queue_free()
	var hb: Transform3D = p.hull.global_transform
	var b0 := _board_frame(hb.origin, hb * Vector3(0, 0, -1.25), hb * Vector3(0, 0.6, 0))
	var b0i := b0.affine_inverse()
	var tri: PackedVector3Array = p.rig.sail_tri()
	var s0i := _sail_frame(tri[0], tri[1], tri[2]).affine_inverse()
	var head: Vector3 = p.rider.head_global() if p.rider != null and p.rider.has_method("head_global") \
		else hb * Vector3(0, 1.7, 0.3)
	_h0_head = b0i * head
	_s0_side = 1.0 if _h0_head.x >= 0.0 else -1.0
	_side = _s0_side
	_pivot = Vector3(_h0_head.x * 0.4, 0.1, _h0_head.z)
	for n in p.hull.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var in_rig: bool = p.rig.is_ancestor_of(mi)
		var in_rider: bool = p.rider != null and p.rider.is_ancestor_of(mi)
		var mesh: Mesh = mi.mesh
		if mi.skin != null or not mi.skeleton.is_empty():
			mesh = mi.bake_mesh_from_current_skeleton_pose()
		elif in_rig:
			mesh = _copy_mesh(mi.mesh)
		if mesh == null:
			continue
		var g := MeshInstance3D.new()
		g.mesh = mesh
		g.material_override = _mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if in_rig:
			_sail_root.add_child(g)
			g.transform = s0i * mi.global_transform
		elif in_rider:
			_rider_root.add_child(g)
			g.transform = b0i * mi.global_transform
		else:
			_board_root.add_child(g)
			g.transform = b0i * mi.global_transform

## Copie des surfaces d'un maillage reconstruit en continu (voile, espars).
static func _copy_mesh(src: Mesh) -> Mesh:
	if not (src is ArrayMesh):
		return src
	var out := ArrayMesh.new()
	for i in src.get_surface_count():
		out.add_surface_from_arrays(src.surface_get_primitive_type(i), src.surface_get_arrays(i))
	return out

func _label_text() -> String:
	if _kind == "speed":
		var txt := "FANTÔME  ·  %s nds" % ("%.2f" % _g_score).replace(".", ",")
		var sr = main.disc.speed
		if sr.phase == "run":
			var u: float = sr.local(main.player.pos).x
			var gt := _ghost_time_at_u(u)
			if gt >= 0.0 and u > 20.0:
				var dd: float = float(sr.t_run) - gt
				txt += "  ·  %s s" % ("%+.1f" % dd).replace(".", ",")
		return txt
	var m := int(_g_score / 60.0)
	return "FANTÔME  ·  " + ("%d:%04.1f" % [m, _g_score - m * 60.0]).replace(".", ",")

func _loaded_ok() -> bool:
	return _g.size() >= _gst * 2
