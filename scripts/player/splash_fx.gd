class_name SplashFx
extends Node3D
## Gerbe de chute : trois couches qui se complètent.
## 1) gouttelettes fines (2 à 5 cm), nettes, qui brillent et retombent vite ;
## 2) embrun : quelques voiles très transparents qui gonflent et se dissipent ;
## 3) cercle d'écume posé sur l'eau qui s'élargit et s'efface.
## `burst(pos, force)` : force 0..1 (petite chute → catapulte à pleine vitesse).

var drops: GPUParticles3D
var mist: GPUParticles3D
var ring: MeshInstance3D
var ring_mat: ShaderMaterial
var _ring_t := 10.0
var _ring_force := 1.0

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float t = 0.0;
uniform float force = 1.0;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Nappe d'écume déchirée : deux bruits (gros lambeaux + filaments) qui s'étirent avec le temps.
	float n1 = texture(noise_tex, UV * 1.3 + vec2(t * 0.02, 0.0)).r;
	float n2 = texture(noise_tex, UV * 4.1 - vec2(0.0, t * 0.03)).r;
	float radius = 0.35 + 0.55 * (1.0 - exp(-t * 1.8));
	float disk = smoothstep(radius, radius * 0.55, r + (n1 - 0.5) * 0.35);
	float lace = smoothstep(0.48, 0.62, n1 * 0.6 + n2 * 0.55);
	float edge = smoothstep(0.12, 0.0, abs(r - radius * 0.9 + (n2 - 0.5) * 0.2)) * smoothstep(0.45, 0.6, n2);
	float fresh = exp(-t * 2.5);
	float a = (disk * mix(lace, 1.0, fresh * 0.5) * 0.45 + edge * 0.25) * exp(-t * 0.9) * force;
	ALBEDO = vec3(0.82, 0.86, 0.86);
	ALPHA = clamp(a, 0.0, 0.5) * smoothstep(1.0, 0.8, r);
}"""

func _ready() -> void:
	top_level = true
	_build_drops()
	_build_mist()
	_build_ring()

func _soft_tex(hard: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(hard, Color(1, 1, 1, 0.85))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t

func _build_drops() -> void:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_tex(0.45)
	m.albedo_color = Color(0.92, 0.95, 0.97, 0.9)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.1
	m.metallic_specular = 0.9
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	q.material = m
	drops = GPUParticles3D.new()
	drops.amount = 360
	drops.lifetime = 1.1
	drops.one_shot = true
	drops.explosiveness = 0.85
	drops.emitting = false
	drops.local_coords = false
	drops.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 38.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.8
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(0.8, 0.8))
	c.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = c
	pm.scale_curve = ct
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = 0.5
	pm.emission_ring_inner_radius = 0.2
	pm.emission_ring_height = 0.1
	pm.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED
	drops.process_material = pm
	add_child(drops)

func _build_mist() -> void:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_tex(0.05)
	m.albedo_color = Color(0.85, 0.88, 0.9, 0.16)
	m.vertex_color_use_as_albedo = true
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.material = m
	mist = GPUParticles3D.new()
	mist.amount = 10
	mist.lifetime = 1.8
	mist.one_shot = true
	mist.explosiveness = 0.7
	mist.emitting = false
	mist.local_coords = false
	mist.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0, -0.6, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.7
	pm.scale_max = 1.5
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.4))
	c.add_point(Vector2(1.0, 1.6))
	var ct := CurveTexture.new()
	ct.curve = c
	pm.scale_curve = ct
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	mist.process_material = pm
	add_child(mist)

func _build_ring() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	ring = MeshInstance3D.new()
	ring.mesh = pm
	ring_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = RING_SHADER
	ring_mat.shader = sh
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 64
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.05
	fn.fractal_octaves = 4
	nt.noise = fn
	ring_mat.set_shader_parameter("noise_tex", nt)
	ring_mat.render_priority = 1
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	add_child(ring)

func burst(p: Vector3, force: float, water_y: float) -> void:
	force = clampf(force, 0.15, 1.0)
	global_position = Vector3(p.x, water_y + 0.05, p.z)
	var dpm := drops.process_material as ParticleProcessMaterial
	dpm.initial_velocity_max = lerpf(3.0, 7.5, force)
	drops.amount_ratio = lerpf(0.35, 1.0, force)
	drops.restart()
	mist.amount_ratio = lerpf(0.4, 1.0, force)
	mist.restart()
	_ring_t = 0.0
	_ring_force = force
	var s := lerpf(1.6, 3.6, force)
	ring.scale = Vector3(s, 1, s)
	ring.visible = true

func _process(dt: float) -> void:
	if not ring.visible:
		return
	_ring_t += dt
	ring_mat.set_shader_parameter("t", _ring_t)
	ring_mat.set_shader_parameter("force", _ring_force)
	if _ring_t > 3.0:
		ring.visible = false
