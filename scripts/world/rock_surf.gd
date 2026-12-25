extends Node3D
## Vagues qui percutent les rochers (14 déc., remi : « ajoute de l'écume et des particules sur
## les rochers quand une vague percute, dont les rochers de Hookoka »).
## Chaque rocher à fleur d'eau proche de la caméra suit la vague qui arrive sur lui (houle du
## large ou vague de bord, la plus grosse des deux) : quand une crête l'atteint, une gerbe d'eau
## part vers le haut et dans le sens de la vague, et une nappe d'écume s'ouvre autour du rocher
## puis se dissout (ocean.gdshader, uniformes rk_a / rk_t / rk_box). Le reste du temps il garde
## un liseré d'écume qui dépend de la taille des vagues.
## Créé par main après les props (preload, sans class_name).

const SprayFxScript := preload("res://scripts/player/spray_fx.gd")
const MAX_ROCKS := 24       # identique au shader
const NEAR := 230.0         # rayon de recherche autour de la caméra
const SPRAY_NEAR := 170.0   # gerbes seulement à portée de vue utile
const POOL := 8
const CELL := 60.0

var main: Node
var _rocks: Array[Vector4] = []        # x, z, rayon à fleur d'eau, hauteur du sommet
var _grid := {}                        # case -> indices de rochers
var _prev := {}                        # indice -> sinus de phase à la vérif. précédente
var _hit_t := {}                       # indice -> temps de la dernière percussion
var _tick := 0.0
var _pool: Array = []                  # [nappes, brume]
var _pi := 0
var _a := PackedVector4Array()
var _t := PackedFloat32Array()

func setup(p_main: Node) -> void:
	main = p_main
	top_level = true
	_collect()
	for i in POOL:
		# colonne : émise sur ~0,3 s (la vague remonte la paroi), couronne et gouttes plus brèves
		var column := _make(96, 1.7, SprayFxScript.K_SHEET, 0.8, 0.75)
		var crown := _make(40, 1.1, SprayFxScript.K_SHEET, 0.7, 0.9)
		var drops := _make(70, 1.5, SprayFxScript.K_DROP, 0.16, 0.7)
		var mist := _make(16, 3.0, SprayFxScript.K_MIST, 2.6, 0.6)
		_pool.append([column, crown, drops, mist])
	_a.resize(MAX_ROCKS)
	_t.resize(MAX_ROCKS)

## Rochers qui sortent de l'eau ou affleurent : écueils de la carte, têtes de récif, gros blocs
## du décor posés dans l'eau (granit de Frénétrat, lave de Hookoka).
func _collect() -> void:
	var terrain: Terrain = main.terrain
	for r: Vector4 in Terrain.rocks():
		if r.w > -0.8:
			_add(Vector4(r.x, r.y, r.z * 0.55, r.w))
	for r: Vector4 in Terrain.reef_heads():
		if r.w > -0.8:
			_add(Vector4(r.x, r.y, r.z * 0.5, r.w))
	var props = main.props
	# parc éolien offshore de Port Gwen : gerbes au pied des fondations
	var wf = props.get("farm") if props else null
	if wf != null:
		for r: Vector4 in wf.foam_rocks():
			_add(r)
	var par = props.get("parcours") if props else null
	if par != null:
		for r: Vector4 in par.foam_rocks():
			_add(r)
	if Terrain.is_bretagne():
		for r: Vector4 in load("res://scripts/world/bretagne/bunkers.gd").call("foam_rocks", terrain.height):
			_add(r)
	# Porz Gwenn : les obstacles « rochers » sont les mêmes blocs que Terrain.rocks()
	if props and not Terrain.is_porz():
		for o in props.obstacles:
			if o.size() >= 5 and str(o[4]) == "Dans les rochers !":
				var p: Vector2 = o[0]
				_add(Vector4(p.x, p.y, float(o[2]), float(o[3])))
		var lst = props.get("_rock_list")
		if lst is Array:
			for e in lst:
				var tr: Transform3D = e[0]
				var s := tr.basis.x.length()
				var h := terrain.height(tr.origin.x, tr.origin.z)
				# dans l'eau (fond entre -3 m et la laisse) et assez gros pour faire face aux vagues
				if s >= 1.6 and h < 0.2 and h > -3.5:
					_add(Vector4(tr.origin.x, tr.origin.z, s * 0.7, tr.origin.y + tr.basis.y.length()))

