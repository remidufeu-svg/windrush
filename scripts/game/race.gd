class_name Race
extends Node3D
## Régate en SLALOM : tous les bords au largue de planing (TWA 100° à 115°), jamais plus
## près que 90° du vent. Départ au travers, bouées d'empannage qui descendent sous le vent en
## zigzag, ligne d'arrivée. Le parcours est posé selon le vent actuel au lancement, à un endroit
## tiré au hasard sur la map à chaque départ (_place_course), en eau libre et loin des récifs.
##
## Phases : "prep" (compte à rebours 20 s), "ocs" (départ anticipé), "racing", "finished".
## `best_s` vaut 0 tant qu'aucun temps n'est enregistré pour ce parcours.
##
## Champs HUD ajoutés au contrat : `legs` (nombre de bords), `splits` (temps cumulés à chaque
## bouée franchie), `leg_times` (durée de chaque bord fini), `leg_best` (record perso de chaque
## bord, 0 si aucun), `points` (bonus d'empannages propres).

signal message(text: String, kind: String)
signal sound(name: String)

const BoatFleet := preload("res://scripts/world/boat_fleet.gd")   # lot bateaux_c
const CommitteeRig := preload("res://scripts/world/committee_rig.gd")   # lot comite_a : portique et pavillons du bateau comité
const RibZodiac := preload("res://scripts/world/rib_zodiac.gd")         # lot comite_a : zodiac de sécurité (modèle réutilisable : RibZodiac.build)

const Bouchots := preload("res://scripts/world/bretagne/bouchots_huitres.gd")
const TideBullPark := preload("res://scripts/world/bretagne/tide_bull_parcours.gd")

const CourseNature := preload("res://scripts/world/course_nature.gd")

const PREP_S := 20.0
## Mise à l'eau loin derrière la ligne (remi 12 déc.) : ~150 m, réduite si le fond manque.
const START_BACK := 150.0
const START_BACK_MIN := 60.0
const LINE_HALF := 45.0           # lignes de départ et d'arrivée de 90 m
const GYBE_RADIUS := 50.0         # zone d'empannage autour d'une bouée
const MIN_DEPTH := 4.0
const REEF_CLEAR := 80.0          # distance mini bouée / récif
## Zone du parcours (Frénétrat : la baie ; Dakala : le lagon, via Terrain.race_area).
var PREFER := Vector2(0.0, -560.0)   # centre souhaité du parcours
var BAY_MIN := Vector2(-430.0, -1150.0)
var BAY_MAX := Vector2(430.0, -140.0)
const RECORDS := "user://records.cfg"
const BEEPS := [20.0, 15.0, 10.0, 5.0, 4.0, 3.0, 2.0, 1.0]
const ORANGE := Color(1.0, 0.4, 0.04)
const YELLOW_LINE := Color(1.0, 0.55, 0.1)
## Bords : angle au vent réel (TWA, degrés) et longueur de base (m). Le côté alterne à
## chaque empannage. Le premier bord est le départ au travers.
## Remi (13 déc.) : bords trop sous le vent, on plane mal. Polaire du jeu (voile 7,8 m²) :
## pointe de vitesse entre 100° et 120° du vent réel ; à 130° on décroche déjà du planing
## par 20 nds. Tous les bords du slalom sont donc au largue de planing, 105-115°.
const LEGS := [[100.0, 260.0], [112.0, 240.0], [115.0, 240.0], [110.0, 220.0]]
const SCALES := [1.0, 0.9, 0.8, 0.7, 0.6, 0.5]
## Foil Race (remi, 16 déc.) : tout le monde en windfoil. Le foil vole dès 45-50° du vent et
## pointe entre 90° et 110° (banc _fpolar, 1750 cm², 18 nds : 25-27 nds au travers), mais
## ralentit beaucoup au grand largue. Bords plus longs et plus serrés au vent que le slalom
## (92-105° contre 100-115°) : 5 bords, ~1,5 km, 4 jibes en vol. Tous au-delà de 90° pour que
## le parcours descende (sinon les bouées d'un même côté se superposent).
const FOIL_LEGS := [[92.0, 320.0], [100.0, 300.0], [105.0, 300.0], [100.0, 290.0], [95.0, 290.0]]
## Formats : "downwind" = Downwind Slalom (bouées en zigzag qui descendent sous le vent),
## "fig8" = Figure 8 Slalom (deux bouées alignées en travers du vent, on enchaîne des huit
## en empannant autour de chacune, départ et arrivée sur la ligne entre les deux).
## "classic" = régate classique (parcours banane) : départ en bas, une bouée au vent à
## contourner, une porte sous le vent (deux bouées, on passe entre), re-bouée au vent, arrivée
## au portant sur la ligne de départ.
const FORMATS := {"classic": "Régate classique", "downwind": "Downwind Slalom", "fig8": "Figure 8 Slalom", "foil": "Foil Race"}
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
var storm := false         # STORM DOWNWIND : le Downwind Slalom dans la tempête (main._storm_race)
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
var spawn_back := START_BACK          # recul réel de la mise à l'eau (m)
## Tirage du lieu de course : -1 = au hasard ; en réseau, net_game pose la même graine sur tous
## les postes avant start_race (elle ne sert qu'une fois).
var spot_seed := -1
## Manche de tournoi (scripts/game/tournament.gd) : lieu imposé {name, pos, r, nature}, vide sinon.
var venue := {}
var heat := ""                        # « manche 2 / 5 », affiché en tête du message et dans le HUD
var nature: Node3D = null             # obstacles naturels de la manche (course_nature.gd)
var spot_name := ""                   # lieu de la carte le plus proche du parcours ("" = aucun)
## Milieux des derniers parcours : on ne recourt pas tout de suite au même endroit.
static var _recent: Array = []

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
	nature = CourseNature.new()
	nature.name = "ObstaclesNaturels"
	add_child(nature)


