extends Node3D
## Ferries en service (25 déc., remi : « je ne vois jamais de ferry en mer ») : deux bateaux de 46 m qui tournent entre les
## lieux de la Bretagne en mode libre.
##
##  - Trajets : calculés sur la carte (ferry_route.gd). À chaque escale, une nouvelle destination au hasard.
##  - Croiser le joueur : si aucun ferry n'est passé à moins de MEET_DIST depuis MEET_EVERY secondes, le plus proche se
##    déroute pour passer à côté de lui, puis reprend son service.
##  - Le ferry ne vise jamais le joueur : il passe à PASS_SIDE m, corne et ralentit si quelqu'un traîne devant l'étrave.
##    La coque est un obstacle mobile (Props.dyn_obstacles).
##  - Eau repoussée (26 déc., remi) : gros bourrelet blanc devant l'étrave, deux vagues de 2 m en V qui servent de rampes,
##    remous des hélices : boat_wake.gd (relief et écume dans la mer), gerbes et brume d'étrave ici.
## Rien en course, au menu ni sur les autres maps. Créé par main (preload, sans class_name).

const Model := preload("res://scripts/world/ferry_model.gd")
const Route := preload("res://scripts/world/ferry_route.gd")
const BoatWake := preload("res://scripts/world/boat_wake.gd")
const Spray := preload("res://scripts/player/spray_fx.gd")
const HORN := "res://assets/sounds/horn_long.ogg"

const COUNT := 2
const CRUISE := 10.0             # m/s (19 nds)
const TURN := 0.09               # rad/s maxi (rayon ~110 m en route, ~20 m au ralenti)
const LOOK := 45.0               # m : point visé sur la route, devant le bateau
const MEET_DIST := 260.0
const MEET_EVERY := 90.0
const PASS_SIDE := 100.0
const PASS_MAX := 700.0          # m : écart accepté quand le joueur est dans trop peu d'eau pour un ferry
const REPLAN := 14.0             # s entre deux corrections de route vers le joueur
const FIRST_DIST := Vector2(380.0, 900.0)   # distance du premier ferry au début d'une session

const BOW := 21.0                # m : étrave à la flottaison, devant le centre
const FX_FAR := 420.0            # m : portée des gerbes d'étrave

class Ferry extends RefCounted:
	var id := 0
	var root: Node3D
	var p := Vector2.ZERO
	var yaw := 0.0
	var rate := 0.0
	var spd := CRUISE
	var y := 0.0
	var pitch := 0.0
	var roll := 0.0
	var path := PackedVector2Array()
	var k := 0
	var dest := Vector2.ZERO
	var trail := BoatWake.Trail.new()
	var dip := 0.0                   # m : enfoncement de l'étrave dans la houle
	var burst_cd := 0.0
	var jets: Array[GPUParticles3D] = []     # gerbes continues de l'étrave
	var bursts: Array[GPUParticles3D] = []   # paquet d'eau quand l'étrave plonge
	var obs: Array = []
	var horn_cd := 0.0
	var blocked := 0.0
	var engine: AudioStreamPlayer3D
	var horn: AudioStreamPlayer3D

	func fwd() -> Vector2:
		return Vector2(-sin(yaw), -cos(yaw))

var main: Node
var route: Route
var ferries: Array[Ferry] = []
var _rng := RandomNumberGenerator.new()
var _meet_t := 0.0               # s depuis la dernière rencontre
var _sent: Ferry = null          # ferry dérouté vers le joueur
var _replan := 0.0
var _routed := false
var _pass := Vector2(INF, INF)   # point de passage visé près du joueur
var _pass_len := 0.0             # m : longueur de route jusqu'à ce point
var _pass_dist := 0.0            # m : distance de passage prévue
var _on := false
var _frame := 0
var _fx: Node3D                  # fabrique de particules (SprayFX)
static var _engine_wav: AudioStreamWAV

func setup(p_main: Node) -> void:
	main = p_main
	name = "Ferries"
	BoatWake.clear_all()
	visible = false
	if not Terrain.is_bretagne():
		return
	_rng.randomize()
	var obs: Array = main.props.obstacles + main.props.dyn_obstacles
	for b: Vector4 in Terrain.beacons():
		obs.append([Vector2(b.x, b.y), Vector2(b.x + 0.01, b.y), 1.0])
	route = Route.new()
	route.setup(main.terrain, Terrain.play_bounds(), obs, Terrain.places())
	if route.stops.size() < 2:
		push_warning("Ferries : pas assez d'escales navigables")
		return
	_fx = Spray.new()
	add_child(_fx)
	for i in COUNT:
		ferries.append(_make(i))

