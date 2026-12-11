class_name Race
extends Node3D
## Régate en SLALOM : tous les bords au portant ou au travers (TWA 100° à 135°), jamais plus
## près que 90° du vent. Départ au travers, bouées d'empannage qui descendent sous le vent en
## zigzag, ligne d'arrivée. Le parcours est posé selon le vent actuel au lancement, dans la
## baie, loin des falaises et à plus de 80 m des récifs.
##
## Phases : "prep" (compte à rebours 15 s), "ocs" (départ anticipé), "racing", "finished".
## `best_s` vaut 0 tant qu'aucun temps n'est enregistré pour ce parcours.
##
## Champs HUD ajoutés au contrat : `legs` (nombre de bords), `splits` (temps cumulés à chaque
## bouée franchie), `leg_times` (durée de chaque bord fini), `leg_best` (record perso de chaque
## bord, 0 si aucun), `points` (bonus d'empannages propres).

signal message(text: String, kind: String)
signal sound(name: String)

const PREP_S := 10.0
const LINE_HALF := 45.0           # lignes de départ et d'arrivée de 90 m
const GYBE_RADIUS := 50.0         # zone d'empannage autour d'une bouée
const MIN_DEPTH := 4.0
const REEF_CLEAR := 80.0          # distance mini bouée / récif
## Zone du parcours (Frénétrat : la baie ; Dakala : le lagon, via Terrain.race_area).
var PREFER := Vector2(0.0, -560.0)   # centre souhaité du parcours
var BAY_MIN := Vector2(-430.0, -1150.0)
var BAY_MAX := Vector2(430.0, -140.0)
const RECORDS := "user://records.cfg"
const BEEPS := [10.0, 5.0, 4.0, 3.0, 2.0, 1.0]
const ORANGE := Color(1.0, 0.4, 0.04)
const YELLOW_LINE := Color(1.0, 0.55, 0.1)
## Bords : angle au vent réel (TWA, degrés) et longueur de base (m). Le côté alterne à
## chaque empannage. Le premier bord est le départ au travers.
const LEGS := [[100.0, 260.0], [130.0, 230.0], [135.0, 230.0], [125.0, 210.0]]
const SCALES := [1.0, 0.9, 0.8, 0.7, 0.6, 0.5]
## Formats : "downwind" = Downwind Slalom (bouées en zigzag qui descendent sous le vent),
## "fig8" = Figure 8 Slalom (deux bouées alignées en travers du vent, on enchaîne des huit
## en empannant autour de chacune, départ et arrivée sur la ligne entre les deux).
## "classic" = régate classique (parcours banane) : départ en bas, une bouée au vent à
## contourner, une porte sous le vent (deux bouées, on passe entre), re-bouée au vent, arrivée
## au portant sur la ligne de départ.
const FORMATS := {"classic": "Régate classique", "downwind": "Downwind Slalom", "fig8": "Figure 8 Slalom"}
const CLASSIC_LEN := 340.0    # ligne de départ -> bouée au vent (m)
const GATE_UP := 70.0         # porte sous le vent : à 70 m au-dessus de la ligne
const GATE_HALF := 20.0       # porte de 40 m
const ROUND_RADIUS := 45.0
const MIN_BUOY_GAP := 30.0    # écart mini entre deux bouées du parcours (m)
const FIG8_GAP := 300.0       # distance entre les deux bouées du huit (m)
const FIG8_LAPS := 2          # tours (un tour = bouée B puis bouée A)
## Récifs de secours si main ne les expose pas : [x, z, rayon].
const REEFS_FALLBACK := [[-330.0, -400.0, 55.0], [190.0, -470.0, 50.0], [650.0, -1020.0, 60.0]]

var main = null
var format := "downwind"
var active := false
var phase := ""
var fin_t := 0.0           # temps depuis l'arrivée (écran de fin)
var _line_side := 0.0      # distance signée à la ligne active (> 0 : au-delà)
var _ocs_t := 0.0          # temps passé en départ volé (rappel sonore)
var countdown := 0.0
var elapsed := 0.0
var leg := 0                       # 0 = avant le départ ; k = bord k en cours (1..N)
var best_s := 0.0
var points := 0
var splits: Array = []             # temps cumulés aux bouées franchies
var leg_times: Array = []
var leg_best: Array = []

var start_c := Vector2(0.0, -500.0)    # centre de la ligne de départ
var finish_c := Vector2(0.0, -700.0)   # centre de la ligne d'arrivée
var gybe_marks: Array = []             # Vector2 des bouées d'empannage
var mark_kinds: Array = []             # "gybe" (empannage), "round" (bouée au vent), "gate" (porte)
var headings: Array = []               # Vector2 : cap de chaque bord
var leg_lens: Array = []
var course_len := 0.0
var _t := Vector2(1.0, 0.0)            # direction vers où souffle le vent
var _placed := false

var _buoys: Array = []                 # [{node, pos: Vector2, draft, up: Vector3, spin}]
var _prev_side := 0.0
var _prev_lat := 0.0
var _have_prev := false
var _last_pp := Vector2.ZERO
var _speed := 0.0
var _warned_line := false
# Suivi d'empannage.
var _in_zone := false
var _sweep := 0.0
@warning_ignore("unused_private_class_variable")
var _prev_ang := 0.0
var _downwind_seen := false
var _wrong_warned := false
var _entry_speed := 0.0
var _min_speed := 0.0
var _min_dist := 0.0


# --- API --------------------------------------------------------------------

func setup(m) -> void:
	main = m
	_build_buoys()
	_show_buoys(false)


