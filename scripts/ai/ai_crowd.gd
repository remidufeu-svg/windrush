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
const TRAIL_STEP := 5.0        # sillage peint par la mer (même forme que le joueur) : un point tous les 5 m
const TRAIL_N := 9             # + la tête (poupe) = 10 points (ocean.gdshader ai_tr, ai_wake)
const TRAIL_RANGE := 350.0
const GEAR_RANGE := 900.0

var main: Node
var mode := ""                 # "" | "free" | "race" | "speed"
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
var _kin_turn: Array = []      # slalom : sens de rotation imposé (passe par le vent arrière), 0 = libre
var _rb: Array = []            # course : bonus/malus de vitesse façon jeu d'arcade (élastique)
var _rb_cd := 0.0
var _trails: Array = []        # PackedVector4Array par IA (x, z, instant, force), le plus récent en dernier
var _trail_on := false
var _trail_gap: Array = []     # vol/chute depuis le dernier point : la trace reprend à la réception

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
		_kin_turn.append(0.0)
		_rb.append(0.0)
		_trails.append(PackedVector4Array())
		_trail_gap.append(false)
		_sail_material(w, Color.WHITE)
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
		_trails[i] = PackedVector4Array()
	_trail_clear()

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
		p.aggr = clampf(_rng.randfn(0.45, 0.25), 0.0, 1.0)
		p.lazy = 0.0
		p.brake = false
		p.configure()
		# slalom entre les 2 bouées : empannages seulement, jamais de virement (remi)
		p.jibe_only = true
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
	# places sur la ligne : réparties sur sa largeur, loin de celle du joueur
	var pl: Windsurfer = main.player
	var pl_lat := (Vector2(pl.pos.x, pl.pos.z) - race.start_c).dot(perp)
	var slots: Array = []
	var tries := 0
	while slots.size() < n and tries < 400:
		tries += 1
		var la := _rng.randf_range(-0.9, 0.9) * Race.LINE_HALF
		if absf(la - pl_lat) < 16.0:
			continue
		var ok := true
		for o in slots:
			if absf(la - float(o)) < 7.0:
				ok = false
				break
		if ok:
			slots.append(la)
	while slots.size() < n:
		slots.append(_rng.randf_range(-0.9, 0.9) * Race.LINE_HALF)
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = "race"
		p.skill = clampf(_rng.randfn(mu, 0.07), 0.15, 0.98)
		p.aggr = clampf(_rng.randfn(0.5, 0.25), 0.0, 1.0)
		p.lazy = 0.4
		p.brake = false
		p.configure()
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, "race", p.skill, used))
		var lat: float = slots[i]
		var hover := _rng.randf_range(14.0, 28.0)
		var sp: Vector2 = _wet_point(race.start_c - h0 * hover + perp * lat)
		# retard au départ (s) : les bons pile au canon, les autres un peu après
		var early := absf(_rng.randfn(lerpf(1.6, 0.2, p.skill), lerpf(1.0, 0.3, p.skill)))
		mem[i] = {"leg": 0, "lat": lat, "early": early, "go": false, "gun": false, "ocs": false, "fin": -1.0,
			"hover": hover, "hs": 1.0 if _rng.randf() < 0.5 else -1.0,
			"prev_side": -1.0, "aim": Vector2.ZERO, "aim_k": -1, "miss": false, "wide": false, "stuck": 0.0,
			# départ volé volontaire : rare, en facile seulement (puis retour derrière la ligne)
			"jump_gun": level == 1 and _rng.randf() < 0.1}
		# orientée vers la ligne (cap le plus proche de la route qui se navigue)
		p.jibe_only = race.format != "classic"
		var tw0 := p._twa_of(h0)
		var tw1 := signf(tw0 if absf(tw0) > 0.01 else 1.0) * clampf(absf(tw0), p.twa_up + deg_to_rad(8.0), p.twa_dn)
		_spawn(i, sp, p._dir_of_twa(tw1))

func _equip(i: int, g: Dictionary) -> void:
	var w: Windsurfer = riders[i]
	w.gear_over = g
	w.apply_gear()
	pilots[i].over = float(g.get("over", 0.0))
	# couleurs : teinte multipliée sur la voile et le pont (pas de texture repeinte)
	_sail_material(w, g.get("sail_tint", Color.WHITE))
	var hull_mi := w.board.get_node_or_null("Hull") as MeshInstance3D if w.board else null
	if hull_mi and hull_mi.mesh and hull_mi.mesh.get_surface_count() > 0:
		var m0 := hull_mi.mesh.surface_get_material(0)
		if m0 is BaseMaterial3D:
			var dm := (m0 as BaseMaterial3D).duplicate() as BaseMaterial3D
			dm.albedo_color = g.get("deck_tint", Color.WHITE)
			hull_mi.set_surface_override_material(0, dm)
	_tier[i] = -1