func _add(r: Vector4) -> void:
	var i := _rocks.size()
	_rocks.append(r)
	var key := Vector2i(floori(r.x / CELL), floori(r.y / CELL))
	if not _grid.has(key):
		_grid[key] = []
	_grid[key].append(i)

## Émetteurs d'un panache : colonne (nappes qui montent le long de la paroi), couronne (nappes
## qui partent en éventail au pied), gouttes (éclats nets) et brume (reste en suspension, dérive).
func _make(amount: int, life: float, kind: int, size: float, expl: float) -> GPUParticles3D:
	SprayFxScript._ensure_materials()
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = expl
	p.randomness = 0.6
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -4, -30), Vector3(60, 40, 60))
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = SprayFxScript._material_kind(kind)
	p.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	match kind:
		SprayFxScript.K_MIST:
			pm.gravity = Vector3(0, -0.6, 0)
			pm.particle_flag_align_y = false
			pm.damping_min = 1.5
			pm.damping_max = 2.8
			pm.scale_min = 0.6
			pm.scale_max = 1.3
			pm.scale_curve = SprayFxScript._curve_tex([Vector2(0, 0.35), Vector2(0.4, 1.4), Vector2(1, 2.6)])
			pm.color_ramp = SprayFxScript._ramp(0.6)
		SprayFxScript.K_DROP:
			pm.gravity = Vector3(0, -9.8, 0)
			pm.particle_flag_align_y = true
			pm.damping_min = 0.2
			pm.damping_max = 0.8
			pm.scale_min = 0.5
			pm.scale_max = 1.2
			pm.scale_curve = SprayFxScript._curve_tex([Vector2(0, 1.0), Vector2(1, 0.7)])
			pm.color_ramp = SprayFxScript._ramp(1.0)
		_:
			pm.gravity = Vector3(0, -9.8, 0)
			pm.particle_flag_align_y = true
			pm.damping_min = 0.5
			pm.damping_max = 1.4
			pm.scale_min = 0.5
			pm.scale_max = 1.3
			# la nappe grandit en montant puis s'effiloche : le shader la déchire avec l'âge
			pm.scale_curve = SprayFxScript._curve_tex([Vector2(0, 0.45), Vector2(0.35, 1.25), Vector2(1, 1.7)])
			pm.color_ramp = SprayFxScript._ramp(0.95)
	p.process_material = pm
	add_child(p)
	return p

## Appelé chaque image par main (après ocean.tick).
func tick(cam: Vector3, t: float, dt: float) -> void:
	_tick -= dt
	if _tick > 0.0 or _rocks.is_empty():
		return
	_tick = 0.1
	var waves = main.waves
	if waves == null:
		return
	# rochers les plus proches de la caméra
	var near: Array = []
	var c0 := Vector2i(floori((cam.x - NEAR) / CELL), floori((cam.z - NEAR) / CELL))
	var c1 := Vector2i(floori((cam.x + NEAR) / CELL), floori((cam.z + NEAR) / CELL))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var key := Vector2i(cx, cz)
			if not _grid.has(key):
				continue
			for i: int in _grid[key]:
				var r := _rocks[i]
				var d := Vector2(r.x - cam.x, r.y - cam.z).length()
				if d < NEAR:
					near.append(Vector2(d, i))
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var n := mini(near.size(), MAX_ROCKS)
	var bmin := Vector2(INF, INF)
	var bmax := Vector2(-INF, -INF)
	var spray_on: bool = Settings.qv("embruns", true)
	var fired := 0
	for k in MAX_ROCKS:
		if k >= n:
			_a[k] = Vector4(0, 0, 0, 0)
			_t[k] = -1000.0
			continue
		var i := int(near[k].y)
		var r := _rocks[i]
		# la plus grosse vague qui arrive sur le rocher (houle du large ou vague de bord)
		var ph0: Vector4 = waves.phase_of(0, r.x, r.y, t)
		var ph2: Vector4 = waves.phase_of(2, r.x, r.y, t)
		var kind := 2 if ph2.z > ph0.z else 0
		var ph := ph2 if kind == 2 else ph0
		var amp := ph.z
		# liseré permanent et force des percussions selon la hauteur des vagues
		var st := clampf(amp / 0.9, 0.0, 1.6)
		var prev: float = _prev.get(i, ph.x)
		_prev[i] = ph.x
		# la crête arrive : le sinus franchit 0,7 en montant (cos < 0 juste avant la crête)
		if amp > 0.3 and prev < 0.7 and ph.x >= 0.7:
			_hit_t[i] = t
			if spray_on and fired < 2 and near[k].x < SPRAY_NEAR:
				_fire(r, waves.dir_of(kind, r.x, r.y), clampf((amp - 0.2) / 1.0, 0.05, 1.0), waves, t)
				fired += 1
		_a[k] = Vector4(r.x, r.y, r.z, st)
		_t[k] = _hit_t.get(i, -1000.0)
		var ext := r.z + 30.0
		bmin = Vector2(minf(bmin.x, r.x - ext), minf(bmin.y, r.y - ext))
		bmax = Vector2(maxf(bmax.x, r.x + ext), maxf(bmax.y, r.y + ext))
	var mat: ShaderMaterial = main.ocean.mat
	mat.set_shader_parameter("rk_a", _a)
	mat.set_shader_parameter("rk_t", _t)
	if n > 0:
		var c := (bmin + bmax) * 0.5
		mat.set_shader_parameter("rk_box", Vector4(c.x, c.y, (bmax - bmin).length() * 0.5, float(n)))
	else:
		mat.set_shader_parameter("rk_box", Vector4(0, 0, 0, 0))

