extends Node3D
## Sargasses en petits tas flottants (remi 26 déc. : « des petits tas de temps en temps »).
## Une image donne au plus un tas par case de CELL mètres : place dans la case (rouge, vert), rayon (bleu,
## RMAX = 1). ocean.gdshader dessine les tas ; ici, les touffes en volume près de la caméra et le frein.
##  - Free Ride : ZONES, calculée une fois par tools/sargasse_zones.tscn (recoins abrités bien garnis,
##    quelques tas le long des côtes, rien au large) ; à relancer si la carte bouge.
##  - Manche de tournoi : les groupes posés par course_nature.gd (add_group).

const ZONES := "res://assets/bretagne/sargasses.png"
const CELL := 10.0
const RMAX := 4.0             # m ; un tas déborde de 1,35 fois son rayon, au plus une demi-case
const R_TOP := 3.7
const V_MIN := 4.5            # m/s : les sargasses ne freinent plus en dessous
const BRAKE := 0.8            # frein dans un tas (1/s)
const NEAR := 75.0            # m : touffes en volume autour de la caméra
const TUFTS := 24
const TELL := 20.0            # s entre deux messages

var main = null
var zones: Image = null
var _race: Image = null
var _cur: Image = null
var _org := Vector2.ZERO
var _size := Vector2i.ZERO
var _pool: Array = []         # MeshInstance3D
var _live: Array = []         # {n, p, yaw, up}
var _at := Vector2.INF        # caméra au dernier choix des touffes
var _tell := 0.0
var _turn := 0


func setup(m) -> void:
	main = m
	var r: Rect2 = main.terrain.depth_rect()
	_org = r.position
	_size = grid_size(r)
	if Terrain.is_bretagne() and ResourceLoader.exists(ZONES):
		var img: Image = (load(ZONES) as Texture2D).get_image()
		if img.get_size() == _size:
			zones = img
		else:
			push_warning("Sargasses : la carte a changé de taille, relancer tools/sargasse_zones.tscn")
	var mt: ShaderMaterial = main.ocean.mat
	mt.set_shader_parameter("weed_org", Vector3(_org.x, _org.y, CELL))
	mt.set_shader_parameter("weed_rmax", RMAX)
	mt.set_shader_parameter("weed_tex", load("res://assets/textures/sargasse/nappe.png"))
	mt.set_shader_parameter("weed_nm", load("res://assets/textures/sargasse/nappe_n.png"))
	var weed := StandardMaterial3D.new()
	weed.albedo_texture = load("res://assets/textures/sargasse/brins.png")
	weed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	weed.alpha_scissor_threshold = 0.4
	weed.vertex_color_use_as_albedo = true
	weed.roughness = 0.75
	weed.metallic_specular = 0.15                   # sinon le ciel les grise en vue rasante
	var meshes: Array = []
	for i in 4:
		meshes.append(_tufts_mesh(31 + i))
	for i in TUFTS:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i % meshes.size()]
		mi.material_override = weed
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_pool.append(mi)


static func grid_size(r: Rect2) -> Vector2i:
	return Vector2i(ceili(r.size.x / CELL), ceili(r.size.y / CELL))


# --- Tas ----------------------------------------------------------------------------------------

## Écrit un tas dans une case ; il n'en sort jamais de plus d'une demi-case.
static func put(img: Image, c: Vector2i, jit: Vector2, r: float) -> void:
	img.set_pixelv(c, Color(jit.x, jit.y, minf(r, R_TOP) / RMAX))


## Vector3(x, z, rayon) du tas de la case, rayon 0 si elle est vide.
func clump(c: Vector2i) -> Vector3:
	if _cur == null or c.x < 0 or c.y < 0 or c.x >= _size.x or c.y >= _size.y:
		return Vector3.ZERO
	var k := _cur.get_pixelv(c)
	return Vector3(_org.x + (c.x + k.r) * CELL, _org.y + (c.y + k.g) * CELL, k.b * RMAX)