func start(fmt: String = "") -> void:
	if FORMATS.has(fmt):
		format = fmt
	_placed = false
	_place_course()
	_load_best()
	active = true
	phase = "prep"
	countdown = PREP_S
	elapsed = 0.0
	leg = 0
	points = 0
	splits = []
	leg_times = []
	_have_prev = false
	_speed = 0.0
	_reset_gybe()
	_trk = new_tracker()
	_warned_line = false
	_hit.reset()
	_show_buoys(true)
	_update_buoys(0.0, true)
	sound.emit("horn")
	var how := "jibez à chaque bouée en descendant sous le vent"
	if format == "fig8":
		how = "%d tours en huit autour des deux bouées" % FIG8_LAPS
	elif format == "classic":
		how = "bouée au vent, porte sous le vent, bouée au vent, arrivée au portant"
	message.emit("%s : départ dans %d s, %s. Restez derrière la ligne." % [FORMATS[format], int(PREP_S), how], "info")


func stop() -> void:
	active = false
	phase = ""
	_show_buoys(false)
	_show_line(false)


func update(dt: float, player_pos: Vector3) -> void:
	if not active:
		return
	_update_buoys(dt, false)
	_collide(dt)
	var pp := Vector2(player_pos.x, player_pos.z)
	if _have_prev and dt > 0.0:
		_speed = lerpf(_speed, (pp - _last_pp).length() / dt, clampf(dt * 3.0, 0.0, 1.0))
	_last_pp = pp

	# Ligne active : départ (bord 0) ou arrivée (dernier bord).
	var n_legs := headings.size()
	var line_c := finish_c if leg == n_legs else start_c
	var h: Vector2 = headings[n_legs - 1] if leg == n_legs else headings[0]
	var side := (pp - line_c).dot(h)
	var lat := (pp - line_c).dot(Vector2(-h.y, h.x))
	_line_side = side
	if not _have_prev or (leg == n_legs and _prev_was_start()):
		_prev_side = side
		_prev_lat = lat

	match phase:
		"prep":
			var before := countdown
			countdown -= dt
			for th in BEEPS:
				if before > th and countdown <= th:
					sound.emit("beep")
			if before > 30.0 and countdown <= 30.0:
				message.emit("30 secondes", "info")
			if before > 10.0 and countdown <= 10.0:
				message.emit("10 secondes : lancez-vous au travers", "warn")
			if countdown <= 5.0 and side > 0.0 and not _warned_line:
				_warned_line = true
				message.emit("Attention : vous êtes au-delà de la ligne", "warn")
			if countdown <= 0.0:
				elapsed = -countdown
				countdown = 0.0
				sound.emit("horn")
				if side > 0.0:
					phase = "ocs"
					_ocs_t = 0.0
					# rappel individuel : pavillon X et second coup de corne
					message.emit("DÉPART VOLÉ (OCS) : repassez derrière la ligne", "bad")
					sound.emit("horn")
				else:
					phase = "racing"
					message.emit("Partez ! Franchissez la ligne", "good")
		"ocs":
			elapsed += dt
			_ocs_t += dt
			if fmod(_ocs_t, 6.0) < dt:
				sound.emit("beep")
			if side < 0.0:
				phase = "racing"
				message.emit("Départ réparé : franchissez la ligne", "info")
		"racing":
			elapsed += dt
			if leg == 0:
				if _crossed(side, lat):
					leg = 1
					splits.append(elapsed)
					message.emit("Départ ! Cap sur la bouée 1", "good")
			elif leg < n_legs:
				_track_mark(pp)
			elif _crossed(side, lat):
				_finish()
		"finished":
			fin_t += dt

	_prev_side = side
	_prev_lat = lat
	_have_prev = true
	_prev_line_is_start = leg != n_legs
	_update_line()


func get_spawn() -> Dictionary:
	if not _placed:
		_place_course()
	var h: Vector2 = headings[0]
	var s := start_c - h * 60.0
	# premier bord au près (parcours classique) : ne jamais partir face au vent, on se
	# place au travers, comme demandé par la procédure (« lancez-vous au travers »)
	var hy := h
	if h.dot(-_t.normalized()) > cos(deg_to_rad(70.0)):
		hy = _heading(_t, 90.0, 1.0)
	return {"pos": Vector3(s.x, 0.0, s.y), "yaw": atan2(-hy.x, -hy.y)}


func hud_data() -> Dictionary:
	var target := _target_point()
	var dv := target - _last_pp
	var brg := fposmod(rad_to_deg(atan2(dv.x, -dv.y)), 360.0)
	var n_legs := headings.size()
	var label := "Ligne de départ"
	if phase == "ocs":
		label = "Ligne de départ (repassez derrière)"
	elif phase == "finished":
		label = "Arrivée"
	elif phase == "racing" and leg >= 1 and leg < n_legs:
		match _kind(leg - 1):
			"round":
				label = "Bouée au vent (contournez-la)"
			"gate":
				label = "Porte sous le vent (passez entre les deux)"
			_:
				label = "Bouée %d (jibez)" % leg
	elif phase == "racing" and leg == n_legs:
		label = "Ligne d'arrivée"
	# type de la prochaine marque et côté où la laisser (-1 gauche, 1 droite, 0 au choix)
	var nk := "line"
	var side := 0
	var ga := Vector2.ZERO
	var gb := Vector2.ZERO
	if phase == "racing" and leg >= 1 and leg < n_legs:
		nk = _kind(leg - 1)
		side = mark_side(leg - 1)
		if nk == "gate":
			var gp := Vector2(-_t.y, _t.x) * GATE_HALF
			ga = gybe_marks[leg - 1] - gp
			gb = gybe_marks[leg - 1] + gp
	elif (phase == "racing" and leg == n_legs) or phase == "finished":
		nk = "finish"
	return {
		"next_kind": nk,
		"next_side": side,
		# contournement en cours (joueur) : 0 = pas encore dépassée, 1 = dépassée du bon côté,
		# il faut tourner maintenant ; round_wrong = laissée du mauvais côté
		"round_stage": int(_trk.get("stage", 0)) if int(_trk.get("k", -1)) == leg - 1 else 0,
		"round_wrong": bool(_trk.get("wrong", false)) and int(_trk.get("k", -1)) == leg - 1,
		"gate_a": ga,
		"gate_b": gb,
		"finish_xz": finish_c,
		"fin_t": fin_t,
		"format_name": str(FORMATS.get(format, "")),
		"active": active,
		"phase": phase,
		"countdown_s": countdown,
		"line_side": _line_side,
		"elapsed_s": elapsed,
		"next_mark": label,
		"next_xz": _target_point(),
		"next_dist": dv.length(),
		"next_bearing_deg": brg,
		"best_s": best_s,
		"leg": leg,
		"legs": n_legs,
		"splits": splits.duplicate(),
		"leg_times": leg_times.duplicate(),
		"leg_best": leg_best.duplicate(),
		"points": points,
	}


