class_name AiCrowd
extends Node3D
## Les autres planchistes du plan d'eau (10 à 12 IA). Chacun est un vrai Windsurfer (même script
## que le joueur : physique, manœuvres, figures, modèle 3D) piloté par un AiPilot.
##
## Mode libre : deux bouées orange (une au bord, une au large). Les IA font le circuit entre les
## deux, puis certaines partent faire autre chose : vagues, sauts et figures, runs de vitesse,
## balade, ou viennent frôler le joueur pour se la péter. Leurs figures réussies près de la caméra
## s'affichent avec la touche à utiliser : un tutoriel « vu sur l'eau ».
## Course : adversaires facile / moyen / difficile qui suivent le parcours avec plus ou moins de
## précision (cap, départ, bouées mal prises) ; classement du joueur dans le HUD.
## Perfs : niveaux de détail selon la distance à la caméra (pose et voile recalculées moins
## souvent, sans gerbes ni ombres au loin, modèle du rider caché au-delà de ~450 m).

const NAMES := ["Malo", "Inès", "Yann", "Lou", "Tiago", "Nora", "Kilian", "Maëlys", "Erwan",
	"Jade", "Sacha", "Léna", "Titouan", "Romy", "Gaël", "Anouk"]
const ORANGE := Color(1.0, 0.4, 0.04)
const MAX_AI := 12
const CIRCUIT_LEN := 430.0
const RIDER_RANGE := 120.0     # au-delà, le rider n'est plus dessiné (planche et voile seules)
const FULL_RANGE := 110.0      # au-delà (ou hors écran), déplacement simplifié seulement
const TRAIL_STEP := 3.0        # traînées blanches à plat : un point tous les 3 m
const TRAIL_N := 40
const GEAR_RANGE := 900.0

var main: Node
var mode := ""                 # "" | "free" | "race"
var level := 2                 # course : 1 facile, 2 moyen, 3 difficile
var riders: Array = []         # Windsurfer
var pilots: Array = []         # AiPilot
var mem: Array = []            # état de tâche par IA (Dictionary)
var _tier: Array = []
var _rng := RandomNumberGenerator.new()
var _built := 0
var _active := 0

# mode libre
var mark_a := Vector2.ZERO     # bouée du bord
var mark_b := Vector2.ZERO     # bouée du large
var _buoys: Array = []
var _buoy_mesh: ArrayMesh
var _buoy_mat: Material
var _buzz_cd := 6.0
var _note_cd := 0.0
var _pair_cd := {}
var _pass_cd: Array = []
var _far_acc: Array = []
var _kin: Array = []           # true : déplacement simplifié (loin ou hors écran)
var _kin_dirty: Array = []
var _kin_pen: Array = []       # pénalité de vitesse après un changement de bord (s)
var _kin_cd: Array = []        # sonde de fond / anti-va-et-vient
var _kin_v: Array = []
var _trails: Array = []        # PackedVector3Array par IA (le plus récent en dernier)
var _trail_mi: MeshInstance3D
var _trail_mesh: ImmediateMesh

# course
var race_order: Array = []     # indices d'IA arrivées, dans l'ordre
var _player_rank_done := false
var _race_t := 0.0

func setup(p_main: Node) -> void:
	main = p_main
	_rng.randomize()
	_buoy_mesh = Race.inflatable_mesh(0.75, 0.8)
	_buoy_mat = Props._paint(ORANGE, 0.16, 0.18, 7.0, 0.0)
	for k in 2:
		var root := Node3D.new()
		root.top_level = true
		var mi := MeshInstance3D.new()
		mi.mesh = _buoy_mesh
		mi.position.y = 0.8
		mi.material_override = _buoy_mat
		mi.set_instance_shader_parameter("y_off", 0.8)
		root.add_child(mi)
		root.visible = false
		add_child(root)
		_buoys.append({"node": root, "pos": Vector2.ZERO, "up": Vector3.UP, "spin": randf() * TAU,
			"off": Vector2.ZERO, "vel": Vector2.ZERO})
	_trail_mesh = ImmediateMesh.new()
	_trail_mi = MeshInstance3D.new()
	_trail_mi.mesh = _trail_mesh
	_trail_mi.top_level = true
	_trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.no_depth_test = false
	_trail_mi.material_override = tm
	add_child(_trail_mi)
	visible = false

## Crée les planchistes (une fois, pendant le chargement : ~0,1 s chacun).
func build(n: int) -> void:
	n = clampi(n, 0, MAX_AI)
	while _built < n:
		var i := _built
		var p := AiPilot.new()
		var w := Windsurfer.new()
		w.ai = p
		w.name = "IA_%d" % i
		var g := AiGear.choose(_rng, Settings.wind_kts, "free", 0.6, {})
		w.gear_over = g
		add_child(w)
		w.setup(main)
		p.setup(w, main, _rng.randi())
		p.nick = NAMES[i % NAMES.size()]
		w.died.connect(_on_died.bind(i))
		w.notify.connect(_on_notify.bind(i))
		w.visible = false
		riders.append(w)
		pilots.append(p)
		mem.append({})
		_pass_cd.append(0.0)
		_far_acc.append(0.0)
		_tier.append(-1)
		_kin.append(false)
		_kin_dirty.append(false)
		_kin_pen.append(0.0)
		_kin_cd.append(0.0)
		_kin_v.append(0.0)
		_trails.append(PackedVector3Array())
		if w.rig._mat_sail:
			w.rig._mat_sail.refraction_enabled = false
		_built += 1

func _collect(n: Node, out: Array) -> void:
	if n is GeometryInstance3D and not (n is GPUParticles3D):
		out.append(n)
	for c in n.get_children():
		_collect(c, out)

func count_wanted() -> int:
	return clampi(int(Settings.q.get("ai_n", 5)), 0, MAX_AI)

# --- Démarrage / arrêt --------------------------------------------------------------------

func stop() -> void:
	mode = ""
	_active = 0
	visible = false
	for w: Windsurfer in riders:
		w.visible = false
	for b in _buoys:
		b.node.visible = false
	race_order.clear()
	for i in _trails.size():
		_trails[i] = PackedVector3Array()
	if _trail_mesh:
		_trail_mesh.clear_surfaces()

