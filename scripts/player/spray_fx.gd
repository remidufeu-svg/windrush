extends Node3D
## Embruns en nappes (13 déc., refonte réalisme 16 déc.) : remplace les points flous de la gerbe
## de rail et de poupe. Peu de grandes particules (shaders/spray_sheet.gdshader) : chaque nappe
## d'eau part du rail, s'étire dans le sens de sa vitesse puis se déchire en filets et en gouttes
## nettes ; des gouttes isolées (petits quads) volent avec chaque gerbe et scintillent au soleil.
##   - deux rails (gauche et droite), plus forts sous le vent, par bouffées sur le clapot ;
##   - gerbe de poupe au planing ;
##   - brume très légère derrière la planche (visible de loin seulement) ;
##   - en l'air : l'eau ruisselle de la carène et suit la planche, puis s'éteint ;
##   - gerbes ponctuelles (réception, chute) : couronne le long de la planche + gouttes + brume.
## Enfant de la coque : positions et directions en repère planche (+z vers l'arrière).

const NOISE_PATH := "res://assets/fx/spray_noise.png"
const SHADER_PATH := "res://shaders/spray_sheet.gdshader"
const RAIL_X := 0.33
const RAIL_Z := 0.42       # milieu de la zone mouillée au planing (moitié arrière)
const RAIL_LEN := 0.38     # demi-longueur de la zone d'émission le long du rail
const K_SHEET := 0
const K_MIST := 1
const K_DROP := 2

static var _mat_sheet: ShaderMaterial
static var _mat_mist: ShaderMaterial
static var _mat_drop: ShaderMaterial

var rails: Array[GPUParticles3D] = []    # [bâbord (-x), tribord (+x)]
var rail_drops: Array[GPUParticles3D] = []
var tail: GPUParticles3D
var tail_drops: GPUParticles3D
var mist: GPUParticles3D
var _bursts: Array = []                  # [[nappes, brume, gouttes], ...]
var _bi := 0
var _air_t := 99.0                        # temps depuis le décollage (ruissellement)

static var _env_t := 0.0

## Couleurs de la mer -> embruns (appelé par le joueur ; matériaux partagés avec les IA).
## Eau fine = diffusion de la mer (sss_col, inscatter), écume = foam_col. En tempête l'écume reste
## claire (une gerbe est toujours plus claire que la mer) : seul le ciel est plus sombre (sky_k).
static func sync_env(ocean_node: Object, dt: float) -> void:
	_env_t -= dt
	if _env_t > 0.0 or _mat_sheet == null or ocean_node == null:
		return
	_env_t = 0.5
	var om := ocean_node.get("mat") as ShaderMaterial
	if om == null:
		return
	var sss = om.get_shader_parameter("sss_col")
	var ins = om.get_shader_parameter("inscatter")
	var fc = om.get_shader_parameter("foam_col")
	var st = om.get_shader_parameter("storm")
	var c_sss: Color = sss if sss is Color else Color(0.08, 0.3, 0.26)
	var c_ins: Color = ins if ins is Color else Color(0.03, 0.2, 0.27)
	var c_foam: Color = fc if fc is Color else Color(0.86, 0.89, 0.88)
	var storm: float = clampf(float(st) if st != null else 0.0, 0.0, 1.0)
	var body := Color(c_sss.r * 1.5 + c_ins.r * 0.9 + 0.05, c_sss.g * 1.5 + c_ins.g * 0.9 + 0.05,
			c_sss.b * 1.5 + c_ins.b * 0.9 + 0.05)
	# eau claire du cœur de la lame : couleur de la mer éclaircie (on voit à travers)
	var lum := body.r * 0.3 + body.g * 0.55 + body.b * 0.15
	body = Color(lum, lum, lum).lerp(body, 0.55).lerp(Color(0.62, 0.68, 0.7), 0.4)
	body = body.lerp(Color(0.5, 0.54, 0.56), storm * 0.5)
	var foam := Color(maxf(c_foam.r, 0.86), maxf(c_foam.g, 0.88), maxf(c_foam.b, 0.89))
	foam = foam.lerp(Color(0.78, 0.8, 0.82), storm * 0.4)
	for m in [_mat_sheet, _mat_mist, _mat_drop]:
		if m == null:
			continue
		m.set_shader_parameter("body_col", body)
		m.set_shader_parameter("foam_c", foam)
		m.set_shader_parameter("sky_k", 1.0 - 0.45 * storm)