const SH_SAIL_AI := preload("res://shaders/sail_ai.gdshader")

## Voile d'IA : teinte propre et matériau léger. Avec la voile du joueur en ShaderMaterial
## (shaders/sail.gdshader, copie d'écran), on remplace par shaders/sail_ai.gdshader, qui garde
## l'uniforme albedo_tex (SailRig.set_accent continue de poser la texture). Ancien matériau
## standard : teinte et réfraction coupée comme avant.
func _sail_material(w: Windsurfer, tint: Color) -> void:
	var rig = w.rig
	if rig == null or rig._mat_sail == null:
		return
	var m: Material = rig._mat_sail
	if m is BaseMaterial3D:
		(m as BaseMaterial3D).albedo_color = tint
		(m as BaseMaterial3D).refraction_enabled = false
		return
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader != SH_SAIL_AI:
			var tex = sm.get_shader_parameter("albedo_tex")
			sm.shader = SH_SAIL_AI
			sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("tint", tint)

func _spawn(i: int, p: Vector2, dir: Vector2) -> void:
	var w: Windsurfer = riders[i]
	var y := atan2(-dir.x, -dir.y)
	w.respawn({"pos": Vector3(p.x, 0.0, p.y), "yaw": y})
	w.visible = true
	_trails[i] = PackedVector4Array()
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
	_kin_turn[i] = 0.0
	if w.state != Windsurfer.S.SAILING:
		w.state = Windsurfer.S.SAILING
	w.vy = 0.0
	w.pitch = 0.0
	_kin_dirty[i] = true     # repose planche, voile et rider (sinon pose figée en l'air ou en manœuvre)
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
		var upwind := ab < deg_to_rad(90.0) and not p.jibe_only
		# slalom : on tourne par le vent arrière (empannage), jamais face au vent
		_kin_turn[i] = s if p.jibe_only else 0.0
		s = -s
		w.side = s
		_kin_pen[i] = 2.5 if upwind else 1.2
		_kin_dirty[i] = true
		_kin_cd[i] = 2.0
	want = s * absf(want)
	var yt := p._from_yaw() + want
	var err := wrapf(yt - w.yaw, -PI, PI)
	var kt := float(_kin_turn[i])
	if kt != 0.0:
		if absf(err) < 0.2:
			_kin_turn[i] = 0.0
		elif signf(err) != kt:
			err += kt * TAU
	w.yaw += clampf(err, -1.1 * dt, 1.1 * dt) if float(_kin_pen[i]) <= 0.0 else clampf(err, -2.2 * dt, 2.2 * dt)
	_kin_pen[i] = maxf(float(_kin_pen[i]) - dt, 0.0)
	w.twa = wrapf(w.yaw - p._from_yaw(), -PI, PI)
	var vt := _polar(absf(w.twa), p) * (0.45 if float(_kin_pen[i]) > 0.0 else 1.0) * (1.0 + float(_rb[i]))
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
	if w.state == Windsurfer.S.AIR or w.state == Windsurfer.S.FALL or w.state == Windsurfer.S.WATER:
		_trail_gap[i] = true
		return
	var trk: PackedVector4Array = _trails[i]
	var p := _trail_tail(w)
	var dl := INF if trk.is_empty() else Vector2(trk[trk.size() - 1].x, trk[trk.size() - 1].y).distance_to(p)
	if dl >= TRAIL_STEP:
		# même intensité que le sillage du joueur (wake.gd), avec la même respiration le long de la trace
		var f := _trail_force(w) * (0.75 + 0.25 * sin(p.x * 0.37 + p.y * 0.11))
		# force négative = pas de trace entre ce point et le précédent (saut, chute, téléport)
		if not trk.is_empty() and (_trail_gap[i] or dl > TRAIL_STEP * 3.0):
			f = -maxf(f, 0.01)
		_trail_gap[i] = false
		trk.append(Vector4(p.x, p.y, main.time_s, f))
		if trk.size() > TRAIL_N:
			trk.remove_at(0)
		_trails[i] = trk

## Poupe de la planche (comme wake.gd : le V sort de l'arrière, collé aux rails).
func _trail_tail(w: Windsurfer) -> Vector2:
	return Vector2(w.pos.x + sin(w.yaw) * 0.35, w.pos.z + cos(w.yaw) * 0.35)

func _trail_force(w: Windsurfer) -> float:
	return clampf((w.vh.length() - 0.5) / 6.0, 0.0, 1.0)

func _trail_clear() -> void:
	if _trail_on and main != null and main.ocean != null:
		_trail_on = false
		var pts := PackedVector4Array()
		pts.resize(50)
		var box := PackedVector4Array()
		box.resize(5)
		main.ocean.set_ai_trails(pts, box)