func start_free() -> void:
	stop()
	if not bool(Settings.q.get("ai_free", true)):
		return
	var n := count_wanted()
	build(n)
	if n == 0:
		return
	mode = "free"
	_active = n
	visible = true
	_place_free_marks()
	var used := {}
	# un profil de chaque d'abord (vitesse, sauts, vagues, balade), puis on complète
	var styles := ["speed", "jump", "wave", "free"]
	var extra := ["jump", "speed", "free", "jump", "wave", "speed", "jump", "free"]
	extra.shuffle()
	styles.append_array(extra)
	var head := styles.slice(0, n)
	head.shuffle()
	styles = head
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = styles[i % styles.size()]
		p.skill = clampf(_rng.randfn(0.62, 0.18), 0.2, 0.97)
		if p.style == "jump":
			p.skill = clampf(p.skill + 0.12, 0.35, 0.98)
		p.lazy = 0.0
		p.brake = false
		p.configure()
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, p.style, p.skill, used))
		var ab := mark_b - mark_a
		var t := _rng.randf_range(0.1, 0.9)
		var lane := _rng.randf_range(-70.0, 70.0)
		var perp := Vector2(-ab.y, ab.x).normalized()
		var sp := mark_a + ab * t + perp * lane
		sp = _wet_point(sp)
		var to_b := _rng.randf() < 0.5
		mem[i] = {"task": "circuit", "to_b": to_b, "lane": lane, "laps": 0, "t": 0.0,
			"wp": Vector2.ZERO, "out": true, "stuck": 0.0}
		var dir := (mark_b if to_b else mark_a) - sp
		_spawn(i, sp, dir)
		pilots[i].set_goal(_circuit_goal(i))

func start_race(lvl: int) -> void:
	stop()
	level = clampi(lvl, 0, 3)
	if level == 0:
		return
	var n := count_wanted()
	build(n)
	if n == 0:
		return
	mode = "race"
	_active = n
	visible = true
	race_order.clear()
	_player_rank_done = false
	_race_t = 0.0
	var race: Race = main.race
	var h0: Vector2 = race.headings[0]
	var perp := Vector2(-h0.y, h0.x)
	var used := {}
	var mu: float = [0.0, 0.34, 0.6, 0.86][level]
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = "race"
		p.skill = clampf(_rng.randfn(mu, 0.07), 0.15, 0.98)
		p.lazy = 0.4
		p.brake = false
		p.configure()
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, "race", p.skill, used))
		var sp: Vector2 = race.start_c - h0 * _rng.randf_range(35.0, 75.0) + perp * _rng.randf_range(-70.0, 70.0)
		sp = _wet_point(sp)
		var lat := _rng.randf_range(-0.8, 0.8) * Race.LINE_HALF
		# départ : les bons partent au bon moment, les autres trop tôt ou trop tard
		# retard au départ (s) : les bons pile au canon, les autres un peu après
		var early := absf(_rng.randfn(lerpf(3.0, 0.3, p.skill), lerpf(2.0, 0.5, p.skill)))
		mem[i] = {"leg": 0, "lat": lat, "early": early, "go": false, "gun": false, "ocs": false, "fin": -1.0,
			"hover": _rng.randf_range(22.0, 45.0), "hs": 1.0 if _rng.randf() < 0.5 else -1.0,
			"prev_side": -1.0, "aim": Vector2.ZERO, "aim_k": -1, "miss": false, "wide": false, "stuck": 0.0,
			# départ volé volontaire : rare, en facile seulement (puis retour derrière la ligne)
			"jump_gun": level == 1 and _rng.randf() < 0.1}
		_spawn(i, sp, perp * (1.0 if _rng.randf() < 0.5 else -1.0))

func _equip(i: int, g: Dictionary) -> void:
	var w: Windsurfer = riders[i]
	w.gear_over = g
	w.apply_gear()
	pilots[i].over = float(g.get("over", 0.0))
	# couleurs : teinte multipliée sur la voile et le pont (pas de texture repeinte)
	if w.rig._mat_sail:
		w.rig._mat_sail.albedo_color = g.get("sail_tint", Color.WHITE)
		w.rig._mat_sail.refraction_enabled = false
	var hull_mi := w.board.get_node_or_null("Hull") as MeshInstance3D if w.board else null
	if hull_mi and hull_mi.mesh and hull_mi.mesh.get_surface_count() > 0:
		var m0 := hull_mi.mesh.surface_get_material(0)
		if m0 is BaseMaterial3D:
			var dm := (m0 as BaseMaterial3D).duplicate() as BaseMaterial3D
			dm.albedo_color = g.get("deck_tint", Color.WHITE)
			hull_mi.set_surface_override_material(0, dm)
	_tier[i] = -1

func _spawn(i: int, p: Vector2, dir: Vector2) -> void:
	var w: Windsurfer = riders[i]
	var y := atan2(-dir.x, -dir.y)
	w.respawn({"pos": Vector3(p.x, 0.0, p.y), "yaw": y})
	w.visible = true
	_trails[i] = PackedVector3Array()
	_kin[i] = false
	_tier[i] = -1
	# départ lancé quand il y a du vent : pas douze planchistes plantés à l'arrêt
	if Settings.wind_kts >= 12.0 and mode == "free":
		w.dbg_plane()
		w.vf = maxf(w.plane_on + 1.5, 6.0)
		w.vh = Vector3(-sin(y), 0, -cos(y)) * w.vf
	w.score = 0

# --- Déplacement simplifié (IA loin ou hors écran) -----------------------------------------

## Vitesse de croisière selon l'angle au vent (m/s), sans physique : une polaire grossière.
func _polar(twa_abs: float, p: AiPilot) -> float:
	var a := rad_to_deg(twa_abs)
	var k := 0.0
	if a < 38.0:
		k = 0.15
	elif a < 90.0:
		k = lerpf(0.75, 1.15, (a - 38.0) / 52.0)
	elif a < 125.0:
		k = lerpf(1.15, 1.2, (a - 90.0) / 35.0)
	else:
		k = lerpf(1.2, 0.75, clampf((a - 125.0) / 55.0, 0.0, 1.0))
	var wms := Settings.wind_ms()
	var v := wms * k * lerpf(0.82, 1.04, p.skill)
	if wms < 5.5:
		v *= 0.6     # pas de planing
	return clampf(v, 1.5, 16.0)

func _to_kin(i: int) -> void:
	var w: Windsurfer = riders[i]
	_kin[i] = true
	_kin_v[i] = w.vh.length()
	_kin_pen[i] = 0.0
	if w.state != Windsurfer.S.SAILING:
		w.state = Windsurfer.S.SAILING
		_kin_dirty[i] = true
	w.lod = 2
	if _tier[i] != 2:
		_set_tier(i, 2)

