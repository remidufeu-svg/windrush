class_name BreakerSpray
extends Node3D
## Gerbes des déferlantes : partout où une vague casse près du joueur (tombant des récifs,
## lèvre de la houle géante en mode Nazaré, rouleaux du bord), une gerbe d'eau et un nuage
## d'embruns giclent dans le sens de la vague. Réserve d'émetteurs réutilisés à tour de rôle.

const POOL := 24
var main: Node
var _drops: Array = []
var _mist: Array = []
var _i := 0
var _tick := 0.0
var _rng := RandomNumberGenerator.new()

func setup(p_main: Node) -> void:
	main = p_main
	top_level = true
	_rng.randomize()
	for i in POOL:
		var root := Node3D.new()
		add_child(root)
		_drops.append(_make(root, false))
		_mist.append(_make(root, true))

func _soft_tex(hard: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(hard, Color(1, 1, 1, 0.8))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t

func _make(parent: Node3D, mist: bool) -> GPUParticles3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_tex(0.05 if mist else 0.4)
	m.vertex_color_use_as_albedo = true
	if mist:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.88, 0.91, 0.93, 0.3)
	else:
		m.albedo_color = Color(0.93, 0.96, 0.98, 0.85)
		m.roughness = 0.3
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 4.0) if mist else Vector2(0.32, 0.32)
	q.material = m
	var p := GPUParticles3D.new()
	p.amount = 70 if mist else 240
	p.lifetime = 2.6 if mist else 1.5
	p.one_shot = true
	p.explosiveness = 0.55 if mist else 0.75
	p.randomness = 0.4
	p.emitting = false
	p.local_coords = false
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 60, 120))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1.0, 0.7)
	pm.spread = 40.0 if mist else 28.0
	pm.initial_velocity_min = 1.0 if mist else 3.0
	pm.initial_velocity_max = 3.5 if mist else 9.0
	pm.gravity = Vector3(0, -0.6, 0) if mist else Vector3(0, -9.8, 0)
	pm.damping_min = 0.6 if mist else 0.3
	pm.damping_max = 1.4 if mist else 1.0
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var c := Curve.new()
	if mist:
		c.add_point(Vector2(0.0, 0.4))
		c.add_point(Vector2(0.4, 1.0))
		c.add_point(Vector2(1.0, 1.4))
	else:
		c.add_point(Vector2(0.0, 1.0))
		c.add_point(Vector2(0.7, 0.8))
		c.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = c
	pm.scale_curve = ct
	var ar := Gradient.new()
	ar.set_color(0, Color(1, 1, 1, 1))
	ar.set_color(1, Color(1, 1, 1, 0))
	var at := GradientTexture1D.new()
	at.gradient = ar
	pm.color_ramp = at
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.0, 0.2, 0.6)
	p.process_material = pm
	parent.add_child(p)
	return p

func _process(delta: float) -> void:
	if main == null or not visible:
		return
	var waves = main.get("waves")
	if waves == null:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.05
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c3 := cam.global_position
	var t: float = main.time_s
	var fired := 0
	# récifs : le tombant de chaque récif proche
	for rf: Vector4 in Terrain.reefs():
		if Vector2(rf.x - c3.x, rf.y - c3.z).length() > 520.0:
			continue
		for k in 3:
			var ang := _rng.randf() * TAU
			var rr := rf.z * _rng.randf_range(0.85, 1.45)
			var x := rf.x + cos(ang) * rr
			var z := rf.y + sin(ang) * rr
			var ph: Vector4 = waves.phase_of(0, x, z, t)
			if ph.x > 0.55 and ph.y < -0.05:
				var f := clampf(waves.a_list[0].w / 0.45, 1.0, 2.2) if waves.giga <= 0.0 else 2.8
				_fire(Vector3(x, 0.0, z), waves.dir_of(0), f, waves, t)
				fired += 1
				break
		if fired >= 3:
			return
	# houle géante : la lèvre des vagues des séries
	if waves.giga > 0.0:
		for k in 16:
			var ang2 := _rng.randf() * TAU
			var rr2 := _rng.randf_range(25.0, 280.0)
			var x2 := c3.x + cos(ang2) * rr2
			var z2 := c3.z + sin(ang2) * rr2
			var ph2: Vector4 = waves.phase_of(0, x2, z2, t)
			if ph2.z > 3.5 and ph2.x > 0.75 and ph2.y < 0.05:
				_fire(Vector3(x2, 0.0, z2), waves.dir_of(0), clampf(ph2.z / 3.0, 2.0, 4.0), waves, t)
				fired += 1
				if fired >= 3:
					return
	# vagues de bord : gerbe là où la lèvre retombe (ligne de déferlement, pas dans les
	# rouleaux d'écume plus près du bord)
	for k in 6:
		var ang3 := _rng.randf() * TAU
		var rr3 := _rng.randf_range(15.0, 260.0)
		var x3 := c3.x + cos(ang3) * rr3
		var z3 := c3.z + sin(ang3) * rr3
		var d: float = waves.depth(x3, z3)
		if d < 0.6 or d > 9.0:
			continue
		var sr: float = waves.shore_break(x3, z3, t)
		if sr < 0.9 or sr > 2.0:
			continue
		var ph3: Vector4 = waves.phase_of(2, x3, z3, t)
		if ph3.z > 0.25 and ph3.x > 0.6 and ph3.y < 0.0:
			_fire(Vector3(x3, 0.0, z3), waves.dir_of(2, x3, z3), clampf(ph3.z * 1.5, 0.5, 1.5), waves, t)
			return

func _fire(p: Vector3, dir: Vector2, force: float, waves, t: float) -> void:
	var drops: GPUParticles3D = _drops[_i]
	var mist: GPUParticles3D = _mist[_i]
	_i = (_i + 1) % POOL
	var root := drops.get_parent() as Node3D
	p.y = waves.sample(p.x, p.z, t).x + 0.3
	root.global_position = p
	# local +z = sens de la vague, local x = le long de la crête
	root.rotation = Vector3(0.0, atan2(dir.x, dir.y), 0.0)
	var pd := drops.process_material as ParticleProcessMaterial
	pd.initial_velocity_min = 3.5 * force
	pd.initial_velocity_max = 9.0 * force
	pd.emission_box_extents = Vector3(3.0 + 3.0 * force, 0.2, 0.6 * force)
	drops.amount_ratio = clampf(0.35 + 0.25 * force, 0.35, 1.0)
	var pm := mist.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 0.8 * force
	pm.initial_velocity_max = 2.5 * force
	pm.emission_box_extents = Vector3(3.5 + 3.5 * force, 0.5, 1.0 * force)
	mist.amount_ratio = clampf(0.3 + 0.25 * force, 0.3, 1.0)
	drops.restart()
	mist.restart()