## Matériau partagé (aussi utilisé par rock_surf.gd) : is_mist = brume, sinon nappe.
static func _material(is_mist: bool) -> ShaderMaterial:
	return _material_kind(K_MIST if is_mist else K_SHEET)

static func _material_kind(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_PATH)
	m.set_shader_parameter("noise_tex", load(NOISE_PATH))
	m.set_shader_parameter("mist", float(kind))
	m.set_shader_parameter("stretch", 1.0 if kind == K_MIST else (1.6 if kind == K_DROP else 1.5))
	# avant la voile (priorité 0) et après la mer (-100) : la voile transparente recouvre les
	# embruns qui sont derrière elle au lieu qu'ils passent par-dessus
	m.render_priority = -1
	return m

static func _ensure_materials() -> void:
	if _mat_sheet == null:
		_mat_sheet = _material_kind(K_SHEET)
	if _mat_mist == null:
		_mat_mist = _material_kind(K_MIST)
	if _mat_drop == null:
		_mat_drop = _material_kind(K_DROP)

static func _curve_tex(pts: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 3.0
	for p in pts:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t

static func _ramp(peak: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.06, Color(1, 1, 1, peak))
	g.add_point(0.6, Color(1, 1, 1, peak * 0.85))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

func _make(amount: int, life: float, kind: int, size: float, one_shot := false) -> GPUParticles3D:
	_ensure_materials()
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 0.85 if one_shot else 0.0
	p.randomness = 0.5
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 12, 24))
	p.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _mat_mist if kind == K_MIST else (_mat_drop if kind == K_DROP else _mat_sheet)
	p.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.particle_flag_align_y = kind != K_MIST
	pm.angle_min = 0.0
	pm.angle_max = 360.0     # sert de graine (INSTANCE_CUSTOM.x) : chaque nappe a sa déchirure
	match kind:
		K_MIST:
			pm.gravity = Vector3(0, -1.2, 0)
			pm.damping_min = 2.5
			pm.damping_max = 4.0
			pm.scale_min = 0.4
			pm.scale_max = 1.1
			pm.scale_curve = _curve_tex([Vector2(0, 0.5), Vector2(1, 1.8)])
			pm.color_ramp = _ramp(0.5)
		K_DROP:
			# gouttes libres : balistiques, peu freinées, elles rétrécissent en s'éloignant
			pm.gravity = Vector3(0, -9.8, 0)
			pm.damping_min = 0.3
			pm.damping_max = 0.9
			pm.scale_min = 0.45
			pm.scale_max = 1.0
			pm.scale_curve = _curve_tex([Vector2(0, 0.9), Vector2(0.3, 1.0), Vector2(1, 0.6)])
			pm.color_ramp = _ramp(1.0)
		_:
			pm.gravity = Vector3(0, -9.8, 0)
			pm.damping_min = 0.6
			pm.damping_max = 1.6
			pm.scale_min = 0.35
			pm.scale_max = 1.1
			# la lame s'ouvre en montant puis s'étale en gouttes
			pm.scale_curve = _curve_tex([Vector2(0, 0.45), Vector2(0.25, 1.0), Vector2(1, 1.3)])
			pm.color_ramp = _ramp(0.92)
	p.process_material = pm
	return p

