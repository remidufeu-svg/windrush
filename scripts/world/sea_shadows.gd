extends RefCounted
## Ombres portées sur la mer (26 déc., remi : aucune ombre sur l'eau). La mer ne lit pas la carte
## d'ombre du moteur (trop chère sur tout l'écran, et coupée à 60 m) : on lui donne les formes des
## objets proches et ocean.gdshader (sea_shadow) calcule leur ombre au pixel.
## Objets : liste d'obstacles de Props (segment, rayon, hauteur), balises, phares, bouées, éoliennes.
## Le joueur est à part (Windsurfer._cast_shadow).

const MAX_OBJ := 16         # taille des tableaux oc_* du shader
const MAX_GEAR := 4         # taille des tableaux gr_* du shader
const GEAR_DIST := 70.0     # m : planchistes au-delà, pas d'ombre
const CELL := 100.0
const PICK_EVERY := 0.25    # s entre deux choix des objets les plus visibles
const MAX_LEN := 3.5        # longueur d'ombre maximale, en hauteurs d'objet (soleil bas)

var main: Node
var _grid := {}             # case -> objets fixes bas (rochers, digues, coques)
var _tall: Array = []       # objets fixes hauts, visibles de loin
var _n_obs := -1
var _picked: Array = []     # objets retenus : [centre, demi-axe, rayon bas, rayon haut, hauteur, source]
var _pick_t := 0.0
var _off := false

func _init(p_main: Node) -> void:
	main = p_main

## Force des ombres sur l'eau : 1 en plein soleil, presque rien sous un ciel couvert.
static func strength(sky: SkyEnv) -> float:
	return clampf(sky.sun.shadow_opacity, 0.0, 1.0) * sqrt(clampf(sky.sun.light_energy, 0.0, 1.0))

func tick(dt: float, cam: Vector3) -> void:
	var oc: Ocean = main.ocean
	var sky: SkyEnv = main.sky
	if oc == null or oc.mat == null or sky == null or sky.sun == null:
		return
	var L := sky.sun_dir()
	var on := strength(sky) if Settings.get_q("shadows") and sky.sun.visible and L.y < -0.08 else 0.0
	if on <= 0.02:
		if not _off:
			_off = true
			_pick_t = 0.0
			oc.mat.set_shader_parameter("oc_n", 0)
			oc.mat.set_shader_parameter("gr_n", 0)
		return
	_off = false
	oc.mat.set_shader_parameter("oc_soft", clampf(tan(deg_to_rad(sky.sun.light_angular_distance)) * 2.0, 0.015, 0.15))
	_gear(oc.mat, L, cam, on)
	_pick_t -= dt
	if _pick_t <= 0.0:
		_pick_t = PICK_EVERY
		_pick(Vector2(cam.x, cam.z))
	_objects(oc.mat, L, on)

# --- planchistes ------------------------------------------------------------

func _gear(mat: ShaderMaterial, L: Vector3, cam: Vector3, on: float) -> void:
	var near: Array = []
	var all: Array = []
	if main.crowd != null and main.crowd.visible:
		all.append_array(main.crowd.riders)
	if main.netgame != null:
		all.append_array(main.netgame._avatars.values())
	if main.split != null and main.split.active:
		all.append(main.split.p2)
	for w in all:
		if not is_instance_valid(w) or not (w as Windsurfer).is_visible_in_tree():
			continue
		var d: float = (w as Windsurfer).pos.distance_to(cam)
		if d < GEAR_DIST:
			near.append([d, w])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var n := mini(near.size(), MAX_GEAR)
	mat.set_shader_parameter("gr_n", n)
	if n == 0:
		return
	var tri := PackedVector2Array()
	var board := PackedVector4Array()
	var body := PackedVector4Array()
	var par := PackedVector2Array()
	tri.resize(MAX_GEAR * 3)
	board.resize(MAX_GEAR)
	body.resize(MAX_GEAR)
	par.resize(MAX_GEAR)
	for i in n:
		var w: Windsurfer = near[i][1]
		var f := w.shadow_shape(L)
		for k in 3:
			tri[i * 3 + k] = f[0][k]
		board[i] = f[1]
		body[i] = f[2]
		par[i] = Vector2(on * (1.0 - smoothstep(GEAR_DIST * 0.75, GEAR_DIST, float(near[i][0]))), w.water_h)
	mat.set_shader_parameter("gr_tri", tri)
	mat.set_shader_parameter("gr_board", board)
	mat.set_shader_parameter("gr_body", body)
	mat.set_shader_parameter("gr_par", par)

# --- objets -----------------------------------------------------------------

func _obj(c: Vector2, u: Vector2, r0: float, r1: float, h: float, src: Variant = null) -> Array:
	return [c, u, r0, r1, h, src]