func _exit_tree() -> void:
	for i in COUNT:
		BoatWake.clear(i)

func _make(i: int) -> Ferry:
	var f := Ferry.new()
	f.id = i
	f.root = Model.build(i)
	add_child(f.root)
	f.obs = [Vector2.ZERO, Vector2.ZERO, Model.B * 0.5, Model.TOP, "Percuté par un ferry !"]
	f.engine = _sound(engine_stream(), 34.0, -4.0, 900.0)
	f.engine.position = Vector3(0.0, 2.0, 14.0)
	f.root.add_child(f.engine)
	SoundTune.attach(f.engine, "ferry_engine")
	f.horn = _sound(load(HORN), 70.0, 2.0, 2200.0)
	f.horn.position = Vector3(0.0, 11.0, -5.0)
	f.root.add_child(f.horn)
	SoundTune.attach(f.horn, "ferry_horn")
	_make_spray(f)
	return f

## Eau arrachée par l'étrave : de chaque côté, nappes, gouttes et brume. Proue vers -Z.
func _make_spray(f: Ferry) -> void:
	for s: float in [-1.0, 1.0]:
		# [nombre, durée, genre, taille, vitesse mini, maxi, montée]
		for d: Array in [[150, 1.1, Spray.K_SHEET, 0.6, 3.0, 7.0, 0.95], [110, 1.2, Spray.K_DROP, 0.13, 4.0, 8.5, 1.2], [64, 2.0, Spray.K_MIST, 2.6, 2.0, 4.5, 0.75]]:
			var e := _emitter(d, s, false)
			e.position = Vector3(s * 1.5, 0.9, -BOW + 2.2)
			f.root.add_child(e)
			f.jets.append(e)
		for d: Array in [[170, 1.6, Spray.K_SHEET, 0.8, 5.0, 11.0, 1.3], [150, 1.7, Spray.K_DROP, 0.16, 6.0, 12.5, 1.5], [60, 2.6, Spray.K_MIST, 3.8, 3.0, 7.5, 1.0]]:
			var e := _emitter(d, s, true)
			e.position = Vector3(s * 1.2, 1.0, -BOW + 1.2)
			f.root.add_child(e)
			f.bursts.append(e)

func _emitter(d: Array, s: float, once: bool) -> GPUParticles3D:
	var e: GPUParticles3D = _fx._make(d[0], d[1], d[2], d[3], once)
	e.visibility_aabb = AABB(Vector3(-26, -6, -26), Vector3(52, 26, 52))
	var pm := e.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.5, 0.35, 2.4)
	pm.direction = Vector3(s, d[6], -0.25)
	pm.spread = 24.0
	if d[2] == Spray.K_MIST:
		pm.color_ramp = Spray._ramp(1.0)   # brume d'un gros bateau : visible de loin
	pm.initial_velocity_min = d[4]
	pm.initial_velocity_max = d[5]
	return e