## Envoie les traînées au shader de la mer (écume peinte dans la surface, suit les vagues).
func _trail_build(cp: Vector3) -> void:
	if main.ocean == null or not main.ocean.has_method("set_ai_trails"):
		return
	var pts := PackedVector4Array()
	pts.resize(50)
	var box := PackedVector4Array()
	box.resize(5)
	var now: float = main.time_s
	for i in mini(_active, 5):
		var trk: PackedVector4Array = _trails[i]
		var w: Windsurfer = riders[i]
		if trk.size() < 1 or cp.distance_to(w.pos) > TRAIL_RANGE + 60.0:
			continue
		# le plus récent en premier, comme wake_pts : tête (poupe, âge 0) puis les points posés
		var c := Vector2.ZERO
		var n := 0
		var head_ok := w.state != Windsurfer.S.AIR and w.state != Windsurfer.S.FALL and w.state != Windsurfer.S.WATER
		if head_ok:
			var hp := _trail_tail(w)
			pts[i * 10] = Vector4(hp.x, hp.y, 0.0, _trail_force(w))
			c += hp
			n = 1
		for k in range(trk.size() - 1, -1, -1):
			var q: Vector4 = trk[k]
			if now - q.z > 9.0:
				break  # même durée de vie que le sillage du joueur (Wake.LIFE)
			pts[i * 10 + n] = Vector4(q.x, q.y, now - q.z, q.w)
			c += Vector2(q.x, q.y)
			n += 1
		if n < 2:
			continue
		c /= float(n)
		var r := 0.0
		for k in n:
			r = maxf(r, c.distance_to(Vector2(pts[i * 10 + k].x, pts[i * 10 + k].y)))
		# marge : le V s'ouvre jusqu'à ~7 m de la trace en vieillissant
		box[i] = Vector4(c.x, c.y, r + 9.0, float(n))
	main.ocean.set_ai_trails(pts, box)
	_trail_on = true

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
			if t.depth_at(q.x, q.y) < 5.0 or not Terrain.ai_box().grow(200.0).has_point(q):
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
	var _cf := -cam.global_transform.basis.z
	_note_cd -= dt
	if mode == "free":
		_update_buoys(dt, false)
		_buzz_cd -= dt
		if _buzz_cd <= 0.0:
			_buzz_cd = _rng.randf_range(10.0, 25.0)
			_maybe_buzz()
	elif mode == "speed":
		_speed_watch_player()
	else:
		_race_t += dt
		_rb_cd -= dt
		if _rb_cd <= 0.0:
			_rb_cd = 0.5
			_rubber_band()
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
		p.brake = false
		if mode == "free":
			_free_task(i, dt)
		elif mode == "speed":
			_speed_task(i, dt)
		else:
			_race_task(i, dt)
		_avoid_player(i)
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
				PerfLog.b()
				w._step(dt / ns)
				PerfLog.e("ia_physique")
			if _rb[i] != 0.0 and w.state == Windsurfer.S.SAILING and w.vf > 2.0:
				w.vf *= 1.0 + float(_rb[i]) * dt * 1.6
				w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * w.vf + Vector3(0.0, w.vh.y, 0.0)
			var t2 := Time.get_ticks_usec()
			PerfLog.b()
			w._update_visuals(dt)
			PerfLog.e("ia_visuel")
			us_step += t2 - t1
			us_vis += Time.get_ticks_usec() - t2
		else:
			# déplacement seul ; rien n'est dessiné hors écran
			_kin_step(i, dt)
			var t2 := Time.get_ticks_usec()
			var vis := on_screen and d < GEAR_RANGE
			if w.visible != vis:
				w.visible = vis
			if vis:
				if _tier[i] != 2:
					_set_tier(i, 2)
				# posée sur l'eau : hauteur de la vague sous la planche (1 image sur 3, sinon elle flotte)
				if (Engine.get_process_frames() + i) % 3 == 0:
					var ws: Vector4 = main.waves.sample(w.pos.x, w.pos.z, main.time_s)
					w.water_h = ws.x
					w._last_ws = ws
					w.pos.y = w.water_h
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
	if mode == "speed":
		var sr: SpeedRun = main.disc.speed
		p = sr.a - sr.dir * (SpeedRun.RUN_IN + 40.0) + Vector2(-sr.dir.y, sr.dir.x) * float(mem[i].get("lane", 15.0))
		mem[i].phase = "climb"
	if mode == "race":
		var race: Race = main.race
		var tgt := _race_target(i)
		p = p.lerp(tgt, 0.3)
		if race.phase == "prep":
			p = race.start_c - race.headings[0] * 90.0
	p = _wet_point(p)
	var dir := Vector2(-Settings.wind_to_dir().y, Settings.wind_to_dir().x)
	if mode == "speed":
		dir = main.disc.speed.dir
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
		return "maintenez %s pendant le jibe" % _k("manoeuvre", "E")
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
		var bx := Terrain.ai_box()
		q.x = clampf(q.x, bx.position.x, bx.end.x)
		q.y = clampf(q.y, bx.position.y, bx.end.y)
		if t.depth_at(q.x, q.y) > 6.0:
			return q
	return mark_b

