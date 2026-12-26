extends Node3D
## Obstacles naturels d'une manche de tournoi (remi 26 déc.) : têtes de roche, aiguilles, îlot rocheux,
## nappe de sargasses, bois flotté. Posés sur la route entre deux bouées, loin des bouées et des lignes ;
## la liste change avec le lieu (Terrain.PG_BRETAGNE.MANCHES). Roche et troncs arrêtent la planche,
## les sargasses accrochent l'aileron et la ralentissent. On passe toujours à côté.
## Créé par race.gd (preload, pas de class_name) ; les IA les contournent avec detour().

const BeaconRocks := preload("res://scripts/world/beacon_rocks.gd")
const NAMES := {"tetes": "têtes de roche", "aiguilles": "aiguilles de granit", "ilot": "îlot rocheux",
	"goemon": "nappe de sargasses", "bois": "bois flotté"}
## Rayon de chaque groupe (m) : ce que les IA contournent, et ce que montre la mini-carte.
const RADIUS := {"tetes": 9.0, "aiguilles": 10.0, "ilot": 12.0, "goemon": 13.0, "bois": 9.0}
const SCANS := ["namaqualand_boulder_04", "namaqualand_boulder_03", "namaqualand_boulder_06", "namaqualand_boulder_05"]
const SINK := 3.0             # m de roche sous l'eau
const CLEAR_BUOY := 60.0      # du bord du groupe à la bouée : le jibe reste libre
const CLEAR_LINE := 32.0      # du bord du groupe aux lignes de départ et d'arrivée
const GAP := 26.0             # entre deux groupes
const MAX_GROUPS := 7
const KELP_V := 4.5           # m/s : les sargasses ne freinent plus en dessous
const KELP_K := 0.45          # freinage dans les sargasses (1/s)
const TUFT_FAR := 140.0       # m : plus loin, le tapis dessiné par la mer suffit

var main = null
var groups: Array = []        # {kind, c: Vector2, r}
var _obs: Array = []          # entrées de Props.dyn_obstacles posées ici
var _foam: Array = []         # Vector4 pour rock_surf
var _float: Array = []        # nœuds qui suivent la mer : {n, p, yaw, lift, up, obs}
var _in_kelp := false
var _rng := RandomNumberGenerator.new()

static var _rock_mat := {}
static var _rock_mesh := {}
static var _log_mesh: Array = []
static var _raft_mesh: Array = []
static var _bark: StandardMaterial3D
static var _weed: StandardMaterial3D


## Pose les groupes de la manche. `race` : parcours déjà placé ; `kinds` : obstacles du lieu.
func build(race: Race, kinds: Array, sd: int) -> void:
	main = race.main
	clear()
	if kinds.is_empty():
		return
	_rng.seed = sd
	var spots := _spots(race, kinds)
	for s: Dictionary in spots:
		groups.append(s)
		match str(s.kind):
			"tetes": _tetes(s.c)
			"aiguilles": _aiguilles(s.c)
			"ilot": _ilot(s.c)
			"goemon": _goemon(s.c)
			"bois": _bois(s.c)
	var props = main.get("props")
	if props != null:
		props.dyn_obstacles.append_array(_obs)
	var surf = main.get("rock_surf")
	if surf != null:
		surf.set_extra(_foam)
	_show_weed()
	update(0.0)


func clear() -> void:
	var props = main.get("props") if main != null else null
	if props != null:
		for o in _obs:
			props.dyn_obstacles.erase(o)
	var surf = main.get("rock_surf") if main != null else null
	if surf != null and not _foam.is_empty():
		surf.set_extra([])
	for c in get_children():
		c.queue_free()
	groups = []
	_obs = []
	_foam = []
	_float = []
	_in_kelp = false
	_show_weed()


## Emplacements : un groupe sur la route de chaque bord, puis quelques-uns en bordure.
func _spots(race: Race, kinds: Array) -> Array:
	var out: Array = []
	var pts: Array = [race.start_c] + race.gybe_marks + [race.finish_c]
	var next := _rng.randi() % kinds.size()
	for side in 3:                      # 0 : sur la route ; 1 et 2 : en bordure, de plus en plus loin
		for k in pts.size() - 1:
			if out.size() >= MAX_GROUPS:
				return out
			var a: Vector2 = pts[k]
			var b: Vector2 = pts[k + 1]
			if a.distance_to(b) < 100.0:
				continue
			var n := (b - a).normalized().orthogonal()
			var kind := str(kinds[next % kinds.size()])
			var r: float = RADIUS[kind]
			for _try in 40:
				var lat := _rng.randf_range(-9.0, 9.0)
				if side > 0:
					lat = _rng.randf_range(30.0, 55.0) * side * (1.0 if _rng.randf() < 0.5 else -1.0)
				var c := a.lerp(b, _rng.randf_range(0.25, 0.75)) + n * lat
				if _free(race, c, r, out):
					out.append({"kind": kind, "c": c, "r": r})
					next += 1
					break
	return out


