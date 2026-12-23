class_name SpeedRun
extends Node3D
## VITESSE : couloir de 500 m chronométré sur eau plate, au largue, comme les speed runs de
## compétition. Porte de départ et d'arrivée en bouées orange, balises tous les 100 m.
## On mesure le temps sur les 500 m (vitesse moyenne) et la pointe de vitesse dans le couloir.
## Runs à volonté : on revient en haut du couloir (ou R) pour repartir. Records sur le disque.

signal message(text: String, kind: String)

const LENGTH := 500.0
const HALF_W := 32.0        # demi-largeur du couloir : en sortir annule le run
const TWA_DEG := 125.0      # angle au vent réel du couloir (largue)
const RUN_IN := 160.0       # élan avant la porte de départ
const MIN_DEPTH := 3.0
var BAY_MIN := Vector2(-430.0, -1150.0)
var BAY_MAX := Vector2(430.0, -140.0)
var PREFER := Vector2(-60.0, -520.0)
const ORANGE := Color(1.0, 0.36, 0.04)
const MS_TO_KTS := 1.0 / 0.514444

var main: Node
var store: Disciplines
var a := Vector2.ZERO        # centre de la porte de départ (x, z)
var dir := Vector2(0, -1)    # sens du couloir
var phase := "approach"      # approach, run, done, out
var t_run := 0.0
var peak := 0.0              # m/s, pointe du run en cours
var last_avg := 0.0          # nds
var last_peak := 0.0         # nds
var best_avg := 0.0
var best_peak := 0.0
var runs := 0
var _prev_u := -1e9
var _tp_t := -1.0            # après l'arrivée : retour au début du couloir (s restantes)
var _tp_busy := false
var _buoys: Array = []
var _mat: Material
var _mesh_gate: Mesh
var _mesh_mark: Mesh

func setup(m: Node, s: Disciplines) -> void:
	main = m
	store = s
	best_avg = float(store.rec("speed_avg", 0.0))
	best_peak = float(store.rec("speed_peak", 0.0))
	visible = false

func start() -> void:
	var ra := Terrain.race_area(Vector2(-60.0, -520.0), Vector2(-430.0, -1150.0), Vector2(430.0, -140.0))
	if Terrain.is_bretagne():
		ra = Terrain.PG_BRETAGNE.speed_area()
	PREFER = ra[0]
	BAY_MIN = ra[1]
	BAY_MAX = ra[2]
	_place()
	if Terrain.is_bretagne() and a == Vector2(-250.0, -600.0):   # vent trop de travers pour la mer intérieure : la rade
		ra = Terrain.race_area(PREFER, BAY_MIN, BAY_MAX)
		PREFER = ra[0]
		BAY_MIN = ra[1]
		BAY_MAX = ra[2]
		_place()
	_build_buoys()
	visible = true
	phase = "approach"
	t_run = 0.0
	runs = 0
	_prev_u = -1e9
	message.emit("VITESSE  ·  500 m au largue  ·  porte orange à fond", "info")

func stop() -> void:
	visible = false

func spawn() -> Dictionary:
	var p := a - dir * RUN_IN
	return {"pos": Vector3(p.x, 0.0, p.y), "yaw": atan2(-dir.x, -dir.y)}

func restart() -> void:
	phase = "approach"
	_prev_u = -1e9
	_tp_t = -1.0
	main.player.respawn(spawn())
	main.camera.reset()

## Après l'arrivée (remi) : on est replacé en haut de la zone d'élan, lancé, cap sur la porte.
## Fondu au noir court comme après une chute ; le résultat du run reste affiché.
func _teleport_start() -> void:
	if _tp_busy:
		return
	_tp_busy = true
	var change := func():
		_tp_busy = false
		var pl: Windsurfer = main.player
		var v := pl.vh.length()
		pl.respawn(spawn())
		pl.dbg_plane()
		pl.vf = maxf(v * 0.85, pl.plane_on + 1.5)
		pl.vh = Vector3(-sin(pl.yaw), 0.0, -cos(pl.yaw)) * pl.vf
		phase = "approach"
		_prev_u = -1e9
		_tp_t = -1.0
	if main.has_method("fall_fade"):
		main.fall_fade(change)
	else:
		change.call()
		main.camera.reset()

