class_name StormFx
extends Node3D
## Ce qui entoure les lames du mode STORM (1er janv. 2027, remi : « on doit vraiment ressentir la peur du mauvais
## temps, des vagues énormes ») : embruns arrachés aux crêtes et poussés par le vent, fracas des grosses lames
## proches, éclairs rares avec leur tonnerre en retard. Actif seulement quand waves.rage > 0.
## Tout est construit et montré une fois pendant le chargement (prepare / warm_up), comme les zodiacs.

const POOL := 14             # bouffées d'embruns réutilisées à tour de rôle
const PUFF := 36             # particules par bouffée
const GAP_FIRST := Vector2(6.0, 12.0)   # premier éclair (s)
const GAP := Vector2(11.0, 26.0)        # puis un toutes les 11 à 26 s
const FAR := Vector2(700.0, 2600.0)     # distance de la foudre (m) : retard et force du tonnerre
const SHOW_D := 1500.0       # distance du panneau de l'éclair
var main: Node
var _puffs: Array[GPUParticles3D] = []
var _next := 0
var _puff_cd := 0.0
var _boom_cd := 3.0
var _flash_mesh: MeshInstance3D
var _flash_mat: ShaderMaterial
var _flash_t := -1.0
var _flash_k := 1.0
var _next_flash := 8.0
var _thunder: Array = []     # [temps restant, distance]
var _amb := -1.0
var _rng := RandomNumberGenerator.new()

func setup(p_main: Node) -> void:
	main = p_main
	top_level = true
	_rng.randomize()
	var q := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/spindrift.gdshader")
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.035
	nt.noise = fn
	mat.set_shader_parameter("noise_tex", nt)
	q.material = mat
	for i in POOL:
		_puffs.append(_puff(q))
	_flash_mesh = MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(1500.0, 820.0)
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = load("res://shaders/lightning.gdshader")
	fq.material = _flash_mat
	_flash_mesh.mesh = fq
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mesh.visible = false
	add_child(_flash_mesh)