func _free(race: Race, c: Vector2, r: float, placed: Array) -> bool:
	for m: Vector2 in race.gybe_marks:
		if c.distance_to(m) < r + CLEAR_BUOY:
			return false
	var h0: Vector2 = race.headings[0]
	var hl: Vector2 = race.headings[-1]
	for l: Array in [[race.start_c, h0], [race.finish_c, hl]]:
		var p := (l[1] as Vector2).orthogonal() * (Race.LINE_HALF + 15.0)
		if Geometry2D.get_closest_point_to_segment(c, l[0] - p, l[0] + p).distance_to(c) < r + CLEAR_LINE:
			return false
	# couloir de lancement derrière la ligne, sur toute sa largeur
	var back := race.start_c - h0 * (race.spawn_back + 30.0)
	if Geometry2D.get_closest_point_to_segment(c, back, race.start_c).distance_to(c) < r + Race.LINE_HALF + 15.0:
		return false
	for g: Dictionary in placed:
		if c.distance_to(g.c) < r + float(g.r) + GAP:
			return false
	for i in 8:
		var q := c + Vector2.from_angle(TAU * i / 8.0) * r
		if race._depth(q) < 2.5:
			return false
	return race._free_water(c)


# --- Navigation des IA --------------------------------------------------------------------------

const LOOK := 80.0            # m : distance à laquelle on commence à s'écarter
const MARGIN := 7.0           # m d'eau gardés entre la planche et le groupe

## But corrigé pour passer à côté du premier groupe sur la route pp -> goal. Les sargasses ne se voient
## que de près : les débutants (skill faible) y entrent.
func detour(pp: Vector2, goal: Vector2, skill: float) -> Vector2:
	var d := goal - pp
	var ln := d.length()
	if ln < 1.0:
		return goal
	var u := d / ln
	var n := u.orthogonal()
	var best := INF
	var aim := goal
	for g: Dictionary in groups:
		if str(g.kind) == "goemon" and skill < 0.5:
			continue
		var rel: Vector2 = (g.c as Vector2) - pp
		var along := rel.dot(u)
		var lat := rel.dot(n)
		var keep := float(g.r) + MARGIN
		if along < 0.0 or along > minf(ln + float(g.r), LOOK) or absf(lat) >= keep or along >= best:
			continue
		best = along
		var sd := -1.0 if lat >= 0.0 else 1.0
		aim = (g.c as Vector2) + n * sd * (keep + 3.0) + u * 4.0
	return aim


# --- Chaque image -------------------------------------------------------------------------------

func update(dt: float) -> void:
	var waves = main.get("waves") if main != null else null
	if waves == null or groups.is_empty():
		return
	var t: float = main.time_s
	var cam: Vector3 = main.camera.global_position if main.get("camera") != null else Vector3.ZERO
	var k := 1.0 if dt <= 0.0 else clampf(dt * 3.5, 0.0, 1.0)
	for f: Dictionary in _float:
		var p: Vector2 = f.p
		# au loin, la hauteur seule suffit une image sur quatre
		if dt > 0.0 and Vector2(cam.x, cam.z).distance_squared_to(p) > 160.0 * 160.0:
			f.skip = (int(f.skip) + 1) % 4
			if int(f.skip) != 0:
				continue
		var s: Vector4 = waves.sample(p.x, p.y, t)
		f.up = (f.up as Vector3).lerp(Vector3(-s.y, 1.0, -s.z).normalized(), k).normalized()
		(f.n as Node3D).transform = Transform3D(Basis(Quaternion(Vector3.UP, f.up)) * Basis(Vector3.UP, f.yaw), Vector3(p.x, s.x + float(f.lift), p.y))
		if f.obs != null:
			f.obs[3] = s.x + 0.5      # un tronc se saute
	if dt > 0.0:
		_kelp(dt)


## Sargasses : l'aileron accroche, la planche ralentit sans s'arrêter.
func _kelp(dt: float) -> void:
	var beds: Array = groups.filter(func(g: Dictionary) -> bool: return str(g.kind) == "goemon")
	if beds.is_empty():
		return
	var pl: Windsurfer = main.player
	var inside := _brake(pl, beds, dt)
	if inside and not _in_kelp and main.get("hud") != null:
		main.hud.notify("Aileron dans les sargasses", "warn")
	_in_kelp = inside
	var cr: AiCrowd = main.crowd
	if cr != null and cr.mode == "race":
		for i in cr._active:
			if _brake(cr.riders[i], beds, dt) and cr._kin[i]:
				cr._kin_v[i] = _slow(float(cr._kin_v[i]), dt)


