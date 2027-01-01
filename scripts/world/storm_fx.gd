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
const VEILS := 11            # nappes d'embruns au ras des crêtes
const CURTAINS := 4          # rideaux de pluie qui passent
const VEIL_R := 150.0        # rayon où ils vivent autour de la caméra (m)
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
var _veil: MultiMeshInstance3D   # air chargé : nappes puis rideaux
var _veil_mat: ShaderMaterial
var _veil_p: Array = []          # [x, z, tirage, opacité, âge, durée, eau à gauche, au milieu, à droite]
var _veil_i := 0
var _veil_j := 0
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
	# matière fine de l'embrun : filaments, bords déchiquetés. Le bruit de 128 px agrandi donnait un flou.
	var mt := NoiseTexture2D.new()
	mt.width = 512
	mt.height = 512
	mt.seamless = true
	mt.generate_mipmaps = true
	var mn := FastNoiseLite.new()
	mn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mn.frequency = 0.014
	mn.fractal_octaves = 6
	mn.fractal_gain = 0.55
	mt.noise = mn
	mat.set_shader_parameter("noise_tex", mt)
	q.material = mat
	for i in POOL:
		_puffs.append(_puff(q))
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = load("res://shaders/storm_veil.gdshader")
	_veil_mat.set_shader_parameter("noise_tex", nt)
	_veil_mat.set_shader_parameter("mist_tex", mt)
	var vq := QuadMesh.new()
	_veil_mat.render_priority = -2   # après la mer (-100), avant la voile et les gerbes du planchiste
	vq.material = _veil_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = vq
	mm.instance_count = VEILS + CURTAINS
	_veil = MultiMeshInstance3D.new()
	_veil.multimesh = mm
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil.custom_aabb = AABB(Vector3(-400, -60, -400), Vector3(800, 200, 800))
	_veil.visible = false
	add_child(_veil)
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
	_veil.visible = on
	if on:
		_veil.global_position = cam.origin
		for i in _veil.multimesh.instance_count:
			_veil.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(40, 20, 1)), -cam.basis.z * 40.0))
			_veil.multimesh.set_instance_custom_data(i, Color(0.3, 1.0 if i >= VEILS else 0.0, 0.3))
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
			_veil.visible = false
			_veil_p.clear()
			_flash_t = -1.0
			_thunder.clear()
			_next_flash = _rng.randf_range(GAP_FIRST.x, GAP_FIRST.y)
		return
	_amb = maxf(_amb, 0.0)
	_air(dt, cam)
	_spindrift(dt, cam)
	_lightning(dt, cam)

## Air chargé : nappes d'embruns et rideaux de pluie poussés par le vent. Chacun naît et meurt en fondu, devant la
## caméra de préférence ; il file à la vitesse du vent, donc il dépasse le planchiste.
func _air(dt: float, cam: Camera3D) -> void:
	var cp := cam.global_position
	var f := -cam.global_transform.basis.z
	var wd := Settings.wind_to_dir()
	var sp := Settings.wind_ms()
	var w: WaveField = main.waves
	var mm := _veil.multimesh
	_veil.visible = true
	_veil.global_position = Vector3(cp.x, 0.0, cp.z)
	_veil_mat.set_shader_parameter("time_s", float(main.time_s))
	if main.get("player") != null:
		_veil_mat.set_shader_parameter("rider", main.player.pos + Vector3(0.0, 2.0, 0.0))
	var first := _veil_p.is_empty()
	var la: Vector4 = w.a_list[0]
	var cel: float = w.b_list[0].w   # vitesse de la lame
	for i in mm.instance_count:
		if first:
			_veil_p.append([0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0])
		var e: Array = _veil_p[i]
		var rain_k := i >= VEILS
		var born := false
		e[4] += dt
		if e[4] >= e[5] or Vector2(e[0] - cp.x, e[1] - cp.z).length() > VEIL_R * 1.5:
			var ang := atan2(f.x, f.z) + _rng.randfn(0.0, 0.7)
			var r := _rng.randf_range(45.0, VEIL_R) if rain_k else _rng.randf_range(26.0, VEIL_R * 0.8)
			e[5] = _rng.randf_range(5.0, 9.0)
			e[4] = _rng.randf() * float(e[5]) if first else 0.0
			# le rideau vient du vent : il naît en amont de l'endroit où on veut le voir
			var up := sp * 2.0 if rain_k else 0.0
			e[0] = cp.x + sin(ang) * r - wd.x * up
			e[1] = cp.z + cos(ang) * r - wd.y * up
			e[2] = _rng.randf()
			e[3] = _rng.randf_range(0.3, 0.5) if rain_k else _rng.randf_range(0.5, 0.8)
			if not rain_k:
				# nappe d'embruns : accrochée à la crête la plus proche, qu'elle accompagne
				var ph: Vector4 = w.phase_of(0, e[0], e[1], main.time_s)
				var d := (PI * 0.5 - atan2(ph.x, ph.y)) * la.z / TAU
				e[0] += la.x * d
				e[1] += la.y * d
				if ph.z < 3.5:
					e[3] *= 0.4
			born = true
		if rain_k:
			e[0] += wd.x * sp * 0.75 * dt
			e[1] += wd.y * sp * 0.75 * dt
		else:
			e[0] += la.x * cel * dt
			e[1] += la.y * cel * dt
		# hauteur de l'eau dessous : un seul point relu par image, c'est un calcul cher
		if born or i == _veil_i:
			var side := Vector2(cp.z - e[1], e[0] - cp.x).normalized() * (47.0 if rain_k else 35.0)
			for j in ([0, 1, 2] if born else [_veil_j]):
				var q := Vector2(e[0], e[1]) + side * float(j - 1)
				var h := w.sample(q.x, q.y, main.time_s).x
				e[6 + j] = h if born else lerpf(e[6 + j], h, 0.7)
		var u: float = e[4] / maxf(e[5], 0.01)
		var op: float = e[3] * smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.65, 1.0, u))
		var sz := Vector2(95.0, 62.0) if rain_k else Vector2(70.0, 20.0)
		var y: float = 24.0 if rain_k else maxf(e[7], (e[6] + e[8]) * 0.5) + 6.5
		# 3e axe : sens du vent, lu par le shader pour coucher la pluie et faire filer les volutes
		var bs := Basis(Vector3(sz.x, 0, 0), Vector3(0, sz.y, 0), Vector3(wd.x, 0.0, wd.y))
		mm.set_instance_transform(i, Transform3D(bs, Vector3(e[0] - cp.x, y, e[1] - cp.z)))
		mm.set_instance_custom_data(i, Color(e[2], 1.0 if rain_k else 0.0, op))
		mm.set_instance_color(i, Color((e[6] - y + 30.0) / 60.0, (e[7] - y + 30.0) / 60.0, (e[8] - y + 30.0) / 60.0))
	_veil_i = (_veil_i + 1) % mm.instance_count
	if _veil_i == 0:
		_veil_j = (_veil_j + 1) % 3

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