## Positions des bouées : bouées d'empannage 1..N-1, puis ligne de départ (2), puis
## ligne d'arrivée (2).
func mark_positions() -> Array:
	var out: Array = []
	for b in _buoys:
		var n: Node3D = b.node
		if n.is_inside_tree():
			out.append(n.global_position)
		else:
			out.append(Vector3(b.pos.x, 0.0, b.pos.y))
	return out


# --- Parcours -----------------------------------------------------------------

func _settings():
	var ml := Engine.get_main_loop() as SceneTree
	return ml.root.get_node_or_null("Settings") if ml != null else null


static func _heading(t: Vector2, twa_deg: float, s: float) -> Vector2:
	var p := Vector2(-t.y, t.x)
	var a := deg_to_rad(twa_deg)
	# Cap = direction d'où vient le vent tournée de TWA, d'un côté ou de l'autre.
	return (-t * cos(a) + p * s * sin(a)).normalized()


func _place_course() -> void:
	var st = _settings()
	if st != null:
		_t = st.wind_to_dir().normalized()
	var ra := Terrain.race_area(Vector2(0.0, -560.0), Vector2(-430.0, -1150.0), Vector2(430.0, -140.0))
	PREFER = ra[0]
	BAY_MIN = ra[1]
	BAY_MAX = ra[2]
	var reefs := _reefs()
	var cands: Array = []
	for ix in range(int(BAY_MIN.x) + 30, int(BAY_MAX.x) - 29, 40):
		for iz in range(int(BAY_MIN.y) + 50, int(BAY_MAX.y) - 58, 40):
			cands.append(Vector2(ix, iz))
	var found := false
	for sc in SCALES:
		for s0 in [1.0, -1.0]:
			var shp := _shape(sc, s0)
			var hs: Array = shp[0]
			var ls: Array = shp[1]
			var offs: Array = shp[2]
			var centroid := Vector2.ZERO
			for o in offs:
				centroid += o
			centroid /= offs.size()
			var sorted := cands.duplicate()
			sorted.sort_custom(func(a, b):
				return (a + centroid).distance_squared_to(PREFER) < (b + centroid).distance_squared_to(PREFER))
			for s in sorted:
				if _course_ok(s, hs, offs, reefs):
					_apply_course(s, hs, ls, offs)
					found = true
					break
			if found:
				break
		if found:
			break
	if not found:
		var shp := _shape(0.5, 1.0)
		_apply_course(Vector2(0.0, -600.0), shp[0], shp[1], shp[2])
		push_warning("Race : aucun parcours de slalom sûr trouvé, placement par défaut")
	_placed = true


## Forme du parcours selon le format : [caps des bords, longueurs, décalages des points depuis
## le départ]. sc = échelle (on rétrécit si ça ne rentre pas), s0 = côté du premier bord.
func _shape(sc: float, s0: float) -> Array:
	var hs: Array = []
	var ls: Array = []
	var offs: Array = [Vector2.ZERO]
	if format == "classic":
		var up := -_t
		var w := up * CLASSIC_LEN * maxf(sc, 0.6)
		var g := up * GATE_UP
		var pts := [w, g, w, Vector2.ZERO]
		var prev := Vector2.ZERO
		for q in pts:
			var d: Vector2 = q - prev
			hs.append(d.normalized())
			ls.append(d.length())
			offs.append(q)
			prev = q
		return [hs, ls, offs]
	if format == "fig8":
		# travers pur dans les deux sens ; départ au milieu, cap sur B, puis A, B, A... et
		# retour sur la ligne du milieu dans le sens du départ
		var p := _heading(_t, 90.0, s0)
		var gap := FIG8_GAP * sc
		var b := p * gap * 0.5
		var a := -p * gap * 0.5
		var pts: Array = []
		for i in FIG8_LAPS:
			pts.append(b)
			pts.append(a)
		pts.append(Vector2.ZERO)
		var prev := Vector2.ZERO
		for q in pts:
			var d: Vector2 = q - prev
			hs.append(d.normalized())
			ls.append(d.length())
			offs.append(q)
			prev = q
		return [hs, ls, offs]
	var side: float = s0
	for lg in LEGS:
		hs.append(_heading(_t, lg[0], side))
		ls.append(lg[1] * sc)
		side = -side
	var acc := Vector2.ZERO
	for k in hs.size():
		acc += hs[k] * ls[k]
		offs.append(acc)
	return [hs, ls, offs]