func _to_full(i: int) -> void:
	var w: Windsurfer = riders[i]
	_kin[i] = false
	_tier[i] = -1
	var v: float = _kin_v[i]
	var fwd := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	w.state = Windsurfer.S.SAILING
	if v > w.plane_on:
		w.dbg_plane()
	w.vf = v
	w.vh = fwd * v
	w.yaw_rate = 0.0
	w.visible = true
	if w.rider.has_method("snap_pose"):
		w.rider.snap_pose()

func _kin_step(i: int, dt: float) -> void:
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	if w.true_wind.length() < 0.1:
		var wd := Settings.wind_to_dir() * Settings.wind_ms()
		w.true_wind = Vector3(wd.x, 0.0, wd.y)
	var pp := Vector2(w.pos.x, w.pos.z)
	var s := w.side
	var beta := p._twa_of(p.goal - pp) if p.has_goal else s * deg_to_rad(100.0)
	var ab := absf(beta)
	var want := beta
	var flip := false
	_kin_cd[i] = float(_kin_cd[i]) - dt
	if ab < p.twa_up:
		want = s * p.twa_up
		flip = beta * s < -deg_to_rad(4.0)
	elif ab > p.twa_dn:
		want = s * p.twa_dn
		flip = beta * s < -deg_to_rad(4.0)
	elif beta * s < 0.0:
		flip = true
	# fond ou bord de carte devant : on change de bord (sonde toutes les 0,5 s)
	if not flip and float(_kin_cd[i]) <= 0.0:
		_kin_cd[i] = 0.5
		if not p._safe_dir(p._dir_of_twa(s * absf(want)), 45.0):
			flip = true
	if flip and float(_kin_pen[i]) <= 0.0:
		var upwind := ab < deg_to_rad(90.0)
		s = -s
		w.side = s
		_kin_pen[i] = 2.5 if upwind else 1.2
		_kin_dirty[i] = true
		_kin_cd[i] = 2.0
	want = s * absf(want)
	var yt := p._from_yaw() + want
	var err := wrapf(yt - w.yaw, -PI, PI)
	w.yaw += clampf(err, -1.1 * dt, 1.1 * dt) if float(_kin_pen[i]) <= 0.0 else clampf(err, -2.2 * dt, 2.2 * dt)
	_kin_pen[i] = maxf(float(_kin_pen[i]) - dt, 0.0)
	w.twa = wrapf(w.yaw - p._from_yaw(), -PI, PI)
	var vt := _polar(absf(w.twa), p) * (0.45 if float(_kin_pen[i]) > 0.0 else 1.0)
	_kin_v[i] = move_toward(float(_kin_v[i]), vt, dt * (0.9 if vt > float(_kin_v[i]) else 2.5))
	var fwd := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	w.vf = _kin_v[i]
	w.vh = fwd * w.vf
	w.pos += w.vh * dt
	w.pos.y = w.water_h
	w.planing = 1.0 if w.vf > w.plane_on else 0.0

# --- Traînées blanches à plat (tracé des IA, lisible de loin) -------------------------------

func _trail_drop(i: int) -> void:
	var w: Windsurfer = riders[i]
	var tr: PackedVector3Array = _trails[i]
	var p := Vector3(w.pos.x, w.water_h + 0.12, w.pos.z)
	if w.state == Windsurfer.S.AIR or w.state == Windsurfer.S.FALL or w.state == Windsurfer.S.WATER:
		return
	if tr.is_empty() or tr[tr.size() - 1].distance_to(p) >= TRAIL_STEP:
		tr.append(p)
		if tr.size() > TRAIL_N:
			tr.remove_at(0)
		_trails[i] = tr

func _trail_build(cp: Vector3) -> void:
	_trail_mesh.clear_surfaces()
	var any := false
	for i in _active:
		if (_trails[i] as PackedVector3Array).size() >= 2:
			any = true
	if not any:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _active:
		var tr: PackedVector3Array = _trails[i]
		var n := tr.size()
		if n < 2:
			continue
		var w: Windsurfer = riders[i]
		# dernier segment jusqu'à la planche
		var pts := tr.duplicate()
		pts.append(Vector3(w.pos.x, w.water_h + 0.12, w.pos.z))
		var m := pts.size()
		var scale := maxf(1.0, cp.distance_to(w.pos) / 110.0)
		for k in range(m - 1):
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
			if dir.length_squared() < 1e-4:
				continue
			dir = dir.normalized()
			var nrm := Vector3(-dir.z, 0.0, dir.x)
			var fa := float(k) / float(m - 1)          # 0 = bout de la traînée, 1 = planche
			var fb := float(k + 1) / float(m - 1)
			var wa := lerpf(1.3, 0.35, fa) * scale
			var wb := lerpf(1.3, 0.35, fb) * scale
			var ca := Color(1, 1, 1, 0.5 * fa)
			var cb := Color(1, 1, 1, 0.5 * fb)
			_trail_mesh.surface_set_color(ca)
			_trail_mesh.surface_add_vertex(a + nrm * wa)
			_trail_mesh.surface_add_vertex(a - nrm * wa)
			_trail_mesh.surface_set_color(cb)
			_trail_mesh.surface_add_vertex(b + nrm * wb)
			_trail_mesh.surface_set_color(ca)
			_trail_mesh.surface_add_vertex(a - nrm * wa)
			_trail_mesh.surface_set_color(cb)
			_trail_mesh.surface_add_vertex(b - nrm * wb)
			_trail_mesh.surface_add_vertex(b + nrm * wb)
	_trail_mesh.surface_end()

## Point d'eau profonde le plus proche (évite d'apparaître sur un haut-fond).
func _wet_point(p: Vector2) -> Vector2:
	var t = main.terrain
	if t.depth_at(p.x, p.y) > 4.0:
		return p
	for r in range(1, 30):
		for k in 12:
			var a := TAU * k / 12.0
			var q := p + Vector2(cos(a), sin(a)) * r * 15.0
			if t.depth_at(q.x, q.y) > 4.0:
				return q
	return p

# --- Bouées du mode libre -------------------------------------------------------------------

