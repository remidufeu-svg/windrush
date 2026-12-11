extends Node3D
## Fantôme : rejoue le meilleur run du joueur en RACE (par parcours) et en VITESSE (500 m).
## Créé par progress.gd. Enregistre le planchiste 10 fois par seconde pendant une tentative, et
## garde la tentative si elle bat le fantôme enregistré (user://ghosts/<clé>.ghost).
##
## Repère : les points sont stockés dans le repère du parcours (origine = ligne de départ ou
## porte du couloir, axe = vent ou couloir, côté du premier bord), donc le fantôme suit le
## parcours même si le vent a tourné ou si le parcours est en miroir.
## Points par échantillon : planche (centre, nez, dessus), voile (amure, tête, point d'écoute),
## tête du planchiste. Le fantôme est dessiné en silhouette translucide (ImmediateMesh).
## Désactivable dans Défis et records (progress.gd, ghost_on).

const DIR := "user://ghosts/"
const STEP := 0.1               # s entre deux échantillons
const NP := 7                   # points par échantillon
const STRIDE := 1 + NP * 3      # t + points
const HOLD_S := 2.5             # le fantôme reste visible après son arrivée
const COL := Color(0.78, 0.9, 1.0, 0.34)
const COL_LINE := Color(0.85, 0.94, 1.0, 0.6)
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
var _clock := 0.0
var _own_clock := false
var _ptr := 0
var _shown := false

var _mi: MeshInstance3D
var _im: ImmediateMesh
var _body: MeshInstance3D
var _label: Label3D

# suivi des modes
var _race_phase := ""
var _race_cd := 0.0
var _sr_phase := ""
var _sr_runs := 0