func _apply_course(s: Vector2, hs: Array, ls: Array, offs: Array) -> void:
	start_c = s
	headings = hs
	leg_lens = ls
	course_len = 0.0
	for l in ls:
		course_len += l
	gybe_marks = []
	mark_kinds = []
	for k in range(1, offs.size() - 1):
		gybe_marks.append(s + offs[k])
		mark_kinds.append("gybe")
	if format == "classic":
		mark_kinds = ["round", "gate", "round"]
	finish_c = s + offs[-1]
	_build_buoys()


func _depth(v: Vector2) -> float:
	if main == null:
		return 100.0
	var t = main.get("terrain")
	if t == null:
		return 100.0
	return t.depth_at(v.x, v.y)


## Récifs : main.reefs si présent (Vector2/Vector3 ou {pos|center, radius}), sinon la liste
## de secours. Renvoie des Vector3(x, z, rayon).
func _reefs() -> Array:
	var out: Array = []
	var src = main.get("reefs") if main != null else null
	if src == null:
		var t = main.get("terrain") if main != null else null
		if t != null:
			src = t.get("reefs")
			# Constante de classe Terrain.REEFS : Vector4(x, z, rayon, profondeur du plateau).
			if src == null and t.get_script() != null:
				src = t.get_script().get_script_constant_map().get("REEFS")
	if not (src is Array):
		src = REEFS_FALLBACK
	for r in src:
		if r is Vector4:
			out.append(Vector3(r.x, r.y, r.z))
		elif r is Vector3:
			out.append(Vector3(r.x, r.z, 25.0))
		elif r is Vector2:
			out.append(Vector3(r.x, r.y, 25.0))
		elif r is Array and r.size() >= 2:
			out.append(Vector3(r[0], r[1], r[2] if r.size() > 2 else 25.0))
		elif r is Dictionary:
			var p = r.get("pos", r.get("center", Vector3.ZERO))
			var rad: float = r.get("radius", 25.0)
			if p is Vector3:
				out.append(Vector3(p.x, p.z, rad))
			elif p is Vector2:
				out.append(Vector3(p.x, p.y, rad))
	return out


func _in_bay(v: Vector2) -> bool:
	return v.x >= BAY_MIN.x and v.x <= BAY_MAX.x and v.y >= BAY_MIN.y and v.y <= BAY_MAX.y


func _clear_of_reefs(v: Vector2, reefs: Array, clear: float) -> bool:
	for r in reefs:
		if v.distance_to(Vector2(r.x, r.y)) < clear + r.z:
			return false
	return true


func _course_ok(s: Vector2, hs: Array, offs: Array, reefs: Array) -> bool:
	# Bouées (empannage et lignes) : dans la baie, eau profonde autour, loin des récifs.
	var marks: Array = []
	for k in range(1, offs.size() - 1):
		marks.append(s + offs[k])
	var h0: Vector2 = hs[0]
	var hl: Vector2 = hs[-1]
	var f: Vector2 = s + offs[-1]
	var line_pts := [s + Vector2(-h0.y, h0.x) * LINE_HALF, s - Vector2(-h0.y, h0.x) * LINE_HALF,
		f + Vector2(-hl.y, hl.x) * LINE_HALF, f - Vector2(-hl.y, hl.x) * LINE_HALF]
	for m in marks + line_pts:
		if not _in_bay(m) or not _clear_of_reefs(m, reefs, REEF_CLEAR):
			return false
	for m in marks:
		for c in [m, m + Vector2(40, 0), m - Vector2(40, 0), m + Vector2(0, 40), m - Vector2(0, 40)]:
			if _depth(c) <= MIN_DEPTH:
				return false
	for m in line_pts:
		if _depth(m) <= MIN_DEPTH:
			return false
	# Bords : eau profonde sur la route et à 30 m de part et d'autre, pas de récif à < 40 m.
	for k in hs.size():
		var a: Vector2 = s + offs[k]
		var b: Vector2 = s + offs[k + 1]
		var h: Vector2 = hs[k]
		var p := Vector2(-h.y, h.x) * 30.0
		var steps := maxi(2, int(a.distance_to(b) / 25.0))
		for i in range(0, steps + 1):
			var c := a.lerp(b, float(i) / steps)
			if _depth(c) <= MIN_DEPTH or _depth(c + p) <= MIN_DEPTH or _depth(c - p) <= MIN_DEPTH:
				return false
			if not _clear_of_reefs(c, reefs, 40.0):
				return false
	# Bouées bien espacées (pas de bouées collées qui se touchent).
	var bp := _buoy_points(s, hs, offs)
	for i in bp.size():
		for j in range(i + 1, bp.size()):
			if (bp[i] as Vector2).distance_to(bp[j]) < MIN_BUOY_GAP:
				return false
	# Mise à l'eau derrière la ligne de départ.
	return _depth(s - h0 * 60.0) > 2.0


static func _near_any(pts: Array, v: Vector2, r: float) -> bool:
	for q: Vector2 in pts:
		if q.distance_to(v) < r:
			return true
	return false


## Positions de toutes les bouées d'un parcours candidat (même logique que _build_buoys).
func _buoy_points(s: Vector2, hs: Array, offs: Array) -> Array:
	var out: Array = []
	for k in range(1, offs.size() - 1):
		var m: Vector2 = s + offs[k]
		if format == "classic" and k == 2:
			var gp := Vector2(-_t.y, _t.x) * GATE_HALF
			out.append(m - gp)
			out.append(m + gp)
		elif not _near_any(out, m, 4.0):
			out.append(m)   # bouée reprise par un autre bord : une seule bouée
	var h0: Vector2 = hs[0]
	var hl: Vector2 = hs[-1]
	var p0 := Vector2(-h0.y, h0.x) * LINE_HALF
	var pl := Vector2(-hl.y, hl.x) * LINE_HALF
	var f: Vector2 = s + offs[-1]
	out.append(s - p0)
	out.append(s + p0)
	for fp: Vector2 in [f - pl, f + pl]:
		if fp.distance_to(s - p0) > 4.0 and fp.distance_to(s + p0) > 4.0:
			out.append(fp)
	return out


