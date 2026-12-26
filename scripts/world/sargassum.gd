extends Node3D
## Sargasses flottantes en amas (remi 26 déc. : « trop régulier, je veux des amas, plus rares, de formes diverses »).
## Une image de la carte, un pixel par PX mètre, dit où il y en a (0 à 1). ocean.gdshader dessine les algues ;
## ici, la forme des amas, les touffes en volume près de la caméra et le frein.
##  - Free Ride : ZONES, calculée une fois par tools/sargasse_zones.tscn (recoins abrités, quelques amas le
##    long des côtes, rien au large) ; à relancer si la carte bouge.
##  - Manche de tournoi : les groupes posés par course_nature.gd (add_group).

const ZONES := "res://assets/bretagne/sargasses.png"
const PX := 1.0
const THICK := 0.45           # épaisseur à partir de laquelle l'aileron accroche
const V_MIN := 7.5            # m/s : les sargasses ne freinent plus en dessous, on reste au planing
const BRAKE := 1.1            # frein dans un amas (1/s)
const NEAR := 48.0            # m : touffes en volume autour de la caméra
const TUFTS := 32
const TUFT_CELL := 3.0        # m : au plus une touffe par case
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
	mt.set_shader_parameter("weed_rect", Vector4(_org.x, _org.y, _size.x * PX, _size.y * PX))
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
	return Vector2i(ceili(r.size.x / PX), ceili(r.size.y / PX))


# --- Amas ---------------------------------------------------------------------------------------

## Épaisseur d'algues en p (0 = eau libre).
func thick(p: Vector2) -> float:
	var q := Vector2i(((p - _org) / PX).floor())
	if _cur == null or q.x < 0 or q.y < 0 or q.x >= _size.x or q.y >= _size.y:
		return 0.0
	return _cur.get_pixelv(q).r


static var _tear: FastNoiseLite

## Tache douce de rayon r (en pixels) ; ok(c) refuse la terre et les limites.
static func _dab(img: Image, c: Vector2, r: float, v: float, ok: Callable) -> void:
	if not ok.call(c):
		return
	if _tear == null:
		_tear = FastNoiseLite.new()
		_tear.seed = 9
		_tear.frequency = 0.16
	var sz := img.get_size()
	for y in range(maxi(floori(c.y - r), 0), mini(ceili(c.y + r), sz.y - 1) + 1):
		for x in range(maxi(floori(c.x - r), 0), mini(ceili(c.x + r), sz.x - 1) + 1):
			var k := minf((1.0 - Vector2(x + 0.5, y + 0.5).distance_to(c) / r) * 1.8, 1.0) * v
			# accrocs : la tache n'est jamais ronde
			k *= clampf(0.72 + _tear.get_noise_2d(x, y) * 1.7, 0.0, 1.0)
			if k > img.get_pixel(x, y).r:
				img.set_pixel(x, y, Color(k, k, k))


## Un amas de `size` m environ, étiré vers `dir` : filaments qui serpentent, s'amincissent et se rompent,
## paquets déchirés, miettes autour. Le tirage décide du mélange, donc deux amas ne se ressemblent pas.
static func amas(img: Image, c: Vector2, size: float, dir: float, rng: RandomNumberGenerator, ok: Callable) -> void:
	size /= PX
	var stringy := rng.randf()                       # 0 : paquet compact ; 1 : tout en filaments
	for i in 1 + int(size * 0.16 * stringy * rng.randf_range(0.6, 1.6)):
		var p := c + Vector2(rng.randfn(0.0, 0.18), rng.randfn(0.0, 0.18)) * size
		var a := dir + rng.randfn(0.0, 0.35) + (PI if rng.randf() < 0.5 else 0.0)
		var ln := size * rng.randf_range(0.35, 1.1)
		var w := clampf(size * rng.randf_range(0.03, 0.12), 0.7, 3.2)
		var curl := 0.0
		var swell := 1.0
		var gap := 0.0
		var d := 0.0
		while d < ln:
			curl = curl * 0.85 + rng.randfn(0.0, 0.06)
			swell = clampf(swell + rng.randfn(0.0, 0.13), 0.25, 1.7)
			a += curl
			var st := maxf(w * swell * 0.4, 0.5)
			p += Vector2.from_angle(a) * st
			d += st
			gap -= st
			if gap < -3.0 and rng.randf() < 0.05:
				gap = rng.randf_range(1.0, 4.5)            # filament rompu
			if gap <= 0.0:
				_dab(img, p, w * swell * (1.0 - 0.6 * d / ln) + 0.5, rng.randf_range(0.65, 1.0), ok)
	if stringy < 0.7:                                # paquets : taches soudées, bord en dents
		var p := c
		for i in 3 + int(size * (1.0 - stringy) * 0.9):
			var r := clampf(size * rng.randf_range(0.05, 0.2), 1.0, 5.5)
			_dab(img, p, r, rng.randf_range(0.6, 1.0), ok)
			p += Vector2.from_angle(dir + rng.randfn(0.0, 0.9) + (PI if rng.randf() < 0.45 else 0.0)) * r * rng.randf_range(0.7, 1.9)
			if rng.randf() < 0.15:
				p = c + Vector2.from_angle(rng.randf() * TAU) * size * rng.randf_range(0.1, 0.4)
	for i in int(size * rng.randf_range(0.1, 0.7)):   # miettes
		var o := Vector2(rng.randfn(0.0, 0.55), rng.randfn(0.0, 0.28)).rotated(dir) * size
		_dab(img, c + o, rng.randf_range(0.6, 1.5), rng.randf_range(0.5, 0.9), ok)