## Position dans le repère du couloir : x = distance depuis la porte de départ, y = écart latéral.
func local(p: Vector3) -> Vector2:
	var rel := Vector2(p.x, p.z) - a
	return Vector2(rel.dot(dir), rel.dot(Vector2(-dir.y, dir.x)))

var _hit := BuoyHit.new()

func update(dt: float, player: Windsurfer) -> void:
	_float_buoys(dt)
	# collision avec les bouées du couloir (balayée, cf. BuoyHit)
	_hit.begin(player, dt)
	if visible:
		for b in _buoys:
			var nd: Node3D = b.node
			if _hit.check(b.pos, float(b.get("hw", 0.5)), 0.0, true, nd.global_position.y + float(b.half_h), "Bouée percutée !") != Vector2.ZERO:
				break
	var l := local(player.pos)
	var u := l.x
	var spd := player.vh.length()
	var inside := absf(l.y) <= HALF_W
	match phase:
		"approach":
			if _prev_u < 0.0 and u >= 0.0 and _prev_u > -60.0:
				if inside:
					phase = "run"
					# fraction d'image déjà parcourue après la porte
					t_run = -u / maxf(spd, 0.5)
					peak = spd
					message.emit("Chrono lancé", "good")
					if main.sfx != null:
						main.sfx.play("beep")
				else:
					message.emit("Hors du couloir", "warn")
		"run":
			t_run += dt
			peak = maxf(peak, spd)
			if player.state == Windsurfer.S.FALL or player.state == Windsurfer.S.WATER:
				_abort("Chute")
			elif not inside:
				_abort("Hors du couloir")
			elif u >= LENGTH:
				# interpolation : temps exact au passage de la ligne
				var over := (u - LENGTH) / maxf(spd, 0.5)
				_finish(maxf(t_run - over, 0.1))
			elif u < -5.0:
				_abort("Demi-tour")
		"done":
			# arrivée : retour automatique au début du couloir
			_tp_t -= dt
			if _tp_t <= 0.0 and player.state != Windsurfer.S.AIR:
				_teleport_start()
			elif u < -40.0:
				phase = "approach"
		"out":
			# on remonte au-dessus de la porte : nouveau run possible
			if u < -40.0:
				phase = "approach"
				message.emit("Nouveau run", "info")
	_prev_u = u

func _abort(msg: String) -> void:
	phase = "out"
	message.emit(msg + "  ·  run annulé", "warn")

func _finish(t: float) -> void:
	phase = "done"
	_tp_t = 2.5
	runs += 1
	t_run = t
	last_avg = LENGTH / t * MS_TO_KTS
	last_peak = peak * MS_TO_KTS
	var rec_avg := last_avg > best_avg
	var rec_peak := last_peak > best_peak
	if rec_avg:
		best_avg = last_avg
		store.set_rec("speed_avg", best_avg)
	if rec_peak:
		best_peak = last_peak
		store.set_rec("speed_peak", best_peak)
	var txt := "%.2f s  ·  moy. %.2f nds  ·  pointe %.1f nds" % [t, last_avg, last_peak]
	if rec_avg:
		message.emit(txt + "  ·  RECORD !", "trick")
	else:
		message.emit(txt, "good")
	if main.sfx != null:
		main.sfx.play("horn")
	# bilan des FINS de la manche (session_bilan.gd) : après le message de résultat
	if main != null and main.get("bilan") != null:
		main.get_tree().create_timer(1.8, true, false, true).timeout.connect(func() -> void:
			if main != null and main.bilan != null and str(main.mode) != "menu":
				main.bilan.show_bilan("Vitesse", false))

func hud_data() -> Dictionary:
	var p: Windsurfer = main.player
	var l := local(p.pos)
	var d := {"title": "vitesse  ·  500 m", "hide_score": true}
	var lines: Array = []
	match phase:
		"approach":
			d["big"] = "%d m" % maxi(0, int(-l.x)) if l.x < 0.0 else "porte"
			lines.append("jusqu'à la porte")
			if runs > 0:
				lines.append("moyenne sur 500 m  ·  %.2f s  ·  pointe %.1f nds" % [t_run, last_peak])
		"run":
			d["big"] = "%.1f s" % t_run
			lines.append("%d / 500 m  ·  pointe %.1f nds" % [clampi(int(l.x), 0, 500), peak * MS_TO_KTS])
			d["bar"] = clampf(l.x / LENGTH, 0.0, 1.0)
		"done":
			d["big"] = "%.2f nds" % last_avg
			lines.append("moyenne sur 500 m  ·  %.2f s  ·  pointe %.1f nds" % [t_run, last_peak])
		"out":
			d["big"] = "annulé"
			lines.append("remontez au-dessus de la porte ou R")
	lines.append("record  %.2f nds moy.  ·  %.1f nds pointe" % [best_avg, best_peak])
	d["lines"] = lines
	# repère de la porte à viser (flèche du HUD) : départ ou arrivée
	var tgt := a if phase != "run" else a + dir * LENGTH
	d["target"] = Vector3(tgt.x, 0.0, tgt.y)
	return d