func _target_point() -> Vector2:
	if phase == "racing" and leg >= 1 and leg <= gybe_marks.size():
		return gybe_marks[leg - 1]
	if phase == "racing" and leg == headings.size():
		return finish_c
	if phase == "finished":
		return finish_c
	return start_c


# --- Franchissements et empannages ---------------------------------------------------

var _prev_line_is_start := true

func _prev_was_start() -> bool:
	return _prev_line_is_start


## Vrai si la planche vient de franchir la ligne active dans le sens du bord, entre ses bouées.
func _crossed(side: float, lat: float) -> bool:
	if not _have_prev:
		return false
	if not (_prev_side < 0.0 and side >= 0.0):
		return false
	var t := _prev_side / (_prev_side - side) if absf(_prev_side - side) > 1e-6 else 0.0
	return absf(lerpf(_prev_lat, lat, t)) <= LINE_HALF + 3.0


func _reset_gybe() -> void:
	_in_zone = false
	_sweep = 0.0
	_downwind_seen = false
	_wrong_warned = false
	_min_speed = 999.0
	_min_dist = 999.0


func _kind(k: int) -> String:
	return str(mark_kinds[k]) if k >= 0 and k < mark_kinds.size() else "gybe"


## Contournement des bouées, même règle pour le joueur et les IA (voir new_tracker/track_mark).
## Une bouée (empannage ou bouée au vent) est validée en deux temps, en la gardant toujours du
## côté indiqué par mark_side(k) :
##   1) on dépasse la bouée dans le sens du bord d'arrivée (ligne perpendiculaire au cap h_in
##      passant par la bouée), la bouée du bon côté ;
##   2) on repart dans le sens du bord suivant (ligne perpendiculaire à h_out), toujours la
##      bouée du bon côté. Passer tout droit à côté, ou la laisser du mauvais côté, ne compte pas.
## Porte : on passe entre les deux bouées en descendant sous le vent.
const ROUND_LAT := 90.0       # écart latéral maxi à la bouée au moment des passages (m)

var _trk := {}

## Côté où laisser la bouée k : 1 = à droite (virage à droite), -1 = à gauche.
func mark_side(k: int) -> int:
	if k < 0 or k >= gybe_marks.size():
		return 0
	if _kind(k) == "gate":
		return 0
	if _kind(k) == "round":
		return -1   # bouée au vent laissée à gauche (bâbord), comme en régate
	if format == "fig8":
		return 1 if k % 2 == 0 else -1
	var h_in: Vector2 = headings[k]
	var h_out: Vector2 = headings[k + 1] if k + 1 < headings.size() else h_in
	var c := h_in.x * h_out.y - h_in.y * h_out.x
	if absf(c) < 0.05:
		c = h_in.x * _t.y - h_in.y * _t.x
	return 1 if c > 0.0 else -1

## État de suivi d'un concurrent (un par IA, un pour le joueur).
static func new_tracker() -> Dictionary:
	return {"k": -1, "stage": 0, "pa": 0.0, "pb": 0.0, "have": false, "wrong": false}

## Avance le suivi du concurrent en pp pour la bouée k ; true quand la bouée est validée.
## Le tracker est remis à zéro tout seul quand k change.
func track_mark(trk: Dictionary, k: int, pp: Vector2) -> bool:
	if k < 0 or k >= gybe_marks.size():
		return false
	if int(trk.get("k", -1)) != k:
		trk.merge(new_tracker(), true)
		trk.k = k
	var m: Vector2 = gybe_marks[k]
	var rel := pp - m
	if _kind(k) == "gate":
		var sd := rel.dot(_t)
		var lat := rel.dot(Vector2(-_t.y, _t.x))
		var ok: bool = trk.have and float(trk.pa) < 0.0 and sd >= 0.0 and absf(lat) <= GATE_HALF + 3.0
		trk.pa = sd
		trk.have = true
		return ok
	var s := float(mark_side(k))
	var h_in: Vector2 = headings[k]
	var h_out: Vector2 = headings[k + 1] if k + 1 < headings.size() else -h_in
	var a := rel.dot(h_in)
	var b := rel.dot(h_out)
	# latéral : > 0 quand la bouée est du bon côté du concurrent
	var lat_in := -rel.dot(Vector2(-h_in.y, h_in.x)) * s
	var lat_out := -rel.dot(Vector2(-h_out.y, h_out.x)) * s
	var done := false
	if trk.have:
		if int(trk.stage) == 0 and float(trk.pa) < 0.0 and a >= 0.0:
			if lat_in > 0.0 and lat_in < ROUND_LAT:
				trk.stage = 1
				trk.wrong = false
			elif lat_in < 0.0 and absf(lat_in) < ROUND_LAT:
				trk.wrong = true
		elif int(trk.stage) == 1 and float(trk.pb) < 0.0 and b >= 0.0:
			if lat_out > 0.0 and lat_out < ROUND_LAT:
				done = true
			elif absf(lat_out) < ROUND_LAT:
				trk.wrong = true
	trk.pa = a
	trk.pb = b
	trk.have = true
	return done