func _puff(mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = PUFF
	p.lifetime = 1.7
	p.one_shot = true
	p.explosiveness = 0.2
	p.emitting = false
	p.local_coords = false
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-50, -12, -50), Vector3(100, 40, 100))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(13.0, 0.3, 1.0)
	pm.direction = Vector3(0.0, 0.16, 1.0)
	pm.spread = 9.0
	pm.gravity = Vector3(0.0, -2.6, 0.0)
	pm.damping_min = 1.0
	pm.damping_max = 4.0
	pm.particle_flag_align_y = true
	pm.scale_min = 1.3
	pm.scale_max = 3.4
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.3))
	c.add_point(Vector2(0.5, 0.9))
	c.add_point(Vector2(1.0, 1.0))
	var ct := CurveTexture.new()
	ct.curve = c
	pm.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.1, Color(1, 1, 1, 1.0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	add_child(p)
	return p

## Pendant le chargement : tout s'affiche une fois devant la caméra, pour que les shaders soient prêts.
func warm_up(cam: Transform3D, on: bool) -> void:
	_flash_mesh.visible = on
	_flash_mat.set_shader_parameter("flash", 0.02)
	_flash_mat.set_shader_parameter("bolt", 1.0)
	if on:
		_flash_mesh.global_transform = cam.translated_local(Vector3(0, 0, -900.0))
		var p := _puffs[0]
		p.global_position = cam * Vector3(0, 0, -25.0)
		p.restart()

func active() -> bool:
	return main.waves != null and main.waves.rage > 0.0 and not (str(main.get("mode")) in ["menu", "setup"])

func tick(dt: float, cam: Camera3D) -> void:
	if cam == null or dt <= 0.0:
		return
	if not active() or Settings.get_q("weather_fx") == false:
		if _amb >= 0.0:
			_light(0.0)
			_amb = -1.0
			_flash_mesh.visible = false
			_flash_t = -1.0
			_thunder.clear()
			_next_flash = _rng.randf_range(GAP_FIRST.x, GAP_FIRST.y)
		return
	_amb = maxf(_amb, 0.0)
	_spindrift(dt, cam)
	_lightning(dt, cam)

func _spindrift(dt: float, cam: Camera3D) -> void:
	_puff_cd -= dt
	_boom_cd -= dt
	if _puff_cd > 0.0:
		return
	_puff_cd = 0.04
	var w: WaveField = main.waves
	var cp := cam.global_position
	var f := -cam.global_transform.basis.z
	var ang := atan2(f.x, f.z) + _rng.randfn(0.0, 0.55)
	var r := 20.0 + 190.0 * pow(_rng.randf(), 1.4)
	var x := cp.x + sin(ang) * r
	var z := cp.z + cos(ang) * r
	var t: float = main.time_s
	# de ce point, on glisse jusqu'au sommet de la lame la plus proche
	var a: Vector4 = w.a_list[0]
	var ph: Vector4 = w.phase_of(0, x, z, t)
	var d := (PI * 0.5 - atan2(ph.x, ph.y)) * a.z / TAU
	x += a.x * d
	z += a.y * d
	ph = w.phase_of(0, x, z, t)
	if ph.z < 4.0 or ph.x < 0.9:
		return
	var top := Vector3(x, w.sample(x, z, t).x, z)
	var dist := top.distance_to(cp)
	if top.y < 3.0 or dist < 14.0:
		return
	var wd := Settings.wind_to_dir()
	var v := clampf(Settings.wind_ms() * 0.8, 9.0, 20.0)
	var p := _puffs[_next]
	_next = (_next + 1) % POOL
	p.global_position = top + Vector3(0.0, 0.25, 0.0)
	p.rotation = Vector3(0.0, atan2(wd.x, wd.y), 0.0)
	var pm := p.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = v * 0.7
	pm.initial_velocity_max = v * 1.25
	p.amount_ratio = clampf(0.4 + (ph.z - 4.0) * 0.25, 0.4, 1.0)
	p.restart()
	_puff_cd = p.lifetime / float(POOL) * 1.15
	# la grosse lame qui s'écroule près de la planche s'entend
	if _boom_cd <= 0.0 and dist < 75.0 and ph.z > 5.0 and main.get("sfx") != null:
		_boom_cd = _rng.randf_range(3.0, 6.5)
		main.sfx.play_at("wave_break", top, 1.0 + 3.0 * clampf((ph.z - 5.0) * 0.6, 0.0, 1.0))

func _lightning(dt: float, cam: Camera3D) -> void:
	_next_flash -= dt
	if _next_flash <= 0.0:
		_next_flash = _rng.randf_range(GAP.x, GAP.y)
		strike(cam, _rng.randf_range(FAR.x, FAR.y), _rng.randf() < 0.5)
	if _flash_t >= 0.0:
		_flash_t += dt
		var k := flash_curve(_flash_t) * _flash_k
		_flash_mat.set_shader_parameter("flash", k)
		_light(k)
		if _flash_t > 0.9:
			_flash_t = -1.0
			_flash_mesh.visible = false
			_light(0.0)
	for i in range(_thunder.size() - 1, -1, -1):
		_thunder[i][0] -= dt
		if _thunder[i][0] <= 0.0:
			var far := clampf((float(_thunder[i][1]) - FAR.x) / (FAR.y - FAR.x), 0.0, 1.0)
			_thunder.remove_at(i)
			if main.get("sfx") != null:
				main.sfx.play("thunder", lerpf(0.0, -9.0, far))

## Lueur : montée en 40 ms, une seule reprise plus faible, puis extinction lente. Jamais plus de deux éclats, pour
## ne pas clignoter.
static func flash_curve(t: float) -> float:
	var a := smoothstep(0.0, 0.04, t) * exp(-maxf(t - 0.04, 0.0) * 9.0)
	var b := 0.55 * smoothstep(0.24, 0.29, t) * exp(-maxf(t - 0.29, 0.0) * 6.0)
	return maxf(a, b) * (1.0 - smoothstep(0.7, 0.9, t))

## Foudre à dist mètres, dans le champ de la caméra ou juste à côté.
func strike(cam: Camera3D, dist: float, bolt: bool) -> void:
	var f := -cam.global_transform.basis.z
	var ang := atan2(f.x, f.z) + _rng.randf_range(-0.7, 0.7)
	var cp := cam.global_position
	_flash_mesh.global_position = Vector3(cp.x + sin(ang) * SHOW_D, 340.0, cp.z + cos(ang) * SHOW_D)
	_flash_mesh.rotation = Vector3(0.0, ang + PI, 0.0)
	_flash_mesh.visible = true
	_flash_mat.set_shader_parameter("seed", _rng.randf())
	_flash_mat.set_shader_parameter("bolt", 1.0 if bolt else 0.0)
	_flash_t = 0.0
	_flash_k = lerpf(1.0, 0.55, clampf((dist - FAR.x) / (FAR.y - FAR.x), 0.0, 1.0))
	_thunder.append([dist / 340.0, dist])

func _light(k: float) -> void:
	if main.get("sky") != null and main.sky.env != null:
		main.sky.env.background_energy_multiplier = 1.0 + 0.35 * k