## A : devant la plage, par ~4 m de fond ; B : au large, à ~430 m, sur un bord de travers
## (aller et retour au reaching, sans tirer de bords).
func _place_free_marks() -> void:
	var t = main.terrain
	var spawn: Dictionary = main.free_spawn()
	var sp: Vector3 = spawn.get("pos", Vector3(-96, 0, -95))
	var ax := sp.x + 40.0
	mark_a = _depth_point(ax, 4.5)
	var wd: Vector2 = Settings.wind_to_dir()
	var from := -wd
	var best := Vector2(mark_a.x, mark_a.y - CIRCUIT_LEN)
	var best_s := -1e9
	for k in 72:
		var a := TAU * k / 72.0
		var u := Vector2(sin(a), -cos(a))
		var twa := absf(rad_to_deg(u.angle_to(from)))
		if twa < 62.0 or twa > 125.0:
			continue
		var b := mark_a + u * CIRCUIT_LEN
		var ok := true
		for s in range(1, 9):
			var q := mark_a + u * CIRCUIT_LEN * s / 8.0
			if t.depth_at(q.x, q.y) < 5.0 or absf(q.x) > 1100.0 or q.y < -1300.0:
				ok = false
				break
		if not ok:
			continue
		var score := -u.y * 2.0 - absf(twa - 95.0) / 40.0
		if score > best_s:
			best_s = score
			best = b
	mark_b = best
	_buoys[0].pos = mark_a
	_buoys[1].pos = mark_b
	for b in _buoys:
		b.off = Vector2.ZERO
		b.vel = Vector2.ZERO
		b.node.visible = true
	_update_buoys(0.0, true)

## Point face à la plage (abscisse x) où le fond atteint `depth` m.
func _depth_point(x: float, depth: float) -> Vector2:
	var t = main.terrain
	var z: float = t.shore_z(x) - 10.0
	for k in 400:
		if t.depth_at(x, z) >= depth:
			return Vector2(x, z)
		z -= 5.0
	return Vector2(x, z)

func _update_buoys(dt: float, snap: bool) -> void:
	var waves = main.waves
	var t: float = main.time_s
	var k := 1.0 if snap else clampf(dt * 4.0, 0.0, 1.0)
	for b in _buoys:
		if not b.node.visible:
			continue
		if not snap and dt > 0.0:
			var vel: Vector2 = b.vel
			var off: Vector2 = b.off
			vel += (-off * 2.5 - vel * 1.6) * dt
			off += vel * dt
			b.vel = vel
			b.off = off
		var bp: Vector2 = b.pos + b.off
		var s: Vector4 = waves.sample(bp.x, bp.y, t)
		var up := Vector3(-s.y, 1.0, -s.z).normalized()
		var cur: Vector3 = b.up
		cur = cur.lerp(up, k).normalized()
		b.up = cur
		var bs := Basis(Quaternion(Vector3.UP, cur)) * Basis(Vector3.UP, b.spin)
		b.node.transform = Transform3D(bs, Vector3(bp.x, s.x - 0.42, bp.y))

func free_marks() -> Array:
	if mode != "free":
		return []
	return [Vector3(mark_a.x, 0.0, mark_a.y), Vector3(mark_b.x, 0.0, mark_b.y)]

# --- Boucle --------------------------------------------------------------------------------

var us_step := 0
var us_vis := 0
var last_us := 0              # coût du dernier tick (µs), pour les tests et le journal de perfs

func tick(dt: float) -> void:
	if mode == "" or _active == 0:
		last_us = 0
		return
	var t0 := Time.get_ticks_usec()
	var cam: Camera3D = main.camera
	var cp := cam.global_position
	var cf := -cam.global_transform.basis.z
	_note_cd -= dt
	if mode == "free":
		_update_buoys(dt, false)
		_buzz_cd -= dt
		if _buzz_cd <= 0.0:
			_buzz_cd = _rng.randf_range(10.0, 25.0)
			_maybe_buzz()
	else:
		_race_t += dt
	# les deux IA les plus proches seulement peuvent avoir la physique complète
	var near_a := -1
	var near_b := -1
	var da := 1e9
	var db := 1e9
	for i in _active:
		var dd: float = riders[i].pos.distance_squared_to(cp)
		if dd < da:
			near_b = near_a
			db = da
			near_a = i
			da = dd
		elif dd < db:
			near_b = i
			db = dd
	for i in _active:
		var w: Windsurfer = riders[i]
		var p: AiPilot = pilots[i]
		if mode == "free":
			_free_task(i, dt)
		else:
			_race_task(i, dt)
		var rel := w.pos - cp
		var d := rel.length()
		var on_screen := cam.is_position_in_frustum(w.pos + Vector3.UP * 2.0) or cam.is_position_in_frustum(w.pos + Vector3.UP * 5.5)
		# physique complète : proche et à l'écran (ou tout près, pour les frôlements et collisions)
		var want_full := (i == near_a or i == near_b) and ((d < FULL_RANGE and on_screen) or d < 30.0)
		if want_full != (not _kin[i]):
			if want_full:
				_to_full(i)
			elif w.state == Windsurfer.S.SAILING or not on_screen or d > FULL_RANGE * 1.5:
				_to_kin(i)
		var t1 := Time.get_ticks_usec()
		if not _kin[i]:
			var tier := 0 if d < 40.0 else 1
			w.lod = tier
			w.vis_every = 1 if tier == 0 else 2
			if tier != _tier[i]:
				_set_tier(i, tier)
			if not w.visible:
				w.visible = true
			p.update(dt)
			var ns := 2 if (tier == 0 and dt > 1.0 / 55.0) else 1
			for k in ns:
				w._step(dt / ns)
			var t2 := Time.get_ticks_usec()
			w._update_visuals(dt)
			us_step += t2 - t1
			us_vis += Time.get_ticks_usec() - t2
		else:
			# déplacement seul ; rien n'est dessiné hors écran
			_kin_step(i, dt)
			var t2 := Time.get_ticks_usec()
			var show := on_screen and d < GEAR_RANGE
			if w.visible != show:
				w.visible = show
			if show:
				if _tier[i] != 2:
					_set_tier(i, 2)
				w.global_position = w.pos
				w.rotation = Vector3(0.0, w.yaw, 0.0)
				if _kin_dirty[i]:
					# changement de bord : on repose une fois voile et rider de l'autre côté
					_kin_dirty[i] = false
					w.lod = 2
					w.vis_every = 1
					w._update_visuals(0.016)
			us_step += t2 - t1
			us_vis += Time.get_ticks_usec() - t2
		_trail_drop(i)
		_stuck_check(i, dt)
	_trail_build(cp)
	_collisions(dt)
	last_us = Time.get_ticks_usec() - t0