func _track_mark(pp: Vector2) -> void:
	var k := leg - 1
	var stage0 := int(_trk.get("stage", 0)) if int(_trk.get("k", -1)) == k else 0
	var done := track_mark(_trk, k, pp)
	# statistiques d'empannage pour le bonus (vitesse gardée, serré à la bouée)
	var dist := pp.distance_to(gybe_marks[k])
	if int(_trk.stage) == 1:
		if stage0 == 0:
			_entry_speed = _speed
			_min_speed = _speed
			_min_dist = dist
		_min_speed = minf(_min_speed, _speed)
		_min_dist = minf(_min_dist, dist)
	if bool(_trk.get("wrong", false)) and not _wrong_warned:
		_wrong_warned = true
		var sd := mark_side(k)
		message.emit("Mauvais côté : laissez la bouée à %s et faites-en le tour" % ("droite" if sd > 0 else "gauche"), "warn")
	if done:
		_mark_done(k)


func _mark_done(k: int) -> void:
	splits.append(elapsed)
	var lt: float = splits[-1] - splits[-2]
	leg_times.append(lt)
	var txt := "Bouée %d : %s · bord %s" % [k + 1, _fmt(elapsed), _fmt(lt)]
	var kind := "good"
	if k < leg_best.size() and (leg_best[k] <= 0.0 or lt < leg_best[k]):
		if leg_best[k] > 0.0:
			txt += " (record perso, %s s)" % _fmt_delta(lt - leg_best[k])
		else:
			txt += " (record perso)"
		leg_best[k] = lt
		_save_best()
	elif k < leg_best.size():
		txt += " (%s s)" % _fmt_delta(lt - leg_best[k])
	message.emit(txt, kind)
	sound.emit("beep")
	# Empannage propre : vitesse gardée, pas d'arrêt, serré à la bouée.
	var keep := _speed / maxf(_entry_speed, 0.1)
	if _kind(k) == "gybe" and _entry_speed > 5.0 and _min_speed > 3.5 and keep > 0.7:
		var bonus := 100
		if keep > 0.85:
			bonus += 50
		if _min_dist < 20.0:
			bonus += 50
		points += bonus
		message.emit("+%d jibe propre" % bonus, "trick")
	leg += 1
	_reset_gybe()
	_trk = new_tracker()
	if leg == headings.size():
		message.emit("Dernier bord : cap sur l'arrivée", "info")
	else:
		match _kind(leg - 1):
			"round":
				message.emit("Cap sur la bouée au vent : remontez en tirant des bords", "info")
			"gate":
				message.emit("Cap sur la porte sous le vent", "info")
			_:
				message.emit("Cap sur la bouée %d" % leg, "info")


func _finish() -> void:
	phase = "finished"
	fin_t = 0.0
	splits.append(elapsed)
	leg_times.append(splits[-1] - splits[-2])
	var k := leg_times.size() - 1
	if k < leg_best.size() and (leg_best[k] <= 0.0 or leg_times[k] < leg_best[k]):
		leg_best[k] = leg_times[k]
	sound.emit("horn")
	var txt := "Arrivée ! Temps : %s" % _fmt(elapsed)
	if points > 0:
		txt += " · %d points" % points
	if best_s <= 0.0 or elapsed < best_s:
		var had := best_s > 0.0
		best_s = elapsed
		message.emit(txt, "good")
		message.emit("Nouveau record !" if had else "Premier temps enregistré", "trick")
	else:
		message.emit(txt + " (record : %s)" % _fmt(best_s), "good")
	_save_best()


static func _fmt(t: float) -> String:
	var m := int(t / 60.0)
	var s := t - m * 60.0
	return ("%d:%04.1f" % [m, s]).replace(".", ",")


static func _fmt_delta(d: float) -> String:
	return ("%+.1f" % d).replace(".", ",")


## Clé de record : les temps ne se comparent que sur un parcours de même longueur.
func _course_key() -> String:
	var pre: String = {"fig8": "fig8", "classic": "banane"}.get(format, "slalom")
	return "%s_%d" % [pre, int(round(course_len / 10.0) * 10.0)]


func _load_best() -> void:
	best_s = 0.0
	leg_best = []
	for i in headings.size():
		leg_best.append(0.0)
	var c := ConfigFile.new()
	if c.load(RECORDS) != OK:
		return
	var sec := _course_key()
	best_s = float(c.get_value(sec, "best_s", 0.0))
	for i in headings.size():
		leg_best[i] = float(c.get_value(sec, "leg%d" % (i + 1), 0.0))


func _save_best() -> void:
	var c := ConfigFile.new()
	c.load(RECORDS)
	var sec := _course_key()
	if best_s > 0.0:
		c.set_value(sec, "best_s", best_s)
	for i in leg_best.size():
		if leg_best[i] > 0.0:
			c.set_value(sec, "leg%d" % (i + 1), leg_best[i])
	c.set_value(sec, "date", Time.get_datetime_string_from_system())
	c.save(RECORDS)


# --- Bouées ---------------------------------------------------------------------------

var _mat: ShaderMaterial
var _band_mat: ShaderMaterial
var _mark_mesh: ArrayMesh
var _line_mesh: ArrayMesh
var _logo_mesh: QuadMesh
var _handle_mat: StandardMaterial3D
const MARK_YELLOW := Color(1.0, 0.82, 0.02)