func setup(player: bool) -> void:
	var n_rail := 36 if player else 14
	# 19 déc. (remi : éclats gris à l'écran) : moitié moins de gouttes libres, plus petites, vie plus courte
	var n_rdrop := 34 if player else 12
	for s in [-1.0, 1.0]:
		var r := _make(n_rail, 0.5, K_SHEET, 0.34)
		var pm := r.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.02, 0.02, RAIL_LEN)
		pm.spread = 22.0
		r.position = Vector3(s * RAIL_X, 0.04, RAIL_Z)
		add_child(r)
		rails.append(r)
		# gouttes libres du même rail : plus rapides, plus dispersées, elles retombent en pluie
		var d := _make(int(n_rdrop * 1.8), 0.42, K_DROP, 0.05)
		var dm := d.process_material as ParticleProcessMaterial
		dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		dm.emission_box_extents = Vector3(0.03, 0.03, RAIL_LEN)
		dm.spread = 34.0
		d.position = Vector3(s * RAIL_X, 0.06, RAIL_Z)
		add_child(d)
		rail_drops.append(d)
	tail = _make(16 if player else 8, 0.6, K_SHEET, 0.32)
	var tpm := tail.process_material as ParticleProcessMaterial
	tpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	tpm.emission_box_extents = Vector3(0.14, 0.02, 0.05)
	tpm.spread = 14.0
	tpm.gravity = Vector3(0, -7.5, 0)
	tail.position = Vector3(0, 0.03, Gear.TAIL_Z + 0.08)
	add_child(tail)
	tail_drops = _make(28 if player else 8, 0.45, K_DROP, 0.038)
	var tdm := tail_drops.process_material as ParticleProcessMaterial
	tdm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	tdm.emission_box_extents = Vector3(0.16, 0.03, 0.06)
	tdm.spread = 26.0
	tail_drops.position = Vector3(0, 0.05, Gear.TAIL_Z + 0.1)
	add_child(tail_drops)
	mist = _make(10 if player else 5, 1.2, K_MIST, 0.75)
	var mpm := mist.process_material as ParticleProcessMaterial
	mpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mpm.emission_box_extents = Vector3(0.3, 0.05, 0.3)
	mpm.direction = Vector3(0, 0.6, 1)
	mpm.spread = 35.0
	mpm.initial_velocity_min = 0.5
	mpm.initial_velocity_max = 1.8
	mist.position = Vector3(0, 0.1, Gear.TAIL_Z + 0.2)
	add_child(mist)
	for i in (2 if player else 1):
		var b := _make(44 if player else 20, 0.7, K_SHEET, 0.32, true)
		var bm := _make(10 if player else 5, 1.5, K_MIST, 1.0, true)
		var bd := _make(80 if player else 20, 0.6, K_DROP, 0.05, true)
		for e in [b, bm, bd]:
			e.top_level = true
			var epm := e.process_material as ParticleProcessMaterial
			epm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			epm.direction = Vector3.UP
			add_child(e)
		_bursts.append([b, bm, bd])