func _clip_water(c: Vector2, u: Vector2, ln: float) -> Vector2:
	var t = main.terrain
	var last := c
	for k in range(1, 27):
		var q := c + u * ln * k / 26.0
		if t.depth_at(q.x, q.y) < 6.0 or not Terrain.ai_box().grow(200.0).has_point(q):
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

func _race_task(i: int, _dt: float) -> void:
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
				# attente à sa place derrière la ligne : voile choquée, on se maintient
				# en avançant à peine (petites corrections, pas d'allers-retours)
				p.lazy = 0.9
				var slot := race.start_c - h0 * float(m.hover) + perp0 * float(m.lat)
				var off := (pp - slot).dot(perp0)
				if absf(off) > 9.0:
					m.hs = -signf(off)
				p.set_goal(slot + perp0 * float(m.hs) * 30.0)
				if pp.distance_to(slot) < 14.0 or side0 > -10.0:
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
	# bouées : même règle que le joueur (Race.track_mark, un suivi par IA) : dépasser la bouée
	# en la laissant du bon côté (Race.mark_side), puis franchir la ligne de sortie dans le sens
	# du bord suivant, toujours du bon côté ; porte franchie entre les deux bouées en descendant.
	var k := leg - 1
	var mk: Vector2 = race.gybe_marks[k]
	var kind := race._kind(k)
	var h_in: Vector2 = race.headings[k]
	var h_out: Vector2 = race.headings[k + 1] if k + 1 < n else -h_in
	var rel := pp - mk
	if int(m.aim_k) != k:
		m.aim_k = k
		m.trk = Race.new_tracker()
		m.back = false
		m.apex_ok = false
		# rayon de passage : serré pour les bons, large et irrégulier pour les débutants
		m.rr = clampf(lerpf(16.0, 7.0, p.skill) + _rng.randfn(0.0, lerpf(4.0, 1.0, p.skill)), 5.0, 24.0)
		m.lat_g = clampf(_rng.randfn(0.0, lerpf(8.0, 3.0, p.skill)), -Race.GATE_HALF + 4.0, Race.GATE_HALF - 4.0)
	var trk: Dictionary = m.trk
	var done := race.track_mark(trk, k, pp)
	var rr: float = m.rr
	if kind == "gate":
		var gl := Vector2(-race._t.y, race._t.x)
		var sd := rel.dot(race._t)
		var g_aim: Vector2 = mk + gl * float(m.lat_g)
		# on vise le point choisi dans la porte, puis on la traverse en descendant
		if sd > 30.0:
			p.set_goal(g_aim - race._t * 20.0)   # passée à côté : on remonte la reprendre
		else:
			p.set_goal(g_aim + race._t * (60.0 if sd > -25.0 else 0.0))
	else:
		var sgn := float(race.mark_side(k))
		var r_in := Vector2(-h_in.y, h_in.x)
		var r_out := Vector2(-h_out.y, h_out.x)
		var a := rel.dot(h_in)
		var bo := rel.dot(h_out)
		var stg := int(trk.get("stage", 0))
		# ligne dépassée sans validation (mauvais côté, ou trop loin) : on revient avant elle,
		# du bon côté, et on la refranchit
		if not m.back and ((stg == 0 and a > 6.0) or (stg == 1 and bo > 6.0)):
			m.back = true
		if m.back:
			if stg == 0:
				p.set_goal(mk - h_in * 22.0 - r_in * sgn * rr)
				if a < -12.0:
					m.back = false
			else:
				p.set_goal(mk - h_out * 22.0 - r_out * sgn * rr)
				if bo < -12.0:
					m.back = false
		elif stg == 0:
			# approche : passer la bouée du bon côté, un peu au-delà de son travers
			p.set_goal(mk - r_in * sgn * rr + h_in * 10.0)
		else:
			# virage serré (épingle) : d'abord le point extérieur de la courbe, puis la sortie,
			# bouée toujours du même côté (une vraie courbe autour d'elle, pas un aller-retour)
			var apex := mk + (h_in - h_out).normalized() * rr if h_in.dot(h_out) < -0.3 else Vector2.INF
			if apex != Vector2.INF and not m.get("apex_ok", false) and pp.distance_to(apex) > 9.0 and bo < -rr * 0.4:
				p.set_goal(apex)
			else:
				m.apex_ok = true
				p.set_goal(mk - r_out * sgn * rr + h_out * 35.0)
	if done:
		m.leg = leg + 1
		m.aim_k = -1
		if leg + 1 >= n:
			var hl2: Vector2 = race.headings[n - 1]
			m.prev_side = (pp - race.finish_c).dot(hl2)

