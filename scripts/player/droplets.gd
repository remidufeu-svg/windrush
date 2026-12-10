class_name Droplets
extends Node3D
## Éclaboussures liquides : gouttes rondes de tailles variées et filaments étirés qui se
## brisent, transparents et réfractifs (shaders/droplet.gdshader). Un jet continu au rail
## sous le vent (piloté par la planche) et des gerbes ponctuelles (réceptions, chutes, chocs).

var rail_drops: GPUParticles3D
var rail_streaks: GPUParticles3D
var _bursts: Array[GPUParticles3D] = []
var _burst_i := 0

static var _mat_drop: ShaderMaterial
static var _mat_streak: ShaderMaterial

static func _mat(streak: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/droplet.gdshader")
	m.set_shader_parameter("streak", 1.0 if streak else 0.0)
	m.render_priority = 2
	return m

func _quad(streak: bool) -> QuadMesh:
	if _mat_drop == null:
		_mat_drop = _mat(false)
		_mat_streak = _mat(true)
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 1.0) if streak else Vector2(1.0, 1.0)
	q.material = _mat_streak if streak else _mat_drop
	return q

func _scale_curve(pts: Array) -> CurveTexture:
	var c := Curve.new()
	for p in pts:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t

func _alpha_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.08, Color(1, 1, 1, 1.0))
	g.add_point(0.7, Color(1, 1, 1, 0.85))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

func _make(streak: bool, amount: int, life: float, one_shot: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 0.92 if one_shot else 0.0
	p.randomness = 0.6
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_pass_1 = _quad(streak)
	p.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 10, 16))
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.3
	pm.damping_max = 1.2
	pm.color_ramp = _alpha_ramp()
	if streak:
		# filaments : alignés sur la vitesse, ils raccourcissent en se brisant en gouttes
		pm.particle_flag_align_y = true
		pm.scale_min = 0.05
		pm.scale_max = 0.18
		pm.scale_curve = _scale_curve([Vector2(0, 0.6), Vector2(0.25, 1.0), Vector2(1, 0.15)])
	else:
		pm.scale_min = 0.008
		pm.scale_max = 0.048
		pm.scale_curve = _scale_curve([Vector2(0, 0.7), Vector2(0.2, 1.0), Vector2(1, 0.5)])
	p.process_material = pm
	return p

func _ready() -> void:
	rail_drops = _make(false, 160, 0.85, false)
	rail_streaks = _make(true, 28, 0.45, false)
	for e in [rail_drops, rail_streaks]:
		var pm := e.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.05, 0.02, 0.35)
		pm.spread = 24.0
		pm.initial_velocity_min = 2.5
		pm.initial_velocity_max = 6.5
		e.emitting = false
		add_child(e)
	for i in 3:
		var b := _make(i % 3 != 2, 45 if i % 3 != 2 else 130, 1.1, true)
		b.top_level = true
		b.emitting = false
		add_child(b)
		_bursts.append(b)
	# un 4e émetteur de gouttes pour doubler les gerbes fortes
	var b2 := _make(false, 120, 1.2, true)
	b2.top_level = true
	add_child(b2)
	_bursts.append(b2)

## Jet du rail : position/direction en local planche, intensité 0..1.
func set_rail(on: bool, local_pos: Vector3, dir: Vector3, amount: float, vmax: float) -> void:
	for e in [rail_drops, rail_streaks]:
		e.emitting = on
		e.position = local_pos
		e.amount_ratio = clampf(amount, 0.02, 1.0)
		var pm := e.process_material as ParticleProcessMaterial
		pm.direction = dir
		pm.initial_velocity_max = vmax
		pm.initial_velocity_min = vmax * 0.4

## Gerbe ponctuelle : un filament + des gouttes, plus haute et plus large avec la force.
func burst(p: Vector3, force: float, up_dir := Vector3.UP) -> void:
	force = clampf(force, 0.1, 1.0)
	var pair := [_bursts[(_burst_i * 2) % 4], _bursts[(_burst_i * 2 + 1) % 4]]
	_burst_i += 1
	for e: GPUParticles3D in pair:
		var pm := e.process_material as ParticleProcessMaterial
		pm.direction = up_dir
		pm.spread = 38.0
		pm.initial_velocity_min = 1.5 + 2.0 * force
		pm.initial_velocity_max = 3.5 + 6.5 * force
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = 0.3 + 0.6 * force
		pm.emission_ring_inner_radius = 0.1
		pm.emission_ring_height = 0.05
		e.amount_ratio = clampf(0.35 + 0.65 * force, 0.0, 1.0)
		e.global_position = p
		e.restart()
		e.emitting = true