func _make_meshes() -> void:
	if _mat != null:
		return
	# PVC gonflable jaune brillant, très peu marqué (shaders/buoy_paint.gdshader)
	_mat = Props._paint(MARK_YELLOW, 0.16, 0.18, 5.0, 0.0)
	_band_mat = _mat
	_handle_mat = StandardMaterial3D.new()
	_handle_mat.albedo_color = Color(0.82, 0.66, 0.02)
	_handle_mat.roughness = 0.35
	# Bouées de parcours gonflables : cube aux arêtes très arrondies, plis de soudure en haut
	# et en bas. Empannages : 1,5 m de large, 1,6 m de haut ; ligne : 1,15 m x 1,25 m.
	_mark_mesh = inflatable_mesh(0.75, 0.8)
	_line_mesh = inflatable_mesh(0.58, 0.62)
	# logo ZEPHAL (marque inventée), imprimé sur le PVC : quad 2:1 posé sur chaque face
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 0.5)
	var lm := StandardMaterial3D.new()
	lm.albedo_texture = load("res://assets/decals/zephal_logo.png")
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	lm.alpha_scissor_threshold = 0.5
	lm.roughness = 0.2
	lm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	qm.material = lm
	_logo_mesh = qm


## Coussin gonflable : section en carré arrondi (superellipse) et profil vertical arrondi,
## plis radiaux près des soudures du haut et du bas, couture verticale au milieu des faces.
## Origine au centre du volume.
static func inflatable_mesh(half_w: float, half_h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 72
	var rings := 30
	var n_plan := 3.4
	var m_prof := 4.6
	for j in rings + 1:
		var phi := lerpf(-PI * 0.5, PI * 0.5, float(j) / rings)
		var cp := cos(phi)
		var sp := sin(phi)
		var pr := pow(absf(cp), 2.0 / m_prof)
		var py := signf(sp) * pow(absf(sp), 2.0 / m_prof)
		for i in seg + 1:
			var th := TAU * float(i) / seg
			var ct := cos(th)
			var s_t := sin(th)
			var rp := 1.0 / pow(pow(absf(ct), n_plan) + pow(absf(s_t), n_plan), 1.0 / n_plan)
			var r := rp * pr
			# plis de soudure : ondulations radiales qui s'effacent vers le milieu
			var edge := smoothstep(0.55, 0.92, absf(py)) * (1.0 - smoothstep(0.97, 1.0, absf(py)))
			r *= 1.0 - edge * (0.018 + 0.012 * sin(th * 31.0 + py * 3.0)) * (0.6 + 0.4 * sin(th * 9.0))
			# couture verticale (soudure) au milieu de chaque face : léger creux
			var face := absf(sin(th * 2.0))
			r *= 1.0 - 0.012 * smoothstep(0.985, 1.0, 1.0 - face) * (1.0 - edge)
			# face légèrement bombée sous la pression
			r *= 1.0 + 0.025 * (1.0 - absf(py)) * pow(absf(sin(th * 2.0)), 0.5)
			st.set_uv(Vector2(float(i) / seg, float(j) / rings))
			st.add_vertex(Vector3(ct * r * half_w, py * half_h, s_t * r * half_w))
	for j in rings:
		for i in seg:
			var a := j * (seg + 1) + i
			var b := a + seg + 1
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b + 1)
			st.add_index(b)
	st.generate_normals()
	return st.commit()


## (Re)crée les bouées pour le parcours courant : empannages, ligne de départ, arrivée.
func _build_buoys() -> void:
	_make_meshes()
	var want: Array = []   # [nom, cylindre?, pos]
	for k in gybe_marks.size():
		if _kind(k) == "gate":
			var gp := Vector2(-_t.y, _t.x) * GATE_HALF
			want.append(["PorteA%d" % (k + 1), true, gybe_marks[k] - gp])
			want.append(["PorteB%d" % (k + 1), true, gybe_marks[k] + gp])
		else:
			# même bouée reprise par un autre bord (bouée au vent du parcours classique) : une seule
			var dup := false
			for w0: Array in want:
				if (w0[2] as Vector2).distance_to(gybe_marks[k]) < 4.0:
					dup = true
			if not dup:
				want.append(["Empannage%d" % (k + 1), true, gybe_marks[k]])
	if not headings.is_empty():
		var h0: Vector2 = headings[0]
		var hl: Vector2 = headings[-1]
		var p0 := Vector2(-h0.y, h0.x) * LINE_HALF
		var pl := Vector2(-hl.y, hl.x) * LINE_HALF
		want.append(["DepartA", false, start_c - p0])
		want.append(["DepartB", false, start_c + p0])
		# arrivée sur la ligne de départ (même bouées) : pas de doublon superposé
		for fw: Array in [["ArriveeA", finish_c - pl], ["ArriveeB", finish_c + pl]]:
			var fp: Vector2 = fw[1]
			if fp.distance_to(start_c - p0) > 4.0 and fp.distance_to(start_c + p0) > 4.0:
				want.append([fw[0], false, fp])
	var vis := active
	for b in _buoys:
		b.node.queue_free()
	_buoys.clear()
	for w in want:
		if w[1]:
			_add_buoy(w[0], _mark_mesh, 0.75, 0.8, 0.42, w[2])
		else:
			_add_buoy(w[0], _line_mesh, 0.58, 0.62, 0.32, w[2])
	_show_buoys(vis)