## Élastique façon jeu de course arcade : si le joueur mène, les IA derrière lui accélèrent
## un peu et viennent le titiller ; s'il est dernier, celles qui sont loin devant lèvent un
## peu le pied. Discret, et dosé par le niveau (facile : attend plus ; difficile : colle plus).
# --- Vitesse à plusieurs : couloir de 500 m (SpeedRun) ---------------------------------------

## Vitesse : n IA (count_wanted) dans le couloir de main.disc.speed, niveau lvl (0 = aucune IA).
## Chacune descend le couloir au largue, est chronométrée comme le joueur (porte de départ ->
## porte d'arrivée, sans sortir du couloir), remonte au vent par l'extérieur et enchaîne les runs.
## Classement par meilleure moyenne : speed_ranking().
func start_speed(lvl: int) -> void:
	stop()
	level = clampi(lvl, 0, 3)
	if level == 0:
		return
	var sr: SpeedRun = main.disc.speed if main.get("disc") != null else null
	if sr == null:
		return
	var n := count_wanted()
	build(n)
	if n == 0:
		return
	mode = "speed"
	_active = n
	visible = true
	_spd_pl_best = 0.0
	_spd_pl_runs = 0
	_spd_pl_seen = sr.runs
	var used := {}
	var mu: float = [0.0, 0.34, 0.6, 0.86][level]
	var nrm := Vector2(-sr.dir.y, sr.dir.x)
	# couloirs fixes de part et d'autre de l'axe (le joueur part au centre), départs étalés
	var lanes := [-20.0, 20.0, -11.0, 11.0, -26.0, 26.0, -16.0, 16.0, -6.0, 6.0, -29.0, 29.0]
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = "speed"
		p.skill = clampf(_rng.randfn(mu, 0.07), 0.15, 0.98)
		p.aggr = clampf(_rng.randfn(0.45, 0.25), 0.0, 1.0)
		p.lazy = 0.0
		p.brake = false
		p.configure()
		p.jibe_only = false
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, "speed", p.skill, used))
		var lane: float = lanes[i % lanes.size()] + _rng.randf_range(-2.0, 2.0)
		var back := SpeedRun.RUN_IN + 50.0 + 45.0 * float(i)
		var sp := _wet_point(sr.a - sr.dir * back + nrm * lane)
		mem[i] = {"phase": "climb", "lane": lane, "rs": signf(lane), "t": 0.0, "peak": 0.0,
			"prev_u": -1e9, "best": 0.0, "last": 0.0, "runs": 0, "stuck": 0.0}
		_spawn(i, sp, sr.dir)
		var w: Windsurfer = riders[i]
		w.dbg_plane()
		w.vf = maxf(w.plane_on + 1.5, 7.0)
		w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * w.vf
		mem[i].phase = "run"
		p.set_goal(sr.a + sr.dir * (SpeedRun.LENGTH + 90.0) + nrm * lane)

var _spd_pl_best := 0.0
var _spd_pl_runs := 0
var _spd_pl_seen := 0

func _speed_watch_player() -> void:
	var sr: SpeedRun = main.disc.speed
	if sr.runs != _spd_pl_seen:
		_spd_pl_seen = sr.runs
		_spd_pl_runs += 1
		_spd_pl_best = maxf(_spd_pl_best, sr.last_avg)