static func _slow(v: float, dt: float) -> float:
	return KELP_V + (v - KELP_V) * exp(-KELP_K * dt) if v > KELP_V else v


func _brake(w: Windsurfer, beds: Array, dt: float) -> bool:
	if w == null or (w.state != Windsurfer.S.SAILING and w.state != Windsurfer.S.JIBE and w.state != Windsurfer.S.TACK):
		return false
	var p := Vector2(w.pos.x, w.pos.z)
	for g: Dictionary in beds:
		if p.distance_to(g.c) < float(g.r) - 1.0:
			# vf est relue dans vh à chaque pas (windsurfer.gd) : c'est vh qu'il faut freiner
			var v := Vector2(w.vh.x, w.vh.z).length()
			if v > KELP_V:
				var q := _slow(v, dt) / v
				w.vh.x *= q
				w.vh.z *= q
				w.vf *= q
			return true
	return false


# --- Roche --------------------------------------------------------------------------------------

## Granit clair des côtes de la map : même scan que les socles de balise, moins vieilli et moins d'algues.
static func _granite(id: String) -> ShaderMaterial:
	if not _rock_mat.has(id):
		var src: MeshInstance3D = (BeaconRocks._proto(id).scene as Node).find_children("*", "MeshInstance3D", true, false)[0]
		var m: ShaderMaterial = src.material_override.duplicate()
		m.set_shader_parameter("age", 0.25)
		m.set_shader_parameter("gain", 1.75)
		m.set_shader_parameter("sat", 0.55)
		m.set_shader_parameter("granite_tint", Color(1.0, 0.94, 0.84))
		m.set_shader_parameter("alg_cover", 0.6)
		_rock_mat[id] = m
	return _rock_mat[id]


## Les scans n'ont ni normales ni tangentes : sans elles, le soleil éclaire le mauvais côté de la roche.
static func _lit_mesh(m: Mesh) -> Mesh:
	if not _rock_mesh.has(m):
		var out := ArrayMesh.new()
		for i in m.get_surface_count():
			var st := SurfaceTool.new()
			st.create_from(m, i)
			st.generate_normals()
			st.generate_tangents()
			st.commit(out)
		_rock_mesh[m] = out
	return _rock_mesh[m]


## Un bloc : rayon à fleur d'eau, sommet (m au-dessus de la mer), scan, obstacle et écume.
## Les blocs hauts sont le même scan dressé sur son grand côté : la roche n'est pas étirée.
func _rock(p: Vector2, r: float, top: float, id: int) -> void:
	var nm: String = SCANS[id % SCANS.size()]
	var pr: Dictionary = BeaconRocks._proto(nm)
	var up := Basis.IDENTITY
	var ab: AABB = pr.aabb
	if top + SINK > 2.2 * r:
		up = Basis(Vector3.BACK, PI * 0.5) if ab.size.x > ab.size.z else Basis(Vector3.RIGHT, PI * 0.5)
		ab = Transform3D(up, Vector3.ZERO) * ab
	var sh := 2.0 * r / maxf(0.5 * (ab.size.x + ab.size.z), 0.01)
	var sv := (top + SINK) / maxf(ab.size.y, 0.01)
	var h := Node3D.new()
	h.scale = Vector3(sh, sv, sh)
	h.rotation.y = _rng.randf() * TAU
	h.position = Vector3(p.x, -SINK - ab.position.y * sv, p.y)
	var n: Node3D = (pr.scene as Node).duplicate()
	var c := ab.get_center()
	n.transform = Transform3D(up, Vector3(-c.x, 0.0, -c.z)) * n.transform
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = _lit_mesh(mi.mesh)
		mi.material_override = _granite(nm)
	h.add_child(n)
	add_child(h)
	_obs.append([p, p + Vector2(0.01, 0.0), r * 0.85, top, "Dans les rochers !"])
	if r > 1.2:
		_foam.append(Vector4(p.x, p.y, r * 0.8, top))


func _around(c: Vector2, d0: float, d1: float, i: int, n: int) -> Vector2:
	return c + Vector2.from_angle(TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / n) * _rng.randf_range(d0, d1)