func _ready() -> void:
	_im = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.top_level = true
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	_mi.material_override = mat
	add_child(_mi)
	_body = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.16
	cap.height = 1.0
	cap.radial_segments = 10
	cap.rings = 3
	_body.mesh = cap
	_body.top_level = true
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = COL
	_body.material_override = bm
	add_child(_body)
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
	_mi.visible = on
	_body.visible = on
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
		_g_end = _rec[_rec.size() - STRIDE]
		_g_score = score
		_g_key = _key
		_save(_key)
		if main.hud != null and _kind == "race":
			main.hud.notify("Fantôme enregistré : votre meilleur temps", "info")
		elif main.hud != null:
			main.hud.notify("Fantôme enregistré : votre meilleur run", "info")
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
	f.store_var({"v": 1, "score": _g_score, "stride": STRIDE, "data": _g,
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
	if not (d is Dictionary) or int(d.get("stride", 0)) != STRIDE:
		return
	var data = d.get("data")
	if not (data is PackedFloat32Array) or data.size() < STRIDE * 2:
		return
	_g = data
	_g_end = _g[_g.size() - STRIDE]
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
	var b := i * STRIDE + 1 + k * 3
	return Vector3(_g[b], _g[b + 1], _g[b + 2])

func _frame_at(t: float) -> Array:
	@warning_ignore("integer_division")
	var n := _g.size() / STRIDE
	if n < 2:
		return []
	t = clampf(t, _g[0], _g_end)
	_ptr = clampi(_ptr, 0, n - 2)
	while _ptr > 0 and _g[_ptr * STRIDE] > t:
		_ptr -= 1
	while _ptr < n - 2 and _g[(_ptr + 1) * STRIDE] <= t:
		_ptr += 1
	var t0 := _g[_ptr * STRIDE]
	var t1 := _g[(_ptr + 1) * STRIDE]
	var k := clampf((t - t0) / maxf(t1 - t0, 1e-4), 0.0, 1.0)
	var out: Array = []
	for j in NP:
		out.append(_to_world(_pt(_ptr, j).lerp(_pt(_ptr + 1, j), k)))
	return out

## Temps du fantôme à une distance donnée le long du couloir (écart en vitesse).
func _ghost_time_at_u(u: float) -> float:
	@warning_ignore("integer_division")
	var n := _g.size() / STRIDE
	for i in range(1, n):
		var u1 := _g[i * STRIDE + 1]
		if u1 >= u:
			var u0 := _g[(i - 1) * STRIDE + 1]
			var k := clampf((u - u0) / maxf(u1 - u0, 1e-4), 0.0, 1.0)
			return lerpf(_g[(i - 1) * STRIDE], _g[i * STRIDE], k)
	return -1.0

func _draw_ghost() -> void:
	var want := enabled and _loaded_ok() and _g_key == _key and _clock <= _g_end + HOLD_S \
		and _clock >= _g[0] - 0.01
	if not want:
		if _shown:
			_show(false)
		return
	var f := _frame_at(_clock)
	if f.is_empty():
		_show(false)
		return
	# fondu à la fin
	var a := 1.0 - clampf((_clock - _g_end) / HOLD_S, 0.0, 1.0)
	var c := Color(COL, COL.a * a)
	var cl := Color(COL_LINE, COL_LINE.a * a)
	var o: Vector3 = f[0]
	var nose: Vector3 = f[1]
	var upp: Vector3 = f[2]
	var fw := (nose - o).normalized()
	var up := (upp - o)
	up = (up - fw * up.dot(fw)).normalized()
	var rt := fw.cross(up).normalized()
	var cam := get_viewport().get_camera_3d()
	var cam_p: Vector3 = cam.global_position if cam else o + Vector3(0, 5, 5)
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# planche : contour à 8 points (nez pointu, arrière carré), dessus et dessous
	var outline := [[1.25, 0.0], [0.85, 0.22], [0.2, 0.33], [-0.6, 0.3], [-1.05, 0.22],
		[-1.05, -0.22], [-0.6, -0.3], [0.2, -0.33], [0.85, -0.22]]
	var top: Array = []
	var bot: Array = []
	for q in outline:
		var b := o + fw * float(q[0]) + rt * float(q[1])
		top.append(b + up * 0.06)
		bot.append(b - up * 0.04)
	var ct := o + up * 0.06
	var cb := o - up * 0.04
	for i in top.size():
		var j := (i + 1) % top.size()
		_tri(ct, top[i], top[j], c)
		_tri(cb, bot[j], bot[i], c)
		_tri(top[i], bot[i], bot[j], c)
		_tri(top[i], bot[j], top[j], c)
	# voile : triangle amure / tête / point d'écoute, mât et wishbone en traits
	var tack: Vector3 = f[3]
	var head: Vector3 = f[4]
	var clew: Vector3 = f[5]
	_tri(tack, head, clew, c)
	_bar(tack, head, 0.035, cl, cam_p)
	var boom0 := tack.lerp(head, 0.3)
	_bar(boom0, clew, 0.03, cl, cam_p)
	_bar(tack, clew, 0.012, cl, cam_p)
	_bar(head, clew, 0.012, cl, cam_p)
	_im.surface_end()
	# corps : capsule des pieds à la tête
	var hd: Vector3 = f[6]
	var feet := o + up * 0.1 - fw * 0.35
	var axis := hd - feet
	var ln := axis.length()
	if ln > 0.3:
		var yb := axis / ln
		var xb := yb.cross(fw)
		if xb.length() < 0.1:
			xb = yb.cross(rt)
		xb = xb.normalized()
		var zb := xb.cross(yb).normalized()
		_body.global_transform = Transform3D(Basis(xb, yb * (ln / 1.0), zb), feet + axis * 0.5)
		(_body.material_override as StandardMaterial3D).albedo_color = c
	if not _shown:
		_show(true)
	_label.global_position = hd + Vector3(0, 0.7, 0)
	_label.modulate = Color(1, 1, 1, 0.85 * a)
	_label.text = _label_text()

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
	return _g.size() >= STRIDE * 2

func _tri(a: Vector3, b: Vector3, c2: Vector3, col: Color) -> void:
	_im.surface_set_color(col)
	_im.surface_add_vertex(a)
	_im.surface_set_color(col)
	_im.surface_add_vertex(b)
	_im.surface_set_color(col)
	_im.surface_add_vertex(c2)

## Trait épais (bande tournée vers la caméra).
func _bar(a: Vector3, b: Vector3, w: float, col: Color, cam_p: Vector3) -> void:
	var d := b - a
	var s := d.cross(cam_p - (a + b) * 0.5)
	if s.length() < 1e-5:
		return
	s = s.normalized() * w
	_tri(a - s, a + s, b + s, col)
	_tri(a - s, b + s, b - s, col)