## Taille au hasard : beaucoup de petits amas, de rares très grands.
static func amas_size(rng: RandomNumberGenerator, lo: float, hi: float) -> float:
	return lerpf(lo, hi, pow(rng.randf(), 2.6))


## Obstacle d'une manche de tournoi : un ou deux amas et des restes dans le cercle (c, r).
func add_group(c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	if _race == null:
		_race = Image.create_empty(_size.x, _size.y, false, Image.FORMAT_L8)
	var o := (c - _org) / PX
	var ok := func(p: Vector2) -> bool: return p.distance_to(o) < r / PX - 1.5
	var dir := rng.randf() * TAU
	amas(_race, o + Vector2.from_angle(rng.randf() * TAU) * r * 0.2, r * rng.randf_range(0.8, 1.5), dir, rng, ok)
	for i in rng.randi_range(0, 2):
		amas(_race, o + Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.4, 0.8), r * rng.randf_range(0.15, 0.45), dir, rng, ok)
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
		var t: Image = img.duplicate()
		t.generate_mipmaps()                          # au loin, un amas se fond au lieu de scintiller
		main.ocean.mat.set_shader_parameter("weed_map", ImageTexture.create_from_image(t))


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


## L'aileron accroche, la planche ralentit sans s'arrêter.
func _brake(w: Windsurfer, dt: float) -> bool:
	if w == null or (w.state != Windsurfer.S.SAILING and w.state != Windsurfer.S.JIBE and w.state != Windsurfer.S.TACK):
		return false
	if thick(Vector2(w.pos.x, w.pos.z)) < THICK:
		return false
	# vf est relue dans vh à chaque pas (windsurfer.gd) : c'est vh qu'il faut freiner
	var v := Vector2(w.vh.x, w.vh.z).length()
	if v > V_MIN:
		var q := slowed(v, dt) / v
		w.vh.x *= q
		w.vh.z *= q
		w.vf *= q
	return true


## Touffes en volume sur les algues les plus proches de la caméra, portées par la houle.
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
		# lire la houle coûte cher : chaque touffe la lit une image sur quatre et s'en approche en douceur
		if f.fresh or (_turn + i) % 4 == 0:
			f.sea = main.waves.sample(p.x, p.y, main.time_s)
		var s: Vector4 = f.sea
		f.y = s.x if f.fresh else lerpf(f.y, s.x, clampf(dt * 14.0, 0.0, 1.0))
		f.up = (f.up as Vector3).lerp(Vector3(-s.y, 1.0, -s.z).normalized(), 1.0 if f.fresh else k).normalized()
		f.fresh = false
		var b := Basis(Quaternion(Vector3.UP, f.up)) * Basis(Vector3.UP, f.yaw)
		(f.n as Node3D).transform = Transform3D(b.scaled_local(Vector3(f.s, 1.0, f.s)), Vector3(p.x, f.y, p.y))


func _pick(cp: Vector2) -> void:
	_at = cp
	var l: Array = []
	var a := Vector2i(((cp - Vector2(NEAR, NEAR)) / TUFT_CELL).floor())
	var n := int(2.0 * NEAR / TUFT_CELL) + 1
	for y in n:
		for x in n:
			var c := a + Vector2i(x, y)
			var h := hash(c)
			var p := (Vector2(c) + Vector2(h % 97, (h / 97) % 97) / 97.0) * TUFT_CELL
			var d := cp.distance_to(p)
			if d < NEAR:
				var k := thick(p)
				if k > 0.5:
					l.append([d, Vector3(p.x, p.y, k), c])
	l.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
	l.resize(mini(l.size(), TUFTS))
	# une touffe déjà posée reste : rien ne saute quand la caméra avance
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
		_live.append({"n": mi, "c": e[2], "p": Vector2(k.x, k.y), "yaw": float(hash(e[2]) % 628) * 0.01, "s": 0.35 + 0.75 * k.z, "up": Vector3.UP, "y": 0.0, "sea": Vector4.ZERO, "fresh": true})
	for mi: Node3D in free_n:
		mi.visible = false


## Touffes sur 3 m : brins détourés, presque couchés, normales vers le ciel (éclairage doux du tapis).
static func _tufts_mesh(sd: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in 48:
		var o := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 1.6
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