func _set_tier(i: int, tier: int) -> void:
	_tier[i] = tier
	var w: Windsurfer = riders[i]
	var rg: Array = []
	var gg: Array = []
	_collect(w.rider, rg)
	for c in w.hull.get_children():
		if c != w.rider:
			_collect(c, gg)
	# ombres : seulement l'IA la plus proche (planche et voile), jamais le rider
	var shadow_rider := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow_gear := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tier == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for gi in rg:
		gi.cast_shadow = shadow_rider
		gi.visibility_range_end = RIDER_RANGE
		gi.visibility_range_end_margin = 30.0
	for gi in gg:
		gi.cast_shadow = shadow_gear
		gi.visibility_range_end = GEAR_RANGE
		gi.visibility_range_end_margin = 60.0

func _stuck_check(i: int, dt: float) -> void:
	var w: Windsurfer = riders[i]
	var m: Dictionary = mem[i]
	if w.vh.length() < 1.0 and w.state != Windsurfer.S.AIR:
		m.stuck = float(m.get("stuck", 0.0)) + dt
	else:
		m.stuck = 0.0
	if float(m.stuck) > 45.0:
		m.stuck = 0.0
		_respawn_ai(i)

func _respawn_ai(i: int) -> void:
	var p := mark_a.lerp(mark_b, _rng.randf_range(0.2, 0.8)) if mode == "free" else Vector2(riders[i].pos.x, riders[i].pos.z)
	if mode == "race":
		var race: Race = main.race
		var tgt := _race_target(i)
		p = p.lerp(tgt, 0.3)
		if race.phase == "prep":
			p = race.start_c - race.headings[0] * 90.0
	p = _wet_point(p)
	var dir := Vector2(-Settings.wind_to_dir().y, Settings.wind_to_dir().x)
	_spawn(i, p, dir)

func _on_died(_reason: String, i: int) -> void:
	var w: Windsurfer = riders[i]
	pilots[i].crashes += 1
	if w._safe_hist.size() > 0 and not _reason.begins_with("Trop longtemps") and not _reason.begins_with("Perdu"):
		w.recover()
	else:
		_respawn_ai(i)

## Figures réussies des IA près de la caméra : affichées avec la touche à utiliser.
func _on_notify(text: String, kind: String, i: int) -> void:
	if kind != "trick" or mode != "free" or _note_cd > 0.0:
		return
	var w: Windsurfer = riders[i]
	if w.pos.distance_to(main.camera.global_position) > 140.0:
		return
	var hint := _trick_hint(text)
	if hint == "":
		return
	_note_cd = 6.0
	main.hud.notify("%s : %s  ·  %s" % [pilots[i].nick, text.split("  ×")[0].replace(" !", ""), hint], "info")

static func _k(a: String, alt: String) -> String:
	var k := UITheme.key_label(a)
	return k if k != "" else alt

func _trick_hint(t: String) -> String:
	var classic := str(Settings.controls) == "classique"
	var up := _k("abattre", "flèche haut") if classic else _k("border", "flèche haut")
	var dn := _k("lofer", "flèche bas") if classic else _k("deborder", "flèche bas")
	var lr := UITheme.keys_label(["deborder", "border"] if classic else ["gauche", "droite"])
	if lr == "":
		lr = "flèches gauche/droite"
	var jump := _k("saut", "Espace")
	if t.contains("BACKFLIP"):
		return "en l'air, maintenez %s" % up
	if t.contains("FRONTFLIP"):
		return "en l'air, maintenez %s" % dn
	if t.contains("HÉLICO"):
		return "en l'air, maintenez %s" % lr
	if t.contains("NO-FOOTER"):
		return "en l'air, maintenez %s + %s" % [_k("harnais", "F"), jump]
	if t.contains("TABLE TOP"):
		return "en l'air, maintenez %s" % _k("manoeuvre", "E")
	if t.contains("ONE-FOOTER"):
		return "en l'air, maintenez %s" % _k("harnais", "F")
	if t.contains("TWEAK"):
		return "en l'air, maintenez %s" % jump
	if t.contains("couché"):
		return "maintenez %s pendant l'empannage" % _k("manoeuvre", "E")
	if t.contains("SURF"):
		return "descendez la face d'une vague au planing"
	return ""

# --- Mode libre : tâches ---------------------------------------------------------------------

func _circuit_goal(i: int) -> Vector2:
	var m: Dictionary = mem[i]
	var ab := mark_b - mark_a
	var perp := Vector2(-ab.y, ab.x).normalized()
	var tgt := mark_b if m.to_b else mark_a
	# on vise un peu au-delà de la bouée, dans son couloir : le virage se fait autour
	return tgt + perp * float(m.lane) * 0.35 + ab.normalized() * (25.0 if m.to_b else -25.0)

func _free_task(i: int, dt: float) -> void:
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	m.t = float(m.t) + dt
	var pp := Vector2(w.pos.x, w.pos.z)
	match str(m.task):
		"circuit":
			var g := _circuit_goal(i)
			p.set_goal(g)
			var buoy := mark_b if m.to_b else mark_a
			if pp.distance_to(buoy) < 45.0 or pp.distance_to(g) < 30.0:
				m.to_b = not m.to_b
				m.laps = int(m.laps) + 1
				if int(m.laps) >= 2 and _rng.randf() < 0.5:
					_next_task(i)
		"wave":
			# va-et-vient dans les vagues de bord : sortie face aux vagues (sauts), retour en surfant
			if float(m.t) < 0.05 or pp.distance_to(m.wp) < 30.0:
				m.out = not m.out
				var x: float = mark_a.x + _rng.randf_range(-220.0, 220.0)
				m.wp = _depth_point(x, 11.0 if m.out else 4.5)
			p.set_goal(m.wp)
			p.jump_rate = 0.85 if m.out else 0.15
			if float(m.t) > 150.0:
				_next_task(i)
		"explore", "speedrun":
			p.set_goal(m.wp)
			if pp.distance_to(m.wp) < 40.0 or float(m.t) > 120.0:
				_next_task(i, "circuit")
		"buzz":
			var pl: Windsurfer = main.player
			var pv := Vector2(pl.vh.x, pl.vh.z)
			var side := Vector2(-pv.y, pv.x).normalized() * 6.0 * float(m.get("bs", 1.0))
			var tgt := Vector2(pl.pos.x, pl.pos.z) + pv * 1.2 + side
			p.set_goal(tgt)
			var d: float = pp.distance_to(Vector2(pl.pos.x, pl.pos.z))
			if float(m.t) > 25.0 or d > 300.0 or pl.state == Windsurfer.S.FALL or pl.state == Windsurfer.S.WATER:
				_next_task(i, "circuit")