func _speed_task(i: int, dt: float) -> void:
	var sr: SpeedRun = main.disc.speed
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	var nrm := Vector2(-sr.dir.y, sr.dir.x)
	var l := sr.local(w.pos)
	var u := l.x
	var lane := float(m.lane)
	var rs := float(m.rs)
	var spd := w.vh.length()
	var down := w.state == Windsurfer.S.FALL or w.state == Windsurfer.S.WATER or w.state == Windsurfer.S.WATERSTART
	p.lazy = 0.0
	match str(m.phase):
		"run":
			# à fond dans son couloir jusqu'après la porte d'arrivée
			p.set_goal(sr.a + sr.dir * (SpeedRun.LENGTH + 90.0) + nrm * lane)
			var pu := float(m.prev_u)
			if pu < 0.0 and u >= 0.0 and pu > -60.0 and absf(l.y) <= SpeedRun.HALF_W:
				m.t = -u / maxf(spd, 0.5)
				m.peak = spd
				m.timing = true
			elif bool(m.get("timing", false)):
				m.t = float(m.t) + dt
				m.peak = maxf(float(m.peak), spd)
				if down or absf(l.y) > SpeedRun.HALF_W:
					m.timing = false
				elif u >= SpeedRun.LENGTH:
					var tt := maxf(float(m.t) - (u - SpeedRun.LENGTH) / maxf(spd, 0.5), 0.1)
					m.last = SpeedRun.LENGTH / tt * SpeedRun.MS_TO_KTS
					m.best = maxf(float(m.best), float(m.last))
					m.runs = int(m.runs) + 1
					m.timing = false
					_speed_note(i, float(m.last))
			if u > SpeedRun.LENGTH + 40.0:
				# arrivée : comme le joueur, retour direct en haut de la zone d'élan, lancé
				m.timing = false
				_speed_tp(i)
		"out":
			# on sort du couloir de son côté avant de remonter (pas à contre-sens dans le couloir)
			var g := sr.a + sr.dir * (SpeedRun.LENGTH + 60.0) + nrm * rs * (SpeedRun.HALF_W + 22.0)
			p.set_goal(g)
			if absf(l.y) > SpeedRun.HALF_W + 12.0 or Vector2(w.pos.x, w.pos.z).distance_to(g) < 18.0:
				m.phase = "climb"
		"climb":
			# remontée au vent par l'extérieur, jusqu'au-dessus de la zone d'élan
			var top := sr.a - sr.dir * (SpeedRun.RUN_IN + 30.0) + nrm * rs * (SpeedRun.HALF_W + 22.0)
			p.set_goal(top)
			if u < -SpeedRun.RUN_IN or Vector2(w.pos.x, w.pos.z).distance_to(top) < 25.0:
				m.phase = "turn"
		"turn":
			# on revient dans son couloir, cap sur l'élan, puis run
			var entry := sr.a - sr.dir * (SpeedRun.RUN_IN * 0.5) + nrm * lane
			p.set_goal(entry)
			var hd := Vector2(-sin(w.yaw), -cos(w.yaw))
			if hd.dot(sr.dir) > 0.8 and absf(l.y - lane) < 10.0:
				m.phase = "run"
			elif u > -20.0:
				m.phase = "run"
	m.prev_u = u

## Replace l'IA en haut de la zone d'élan, dans son couloir, lancée : jamais sur le joueur
## ni sur une autre IA (on recule tant que la place est prise).
func _speed_tp(i: int) -> void:
	var sr: SpeedRun = main.disc.speed
	var m: Dictionary = mem[i]
	var w: Windsurfer = riders[i]
	var nrm := Vector2(-sr.dir.y, sr.dir.x)
	var v := w.vh.length()
	var back := SpeedRun.RUN_IN + _rng.randf_range(10.0, 50.0)
	var pl := Vector2(main.player.pos.x, main.player.pos.z)
	var sp := sr.a - sr.dir * back + nrm * float(m.lane)
	for k in 8:
		var free := sp.distance_to(pl) > 25.0
		for j in _active:
			if j != i and sp.distance_to(Vector2(riders[j].pos.x, riders[j].pos.z)) < 15.0:
				free = false
		if free:
			break
		sp -= sr.dir * 25.0
	_spawn(i, _wet_point(sp), sr.dir)
	w.dbg_plane()
	w.vf = maxf(v * 0.85, w.plane_on + 1.5)
	w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * w.vf
	m.phase = "run"
	m.prev_u = -1e9
	pilots[i].set_goal(sr.a + sr.dir * (SpeedRun.LENGTH + 90.0) + nrm * float(m.lane))

## Annonce le run d'une IA proche (une ligne, pas plus d'une toutes les 6 s).
func _speed_note(i: int, kts: float) -> void:
	if _note_cd > 0.0 or main.hud == null:
		return
	if riders[i].pos.distance_to(main.player.pos) > 220.0:
		return
	_note_cd = 6.0
	main.hud.notify("%s : %.2f nds sur 500 m" % [pilots[i].nick, kts], "info")

## Classement de la vitesse : meilleure moyenne de la session (nds), joueur compris.
## [{name, avg, runs, me}] trié du plus rapide au plus lent (0 run = en bas).
func speed_ranking() -> Array:
	if mode != "speed":
		return []
	var out: Array = [{"name": "VOUS", "avg": _spd_pl_best, "runs": _spd_pl_runs, "me": true}]
	for i in _active:
		out.append({"name": pilots[i].nick, "avg": float(mem[i].best), "runs": int(mem[i].runs), "me": false})
	out.sort_custom(func(x, y): return float(x.avg) > float(y.avg))
	return out