func _sound(st: AudioStream, unit: float, db: float, far: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = st
	a.bus = "Effets"   # bus créé plus tard par sfx.gd : ne pas tester son existence ici
	a.unit_size = unit
	a.volume_db = db
	a.max_distance = far
	a.attenuation_filter_cutoff_hz = 6000.0
	return a

# --- API ----------------------------------------------------------------------------------------------------------------

## Menu debug : amène un ferry devant le joueur. Renvoie false s'il n'y a pas assez d'eau.
func call_ahead() -> bool:
	if not _on:
		return false
	var f := ferries[0]
	return _place_near(f, Vector2(180.0, 320.0))

# --- boucle ---------------------------------------------------------------------------------------------------------------

## Appelé chaque image par main (dt = 0 en pause).
func tick(dt: float) -> void:
	if ferries.is_empty():
		return
	var on: bool = main.mode == "free"
	if on != _on:
		_set_on(on)
	for f in ferries:
		f.engine.stream_paused = dt <= 0.0
		f.horn.stream_paused = dt <= 0.0
	if not on or dt <= 0.0:
		return
	_frame += 1
	var pp := _player()
	_meet(pp, dt)
	var cam := get_viewport().get_camera_3d()
	for f in ferries:
		_steer(f, pp, dt)
		_float(f, pp, dt)
		_wake(f)
		_spray(f, cam, dt)
	BoatWake.push(main.ocean.mat)

func _player() -> Vector2:
	return Vector2(main.player.pos.x, main.player.pos.z)

func _set_on(on: bool) -> void:
	_on = on
	visible = on
	for f in ferries:
		if on:
			main.props.dyn_obstacles.append(f.obs)
			f.engine.play(_rng.randf() * 2.0)
		else:
			main.props.dyn_obstacles.erase(f.obs)
			f.engine.stop()
			f.horn.stop()
			BoatWake.clear(f.id)
			for e in f.jets + f.bursts:
				e.emitting = false
	if not on:
		BoatWake.push(main.ocean.mat)
		return
	# début de session : un ferry déjà en vue qui vient vers le joueur, l'autre en service ailleurs
	_meet_t = 0.0
	_sent = null
	if not _place_near(ferries[0], FIRST_DIST):
		_place_at_stop(ferries[0])
	for i in range(1, ferries.size()):
		_place_at_stop(ferries[i])

func _place(f: Ferry, path: PackedVector2Array, dest: Vector2) -> void:
	f.path = path
	f.k = 1
	f.dest = dest
	f.p = path[0]
	var d := path[1] - path[0]
	f.yaw = atan2(-d.x, -d.y)
	f.rate = 0.0
	f.spd = CRUISE
	f.y = 0.0
	f.pitch = 0.0
	f.roll = 0.0
	f.blocked = 0.0
	f.trail.pts.clear()
	f.dip = 0.0
	_pose(f)

func _place_at_stop(f: Ferry) -> void:
	var pp := _player()
	for tries in 30:
		var a := route.stops[_rng.randi() % route.stops.size()]
		if a.distance_to(pp) < 700.0 or _other_near(f, a, 300.0):
			continue
		var b := _pick_dest(a)
		var path := route.path(a, b)
		if path.size() > 4:
			_place(f, path, b)
			return
	_place(f, route.path(route.stops[0], route.stops[1]), route.stops[1])

## Pose le ferry à une distance donnée du joueur, plutôt devant lui, en route pour passer à côté.
func _place_near(f: Ferry, dist: Vector2) -> bool:
	var pp := _player()
	var ahead := Vector2(-sin(main.player.yaw), -cos(main.player.yaw))
	for tries in 60:
		var spread := 0.5 + 2.6 * float(tries) / 60.0
		var far := lerpf(dist.x + 150.0, dist.y, float(tries) / 60.0)
		var q := pp + ahead.rotated(_rng.randf_range(-spread, spread)) * _rng.randf_range(dist.x, far)
		if not route.navigable(q) or _other_near(f, q, 200.0):
			continue
		# pas de départ derrière une île, d'où il mettrait des minutes à arriver
		if _route_by_player(f, q, pp) and (_pass_len < q.distance_to(pp) * 1.6 + 150.0):
			_place(f, f.path, f.dest)
			_sent = f
			_routed = true
			_replan = REPLAN
			return true
	# joueur dans une crique : le ferry part d'une route qui passe à l'eau navigable la plus proche, 350 m avant ce point
	var w := route.nearest(pp, 1200.0, true)
	if w.x == INF:
		return false
	for tries in 12:
		var a := route.path(route.stops[_rng.randi() % route.stops.size()], w)
		var i := a.size() - 1
		var left := 350.0
		while i > 0 and left > 0.0:
			left -= a[i].distance_to(a[i - 1])
			i -= 1
		if left > 0.0 or _other_near(f, a[i], 200.0):
			continue
		var dest := _pick_dest(w)
		_place(f, a.slice(i) + route.path(w, dest).slice(1), dest)
		return true
	return false

func _other_near(f: Ferry, q: Vector2, r: float) -> bool:
	for o in ferries:
		if o != f and not o.path.is_empty() and o.p.distance_to(q) < r:
			return true
	return false

func _pick_dest(from: Vector2) -> Vector2:
	var best := route.stops[0]
	for tries in 12:
		best = route.stops[_rng.randi() % route.stops.size()]
		if best.distance_to(from) > 700.0:
			break
	return best

## Route de `from` à une escale en passant à côté du joueur (point estimé à l'arrivée du ferry).
func _route_by_player(f: Ferry, from: Vector2, pp: Vector2) -> bool:
	var v := Vector2(main.player.vh.x, main.player.vh.z)
	var lead := minf(from.distance_to(pp) / (CRUISE + v.length()), 25.0)
	var c := pp + v * lead
	var dir := (c - from).normalized()
	# côté où le bateau se trouve déjà, sinon le côté le plus profond
	for side: float in [1.0, -1.0]:
		var q := c + dir.orthogonal() * PASS_SIDE * side
		var w := route.nearest(q, PASS_MAX, true)
		if w.x == INF or w.distance_to(c) < PASS_SIDE * 0.5:
			continue
		var a := route.path(from, w, c)
		# il continue droit devant après le joueur
		var dest := Vector2(INF, INF)
		var score := -2.0
		for s in route.stops:
			if s.distance_to(w) > 500.0:
				var k := (s - w).normalized().dot(dir) + _rng.randf() * 0.4
				if k > score:
					score = k
					dest = s
		if a.size() < 2 or dest.x == INF:
			continue
		var b := route.path(w, dest, c)
		if b.size() < 2:
			continue
		f.path = a + b.slice(1)
		f.k = 1
		f.dest = dest
		_pass = w
		_pass_dist = w.distance_to(c)
		_pass_len = 0.0
		for i in range(1, a.size()):
			_pass_len += a[i].distance_to(a[i - 1])
		return true
	return false

## Rencontres : compte le temps sans ferry proche et déroute le plus proche quand c'est trop long.
func _meet(pp: Vector2, dt: float) -> void:
	_meet_t += dt
	var near: Ferry = ferries[0]
	for f in ferries:
		if f.p.distance_to(pp) < near.p.distance_to(pp):
			near = f
	if near.p.distance_to(pp) < (maxf(MEET_DIST, _pass_dist + 40.0) if near == _sent else MEET_DIST):
		_meet_t = 0.0
		_sent = null
	if _sent == null and _meet_t > MEET_EVERY:
		_sent = near
		_routed = false
		_replan = 0.0
	if _sent != null:
		_replan -= dt
		if _replan <= 0.0:
			_replan = REPLAN if _routed else 2.0
			# il garde son cap tant que le point visé reste bon (sinon il hésite entre les deux côtés d'une île)
			var good := _pass.distance_to(pp) < _pass_dist + 200.0 and _sent.p.distance_to(_pass) > 70.0
			if (not good or not _routed) and route.can_turn(_sent.p):
				_routed = _route_by_player(_sent, _sent.p, pp)

func _steer(f: Ferry, pp: Vector2, dt: float) -> void:
	# point visé : le premier point de la route à plus de LOOK mètres
	while f.k < f.path.size() - 1 and f.p.distance_to(f.path[f.k]) < LOOK:
		f.k += 1
	if f.k >= f.path.size() - 1 and f.p.distance_to(f.path[-1]) < LOOK + 10.0:
		var d := _pick_dest(f.p)
		var np := route.path(f.p, d)
		if np.size() > 2:
			f.path = np
			f.k = 1
			f.dest = d
	var to := f.path[f.k] - f.p
	var err := wrapf(atan2(-to.x, -to.y) - f.yaw, -PI, PI)
	var fw := f.fwd()
	# vitesse : au ralenti dans les virages serrés (il pivote presque sur place, sans mordre sur les hauts-fonds) et si
	# quelqu'un est devant l'étrave
	var want := CRUISE * lerpf(1.0, 0.18, smoothstep(0.3, 1.1, absf(err)))
	if not route.navigable(f.p + fw * 42.0):
		want = minf(want, 1.5)
	f.horn_cd -= dt
	var rel := pp - f.p
	var along := rel.dot(fw)
	var side := absf(rel.dot(fw.orthogonal()))
	if along > 0.0 and along < 170.0 and side < 16.0:
		if f.horn_cd <= 0.0:
			f.horn_cd = 24.0
			f.horn.play()
		if along < 75.0:
			f.blocked += dt
			# il ne reste pas bloqué : après 12 s il repart au pas
			want = minf(want, 0.4 if f.blocked < 12.0 else 2.5)
	else:
		f.blocked = maxf(0.0, f.blocked - dt)
	for o in ferries:
		if o.id < f.id:
			var r := o.p - f.p
			if r.length() < 130.0 and r.dot(fw) > 0.0:
				want = minf(want, 1.0)
	f.spd = move_toward(f.spd, want, dt * (1.6 if want < f.spd else 0.5))
	f.rate = lerpf(f.rate, clampf(err * 0.6, -TURN, TURN), 1.0 - exp(-dt * 1.2))
	f.yaw = wrapf(f.yaw + f.rate * dt, -PI, PI)
	f.p += f.fwd() * f.spd * dt
	f.engine.pitch_scale = 0.75 + 0.3 * f.spd / CRUISE

## Un bateau de 46 m ne suit que la houle longue : hauteur, tangage et gîte filtrés. Au loin, une mesure sur quatre.
func _float(f: Ferry, pp: Vector2, dt: float) -> void:
	var near := f.p.distance_to(pp) < 500.0
	if near or (_frame + f.id) % 4 == 0:
		var h := dt if near else dt * 4.0
		var fw := f.fwd()
		var rt := Vector2(-fw.y, fw.x)
		var t: float = main.time_s
		BoatWake.skip = BoatWake.SEA_ONLY
		var bow := _sea(f.p + fw * 15.0, t)
		var stern := _sea(f.p - fw * 15.0, t)
		var pt := _sea(f.p - rt * 4.0, t)
		var sb := _sea(f.p + rt * 4.0, t)
		BoatWake.skip = -1
		var a := 1.0 - exp(-h * 0.9)
		f.y = lerpf(f.y, (bow + stern + pt + sb) * 0.25 * 0.6, a)
		f.pitch = lerpf(f.pitch, clampf((bow - stern) / 30.0, -0.05, 0.05), a)
		f.dip = lerpf(f.dip, bow - f.y - f.pitch * 15.0, 1.0 - exp(-h * 4.0))
		f.roll = lerpf(f.roll, clampf((sb - pt) / 8.0 * 0.35 - f.rate * 0.35, -0.07, 0.07), a)
	_pose(f)

func _sea(q: Vector2, t: float) -> float:
	return main.waves.sample(q.x, q.y, t).x

func _pose(f: Ferry) -> void:
	f.root.transform = Transform3D(Basis.from_euler(Vector3(f.pitch, f.yaw, f.roll)), Vector3(f.p.x, f.y, f.p.y))
	var ax := f.fwd() * (Model.L * 0.5 - Model.B * 0.5)
	f.obs[0] = f.p - ax
	f.obs[1] = f.p + ax
	f.obs[3] = f.y + Model.TOP

# --- eau repoussée --------------------------------------------------------------------------------------------------------

func _wake(f: Ferry) -> void:
	var fw := f.fwd()
	var bow := f.p + fw * BOW
	var k := clampf(f.spd / CRUISE, 0.0, 1.0)
	var now: float = main.time_s
	f.trail.add(0, bow, now, k)
	# l'étrave qui plonge dans la houle pousse plus d'eau, celle qui déjauge en pousse moins
	BoatWake.set_boat(f.id, f.trail, bow, fw, now, k, k * k * clampf(1.0 + f.dip * 0.5, 0.65, 1.4))

func _spray(f: Ferry, cam: Camera3D, dt: float) -> void:
	var k := clampf(f.spd / CRUISE, 0.0, 1.0)
	var on := cam != null and k > 0.35 and Settings.fx() and Vector2(cam.global_position.x, cam.global_position.z).distance_to(f.p) < FX_FAR
	for e in f.jets:
		e.emitting = on
		e.amount_ratio = clampf(k * (0.75 + f.dip * 0.5), 0.2, 1.0)
	f.burst_cd -= dt
	if on and f.burst_cd <= 0.0 and f.dip > 0.12:
		var force := clampf(0.45 + f.dip * 0.6, 0.0, 1.0) * k
		f.burst_cd = _rng.randf_range(2.6, 4.4)
		for e in f.bursts:
			e.amount_ratio = force
			e.restart()

# --- son --------------------------------------------------------------------------------------------------------------------

## Son du moteur, fabriqué une seule fois.
static func engine_stream() -> AudioStreamWAV:
	if _engine_wav == null:
		_engine_wav = _make_engine()
	return _engine_wav

## Diesel lent : 2 s en boucle, harmoniques de 21 Hz et souffle grave.
static func _make_engine() -> AudioStreamWAV:
	const SR := 22050
	var n := SR * 2
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var ph := PackedFloat32Array()
	for h in 10:
		ph.append(r.randf() * TAU)
	# bruit grave en boucle : la fin est fondue dans le début
	var nz := PackedFloat32Array()
	nz.resize(n + 4000)
	var y := 0.0
	for i in nz.size():
		y += (r.randf_range(-1.0, 1.0) - y) * 0.05
		nz[i] = y
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var t := float(i) / float(SR)
		var v := 0.0
		for h in 10:
			v += sin(TAU * 21.0 * float(h + 1) * t + ph[h]) / pow(float(h + 1), 0.6)
		var b := nz[i]
		if i < 4000:
			b = lerpf(nz[n + i], nz[i], float(i) / 4000.0)
		var beat := 0.75 + 0.25 * sin(TAU * 10.5 * t)
		bytes.encode_s16(i * 2, int(clampf(v * 0.13 * beat + b * 1.3, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w