## Panache sur la face du rocher qui reçoit la vague : la vague s'écrase, l'eau monte le long de
## la paroi en colonne (jusqu'à 6-9 m pour une grosse vague), s'ouvre en éventail au sommet et
## retombe derrière le rocher dans le sens de la vague ; une couronne part au pied, des gouttes
## nettes partout, et une brume qui reste quelques secondes et dérive sous le vent.
func _fire(r: Vector4, dir: Vector2, force: float, waves, t: float) -> void:
	var grp: Array = _pool[_pi]
	_pi = (_pi + 1) % POOL
	var d := dir.normalized() if dir.length() > 0.01 else Vector2(0, 1)
	var face := Vector2(r.x, r.y) - d * r.z * 0.9
	var y: float = waves.sample(face.x, face.y, t).x + 0.15
	var fwd := Vector3(d.x, 0.0, d.y)
	var b := Basis.looking_at(fwd, Vector3.UP)
	var top := clampf(r.w, 0.5, 6.0)
	# vitesse verticale : hauteur du panache ~ v²/2g ; 2 m pour une petite vague, 8 m et plus
	# pour une grosse vague sur un gros rocher
	# 17 déc. (remi : de grosses gerbes pour de petites vagues) : la hauteur suit la vague locale,
	# ~0,6 m pour amp 0,3 jusqu'à 7 m et plus pour une grosse vague
	var vup := 2.6 + 9.5 * force + top * 0.15 * force
	var wide := r.z * 0.9 + 0.4
	for j in grp.size():
		var e: GPUParticles3D = grp[j]
		var pm := e.process_material as ParticleProcessMaterial
		e.global_transform = Transform3D(b, Vector3(face.x, y, face.y))
		# box en repère local : x le long de la face, z dans le sens de la vague (-z = avant)
		match j:
			0: # colonne
				pm.emission_box_extents = Vector3(wide * 0.6, 0.3, 0.35)
				pm.direction = Vector3(0, 1.0, -0.22)
				pm.spread = 14.0
				pm.initial_velocity_min = vup * 0.7
				pm.initial_velocity_max = vup * 1.15
				pm.linear_accel_min = -1.0
				pm.linear_accel_max = 0.0
			1: # couronne au pied
				pm.emission_box_extents = Vector3(wide, 0.25, 0.5)
				pm.direction = Vector3(0, 0.75, -0.5)
				pm.spread = 50.0
				pm.initial_velocity_min = 0.8 + 3.2 * force
				pm.initial_velocity_max = 1.6 + 7.0 * force
			2: # gouttes
				pm.emission_box_extents = Vector3(wide * 0.7, 0.4, 0.4)
				pm.direction = Vector3(0, 1.0, -0.3)
				pm.spread = 28.0
				pm.initial_velocity_min = vup * 0.6
				pm.initial_velocity_max = vup * 1.3
			_: # brume
				pm.emission_box_extents = Vector3(wide * 0.8, 0.6 + top * 0.3, 0.6)
				pm.direction = Vector3(0, 1.0, -0.5)
				pm.spread = 45.0
				pm.initial_velocity_min = 0.5 + 2.2 * force
				pm.initial_velocity_max = 1.0 + 4.5 * force + top * 0.3 * force
		e.amount_ratio = clampf(0.08 + 0.92 * force, 0.0, 1.0)
		e.restart()
		e.emitting = true