## {rank, field} du joueur à la vitesse (meilleure moyenne).
func speed_rank() -> Dictionary:
	var r := speed_ranking()
	for k in r.size():
		if bool(r[k].me):
			return {"rank": k + 1, "field": r.size()}
	return {}

func _rubber_band() -> void:
	var race: Race = main.race
	for i in _active:
		_rb[i] = 0.0
	if race.phase != "racing" or race.leg < 1:
		return
	var pl: Windsurfer = main.player
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var n := race.headings.size()
	var pl_tgt: Vector2 = race.finish_c if race.leg >= n else race.gybe_marks[race.leg - 1]
	var pl_prog := float(race.leg) * 400.0 - plp.distance_to(pl_tgt)
	var catch_k: float = [0.0, 0.05, 0.09, 0.13][level]    # bonus maxi pour revenir sur le joueur
	var wait_k: float = [0.0, 0.16, 0.09, 0.04][level]     # ralentissement maxi pour l'attendre
	var ahead_n := 0
	var progs: Array = []
	for i in _active:
		var m: Dictionary = mem[i]
		var w: Windsurfer = riders[i]
		var leg := int(m.leg)
		var pr := float(leg) * 400.0 - Vector2(w.pos.x, w.pos.z).distance_to(_race_target(i))
		if float(m.fin) >= 0.0:
			pr = 1e6
		progs.append(pr)
		if pr > pl_prog:
			ahead_n += 1
	var pl_first := ahead_n == 0
	var pl_last := ahead_n == _active
	for i in _active:
		if float(mem[i].fin) >= 0.0:
			continue
		var gap: float = pl_prog - float(progs[i])     # > 0 : le joueur est devant cette IA
		if pl_first and gap > 15.0:
			# revenir coller le joueur, sans le dépasser d'office
			_rb[i] = catch_k * clampf((gap - 15.0) / 120.0, 0.0, 1.0)
		elif pl_last and gap < -60.0:
			_rb[i] = -wait_k * clampf((-gap - 60.0) / 200.0, 0.0, 1.0)

## Croisement avec le joueur, selon la position et le caractère de l'IA :
## - le joueur devant elle, ou plus près de la bouée (priorité à l'intérieur) : elle cède,
##   choque et passe derrière lui (le joueur sent qu'il l'a bloquée) ;
## - elle devant : une agressive garde son cap et force le passage, une prudente s'écarte.
func _avoid_player(i: int) -> void:
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	var pl: Windsurfer = main.player
	if pl == null or w.state != Windsurfer.S.SAILING:
		return
	if mode == "free" and str(mem[i].get("task", "")) == "buzz":
		return
	var pp := Vector2(w.pos.x, w.pos.z)
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var rel := plp - pp
	var d := rel.length()
	if d > 30.0 or d < 0.1:
		return
	var f := Vector2(-sin(w.yaw), -cos(w.yaw))
	var r := Vector2(-f.y, f.x)
	var vrel := Vector2(w.vh.x, w.vh.z) - Vector2(pl.vh.x, pl.vh.z)
	var closing := vrel.dot(rel / d)
	if closing < 0.3:
		return
	# temps et distance du plus proche passage si chacun garde son cap
	var t_cpa := clampf(rel.dot(vrel) / maxf(vrel.length_squared(), 0.01), 0.0, 6.0)
	var miss := (rel - vrel * t_cpa).length()
	if miss > 6.0:
		return
	var pl_prio := rel.dot(f) > 4.0          # le joueur est devant elle
	if mode == "race" and int(mem[i].get("leg", 0)) >= 1:
		var tg := _race_target(i)
		if tg.distance_to(pp) < 70.0 and tg.distance_to(plp) < tg.distance_to(pp) - 3.0:
			pl_prio = true                   # le joueur arrive le premier à la bouée
	if pl_prio:
		# on cède : voile choquée et on passe derrière lui
		var pf := Vector2(-sin(pl.yaw), -cos(pl.yaw))
		p.brake = true
		p.set_goal(plp - pf * 14.0 + (plp - pp).normalized() * 4.0)
	elif p.aggr < 0.55:
		var away := -signf(rel.dot(r)) if absf(rel.dot(r)) > 0.5 else 1.0
		p.set_goal(pp + f * 30.0 + r * away * 22.0)
	# sinon : agressive et devant, elle garde son cap et force le passage