func start(fmt: String = "") -> void:
	if FORMATS.has(fmt):
		format = fmt
	_placed = false
	_place_course()
	nature.main = main
	nature.build(self, venue.get("nature", []), maxi(spot_seed, 0))
	spot_seed = -1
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
	var how := "jibez à chaque bouée"
	if format == "fig8":
		how = "%d tours en huit" % FIG8_LAPS
	elif format == "classic":
		how = "au vent, porte, au vent, arrivée"
	elif format == "foil":
		how = "jibez en vol à chaque bouée"
	var title := format_name()
	if spot_name != "":
		title += "  ·  " + spot_name
	if heat != "":
		title = heat.to_upper() + "  ·  " + title
	message.emit("%s  ·  départ dans %d s  ·  %s" % [title, int(PREP_S), how], "info")


func stop() -> void:
	active = false
	phase = ""
	_show_buoys(false)
	_show_line(false)
	venue = {}
	heat = ""
	if nature != null:
		nature.clear()


func update(dt: float, player_pos: Vector3) -> void:
	if not active:
		return
	_update_buoys(dt, false)
	nature.update(dt)
	_update_xray(dt)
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
				message.emit("30 s", "info")
			if before > 15.0 and countdown <= 15.0:
				message.emit("15 s : vers la ligne", "info")
			if before > 10.0 and countdown <= 10.0:
				message.emit("10 s : lancez-vous", "warn")
			if countdown <= 5.0 and side > 0.0 and not _warned_line:
				_warned_line = true
				message.emit("Au-delà de la ligne !", "warn")
			if countdown <= 0.0:
				elapsed = -countdown
				countdown = 0.0
				sound.emit("horn")
				if side > 0.0:
					phase = "ocs"
					_ocs_t = 0.0
					# rappel individuel : pavillon X et second coup de corne
					message.emit("DÉPART VOLÉ", "bad")
					sound.emit("horn")
				else:
					phase = "racing"
					message.emit("Partez !", "good")
		"ocs":
			elapsed += dt
			_ocs_t += dt
			if fmod(_ocs_t, 6.0) < dt:
				sound.emit("beep")
			if side < 0.0:
				phase = "racing"
				message.emit("Départ réparé : partez", "info")
		"racing":
			elapsed += dt
			if leg == 0:
				if _crossed(side, lat):
					leg = 1
					splits.append(elapsed)
					message.emit("Cap sur la bouée 1", "good")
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
	var s := start_c - h * spawn_back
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
		"format_name": format_name(),
		"heat": heat,
		"nature": nature.groups if nature != null else [],
		"active": active,
		"phase": phase,
		"countdown_s": countdown,
		"line_side": _line_side,
		# extrémités de la ligne de départ (repère à l'écran avant le franchissement)
		"line_a": start_c - Vector2(-headings[0].y, headings[0].x) * LINE_HALF if not headings.is_empty() else Vector2.ZERO,
		"line_b": start_c + Vector2(-headings[0].y, headings[0].x) * LINE_HALF if not headings.is_empty() else Vector2.ZERO,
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


const SPOT_R := 450.0          # le milieu du parcours tombe à moins de 450 m du lieu tiré
const SPOT_GAP := 600.0        # écart mini avec les derniers parcours (m)
const SPOT_MEMORY := 3
const CAND_STEP := 40

## Tire le lieu de la course : les lieux de la carte dans un ordre au hasard, puis un départ au
## hasard autour du lieu, le premier où tout le parcours tient en eau libre. La taille du parcours
## reste la même partout tant qu'un lieu convient (les records se comparent par longueur).
func _place_course() -> void:
	var st = _settings()
	if st != null:
		_t = st.wind_to_dir().normalized()
	var ra := Terrain.race_area(Vector2(0.0, -560.0), Vector2(-430.0, -1150.0), Vector2(430.0, -140.0))
	PREFER = ra[0]
	BAY_MIN = ra[1]
	BAY_MAX = ra[2]
	var zone := Terrain.race_zone()
	if zone.has_area():
		BAY_MIN = zone.position
		BAY_MAX = zone.end
	var rng := RandomNumberGenerator.new()
	if spot_seed >= 0:
		rng.seed = spot_seed
	else:
		rng.randomize()
	# en réseau, les derniers lieux diffèrent d'un poste à l'autre : on n'en tient pas compte
	var recent: Array = [] if spot_seed >= 0 else _recent
	var reefs := _reefs()
	_find_hazards()
	var places := _spot_places(rng)
	spot_name = ""
	var pick: Array = []
	if not venue.is_empty():
		for sc in SCALES:
			pick = _pick_spot([[venue.name, venue.pos, venue.r]], [_shape(sc, 1.0), _shape(sc, -1.0)], reefs, rng, [])
			if not pick.is_empty():
				break
	for sc in SCALES:
		if not pick.is_empty():
			break
		var shapes: Array = [_shape(sc, 1.0), _shape(sc, -1.0)]
		pick = _pick_spot(places, shapes, reefs, rng, recent)
		if pick.is_empty() and not recent.is_empty():
			pick = _pick_spot(places, shapes, reefs, rng, [])
		if not pick.is_empty():
			break
	if pick.is_empty():
		var shp := _shape(0.5, 1.0)
		_apply_course(PREFER, shp[0], shp[1], shp[2])
		push_warning("Race : aucun parcours de slalom sûr trouvé, placement par défaut")
	else:
		var shp: Array = pick[1]
		_apply_course(pick[0], shp[0], shp[1], shp[2])
		spot_name = pick[2]
		if spot_seed < 0:
			_recent.append(pick[0] + _centroid(shp[2]))
			if _recent.size() > SPOT_MEMORY:
				_recent.pop_front()
	_placed = true