## Quelques tas espacés dans le cercle (c, r) : obstacle d'une manche de tournoi.
func add_group(c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	if _race == null:
		_race = Image.create_empty(_size.x, _size.y, false, Image.FORMAT_RGB8)
	var a := Vector2i(((c - Vector2(r, r) - _org) / CELL).floor())
	var b := Vector2i(((c + Vector2(r, r) - _org) / CELL).floor())
	for y in range(maxi(a.y, 0), mini(b.y, _size.y - 1) + 1):
		for x in range(maxi(a.x, 0), mini(b.x, _size.x - 1) + 1):
			var j := Vector2(rng.randf(), rng.randf())
			var s := rng.randf_range(1.3, 3.0)
			if rng.randf() < 0.8 and (_org + (Vector2(x, y) + j) * CELL).distance_to(c) < r - s:
				put(_race, Vector2i(x, y), j, s)
	_cur = null


func clear_groups() -> void:
	_race = null
	use(null)


func use(img: Image) -> void:
	if img == _cur:
		return
	_cur = img
	_at = Vector2.INF
	main.ocean.mat.set_shader_parameter("weed_on", img != null)
	if img != null:
		main.ocean.mat.set_shader_parameter("weed_cells", ImageTexture.create_from_image(img))


# --- Chaque image -------------------------------------------------------------------------------

func update(dt: float) -> void:
	var img: Image = null
	if main.mode == "race":
		img = _race
	elif main.mode == "free" and not main.storm and not main.nazare and not main.disc.is_active() and not main.tuto.active:
		img = zones
	use(img)
	float_tufts(dt)
	if _cur == null:
		return
	_tell -= dt
	if _brake(main.player, dt) and _tell <= 0.0:
		_tell = TELL
		main.hud.notify("Aileron dans les sargasses", "warn")
	if main.split != null and main.split.active and main.split.p2 != null:
		_brake(main.split.p2, dt)
	var cr: AiCrowd = main.crowd
	if cr != null and cr.mode != "":
		for i in cr._active:
			if _brake(cr.riders[i], dt) and cr._kin[i]:
				cr._kin_v[i] = slowed(float(cr._kin_v[i]), dt)


static func slowed(v: float, dt: float) -> float:
	return V_MIN + (v - V_MIN) * exp(-BRAKE * dt) if v > V_MIN else v


func inside(p: Vector2) -> bool:
	var q := Vector2i(((p - _org) / CELL - Vector2(0.5, 0.5)).floor())
	for i in 4:
		var k := clump(q + Vector2i(i & 1, i >> 1))
		if k.z > 0.0 and p.distance_to(Vector2(k.x, k.y)) < k.z:
			return true
	return false


## L'aileron accroche, la planche ralentit sans s'arrêter.
func _brake(w: Windsurfer, dt: float) -> bool:
	if w == null or (w.state != Windsurfer.S.SAILING and w.state != Windsurfer.S.JIBE and w.state != Windsurfer.S.TACK):
		return false
	if not inside(Vector2(w.pos.x, w.pos.z)):
		return false
	# vf est relue dans vh à chaque pas (windsurfer.gd) : c'est vh qu'il faut freiner
	var v := Vector2(w.vh.x, w.vh.z).length()
	if v > V_MIN:
		var q := slowed(v, dt) / v
		w.vh.x *= q
		w.vh.z *= q
		w.vf *= q
	return true


## Touffes en volume sur les tas les plus proches de la caméra, portées par la houle.
func float_tufts(dt: float) -> void:
	if _cur == null:
		if not _live.is_empty():
			_live = []
			for n: Node3D in _pool:
				n.visible = false
		return
	var cam: Vector3 = main.get_viewport().get_camera_3d().global_position if main.get_viewport().get_camera_3d() != null else Vector3.ZERO
	var cp := Vector2(cam.x, cam.z)
	if cp.distance_to(_at) > 6.0:
		_pick(cp)
	var k := 1.0 if dt <= 0.0 else clampf(dt * 3.5, 0.0, 1.0)
	_turn += 1
	for i in _live.size():
		var f: Dictionary = _live[i]
		var p: Vector2 = f.p
		# lire la houle coûte cher : les tas éloignés ne la suivent qu'une image sur quatre
		if not f.fresh and (_turn + i) % 4 != 0 and cp.distance_squared_to(p) > 22.0 * 22.0:
			continue
		var s: Vector4 = main.waves.sample(p.x, p.y, main.time_s)
		f.up = (f.up as Vector3).lerp(Vector3(-s.y, 1.0, -s.z).normalized(), 1.0 if f.fresh else k).normalized()
		f.fresh = false
		var b := Basis(Quaternion(Vector3.UP, f.up)) * Basis(Vector3.UP, f.yaw)
		(f.n as Node3D).transform = Transform3D(b.scaled_local(Vector3(f.s, 1.0, f.s)), Vector3(p.x, s.x, p.y))


func _pick(cp: Vector2) -> void:
	_at = cp
	var l: Array = []
	var a := Vector2i(((cp - Vector2(NEAR, NEAR) - _org) / CELL).floor())
	var n := int(2.0 * NEAR / CELL) + 1
	for y in n:
		for x in n:
			var c := a + Vector2i(x, y)
			var k := clump(c)
			if k.z > 0.0:
				var d := cp.distance_to(Vector2(k.x, k.y))
				if d < NEAR:
					l.append([d, k, c])
	l.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
	l.resize(mini(l.size(), TUFTS))
	# un tas déjà garni garde ses touffes : rien ne saute quand la caméra avance
	var free_n: Array = _pool.duplicate()
	var old := {}
	for f: Dictionary in _live:
		old[f.c] = f
	_live = []
	var todo: Array = []
	for e: Array in l:
		if old.has(e[2]):
			_live.append(old[e[2]])
			free_n.erase(old[e[2]].n)
		else:
			todo.append(e)
	for e: Array in todo:
		var k: Vector3 = e[1]
		var mi: MeshInstance3D = free_n.pop_back()
		mi.visible = true
		_live.append({"n": mi, "c": e[2], "p": Vector2(k.x, k.y), "yaw": float(hash(e[2]) % 628) * 0.01, "s": k.z / 2.9, "up": Vector3.UP, "fresh": true})
	for mi: Node3D in free_n:
		mi.visible = false


## Touffes sur 5 m : brins détourés, presque couchés, normales vers le ciel (éclairage doux du tapis).
static func _tufts_mesh(sd: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in 130:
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