func _next_task(i: int, force := "") -> void:
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	p.configure()
	var task := force
	if task == "":
		var r := _rng.randf()
		match p.style:
			"wave":
				task = "wave" if r < 0.75 else "circuit"
			"speed":
				task = "speedrun" if r < 0.35 else "circuit"
			"jump":
				task = "circuit" if r < 0.5 else ("explore" if r < 0.8 else "wave")
			_:
				task = "explore" if r < 0.4 else ("wave" if r < 0.55 else "circuit")
	m.task = task
	m.t = 0.0
	m.laps = 0
	var pp := Vector2(riders[i].pos.x, riders[i].pos.z)
	match task:
		"explore":
			m.wp = _random_water(pp, 250.0, 550.0)
		"speedrun":
			# long bord de travers, le plus loin possible
			var from := -Settings.wind_to_dir()
			var s := 1.0 if _rng.randf() < 0.5 else -1.0
			var u := from.rotated(s * deg_to_rad(_rng.randf_range(100.0, 120.0)))
			m.wp = _clip_water(pp, u, 650.0)
		"wave":
			m.out = false
			m.wp = _depth_point(mark_a.x + _rng.randf_range(-200.0, 200.0), 11.0)
		"circuit":
			var ab := mark_b - mark_a
			m.to_b = (pp - mark_a).dot(ab) < ab.length_squared() * 0.5
			p.set_goal(_circuit_goal(i))

func _random_water(c: Vector2, rmin: float, rmax: float) -> Vector2:
	var t = main.terrain
	for k in 30:
		var a := _rng.randf() * TAU
		var q := c + Vector2(cos(a), sin(a)) * _rng.randf_range(rmin, rmax)
		q.x = clampf(q.x, -900.0, 900.0)
		q.y = clampf(q.y, -1200.0, -120.0)
		if t.depth_at(q.x, q.y) > 6.0:
			return q
	return mark_b

func _clip_water(c: Vector2, u: Vector2, len: float) -> Vector2:
	var t = main.terrain
	var last := c
	for k in range(1, 27):
		var q := c + u * len * k / 26.0
		if t.depth_at(q.x, q.y) < 6.0 or absf(q.x) > 1100.0 or q.y < -1300.0:
			break
		last = q
	return last if last.distance_to(c) > 120.0 else mark_b

## Frimeur : un bon planchiste vient frôler le joueur quand il plane.
func _maybe_buzz() -> void:
	var pl: Windsurfer = main.player
	if pl.state != Windsurfer.S.SAILING or pl.planing < 0.4:
		return
	var best := -1
	var bd := 220.0
	for i in _active:
		var p: AiPilot = pilots[i]
		if p.style == "speed" or p.skill < 0.5 or str(mem[i].task) == "buzz":
			continue
		var d: float = riders[i].pos.distance_to(pl.pos)
		if d < bd and riders[i].state == Windsurfer.S.SAILING:
			bd = d
			best = i
	if best >= 0 and _rng.randf() < 0.6:
		_next_task(best, "buzz")
		mem[best].bs = 1.0 if _rng.randf() < 0.5 else -1.0

# --- Course -------------------------------------------------------------------------------------

func _race_target(i: int) -> Vector2:
	var race: Race = main.race
	var m: Dictionary = mem[i]
	var leg := int(m.leg)
	var n := race.headings.size()
	if leg <= 0:
		return race.start_c
	if leg >= n:
		return race.finish_c
	return race.gybe_marks[leg - 1]