## Lieux de la carte [nom, position] dans un ordre au hasard. Le dernier, sans nom, couvre toute la
## zone : il sert si aucun lieu ne convient.
func _spot_places(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var bay := Rect2(BAY_MIN, BAY_MAX - BAY_MIN)
	for pl in Terrain.places():
		if bay.has_point(pl[1]):
			out.append([str(pl[0]), pl[1], SPOT_R])
	_shuffle(out, rng)
	out.append(["", bay.get_center(), bay.size.length()])
	return out


## Premier départ qui convient : [départ, forme, nom du lieu], ou [] si rien ne tient.
func _pick_spot(places: Array, shapes: Array, reefs: Array, rng: RandomNumberGenerator, recent: Array) -> Array:
	for pl in places:
		var c: Vector2 = pl[1]
		var r: float = pl[2]
		var x0 := maxf(c.x - r, BAY_MIN.x)
		var x1 := minf(c.x + r, BAY_MAX.x)
		var z0 := maxf(c.y - r, BAY_MIN.y)
		var z1 := minf(c.y + r, BAY_MAX.y)
		var mids: Array = []
		for x in range(int(x0), int(x1) + 1, CAND_STEP):
			for z in range(int(z0), int(z1) + 1, CAND_STEP):
				var m := Vector2(x, z)
				if m.distance_to(c) <= r and not _near_any(recent, m, SPOT_GAP):
					mids.append(m)
		_shuffle(mids, rng)
		if not venue.is_empty():      # manche de tournoi : au plus près du décor du lieu, à 80 m près
			mids.sort_custom(func(a: Vector2, b: Vector2) -> bool: return floori(a.distance_to(c) / 80.0) < floori(b.distance_to(c) / 80.0))
		var first := rng.randi() % 2
		for m: Vector2 in mids:
			for k in 2:
				var shp: Array = shapes[(first + k) % 2]
				var s: Vector2 = m - _centroid(shp[2])
				if _course_ok(s, shp[0], shp[2], reefs):
					return [s, shp, pl[0]]
	return []


static func _centroid(offs: Array) -> Vector2:
	var c := Vector2.ZERO
	for o: Vector2 in offs:
		c += o
	return c / offs.size()


## Mélange avec le tirage de la course (Array.shuffle() prendrait le hasard global, différent sur
## chaque poste en réseau).
static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var v = a[i]
		a[i] = a[j]
		a[j] = v


const OBS_CLEAR := 25.0        # distance mini entre la route et un obstacle fixe (m)
var _hazards: Array = []       # Vector2 : balises et bateaux au mouillage à éviter

func _find_hazards() -> void:
	_hazards = []
	for b: Vector4 in Terrain.beacons():
		_hazards.append(Vector2(b.x, b.y))
	if Terrain.is_bretagne():
		for e: Array in Bouchots.MOOR:
			_hazards.append(Vector2(e[0], e[1]))


## Vrai si rien de dur ne se trouve à moins de OBS_CLEAR du point : rochers, bâti, éoliennes,
## balises, mouillages, et le parc TIDE BULL (rampes, anneaux, bouées géantes).
func _free_water(c: Vector2) -> bool:
	if _near_any(_hazards, c, OBS_CLEAR):
		return false
	if Terrain.is_bretagne():
		if TideBullPark.in_zone(c, -60.0):
			return false
		for port: Rect2 in Terrain.PG_BRETAGNE.RACE_CLOSED:
			if port.has_point(c):
				return false
	# grosse houle régulière au large (WaveField.zone_def) : trop creusée pour une régate
	var zd := WaveField.zone_def()
	if zd.z > 0.0 and absf(c.x - zd.x) < zd.w * 0.7 and absf(c.y - zd.y) < zd.z * 0.7:
		return false
	var props = main.get("props") if main != null else null
	if props == null:
		return true
	for d: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var q := c + d * OBS_CLEAR
		for o: Array in props.obstacles_near(q.x, q.y):
			if Geometry2D.get_closest_point_to_segment(c, o[0], o[1]).distance_to(c) < OBS_CLEAR + float(o[2]):
				return false
	return true


## Dernier contrôle, serré, avec le relief exact : une tête de roche passe entre les points espacés
## de 25 m des autres contrôles et n'apparaît pas toujours dans l'image de la mer.
func _no_shoal(s: Vector2, h0: Vector2, offs: Array) -> bool:
	var ter = main.get("terrain") if main != null else null
	if ter == null:
		return true
	var path: Array = [s - h0 * START_BACK]
	for o: Vector2 in offs:
		path.append(s + o)
	for k in path.size() - 1:
		var a: Vector2 = path[k]
		var b: Vector2 = path[k + 1]
		var p := (b - a).normalized().orthogonal() * 12.0
		var n := maxi(1, ceili(a.distance_to(b) / 5.0))
		for i in n + 1:
			var c := a.lerp(b, float(i) / n)
			for q: Vector2 in [c, c + p, c - p]:
				if ter.height(q.x, q.y) > -2.5:
					return false
	return true


## Couloir de lancement derrière la ligne : assez d'eau et rien de dur sur START_BACK mètres (le
## joueur y est mis à l'eau, les IA y attendent le départ).
func _run_up_ok(s: Vector2, h0: Vector2) -> bool:
	var p := Vector2(-h0.y, h0.x) * 30.0
	var x := 25.0
	while x <= START_BACK:
		var c := s - h0 * x
		if _depth(c) <= 2.5 or _depth(c + p) <= 2.5 or _depth(c - p) <= 2.5 or not _free_water(c):
			return false
		x += 25.0
	return true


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
	for lg in (FOIL_LEGS if format == "foil" else LEGS):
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
	spawn_back = _fit_back(s, hs[0])
	_build_buoys()


## Recul de la mise à l'eau : le plus grand (jusqu'à START_BACK) dont toute la route jusqu'à la
## ligne est en eau navigable (> 2,5 m) et loin des récifs.
func _fit_back(s: Vector2, h0: Vector2) -> float:
	var reefs := _reefs()
	var d := START_BACK
	while d > START_BACK_MIN:
		var ok := true
		var x := 0.0
		while x <= d:
			var c := s - h0 * x
			if _depth(c) <= 2.5 or not _clear_of_reefs(c, reefs, 15.0):
				ok = false
				break
			x += 15.0
		if ok:
			return d
		d -= 10.0
	return START_BACK_MIN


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
		if _depth(m) <= MIN_DEPTH or not _free_water(m):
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
			if not _clear_of_reefs(c, reefs, 40.0) or not _free_water(c):
				return false
	# Bouées bien espacées (pas de bouées collées qui se touchent).
	var bp := _buoy_points(s, hs, offs)
	for i in bp.size():
		for j in range(i + 1, bp.size()):
			if (bp[i] as Vector2).distance_to(bp[j]) < MIN_BUOY_GAP:
				return false
	# Mise à l'eau derrière la ligne de départ.
	return _run_up_ok(s, h0) and _no_shoal(s, h0, offs)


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
		# remi (17 déc.) : en slalom, que des empannages aux bouées. Les deux bouées sont en travers
		# du vent : le sens du virage (donc le côté où l'on laisse la bouée) est celui qui passe par
		# le vent arrière (avant, k % 2 : tout le huit se virait par le vent debout)
		var hh: Vector2 = headings[k]
		return 1 if hh.x * _t.y - hh.y * _t.x > 0.0 else -1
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
		message.emit("Mauvais côté : bouée à %s" % ("droite" if sd > 0 else "gauche"), "warn")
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
		message.emit("Cap sur l'arrivée", "info")
	else:
		match _kind(leg - 1):
			"round":
				message.emit("Cap sur la bouée au vent", "info")
			"gate":
				message.emit("Cap sur la porte", "info")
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
	var txt := "Arrivée  ·  %s" % _fmt(elapsed)
	if points > 0:
		txt += "  ·  %d pts" % points
	if best_s <= 0.0 or elapsed < best_s:
		var had := best_s > 0.0
		best_s = elapsed
		message.emit(txt, "good")
		message.emit("Nouveau record !" if had else "Premier temps", "trick")
	else:
		message.emit(txt + " (record : %s)" % _fmt(best_s), "good")
	_save_best()


static func _fmt(t: float) -> String:
	var m := int(t / 60.0)
	var s := t - m * 60.0
	return ("%d:%04.1f" % [m, s]).replace(".", ",")


static func _fmt_delta(d: float) -> String:
	return ("%+.1f" % d).replace(".", ",")


## Nom de la course en cours.
func format_name() -> String:
	return "Storm Downwind" if storm else str(FORMATS.get(format, "Course"))


## Clé de record : les temps ne se comparent que sur un parcours de même longueur.
func _course_key() -> String:
	var pre: String = {"fig8": "fig8", "classic": "banane", "foil": "foil"}.get(format, "slalom")
	if storm:
		pre = "storm"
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
## Bouée usée (bidon de PVC avachi, plis, carrés, cordage) : alterne avec le cube simple (23 déc.)
const BuoyWorn := preload("res://scripts/world/buoy_worn.gd")
var _worn_mat: ShaderMaterial
var _worn_tab_mat: StandardMaterial3D
var _worn_rope_mat: StandardMaterial3D
var _worn_cache := {}     # "grosse"/"ligne" -> [{body, gear}] (3 et 2 formes différentes)


func _make_meshes() -> void:
	if _mat != null:
		return
	# PVC gonflable jaune brillant, très peu marqué (shaders/buoy_paint.gdshader)
	_mat = Props._paint(MARK_YELLOW, 0.16, 0.18, 5.0, 0.0)
	# contour blanc visible à travers la voile (passe sans profondeur, après la voile)
	var xr := ShaderMaterial.new()
	xr.shader = load("res://shaders/buoy_xray.gdshader")
	xr.render_priority = 120
	_mat.next_pass = xr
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
	# PVC usé : shader buoy_pvc (carrés, logo, vieillissement), même contour de voile que la simple
	_worn_mat = ShaderMaterial.new()
	_worn_mat.shader = load("res://shaders/buoy_pvc.gdshader")
	_worn_mat.set_shader_parameter("base", MARK_YELLOW)
	_worn_mat.set_shader_parameter("logo", load("res://assets/decals/zephal_logo.png"))
	_worn_mat.next_pass = _mat.next_pass
	_worn_tab_mat = StandardMaterial3D.new()
	_worn_tab_mat.albedo_color = Color(0.85, 0.65, 0.03)
	_worn_tab_mat.roughness = 0.6
	_worn_tab_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_worn_rope_mat = StandardMaterial3D.new()
	_worn_rope_mat.albedo_color = Color(0.66, 0.6, 0.48)
	_worn_rope_mat.roughness = 0.95
	_worn_rope_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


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
	# une bouée sur deux (par groupe : une porte, une ligne, un empannage) en version usée
	var groups := {}
	for w in want:
		var key: String = w[0]
		key = key.replace("PorteA", "Porte").replace("PorteB", "Porte")
		if key.ends_with("A") or key.ends_with("B"):
			key = key.left(key.length() - 1)
		if not groups.has(key):
			groups[key] = groups.size()
		var worn: bool = int(groups[key]) % 2 == 1
		if w[1]:
			_add_buoy(w[0], _mark_mesh, 0.75, 0.8, 0.42, w[2], worn)
		else:
			_add_buoy(w[0], _line_mesh, 0.58, 0.62, 0.32, w[2], worn)
			# côté B de la départ : c'est le bateau comité qui porte le pavillon
			if w[0] != "DepartB":
				_add_pole(_buoys[-1], float(_buoys[-1].hh))
	# bateau comité au bout de la ligne de départ (côté B), en dehors de la ligne
	if not headings.is_empty():
		var h0b: Vector2 = headings[0]
		var al := Vector2(-h0b.y, h0b.x)
		var comite_pos := start_c + al * (LINE_HALF + 5.0)
		_add_boat(comite_pos)
		_add_rib(comite_pos + al * 12.5 + Vector2(_t.x, _t.y).normalized() * 4.0)
	_show_buoys(vis)


func _add_buoy(n: String, body: Mesh, half_w: float, half_h: float, draft: float, pos: Vector2, worn := false) -> void:
	var root := Node3D.new()
	root.name = n
	root.top_level = true
	if worn:
		_add_worn(root, n, half_w, half_h, pos)
		return
	var mi := MeshInstance3D.new()
	mi.mesh = body
	mi.position.y = half_h
	mi.material_override = _mat
	mi.set_instance_shader_parameter("y_off", half_h)
	mi.set_instance_shader_parameter("xray", 0.0)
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
	_buoys.append({"node": root, "pos": pos, "draft": draft, "up": Vector3.UP, "body": mi, "xr": 0.0,
		"spin": randf() * TAU, "hw": half_w, "hh": half_h, "off": Vector2.ZERO, "vel": Vector2.ZERO})


## Bouée usée : bidon avachi de 2 m (grosse) ou 1,56 m (ligne), incliné sous la houle, avec
## pattes d'ancrage et cordage. Mêmes collisions et même contour de voile que la bouée simple.
func _add_worn(root: Node3D, n: String, half_w: float, half_h: float, pos: Vector2) -> void:
	var big := half_h > 0.7
	var key := "grosse" if big else "ligne"
	var hw := 0.68 if big else 0.52
	var hh := 1.0 if big else 0.78
	if not _worn_cache.has(key):
		var arr: Array = []
		for k in (3 if big else 2):
			var sd := 1.3 + 2.9 * float(k) + (0.0 if big else 5.0)
			var gm := BuoyWorn.gear(hw, hh, sd)
			gm.surface_set_material(0, _worn_tab_mat)
			gm.surface_set_material(1, _worn_rope_mat)
			arr.append({"body": BuoyWorn.body(hw, hh, sd), "gear": gm, "seed": sd})
		_worn_cache[key] = arr
	var forms: Array = _worn_cache[key]
	var f: Dictionary = forms[_buoys.size() % forms.size()]
	var mi := MeshInstance3D.new()
	mi.mesh = f.body
	mi.position.y = hh
	mi.material_override = _worn_mat
	mi.set_instance_shader_parameter("seed", float(f.seed) + float(_buoys.size()) * 0.37)
	mi.set_instance_shader_parameter("y_off", hh)
	mi.set_instance_shader_parameter("xray", 0.0)
	root.add_child(mi)
	var g := MeshInstance3D.new()
	g.mesh = f.gear
	g.position.y = hh
	root.add_child(g)
	add_child(root)
	var draft := 0.525 * hh
	_buoys.append({"node": root, "pos": pos, "draft": draft, "up": Vector3.UP, "body": mi, "xr": 0.0,
		"spin": randf() * TAU, "hw": hw * 1.03, "hh": hh, "off": Vector2.ZERO, "vel": Vector2.ZERO,
		"lean": randf_range(0.05, 0.13) * (1.0 if randf() > 0.5 else -1.0), "lax": randf() * TAU})


## Mât et pavillon orange sur la bouée de ligne (côté gauche) ; bateau comité à l'autre bout.
## Pavillon orange : signal réel des règles de course, il marque les extrémités de la ligne.
const POLE_H := 4.2
var _pole_mat: StandardMaterial3D

func _line_mats() -> void:
	if _pole_mat != null:
		return
	_pole_mat = StandardMaterial3D.new()
	_pole_mat.albedo_color = Color(0.86, 0.87, 0.86)
	_pole_mat.metallic = 0.6
	_pole_mat.roughness = 0.35

func _flag_material(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flag.gdshader")
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("phase", randf() * TAU)
	return m

## Pavillon en tissu : quad subdivisé accroché par son bord gauche, orienté sous le vent
## par _update_buoys. tex : image optionnelle (pavillon de classe).
func _make_flag(parent: Node3D, pos: Vector3, w: float, h: float, mat: Material) -> Node3D:
	var piv := Node3D.new()
	piv.position = pos
	var q := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(w, h)
	pm.subdivide_width = 16
	pm.subdivide_depth = 4
	q.mesh = pm
	q.material_override = mat
	q.position = Vector3(w * 0.5, -h * 0.5, 0.0)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piv.add_child(q)
	parent.add_child(piv)
	return piv

func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r0
	cm.bottom_radius = r1
	cm.height = h
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _add_pole(b: Dictionary, top: float) -> void:
	_line_mats()
	var root: Node3D = b.node
	var base := top * 2.0 - 0.1
	_cyl(root, 0.03, 0.04, POLE_H, Vector3(0.0, base + POLE_H * 0.5, 0.0), _pole_mat)
	b["flags"] = [_make_flag(root, Vector3(0.0, base + POLE_H - 0.08, 0.0), 1.2, 0.8, _flag_material(ORANGE))]

## Bateau comité : vedette de 9 m (coque en V lissée, liston, bande de flottaison),
## timonerie avec pare-brise incliné, main courante, mât de signaux avec vergue ;
## pavillon orange d'un bord, pavillon de classe bleu et blanc de l'autre. Mouillé nez au vent.
func _add_boat(pos: Vector2) -> void:
	_line_mats()
	var root := Node3D.new()
	root.name = "Comite"
	root.top_level = true
	# coque et superstructure : bateau à deux moteurs du pack low poly (lot bateaux_c, 19 déc.), 10,7 m, proue vers -Z
	root.add_child(BoatFleet.instance("deux_moteurs"))
	# portique de signaux en tube alu, traverse, mâts de pavillons en tissu, cordages, bouées de sauvetage (lot comite_a)
	var flags: Array = CommitteeRig.build(root)
	for c in root.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(root)
	_buoys.append({"node": root, "pos": pos, "draft": 0.0, "up": Vector3.UP, "boat": true,
		"spin": atan2(_t.x, _t.y), "hw": 1.4, "hh": 0.7, "off": Vector2.ZERO, "vel": Vector2.ZERO,
		"flags": flags})

## Zodiac de sécurité du comité (lot comite_a), au mouillage à côté du bateau comité, nez au vent, pilote à la console.
func _add_rib(pos: Vector2) -> void:
	var root := Node3D.new()
	root.name = "ZodiacSecurite"
	root.top_level = true
	var flags: Array = RibZodiac.build(root)
	add_child(root)
	_buoys.append({"node": root, "pos": pos, "draft": 0.07, "up": Vector3.UP, "boat": true,
		"spin": atan2(_t.x, _t.y) + 0.35, "hw": 1.0, "hh": 0.5, "off": Vector2.ZERO, "vel": Vector2.ZERO,
		"flags": flags, "hit_ks": [-1.6, 0.0, 1.6], "hit_r": 1.15, "hit_h": 1.0, "hit_msg": "Zodiac de sécurité percuté !"})

const BOAT_L := 9.0
const BOAT_B := 1.45      # demi-largeur au maître-bau

## Demi-largeur au niveau du pont selon z (étrave en -Z, tableau arrière en +Z).
static func _half_beam(z: float) -> float:
	var t := clampf((z + BOAT_L * 0.5) / BOAT_L, 0.0, 1.0)   # 0 étrave -> 1 arrière
	return BOAT_B * (0.12 + 0.88 * pow(sin(minf(t * 1.6, 1.0) * PI * 0.5), 0.7))

## Hauteur du liston : tonture qui monte vers l'étrave.
static func _sheer(z: float) -> float:
	var t := clampf((z + BOAT_L * 0.5) / BOAT_L, 0.0, 1.0)
	return 0.95 + 0.55 * pow(1.0 - t, 2.0)

## Profondeur de quille (tirant d'eau) : remonte à l'étrave.
static func _keel(z: float) -> float:
	var t := clampf((z + BOAT_L * 0.5) / BOAT_L, 0.0, 1.0)
	return -0.55 + 0.75 * pow(1.0 - t, 3.0)

static func _hull_col(y: float) -> Color:
	if y < 0.08:
		return Color(0.42, 0.08, 0.07)          # antifouling sous la flottaison
	if y < 0.26:
		return Color(0.06, 0.12, 0.26)          # bande de flottaison bleu marine
	return Color(0.93, 0.94, 0.93)

## Coque lissée : sections en V (quille, bouchain, liston) lofées de l'étrave au tableau.
static func _hull_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := 28
	var prof := 9          # points par demi-section, de la quille au liston
	var secs: Array = []
	for i in nz + 1:
		var z := lerpf(-BOAT_L * 0.5, BOAT_L * 0.5, float(i) / nz)
		var hb := _half_beam(z)
		var ks := _keel(z)
		var sh := _sheer(z)
		var pts: Array = []
		for k in prof + 1:
			var u := float(k) / prof
			# V avec bouchain arrondi : x suit une courbe, y monte de la quille au liston
			var x := hb * pow(sin(u * PI * 0.5), 0.6) * (0.78 + 0.22 * u)
			var y := lerpf(ks, sh, pow(u, 1.25))
			pts.append(Vector3(x, y, z))
		secs.append(pts)
	for sd: float in [-1.0, 1.0]:
		for i in nz:
			for k in prof:
				var a: Vector3 = secs[i][k]
				var b: Vector3 = secs[i][k + 1]
				var c: Vector3 = secs[i + 1][k]
				var d: Vector3 = secs[i + 1][k + 1]
				a.x *= sd; b.x *= sd; c.x *= sd; d.x *= sd
				var quad := [a, c, d, a, d, b] if sd > 0 else [a, d, c, a, b, d]
				for v: Vector3 in quad:
					st.set_color(_hull_col(v.y))
					st.add_vertex(v)
	# tableau arrière
	var last: Array = secs[nz]
	for k in prof:
		for sd: float in [-1.0, 1.0]:
			var a: Vector3 = last[k]
			var b: Vector3 = last[k + 1]
			a.x *= sd; b.x *= sd
			var c := Vector3(0.0, (a.y + b.y) * 0.5, a.z)
			var tri := [a, b, c] if sd > 0 else [a, c, b]
			for v: Vector3 in tri:
				st.set_color(_hull_col(v.y))
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## Pont : surface au niveau du liston, légèrement en retrait.
static func _deck_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := 28
	for i in nz:
		var z0 := lerpf(-BOAT_L * 0.5, BOAT_L * 0.5, float(i) / nz)
		var z1 := lerpf(-BOAT_L * 0.5, BOAT_L * 0.5, float(i + 1) / nz)
		var b0 := _half_beam(z0) * 0.93
		var b1 := _half_beam(z1) * 0.93
		var y0 := _sheer(z0) - 0.04
		var y1 := _sheer(z1) - 0.04
		var p := [Vector3(-b0, y0, z0), Vector3(b0, y0, z0), Vector3(b1, y1, z1), Vector3(-b1, y1, z1)]
		for v: Vector3 in [p[0], p[2], p[1], p[0], p[3], p[2]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## Bouée cachée par la voile du joueur : on teste les segments caméra -> bouée (pied, milieu,
## haut) contre le triangle de la voile (amure, tête, point d'écoute) ; le contour blanc
## apparaît en fondu. Quelques tests par bouée et par image, aucun coût GPU hors bouée cachée.
func _update_xray(dt: float) -> void:
	if aids_hidden:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var pl = main.get("player") if main != null else null
	var rig = pl.get("rig") if pl != null else null
	var tri := PackedVector3Array()
	if cam != null and rig != null and rig.has_method("sail_tri") and rig.is_visible_in_tree():
		tri = rig.sail_tri()
	var k := clampf(dt * 8.0, 0.0, 1.0)
	for b in _buoys:
		var mi = b.get("body")
		if mi == null:
			continue
		var target := 0.0
		if tri.size() == 3 and b.node.visible:
			var c: Vector3 = cam.global_position
			var bp: Vector3 = b.node.global_position
			if c.distance_squared_to(bp) < 500.0 * 500.0:
				var hh: float = b.hh
				for y: float in [0.2, hh, 2.0 * hh]:
					var hit = Geometry3D.segment_intersects_triangle(c, bp + Vector3(0.0, y, 0.0), tri[0], tri[1], tri[2])
					if hit != null:
						target = 1.0
						break
		var xr: float = lerpf(float(b.xr), target, k)
		if absf(xr - float(b.xr)) > 0.002 or (target == 0.0 and xr < 0.01 and float(b.xr) != 0.0):
			if target == 0.0 and xr < 0.01:
				xr = 0.0
			b.xr = xr
			(mi as GeometryInstance3D).set_instance_shader_parameter("xray", xr)


## Repères d'aide (contour blanc des bouées cachées par la voile, rideau et peinture de la ligne de
## départ / d'arrivée) : masqués en mode photo, Ciné Studio, vue CINÉ et interface masquée.
## Appelé à chaque image par main ; ne fait rien tant que l'état ne change pas.
var aids_hidden := false
var _rl_last := Vector4.ZERO

func set_aids_hidden(v: bool) -> void:
	if v == aids_hidden:
		return
	aids_hidden = v
	if v:
		for b in _buoys:
			var mi = b.get("body")
			if mi != null and float(b.xr) != 0.0:
				b.xr = 0.0
				(mi as GeometryInstance3D).set_instance_shader_parameter("xray", 0.0)
		if _wall != null:
			_wall.visible = false
		var m := _ocean_mat()
		if m != null:
			m.set_shader_parameter("rl_par", Vector4.ZERO)
	else:
		if line_visible:
			if _wall != null:
				_wall.visible = true
			var m2 := _ocean_mat()
			if m2 != null:
				m2.set_shader_parameter("rl_par", _rl_last)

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
		var org := Vector3(bp.x, h - b.draft, bp.y)
		if b.has("lean"):
			# bouée usée : avachie, penche en plus de la pente de la vague (pivot à la flottaison)
			var ax := Vector3(cos(float(b.lax)), 0.0, sin(float(b.lax)))
			var bs2 := bs * Basis(ax, float(b.lean) * (1.0 + 0.25 * sin(t * 0.8 + float(b.spin) * 2.0)))
			var pv := Vector3(0.0, float(b.draft), 0.0)
			org += bs * pv - bs2 * pv
			bs = bs2
		n.transform = Transform3D(bs, org)
		# pavillons : orientés sous le vent, ils claquent un peu
		for fl in b.get("flags", []):
			var fn: Node3D = fl
			var wy := atan2(_t.x, _t.y) - float(b.spin)
			fn.rotation = Vector3(0.0, wy + PI * 0.5 + 0.05 * sin(t * 1.3 + float(b.spin) * 3.0), 0.0)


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
		if b.get("boat", false):
			# coque de 8 m : trois cercles le long de l'axe, le bateau ne bouge pas
			var ax := Vector2(-sin(float(b.spin)), -cos(float(b.spin)))
			var hit := false
			for k: float in b.get("hit_ks", [-3.4, 0.0, 3.4]):
				if _hit.check(b.pos + ax * k, float(b.get("hit_r", 1.9)), 0.0, false, b.node.position.y + float(b.get("hit_h", 1.8)), String(b.get("hit_msg", "Bateau comité percuté !"))) != Vector2.ZERO:
					hit = true
					break
			if hit:
				break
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
		if _wall != null:
			_wall.visible = false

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
	var along := Vector2(-h.y, h.x)
	var col := LINE_RED if st == "red" else LINE_BLUE
	var is_finish := phase == "racing" and leg == n_legs
	_place_wall(c, along, col, is_finish)
	if aids_hidden:
		_wall.visible = false
	var m := _ocean_mat()
	if m == null:
		return
	m.set_shader_parameter("rl_geo", Vector4(c.x, c.y, along.x, along.y))
	_rl_last = Vector4(LINE_HALF - 1.0, 0.42, 0.0, 1.0 if is_finish else 0.0)
	m.set_shader_parameter("rl_par", Vector4.ZERO if aids_hidden else _rl_last)
	m.set_shader_parameter("rl_col", Vector3(col.r, col.g, col.b))

# --- Rideau de lumière au-dessus de la ligne --------------------------------------------

const WALL_H := 3.4       # hauteur du quad (m) : voile bas, 2,4 m au-dessus de la mer
const WALL_BASE := 1.0    # part du quad sous le niveau moyen de la mer (m)
var _wall: MeshInstance3D
var _wall_mat: ShaderMaterial

## Voile translucide entre les deux bouées (race_line_wall.gdshader) : visible de loin, ne
## dépend pas de la houle (la base s'efface dans l'eau). Rouge avant le départ, bleu ensuite,
## bandeau damier à l'arrivée.
func _place_wall(c: Vector2, along: Vector2, col: Color, is_finish: bool) -> void:
	if _wall == null:
		_wall_mat = ShaderMaterial.new()
		_wall_mat.shader = load("res://shaders/race_line_wall.gdshader")
		_wall_mat.render_priority = 2
		var pm := PlaneMesh.new()
		pm.orientation = PlaneMesh.FACE_Z
		pm.size = Vector2(2.0, WALL_H)
		_wall = MeshInstance3D.new()
		_wall.name = "LigneRideau"
		_wall.mesh = pm
		_wall.material_override = _wall_mat
		_wall.top_level = true
		_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wall.extra_cull_margin = 100.0
		add_child(_wall)
	var half := LINE_HALF - 0.9
	_wall.scale = Vector3(half, 1.0, 1.0)
	# axe X du quad le long de la ligne, normale horizontale
	var ax := Vector3(along.x, 0.0, along.y).normalized()
	# demi-longueur dans l'axe X du quad (Basis.scaled() agit dans le repère monde : il
	# déformait le voile dès que la ligne n'était pas alignée sur X, d'où le décalage)
	var zax := ax.cross(Vector3.UP).normalized()
	var basis := Basis(ax * half, Vector3.UP, zax)
	_wall.global_transform = Transform3D(basis, Vector3(c.x, WALL_H * 0.5 - WALL_BASE, c.y))
	_wall.visible = true
	_wall_mat.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	_wall_mat.set_shader_parameter("finish", 1.0 if is_finish else 0.0)
	_wall_mat.set_shader_parameter("half_len", half)
	_wall_mat.set_shader_parameter("wall_h", WALL_H)
	_wall_mat.set_shader_parameter("base_y", WALL_BASE)