## Têtes de roche : elles dépassent à peine, on les saute ou on les contourne.
func _tetes(c: Vector2) -> void:
	_rock(c, _rng.randf_range(2.0, 2.6), _rng.randf_range(0.9, 1.3), 0)
	for i in 4:
		_rock(_around(c, 4.5, 6.8, i, 4), _rng.randf_range(1.1, 1.9), _rng.randf_range(0.4, 1.0), i + 1)


## Aiguilles : hautes, visibles de loin, elles coupent le vent de la vue.
func _aiguilles(c: Vector2) -> void:
	_rock(c, 3.4, _rng.randf_range(8.0, 10.0), 0)
	for i in 2:
		_rock(_around(c, 5.0, 6.5, i, 2), 2.2, _rng.randf_range(3.5, 5.5), i + 1)
	for i in 3:
		_rock(_around(c, 6.0, 8.0, i, 3), 1.3, _rng.randf_range(0.6, 1.2), i + 2)


## Îlot : un gros dos rond entouré de blocs.
func _ilot(c: Vector2) -> void:
	_rock(c, 6.8, _rng.randf_range(3.0, 3.8), 1)
	for i in 5:
		_rock(_around(c, 7.5, 9.0, i, 5), _rng.randf_range(1.5, 2.5), _rng.randf_range(0.7, 1.8), i)


# --- Bois flotté et sargasses ----------------------------------------------------------------------

func _floater(mesh: Mesh, mat: Material, p: Vector2, yaw: float, lift: float, obs, far := 700.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.visibility_range_end = far
	add_child(mi)
	_float.append({"n": mi, "p": p, "yaw": yaw, "lift": lift, "up": Vector3.UP, "obs": obs, "skip": _rng.randi() % 4})


## Troncs arrachés par la tempête, couchés dans tous les sens.
func _bois(c: Vector2) -> void:
	if _log_mesh.is_empty():
		_bark = StandardMaterial3D.new()
		_bark.albedo_texture = load("res://assets/textures/bark/pin_bark_c.jpg")
		_bark.normal_enabled = true
		_bark.normal_texture = load("res://assets/textures/bark/pin_bark_n.jpg")
		_bark.roughness = 0.75
		_bark.albedo_color = Color(0.62, 0.52, 0.43)      # bois lavé par la mer
		for i in 3:
			_log_mesh.append(_log(11 + i))
	for i in 4:
		var p := _around(c, 0.5 if i == 0 else 3.5, 1.0 if i == 0 else 6.0, i, 4)
		var yaw := _rng.randf() * TAU
		var ax := Vector2(-sin(yaw), -cos(yaw)) * 3.4       # tronc couché le long de -Z
		var o := [p - ax, p + ax, 0.3, 0.5, "Dans un tronc !"]
		_obs.append(o)
		_floater(_log_mesh[i % _log_mesh.size()], _bark, p, yaw, 0.06, o)


## Tronc de 7,5 m couché le long de Z, avec ses moignons de branches et sa souche.
static func _log(sd: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bend := rng.randf_range(-0.35, 0.35)
	var path: Array = []
	for i in 13:
		var u := i / 12.0
		path.append([Vector3(bend * sin(u * PI), 0.06 * sin(u * 7.0), lerpf(3.75, -3.75, u)), lerpf(0.36, 0.17, u) * (1.0 + 0.5 * maxf(0.0, 1.0 - u * 9.0))])
	_tube(st, path, 12, rng)
	for i in 5:
		var u := rng.randf_range(0.25, 0.95)
		var a := rng.randf_range(-0.6, PI + 0.6)
		var o := Vector3(bend * sin(u * PI), 0.0, lerpf(3.75, -3.75, u))
		var d := Vector3(cos(a), sin(a), -0.6).normalized() * rng.randf_range(0.5, 1.3)
		_tube(st, [[o, 0.09], [o + d * 0.6, 0.06], [o + d, 0.025]], 6, rng)
	for i in 6:                 # racines
		var a := TAU * i / 6.0 + rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), sin(a), 0.7) * rng.randf_range(0.35, 0.65)
		var o := Vector3(0.0, 0.0, 3.6)
		_tube(st, [[o, 0.2], [o + d * 0.6, 0.1], [o + d, 0.03]], 6, rng)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## Tube le long de `path` ([centre, rayon]), refermé aux deux bouts.