# --- Couloir --------------------------------------------------------------------

## Cherche un couloir de 500 m (+ élan) en eau assez profonde, dans la baie, au largue sur
## l'une ou l'autre amure, le plus proche possible du centre de la baie.
func _place() -> void:
	var to: Vector2 = Settings.wind_to_dir()
	var from := -to.normalized()
	var best := INF
	var found := false
	for tack in [1.0, -1.0]:
		var dv := from.rotated(deg_to_rad(TWA_DEG) * tack).normalized()
		var x := BAY_MIN.x
		while x <= BAY_MAX.x:
			var z := BAY_MIN.y
			while z <= BAY_MAX.y:
				var s := Vector2(x, z)
				var mid := s + dv * LENGTH * 0.5
				var cost := mid.distance_to(PREFER)
				if cost < best and _course_ok(s, dv):
					best = cost
					a = s
					dir = dv
					found = true
				z += 40.0
			x += 40.0
	if not found:
		# repli : le long de la baie, travers au vent
		a = Vector2(-250.0, -600.0)
		dir = Vector2(1.0, 0.0)

func _course_ok(s: Vector2, dv: Vector2) -> bool:
	var n := Vector2(-dv.y, dv.x)
	var u := -RUN_IN
	while u <= LENGTH + 60.0:
		for lat in [-HALF_W - 10.0, 0.0, HALF_W + 10.0]:
			var p: Vector2 = s + dv * u + n * float(lat)
			if p.x < BAY_MIN.x - 150.0 or p.x > BAY_MAX.x + 150.0 or p.y < BAY_MIN.y - 100.0 or p.y > BAY_MAX.y:
				return false
			if main.terrain.depth_at(p.x, p.y) < MIN_DEPTH:
				return false
		u += 25.0
	return true

# --- Bouées ----------------------------------------------------------------------

func _build_buoys() -> void:
	if _mat == null:
		_mat = Props._paint(ORANGE, 0.2, 0.15, 3.0, 0.0)
		_mesh_gate = Race.inflatable_mesh(0.62, 1.1)
		_mesh_mark = Race.inflatable_mesh(0.42, 0.55)
	for b in _buoys:
		b.node.queue_free()
	_buoys.clear()
	var n := Vector2(-dir.y, dir.x)
	for u in [0.0, 100.0, 200.0, 300.0, 400.0, LENGTH]:
		var gate: bool = u == 0.0 or u == LENGTH
		for sd in [-1.0, 1.0]:
			var p: Vector2 = a + dir * float(u) + n * HALF_W * float(sd)
			_add_buoy(p, _mesh_gate if gate else _mesh_mark, 1.1 if gate else 0.55, 0.45 if gate else 0.25)
			_buoys[-1]["hw"] = 0.62 if gate else 0.42
	_float_buoys(0.0, true)

func _add_buoy(p: Vector2, mesh: Mesh, half_h: float, draft: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.set_instance_shader_parameter("y_off", half_h)
	mi.top_level = true
	add_child(mi)
	_buoys.append({"node": mi, "pos": p, "half_h": half_h, "draft": draft, "up": Vector3.UP})

func _float_buoys(dt: float, snap: bool = false) -> void:
	if not visible:
		return
	var t: float = main.time_s
	var k := 1.0 if snap else clampf(dt * 4.0, 0.0, 1.0)
	for b in _buoys:
		var s: Vector4 = main.waves.sample(b.pos.x, b.pos.y, t)
		var up := Vector3(-s.y, 1.0, -s.z).normalized()
		b.up = (b.up as Vector3).lerp(up, k).normalized()
		var bs := Basis(Quaternion(Vector3.UP, b.up))
		(b.node as Node3D).global_transform = Transform3D(bs, Vector3(b.pos.x, s.x - b.draft + b.half_h, b.pos.y))