## Range une fois les objets fixes ; refait si la liste d'obstacles change.
func _build() -> void:
	_grid.clear()
	_tall.clear()
	var props = main.props
	_n_obs = props.obstacles.size()
	for o: Array in props.obstacles:
		var h := float(o[3])
		var c: Vector2 = (o[0] + o[1]) * 0.5
		if h < 1.0 or main.terrain.height_fast(c.x, c.y) > 0.5:
			continue   # rocher à fleur d'eau, ou objet à terre
		var r := float(o[2])
		var rock: bool = o.size() > 4 and str(o[4]).contains("rocher")
		_add(_obj(c, (o[1] - o[0]) * 0.5, r, r * (0.45 if rock else 0.85), h))
	for b: Dictionary in props._danger:
		_add(_obj(b.pos, Vector2.ZERO, float(b.hit_r) * 0.8, 0.25, float(b.hit_top)))
	# phares sur leur rocher : l'obstacle s'arrête au rocher, la tour monte jusqu'au feu
	for n in main.get_children():
		if n is Props.Phares:
			for f: Dictionary in n._feux:
				var p: Vector3 = f.pos
				_add(_obj(Vector2(p.x, p.z), Vector2.ZERO, 3.2, 1.8, p.y + 1.5))

func _add(o: Array) -> void:
	if float(o[4]) > 9.0:
		_tall.append(o)
		return
	var key := Vector2i(floori(o[0].x / CELL), floori(o[0].y / CELL))
	if not _grid.has(key):
		_grid[key] = []
	_grid[key].append(o)

## Garde les objets dont l'ombre prend le plus de place à l'écran.
func _pick(cam: Vector2) -> void:
	var props = main.props
	if props == null or not props.visible:
		_picked.clear()
		return
	if _n_obs != props.obstacles.size():
		_build()
	var l: Array = []
	for o in _tall:
		_score(l, o, cam)
	var k := Vector2i(floori(cam.x / CELL), floori(cam.y / CELL))
	for i in range(-2, 3):
		for j in range(-2, 3):
			for o in _grid.get(k + Vector2i(i, j), []):
				_score(l, o, cam)
	for o: Array in props.dyn_obstacles:
		_score(l, _obj((o[0] + o[1]) * 0.5, (o[1] - o[0]) * 0.5, float(o[2]), float(o[2]) * 0.8, float(o[3]), o), cam)
	if props.tide != null:
		for b: Dictionary in props.tide.list:
			_score(l, _obj(b.pos, Vector2.ZERO, 2.3, 1.6, 4.4, b.node), cam)
	if main.race != null and main.race.active:
		for b: Dictionary in main.race._buoys:
			_score(l, _obj(b.pos, Vector2.ZERO, float(b.hw), float(b.hw) * 0.8, float(b.hh) * 2.0 - float(b.draft), b.node), cam)
	if props.farm != null and props.farm.is_visible_in_tree():
		for t: Dictionary in props.farm.turbines:
			if cam.distance_to(t.pos) < 250.0:
				for a in 3:
					_score(l, _obj(t.pos, Vector2.ZERO, 0.3, 0.3, 22.0, [t.spin, float(a) * TAU / 3.0]), cam)
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_picked.clear()
	for i in mini(l.size(), MAX_OBJ):
		_picked.append(l[i][1])

func _score(l: Array, o: Array, cam: Vector2) -> void:
	var size := float(o[4]) + float(o[2])
	var d := maxf(cam.distance_to(o[0]) - (o[1] as Vector2).length(), 1.0)
	if d < 60.0 + size * 25.0:
		l.append([size / d, o])

func _objects(mat: ShaderMaterial, L: Vector3, on: float) -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	var c := PackedVector4Array()
	a.resize(MAX_OBJ)
	b.resize(MAX_OBJ)
	c.resize(MAX_OBJ)
	var sd := (Vector2(L.x, L.z) / -L.y).limit_length(MAX_LEN)
	var n := 0
	for o: Array in _picked:
		var p: Vector2 = o[0]
		var u: Vector2 = o[1]
		var s := sd * float(o[4])
		var src: Variant = o[5]
		if typeof(src) == TYPE_OBJECT:         # bouée : suit sa dérive
			if not is_instance_valid(src) or not (src as Node3D).is_visible_in_tree():
				continue
			p = Vector2(src.global_position.x, src.global_position.z)
		elif src is Array and src[0] is Vector2:   # obstacle mobile : tenu à jour par son propriétaire
			p = (src[0] + src[1]) * 0.5
			u = (src[1] - src[0]) * 0.5
			s = sd * float(src[3])
		elif src is Array:                     # pale d'éolienne : du moyeu au bout, projetée
			var x: Transform3D = (src[0] as Node3D).global_transform
			var tip: Vector3 = x * (Vector3(sin(src[1]), cos(src[1]), 0.0) * main.props.farm.RADIUS)
			var g0 := Vector2(x.origin.x, x.origin.z) + sd * x.origin.y
			p = g0
			s = Vector2(tip.x, tip.z) + sd * tip.y - g0
			u = Vector2.ZERO
		a[n] = Vector4(p.x, p.y, u.length() + s.length() + float(o[2]) + 3.0, on)
		b[n] = Vector4(u.x, u.y, o[2], o[3])
		c[n] = Vector4(s.x, s.y, 0.0, 0.0)
		n += 1
	mat.set_shader_parameter("oc_n", n)
	if n == 0:
		return
	mat.set_shader_parameter("oc_a", a)
	mat.set_shader_parameter("oc_b", b)
	mat.set_shader_parameter("oc_c", c)