static func _tube(st: SurfaceTool, path: Array, seg: int, rng: RandomNumberGenerator) -> void:
	var rings: Array = []
	var dist := 0.0
	for i in path.size():
		var c: Vector3 = path[i][0]
		var d: Vector3 = ((path[mini(i + 1, path.size() - 1)][0] as Vector3) - (path[maxi(i - 1, 0)][0] as Vector3)).normalized()
		var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var y := x.cross(d)
		if i > 0:
			dist += c.distance_to(path[i - 1][0])
		var ring: Array = []
		for j in seg:
			var a := TAU * j / seg
			ring.append(c + (x * cos(a) + y * sin(a)) * float(path[i][1]) * rng.randf_range(0.97, 1.03))
		ring.append(ring[0])
		rings.append([ring, dist, c])
	var quad := func(i: int, j: int) -> void:
		st.set_uv(Vector2(float(j) / seg, float(rings[i][1]) * 0.28))
		st.add_vertex(rings[i][0][j])
	for i in rings.size() - 1:
		for j in seg:
			for e: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
				quad.call(i + e.x, j + e.y)
	for cap: Array in [[0, true], [rings.size() - 1, false]]:
		var rg: Array = rings[cap[0]]
		for j in seg:
			var tri := [rg[2], rg[0][j + 1], rg[0][j]] if cap[1] else [rg[2], rg[0][j], rg[0][j + 1]]
			for v: Vector3 in tri:
				st.set_uv(Vector2(v.x, v.y) * 0.8)
				st.add_vertex(v)


## Nappe de sargasses : le tapis est dessiné par la mer (_show_weed), des touffes en volume en dépassent.
func _goemon(c: Vector2) -> void:
	if _raft_mesh.is_empty():
		_weed = StandardMaterial3D.new()
		_weed.albedo_texture = load("res://assets/textures/sargasse/brins.png")
		_weed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_weed.alpha_scissor_threshold = 0.4
		_weed.vertex_color_use_as_albedo = true
		_weed.roughness = 0.75
		_weed.metallic_specular = 0.15                   # sinon le ciel les grise en vue rasante
		for i in 4:
			_raft_mesh.append(_raft(31 + i))
	var n := 16
	for i in n:
		# spirale de tournesol : le champ est couvert sans grille visible
		var d := sqrt((i + 0.5) / n) * (float(RADIUS.goemon) - 2.5)
		var p := c + Vector2.from_angle(i * 2.39996 + _rng.randf_range(-0.2, 0.2)) * d
		_floater(_raft_mesh[i % _raft_mesh.size()], _weed, p, _rng.randf() * TAU, 0.0, null, TUFT_FAR)


## Donne les nappes de la manche à la mer (ocean.gdshader), ou les retire.
func _show_weed() -> void:
	var sea = main.get("ocean") if main != null else null
	if sea == null:
		return
	var l := PackedVector4Array()
	var box := Rect2()
	for g: Dictionary in groups:
		if str(g.kind) == "goemon":
			var c: Vector2 = g.c
			var r := Rect2(c, Vector2.ZERO).grow(float(g.r) * 1.4)
			box = r if l.is_empty() else box.merge(r)
			l.append(Vector4(c.x, c.y, float(g.r), 0.0))
	var m: ShaderMaterial = sea.mat
	m.set_shader_parameter("weed_n", l.size())
	if l.is_empty():
		return
	l.resize(MAX_GROUPS)
	m.set_shader_parameter("weed", l)
	m.set_shader_parameter("weed_box", Vector4(box.position.x, box.position.y, box.end.x, box.end.y))
	m.set_shader_parameter("weed_tex", load("res://assets/textures/sargasse/nappe.png"))
	m.set_shader_parameter("weed_nm", load("res://assets/textures/sargasse/nappe_n.png"))


## Touffes sur 5 m : brins détourés, presque couchés, normales vers le ciel (éclairage doux du tapis).
static func _raft(sd: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in 170:
		var o := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 2.6
		var a := rng.randf() * TAU
		var lay := rng.randf_range(0.12, 0.6)            # inclinaison sur l'eau
		var ln := rng.randf_range(0.45, 0.8)
		var side := Vector3(-sin(a), 0.0, cos(a)) * ln * 0.25
		var up := Vector3(cos(a) * cos(lay), sin(lay), sin(a) * cos(lay)) * ln
		var b := Vector3(o.x, -0.07, o.y)
		var u := float(rng.randi() % 4) * 0.25
		var g := rng.randf_range(0.4, 0.78)
		var col := Color(g, g * rng.randf_range(0.95, 1.08), g * 1.35)
		var v := [[b - side, Vector2(u, 1.0)], [b + side, Vector2(u + 0.25, 1.0)], [b + side + up, Vector2(u + 0.25, 0.0)], [b - side + up, Vector2(u, 0.0)]]
		for i: int in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:      # deux faces, même normale : aucun côté noir
			st.set_color(col)
			st.set_normal((Vector3.UP + up * 0.5).normalized())
			st.set_uv(v[i][1])
			st.add_vertex(v[i][0])
	return st.commit()