func _add_buoy(n: String, body: Mesh, half_w: float, half_h: float, draft: float, pos: Vector2) -> void:
	var root := Node3D.new()
	root.name = n
	root.top_level = true
	var mi := MeshInstance3D.new()
	mi.mesh = body
	mi.position.y = half_h
	mi.material_override = _mat
	mi.set_instance_shader_parameter("y_off", half_h)
	root.add_child(mi)
	# poignées latérales (sangles soudées) sur deux faces opposées
	for sd: float in [-1.0, 1.0]:
		var h := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = half_h * 0.16
		tm.outer_radius = half_h * 0.16 + 0.035
		tm.rings = 14
		tm.ring_segments = 6
		h.mesh = tm
		h.material_override = _handle_mat
		h.position = Vector3(sd * half_w * 1.0, half_h * 1.05, 0.0)
		h.rotation = Vector3(0.0, 0.0, PI * 0.5)
		h.scale = Vector3(1.0, 1.0, 1.6)
		root.add_child(h)
	# logo de la marque (inventée) sur les deux faces sans poignées, à mi-hauteur
	var lw := half_w * 0.98
	for f in 2:
		var q := MeshInstance3D.new()
		q.mesh = _logo_mesh
		q.scale = Vector3(lw, lw, 1.0)
		var a := float(f) * PI
		q.rotation = Vector3(0.0, a, 0.0)
		q.position = Vector3(sin(a), 0.0, cos(a)) * half_w * 1.045 + Vector3(0.0, half_h, 0.0)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(q)
	add_child(root)
	_buoys.append({"node": root, "pos": pos, "draft": draft, "up": Vector3.UP,
		"spin": randf() * TAU, "hw": half_w, "hh": half_h, "off": Vector2.ZERO, "vel": Vector2.ZERO})


func _show_buoys(v: bool) -> void:
	for b in _buoys:
		b.node.visible = v


## Les bouées suivent la surface et s'inclinent selon la pente, avec un peu d'inertie.
func _update_buoys(dt: float, snap: bool) -> void:
	var waves = main.get("waves") if main != null else null
	var t: float = main.get("time_s") if main != null and main.get("time_s") != null else 0.0
	var k := 1.0 if snap else clampf(dt * 4.0, 0.0, 1.0)
	for b in _buoys:
		var n: Node3D = b.node
		var h := 0.0
		var up := Vector3.UP
		# bouée heurtée : elle recule puis revient sur son mouillage (ressort amorti)
		if not snap and dt > 0.0:
			var vel: Vector2 = b.vel
			var off: Vector2 = b.off
			vel += (-off * 2.5 - vel * 1.6) * dt
			off += vel * dt
			b.vel = vel
			b.off = off
		var bp: Vector2 = b.pos + b.off
		if waves != null:
			var s: Vector4 = waves.sample(bp.x, bp.y, t)
			h = s.x
			up = Vector3(-s.y, 1.0, -s.z).normalized()
		var cur: Vector3 = b.up
		cur = cur.lerp(up, k).normalized()
		b.up = cur
		var q := Quaternion(Vector3.UP, cur)
		var bs := Basis(q) * Basis(Vector3.UP, b.spin)
		n.transform = Transform3D(bs, Vector3(bp.x, h - b.draft, bp.y))


# --- Collision avec les bouées ---------------------------------------------------------

var _hit := BuoyHit.new()
var hits: int:
	get: return _hit.hits
@warning_ignore("unused_private_class_variable")
var _hit_cd: float:
	set(v): pass                # compatibilité des outils de test

## Boîte de collision orientée par bouée (cube gonflable), balayée sur l'image (BuoyHit).
func _collide(dt: float) -> void:
	var pl = main.get("player") if main != null else null
	_hit.begin(pl, dt)
	if pl == null:
		return
	for b in _buoys:
		if not b.node.visible:
			continue
		var c: Vector2 = b.pos + b.off
		var top: float = b.node.position.y + 2.0 * float(b.hh)
		var n := _hit.check(c, float(b.hw), float(b.spin), true, top, "Bouée percutée !")
		if n != Vector2.ZERO:
			b.vel = b.vel - n * clampf(_hit.last_speed() * 0.35, 0.3, 3.0)
			if _hit.last_speed() >= BuoyHit.HIT_SPEED:
				sound.emit("beep")
			break


# --- Ligne de départ sur l'eau ----------------------------------------------------------

const LINE_RED := Color(0.95, 0.1, 0.08)
const LINE_BLUE := Color(0.05, 0.45, 1.0)
var line_state := ""             # "red", "blue" ou "" (tests)
var line_visible := false
var zone_visible := false

func _ocean_mat() -> ShaderMaterial:
	var oc = main.get("ocean") if main != null else null
	if oc == null:
		return null
	return oc.get("mat")

func _show_line(v: bool) -> void:
	if not v:
		line_state = ""
		line_visible = false
		zone_visible = false
		var m := _ocean_mat()
		if m != null:
			m.set_shader_parameter("rl_par", Vector4.ZERO)

## Ligne peinte sur l'eau par le shader de la mer (ocean.gdshader, rl_*) : pointillés rouges
## pendant la procédure et en départ volé, avec des hachures légères côté parcours (zone
## interdite) ; bleus au coup de corne jusqu'au franchissement ; ligne d'arrivée bleue au
## dernier bord.
func _update_line() -> void:
	if headings.is_empty():
		return
	var n_legs := headings.size()
	var st := ""
	var c := start_c
	var h: Vector2 = headings[0]
	if phase == "prep" or phase == "ocs":
		st = "red"
	elif phase == "racing" and leg == 0:
		st = "blue"
	elif phase == "racing" and leg == n_legs:
		st = "blue"
		c = finish_c
		h = headings[n_legs - 1]
	if st == "":
		_show_line(false)
		return
	line_state = st
	line_visible = true
	zone_visible = st == "red"
	var m := _ocean_mat()
	if m == null:
		return
	var along := Vector2(-h.y, h.x)
	m.set_shader_parameter("rl_geo", Vector4(c.x, c.y, along.x, along.y))
	m.set_shader_parameter("rl_par", Vector4(LINE_HALF - 1.0, 1.0, 1.0 if zone_visible else 0.0, 0.0))
	var col := LINE_RED if st == "red" else LINE_BLUE
	m.set_shader_parameter("rl_col", Vector3(col.r, col.g, col.b))