## Choc entre deux planchistes : échange d'impulsion le long de la normale de contact
## (restitution faible), rotation selon le point d'impact ; chacun part de son côté.
## Celui qui percute (sa vitesse porte vers l'autre) est en tort : il tombe si le choc est
## fort ; celui qui est percuté est seulement secoué (jamais de chute).
func _hard_hit(wa: Windsurfer, wb: Windsurfer, nrm: Vector2, contact: Vector2, rel: float) -> void:
	var va := Vector2(wa.vh.x, wa.vh.z)
	var vb := Vector2(wb.vh.x, wb.vh.z)
	var into := (va - vb).dot(nrm)        # < 0 : on se rapproche (nrm va de b vers a)
	if into >= 0.0:
		return
	var ma: float = wa.mass
	var mb: float = wb.mass
	var e := 0.35
	var j := -(1.0 + e) * into / (1.0 / ma + 1.0 / mb)
	var va2 := va + nrm * (j / ma)
	var vb2 := vb - nrm * (j / mb)
	# en tort : celui dont la vitesse porte le plus vers l'autre
	var a_in := va.dot(-nrm)
	var b_in := vb.dot(nrm)
	var striker: Windsurfer = wa if a_in >= b_in else wb
	var falls := rel >= HIT_REL
	for pair in [[wa, va2, nrm * j, ma], [wb, vb2, -nrm * j, mb]]:
		var w: Windsurfer = pair[0]
		var v2: Vector2 = pair[1]
		var imp: Vector2 = pair[2]
		var m: float = pair[3]
		var down := falls and w == striker
		if down:
			w.hit_obstacle("Vous l'avez percuté" if w.ai == null else "Collision")
		else:
			# percuté (ou choc moyen) : secoué, déporté, ralenti, mais debout
			w._vib(0.6, 0.9, 0.3)
			if w.ai == null and main.get("camera") != null:
				main.camera.impulse(clampf(rel / 8.0, 0.3, 1.0))
		var f := Vector2(-sin(w.yaw), -cos(w.yaw))
		var rr := contact - Vector2(w.pos.x, w.pos.z)
		# moment de l'impulsion autour du centre de la planche (inertie ~ m * 0,7 m²)
		var torque := rr.x * imp.y - rr.y * imp.x
		w.yaw_rate += clampf(-torque / (m * 0.7), -3.5, 3.5) * (1.0 if down else 0.4)
		if down:
			w.vf = v2.dot(f)
			w.vh = Vector3(v2.x, 0.0, v2.y)
			# le rider est projeté dans le sens de sa nouvelle vitesse (repère local de la planche)
			var vloc := Vector3(v2.x, 0.0, v2.y).rotated(Vector3.UP, -w.yaw)
			w.fly_v = Vector3(vloc.x * 0.8, maxf(w.fly_v.y, 1.2 + v2.length() * 0.12), vloc.z * 0.8)
		else:
			# reste sur sa planche : on garde la vitesse dans l'axe (amputée) et la poussée latérale
			w.vf = maxf(v2.dot(f), w.vf * 0.6)
			w.vh = Vector3(v2.x, w.vh.y, v2.y)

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
const HIT_MED := 3.5          # m/s : au-dessus, vrai choc physique (rebond, rotation) sans chute
const HIT_REL := 8.0          # m/s de vitesse de rapprochement : au-dessus (gros choc), on tombe tous les deux ; sinon on se pousse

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
			# vitesse d'impact : seulement la composante qui rapproche (deux planches côte à côte
			# qui se frôlent à la même vitesse ne se font pas tomber)
			var rel := maxf(-(va - vb).dot(nrm), 0.0)
			var key := "%d_%d" % [a, b]
			var fallen_a := wa.state == Windsurfer.S.FALL or wa.state == Windsurfer.S.WATER
			var fallen_b := wb.state == Windsurfer.S.FALL or wb.state == Windsurfer.S.WATER
			if rel > HIT_MED and not _pair_cd.has(key) and not (fallen_a or fallen_b):
				_pair_cd[key] = 2.0
				_hard_hit(wa, wb, nrm, ((r[1] as Vector2) + (r[2] as Vector2)) * 0.5, rel)
				continue
			# contact lent : pas de chute, on se repousse, on ralentit (le plus rapide surtout)
			# et l'autre passe
			var damp := exp(-2.2 * dt)
			if is_pl and not _pair_cd.has(key + "v"):
				_pair_cd[key + "v"] = 0.5
				wb._vib(0.35, 0.5, 0.15)
			if wa.vf > wb.vf:
				wa.vf *= damp
			else:
				wb.vf *= damp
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
					# mêmes seuils que BuoyHit : chute seulement sur choc de face rapide, sans catapulte
					var v2 := Vector2(w.vh.x, w.vh.z)
					var into := v2.dot(nn)
					if -into >= BuoyHit.FALL_CLOSING and -into >= sp * BuoyHit.FRONTAL:
						w.hit_obstacle("Bouée percutée !", "normal")
					elif into < 0.0:
						v2 -= nn * into
						v2 *= BuoyHit.SCRAPE_KEEP
						w.vh = Vector3(v2.x, w.vh.y, v2.y)
						w.vf *= BuoyHit.SCRAPE_KEEP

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