## Une image : on_water = planche posée, air = en vol.
## lee = côté sous le vent en x (+1 tribord, -1 bâbord) ; puff 0..1 bouffées du clapot.
func tick(dt: float, on: bool, air: bool, speed: float, planing: float, lee: float,
		puff: float, chatter: float, boost: float, lod: int) -> void:
	if air:
		_air_t += dt
	else:
		_air_t = 0.0 if on else 99.0
	var spd := clampf((speed - 2.5) / 9.0, 0.0, 1.0)
	var rail_on := on and not air and speed > 2.5 and lod <= 1
	for i in 2:
		var r := rails[i]
		var d := rail_drops[i]
		var s := -1.0 if i == 0 else 1.0
		var pm := r.process_material as ParticleProcessMaterial
		var dm := d.process_material as ParticleProcessMaterial
		var is_lee := s * lee > 0.0
		if rail_on:
			# sous le vent : grosse lame ; au vent : plus fine mais bien là (planche gîtée)
			var k := (1.0 if is_lee else 0.4) * spd * clampf(0.45 + 0.75 * puff, 0.3, 1.0)
			k = maxf(k, boost * (1.0 if is_lee else 0.4))
			r.emitting = k > 0.03
			r.amount_ratio = clampf(k, 0.05, 1.0)
			# lame basse et plate : elle part sur le côté et vers l'arrière, peu vers le haut
			pm.direction = Vector3(s * 1.0, 0.45 + 0.2 * planing, 0.7)
			var vmax := 1.4 + 2.4 * spd * (1.0 if is_lee else 0.7) + 1.4 * chatter + 1.6 * boost
			pm.initial_velocity_max = vmax
			pm.initial_velocity_min = vmax * 0.45
			pm.inherit_velocity_ratio = 0.15
			pm.gravity = Vector3(0, -9.8, 0)
			r.position = Vector3(s * RAIL_X, 0.04, RAIL_Z)
			# gouttes : plus vite, plus haut, plus dispersées, surtout au planing et sur les chocs
			var kd := k * (0.5 + 0.5 * planing) * (0.6 + 0.4 * puff)
			d.emitting = kd > 0.04 and lod == 0
			d.amount_ratio = clampf(kd, 0.05, 1.0)
			dm.direction = Vector3(s * 1.0, 0.7 + 0.2 * planing, 0.5)
			dm.initial_velocity_max = vmax * 1.35
			dm.initial_velocity_min = vmax * 0.6
			dm.inherit_velocity_ratio = 0.25
			d.position = Vector3(s * RAIL_X, 0.06, RAIL_Z)
		elif air and _air_t < 0.9 and lod == 0:
			# en l'air : l'eau ruisselle de la carène et suit la planche, puis s'arrête
			var ka := (1.0 - _air_t / 0.9) * clampf(speed / 8.0, 0.3, 1.0)
			r.emitting = ka > 0.05
			r.amount_ratio = clampf(ka * 0.7, 0.05, 1.0)
			pm.direction = Vector3(s * 0.25, -0.6, 0.4)
			pm.initial_velocity_min = 0.2
			pm.initial_velocity_max = 1.2
			pm.inherit_velocity_ratio = 0.92
			r.position = Vector3(s * (RAIL_X - 0.04), -0.01, RAIL_Z + 0.2)
			d.emitting = ka > 0.1
			d.amount_ratio = clampf(ka * 0.5, 0.05, 1.0)
			dm.direction = Vector3(s * 0.3, -0.8, 0.3)
			dm.initial_velocity_min = 0.1
			dm.initial_velocity_max = 0.8
			dm.inherit_velocity_ratio = 0.9
			d.position = Vector3(s * (RAIL_X - 0.04), -0.01, RAIL_Z + 0.2)
		else:
			r.emitting = false
			d.emitting = false
	# gerbe de poupe : naît vers 12 nœuds, pleine vers 30
	var tk := smoothstep(6.0, 15.0, speed) * smoothstep(0.4, 0.9, planing)
	var t_on := on and not air and tk > 0.03 and lod == 0
	tail.emitting = t_on
	tail_drops.emitting = t_on
	if t_on:
		var ta := clampf(tk * clampf(0.55 + 0.6 * puff, 0.3, 1.0), 0.05, 1.0)
		tail.amount_ratio = ta
		tail_drops.amount_ratio = ta
		var tpm := tail.process_material as ParticleProcessMaterial
		tpm.initial_velocity_max = 1.5 + 3.0 * tk
		tpm.initial_velocity_min = 0.8 + 1.0 * tk
		tpm.direction = Vector3(-lee * 0.3, 0.7, 1.0)
		tpm.inherit_velocity_ratio = 0.1
		var tdm := tail_drops.process_material as ParticleProcessMaterial
		tdm.initial_velocity_max = 2.2 + 3.6 * tk
		tdm.initial_velocity_min = 1.0 + 1.4 * tk
		tdm.direction = Vector3(-lee * 0.3, 0.9, 0.9)
		tdm.inherit_velocity_ratio = 0.2
	# brume : ce qui se voit de loin (très faible de près)
	var m_on := on and not air and speed > 5.0 and lod <= 1
	mist.emitting = m_on
	if m_on:
		mist.amount_ratio = clampf(smoothstep(5.0, 14.0, speed) * (0.5 + 0.5 * puff) + boost * 0.5, 0.05, 1.0)
		mist.position = Vector3(lee * 0.25, 0.1, Gear.TAIL_Z - 0.1)