func _race_task(i: int, dt: float) -> void:
	var race: Race = main.race
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	var pp := Vector2(w.pos.x, w.pos.z)
	var n := race.headings.size()
	var h0: Vector2 = race.headings[0]
	var perp0 := Vector2(-h0.y, h0.x)
	var side0 := (pp - race.start_c).dot(h0)
	var lat0 := (pp - race.start_c).dot(perp0)
	p.brake = false
	if float(m.fin) >= 0.0:
		# arrivé : on se dégage tranquillement sous le vent de la ligne
		p.lazy = 0.8
		p.set_goal(race.finish_c + race._t * 220.0 + perp0 * float(m.lat) * 3.0)
		return
	var leg := int(m.leg)
	if leg == 0:
		var dline := race.start_c + perp0 * float(m.lat)
		if race.phase == "prep":
			var to_line := maxf(-side0, 0.0)
			# vitesse de lancement : celle du planing, pas celle de l'attente voile choquée
			var v_est := maxf(w.vh.length(), clampf(Settings.wind_ms() * 0.75, 4.0, 9.0))
			if absf(p._twa_of(h0)) < p.twa_up + deg_to_rad(5.0):
				v_est *= 0.6     # départ au près : on remonte en bords, la ligne se rapproche moins vite
			var t_arr := to_line / v_est + 1.5      # 1,5 s pour relancer
			var t_need := t_arr + maxf(float(m.early), 0.0)
			if m.get("jump_gun", false):
				t_need += 4.0
			if race.countdown <= t_need:
				m.go = true
			if m.go and not m.get("jump_gun", false):
				# lancé mais nettement en avance : on choque un peu ; tout près de la ligne on la longe
				if t_arr < race.countdown - 2.5:
					p.brake = true
				if side0 > -lerpf(14.0, 6.0, p.skill) and race.countdown > 0.6:
					p.lazy = 0.6
					p.brake = true
					p.set_goal(race.start_c - h0 * 14.0 + perp0 * float(m.hs) * 250.0)
					if absf(lat0) > Race.LINE_HALF * 0.9 and signf(lat0) == float(m.hs):
						m.hs = -float(m.hs)
					m.prev_side = side0
					return
			if not m.go:
				# attente derrière la ligne : petits bords en travers, voile choquée
				p.lazy = 0.75
				var hp := race.start_c - h0 * float(m.hover) + perp0 * float(m.hs) * 45.0
				if pp.distance_to(hp) < 20.0:
					m.hs = -float(m.hs)
				p.set_goal(hp)
				if side0 > -25.0:
					p.brake = true
				return
		if race.phase != "prep" and not m.gun:
			m.gun = true
			m.go = true
			# départ volé : au coup de canon, encore au-delà de la ligne -> on revient
			if side0 >= 0.0 and absf(lat0) < Race.LINE_HALF * 1.5:
				m.ocs = true
		if m.ocs:
			p.lazy = 0.3
			p.set_goal(race.start_c - h0 * 40.0 + perp0 * float(m.lat))
			if side0 < -5.0:
				m.ocs = false
			m.prev_side = side0
			return
		p.lazy = 0.0
		p.set_goal(dline + h0 * 60.0)
		# ligne coupée après le canon (tolérant sur le travers : pas de demi-tour pour 10 m)
		if race.phase != "prep" and side0 >= 0.0 and absf(lat0) <= Race.LINE_HALF * 2.0:
			m.leg = 1
			m.aim_k = -1
		m.prev_side = side0
		return
	p.lazy = 0.0
	if leg >= n:
		var hl: Vector2 = race.headings[n - 1]
		var pl := Vector2(-hl.y, hl.x)
		var sf := (pp - race.finish_c).dot(hl)
		var lf := (pp - race.finish_c).dot(pl)
		p.set_goal(race.finish_c + pl * float(m.lat) * 0.6 + hl * 40.0)
		if sf >= 0.0 and absf(lf) <= Race.LINE_HALF * 2.0:
			m.fin = race.elapsed
			race_order.append(i)
			if race_order.size() == 1 and race.phase == "racing":
				main.hud.notify("%s gagne la manche en %s" % [p.nick, Race._fmt(race.elapsed)], "info")
		m.prev_side = sf
		return
	# bouées : point visé décalé (plus ou moins bien), bouée validée si on passe assez près
	var k := leg - 1
	var mk: Vector2 = race.gybe_marks[k]
	var kind := race._kind(k)
	var h_in: Vector2 = race.headings[k]
	var h_out: Vector2 = race.headings[k + 1] if k + 1 < n else h_in
	if int(m.aim_k) != k:
		m.aim_k = k
		m.miss = false
		m.wide = false
		m.thru = false
		var err := _rng.randfn(0.0, lerpf(14.0, 3.0, p.skill))
		var off := absf(err) + lerpf(10.0, 6.0, p.skill)
		# bouée mal prise (facile seulement, rarement) : trop large, il faut revenir la chercher
		if level == 1 and _rng.randf() < 0.08:
			off = _rng.randf_range(55.0, 75.0)
			m.wide = true
		var outside := (h_in - h_out)
		outside = outside.normalized() if outside.length() > 0.1 else Vector2(-h_in.y, h_in.x)
		match kind:
			"gate":
				m.aim = mk + Vector2(-race._t.y, race._t.x) * clampf(err, -Race.GATE_HALF + 5.0, Race.GATE_HALF - 5.0)
			"round":
				m.aim = mk - race._t * minf(off, 30.0) * 0.5
			_:
				m.aim = mk + outside * off
	var aim: Vector2 = m.aim
	var dm := pp.distance_to(mk)
	# on vise à travers la bouée : à l'approche, le but passe déjà sur le bord suivant
	# (sinon le pilote, arrivé sur son point, tourne en rond ou fait demi-tour)
	var nxt: Vector2 = race.gybe_marks[k + 1] if k + 1 < race.gybe_marks.size() else race.finish_c
	if not m.miss and pp.distance_to(aim) < 30.0:
		m.thru = true     # reste acquis jusqu'à la validation (pas de va-et-vient du but)
	if m.miss or not m.get("thru", false):
		p.set_goal(aim)
	elif kind == "gate":
		p.set_goal(aim + race._t * 60.0)   # la porte se franchit en descendant
	else:
		p.set_goal(aim + (nxt - aim).normalized() * 80.0)
	var done := false
	match kind:
		"gate":
			var sd := (pp - mk).dot(race._t)
			var lt := (pp - mk).dot(Vector2(-race._t.y, race._t.x))
			done = sd >= 0.0 and absf(lt) <= Race.GATE_HALF * 2.5 and dm < 70.0
		"round":
			done = dm < Race.ROUND_RADIUS * 0.8 or ((pp - mk).dot(h_out) > 5.0 and dm < 70.0)
		_:
			var past := (pp - mk).dot(h_in)
			done = dm < Race.GYBE_RADIUS * 0.9 and (past > -8.0 or m.get("thru", false))
			# dépassée : validée si on est passé à peu près au bon endroit (pas de demi-tour),
			# sauf bouée volontairement ratée en facile
			if not done and past > 0.0 and dm < 90.0 and not m.get("wide", false):
				done = true
			if not done and past > 35.0 and m.get("wide", false) and not m.miss:
				m.miss = true
				m.thru = false
				m.aim = mk + (h_in - h_out).normalized() * 8.0
	# filet de sécurité : déjà sur le bord suivant et arrivé au but de sortie -> bouée prise
	if not done and not m.miss and m.get("thru", false) and pp.distance_to(p.goal) < 25.0:
		done = true
	if done:
		m.leg = leg + 1
		m.aim_k = -1
		if leg + 1 >= n:
			var hl2: Vector2 = race.headings[n - 1]
			m.prev_side = (pp - race.finish_c).dot(hl2)

## Progression comparable entre concurrents (plus grand = devant).
func _progress(leg: int, pp: Vector2, tgt: Vector2) -> float:
	return float(leg) * 100000.0 - pp.distance_to(tgt)

## {rank, field} du joueur en course (classement en temps réel).
func player_rank() -> Dictionary:
	if mode != "race":
		return {}
	var race: Race = main.race
	var pl: Windsurfer = main.player
	var field := _active + 1
	var ahead := 0
	if race.phase == "finished":
		var my_t := race.elapsed
		for i in race_order:
			if float(mem[i].fin) <= my_t:
				ahead += 1
		return {"rank": ahead + 1, "field": field}
	ahead = race_order.size()
	var pp := Vector2(pl.pos.x, pl.pos.z)
	var my := _progress(race.leg, pp, race._target_point())
	for i in _active:
		if float(mem[i].fin) >= 0.0:
			continue
		var w: Windsurfer = riders[i]
		var q := Vector2(w.pos.x, w.pos.z)
		if _progress(int(mem[i].leg), q, _race_target(i)) > my:
			ahead += 1
	return {"rank": ahead + 1, "field": field}

## Annonce du classement à l'arrivée du joueur (une fois).
func race_finished_note() -> void:
	if mode != "race" or _player_rank_done:
		return
	_player_rank_done = true
	var r := player_rank()
	if r.is_empty():
		return
	var rk := int(r.rank)
	main.hud.notify("Classement : %s sur %d" % ["1er" if rk == 1 else "%de" % rk, int(r.field)], "good" if rk <= 3 else "info")

# --- Collisions ---------------------------------------------------------------------------------

const BOARD_HALF := 1.15
const HIT_REL := 3.5          # m/s de vitesse relative : au-dessus, on tombe tous les deux

func _seg_dist(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> Array:
	# distance minimale entre deux segments 2D (approchée par échantillonnage des extrémités)
	var best := 1e9
	var pa := a0
	var pb := b0
	for s in [[a0, b0, b1], [a1, b0, b1]]:
		var q := Geometry2D.get_closest_point_to_segment(s[0], s[1], s[2])
		var d: float = (s[0] as Vector2).distance_to(q)
		if d < best:
			best = d
			pa = s[0]
			pb = q
	for s in [[b0, a0, a1], [b1, a0, a1]]:
		var q := Geometry2D.get_closest_point_to_segment(s[0], s[1], s[2])
		var d: float = (s[0] as Vector2).distance_to(q)
		if d < best:
			best = d
			pa = q
			pb = s[0]
	return [best, pa, pb]

func _collisions(dt: float) -> void:
	for k in _pair_cd.keys():
		_pair_cd[k] = float(_pair_cd[k]) - dt
		if float(_pair_cd[k]) <= 0.0:
			_pair_cd.erase(k)
	var all: Array = riders.slice(0, _active)
	var pl: Windsurfer = main.player
	all.append(pl)
	var np := all.size()
	var segs: Array = []
	for w: Windsurfer in all:
		var c := Vector2(w.pos.x, w.pos.z)
		var f := Vector2(-sin(w.yaw), -cos(w.yaw))
		segs.append([c + f * BOARD_HALF, c - f * BOARD_HALF, c])
	for a in np:
		var wa: Windsurfer = all[a]
		for b in range(a + 1, np):
			var wb: Windsurfer = all[b]
			var ca: Vector2 = segs[a][2]
			var cb: Vector2 = segs[b][2]
			var dc := ca.distance_to(cb)
			if dc > 6.0:
				continue
			if b < _active and _kin[a] and _kin[b]:
				continue
			if absf(wa.pos.y - wb.pos.y) > 1.3:
				continue
			var is_pl := b == np - 1
			if is_pl:
				_close_pass(a, dc)
			var r := _seg_dist(segs[a][0], segs[a][1], segs[b][0], segs[b][1])
			var d: float = r[0]
			# planche + gréement : ~0,9 m d'encombrement latéral (pieds, wishbone)
			if d > 0.9:
				continue
			var nrm: Vector2 = (r[1] as Vector2) - (r[2] as Vector2)
			nrm = nrm.normalized() if nrm.length() > 1e-3 else (ca - cb).normalized()
			var va := Vector2(wa.vh.x, wa.vh.z)
			var vb := Vector2(wb.vh.x, wb.vh.z)
			var rel := (va - vb).length()
			var key := "%d_%d" % [a, b]
			var fallen_a := wa.state == Windsurfer.S.FALL or wa.state == Windsurfer.S.WATER
			var fallen_b := wb.state == Windsurfer.S.FALL or wb.state == Windsurfer.S.WATER
			if rel > HIT_REL and not _pair_cd.has(key) and not (fallen_a and fallen_b):
				_pair_cd[key] = 2.0
				var na: String = "un autre planchiste" if is_pl else str(pilots[b].nick)
				var nb: String = str(pilots[a].nick)
				wa.hit_obstacle("Collision avec " + (("vous") if is_pl else na))
				wb.hit_obstacle("Collision avec " + nb)
				continue
			# contact lent : on se repousse et on glisse l'un contre l'autre
			var push := (0.9 - d) * 0.5
			wa.pos.x += nrm.x * push
			wa.pos.z += nrm.y * push
			wb.pos.x -= nrm.x * push
			wb.pos.z -= nrm.y * push
			var into := (va - vb).dot(nrm)
			if into < 0.0:
				va -= nrm * into * 0.5
				vb += nrm * into * 0.5
				wa.vh = Vector3(va.x, wa.vh.y, va.y)
				wb.vh = Vector3(vb.x, wb.vh.y, vb.y)
	# bouées du mode libre : tout le monde peut les percuter
	if mode == "free":
		for w: Windsurfer in all:
			for bo in _buoys:
				var c: Vector2 = bo.pos + bo.off
				var q := Vector2(w.pos.x, w.pos.z)
				var f := Vector2(-sin(w.yaw), -cos(w.yaw))
				var cl := Geometry2D.get_closest_point_to_segment(c, q + f * 1.1, q - f * 1.0)
				var dd := c.distance_to(cl)
				if dd < 1.0 and w.pos.y < bo.node.position.y + 1.8:
					var nn := (cl - c).normalized() if dd > 1e-3 else -f
					var sp := w.vh.length()
					w.pos.x += nn.x * (1.0 - dd)
					w.pos.z += nn.y * (1.0 - dd)
					bo.vel = bo.vel - nn * clampf(sp * 0.35, 0.3, 3.0)
					if sp >= BuoyHit.HIT_SPEED:
						w.hit_obstacle("Bouée percutée !")

## Passage serré entre le joueur et une IA (sans contact) : frime récompensée.
func _close_pass(a: int, dc: float) -> void:
	if dc > 4.0 or dc < 1.2 or _pass_cd[a] > Time.get_ticks_msec() / 1000.0:
		return
	var wa: Windsurfer = riders[a]
	var pl: Windsurfer = main.player
	if pl.state != Windsurfer.S.SAILING and pl.state != Windsurfer.S.AIR:
		return
	var rel := (Vector2(wa.vh.x, wa.vh.z) - Vector2(pl.vh.x, pl.vh.z)).length()
	if rel < 5.0:
		return
	_pass_cd[a] = Time.get_ticks_msec() / 1000.0 + 8.0
	if mode == "free" and str(mem[a].get("task", "")) == "buzz":
		main.hud.notify("%s vous frôle pour frimer" % pilots[a].nick, "info")
		_next_task(a, "circuit")
	elif pl.vh.length() > wa.vh.length():
		pl._award(150, "FRÔLÉ ! " + pilots[a].nick, "trick", true)