## Filet de gouttes sous une main qui traîne dans l'eau (geste des adversaires) : gouttes seules, serrées.
func trickle(p: Vector3, vel: Vector3) -> void:
	if _bursts.is_empty():
		return
	var grp: Array = _bursts[_bi % _bursts.size()]
	if grp.size() < 3:
		return
	_bi += 1
	var e: GPUParticles3D = grp[2]
	var pm := e.process_material as ParticleProcessMaterial
	e.global_transform = Transform3D(Basis.IDENTITY, p)
	pm.emission_box_extents = Vector3(0.04, 0.01, 0.04)
	pm.spread = 28.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.7
	pm.radial_velocity_min = 0.1
	pm.radial_velocity_max = 0.5
	pm.inherit_velocity_ratio = 0.0
	pm.direction = Vector3(0, 1, 0) + Vector3(vel.x, 0.0, vel.z) * 0.06
	e.amount_ratio = 0.4
	e.restart()

## Gerbe ponctuelle (réception, chute, choc) : couronne le long de la planche + gouttes + brume.
## basis = orientation de la planche (la gerbe suit sa longueur), force 0..1.
func burst(p: Vector3, force: float, b_basis := Basis.IDENTITY, vel := Vector3.ZERO) -> void:
	if _bursts.is_empty():
		return
	force = clampf(force, 0.1, 1.0)
	var grp: Array = _bursts[_bi % _bursts.size()]
	_bi += 1
	var bz := Vector3(b_basis.z.x, 0.0, b_basis.z.z)
	var flat := Basis.looking_at(bz.normalized() if bz.length() > 0.1 else Vector3.BACK, Vector3.UP)
	for j in grp.size():
		var e: GPUParticles3D = grp[j]
		var pm := e.process_material as ParticleProcessMaterial
		e.global_transform = Transform3D(flat, p)
		pm.emission_box_extents = Vector3(0.32 + 0.25 * force, 0.04, 0.7 + 0.4 * force)
		match j:
			1:   # brume
				pm.spread = 70.0
				pm.initial_velocity_min = 0.6 + 0.6 * force
				pm.initial_velocity_max = 1.2 + 1.8 * force
			2:   # gouttes : plus haut et plus loin que la couronne, retombent en pluie
				pm.spread = 40.0
				pm.initial_velocity_min = 1.6 + 1.6 * force
				pm.initial_velocity_max = 2.8 + 3.4 * force
				pm.radial_velocity_min = 1.0 + 1.0 * force
				pm.radial_velocity_max = 2.0 + 2.2 * force
				pm.inherit_velocity_ratio = 0.0
			_:   # couronne basse et large (~2 m de haut au plus fort), pas un geyser
				pm.spread = 30.0
				pm.initial_velocity_min = 1.0 + 1.0 * force
				pm.initial_velocity_max = 1.8 + 2.4 * force
				# la couronne s'ouvre vers l'extérieur de la planche
				pm.radial_velocity_min = 0.8 + 0.8 * force
				pm.radial_velocity_max = 1.4 + 1.6 * force
				pm.inherit_velocity_ratio = 0.0
		pm.direction = Vector3(0, 1, 0) + Vector3(vel.x, 0.0, vel.z) * 0.04
		e.amount_ratio = clampf(0.35 + 0.65 * force, 0.0, 1.0)
		e.restart()
		e.emitting = true
