extends Node3D
## Banc des dauphins sans charger la carte : mer réelle (Ocean, WaveField), planchiste simulé.
##   godot --headless --fixed-fps 60 --path . res://tools/dolphin_test.tscn               -> distances mesurées
##   xvfb-run godot --fixed-fps 30 --path . --resolution 960x540 res://tools/dolphin_test.tscn -- shots=<dossier>
## Options : v=<vitesse du planchiste, m/s>, seed=<graine>, turn=1 (il serpente et jibe), secs=<durée>

class FakeMode:
	var active := false
	func is_active() -> bool:
		return active

class FakePlayer:
	var pos := Vector3.ZERO
	var vh := Vector3.ZERO
	var yaw := 0.0

class FakeHud:
	func notify(t: String, _k: String) -> void:
		print("MSG ", t)
	func add_fins_gain(_n: int) -> void:
		pass

class FakeMain extends Node3D:
	var mode := "free"
	var player := FakePlayer.new()
	var split := FakeMode.new()
	var tuto := FakeMode.new()
	var disc := FakeMode.new()
	var netgame = null
	var crowd = null
	var sfx = null
	var hud := FakeHud.new()
	var storm := false
	var paused := false
	var _dying := false
	var _respawn_t := -1.0
	var time_s := 100.0
	var terrain: Terrain
	var waves: WaveField
	var wind: Wind
	var ocean: Ocean
	var camera: Camera3D

const Dolphins := preload("res://scripts/world/dolphin_event.gd")
var m: FakeMain
var ev: Node3D
var _t := 0.0
var _v := 11.0
var _turn := false
var _secs := 28.0
var _shots := ""
var _view := "poursuite"
var _board: Node3D
var _dists: Array = []       # distance de chaque dauphin, chaque image, une fois arrivés
var _front := 0
var _jumps := 0
var _min_air := 1e9
var _air := {}
var _land_t := -1.0
var _land_p := Vector3.ZERO
var _shot_i := 0

func _ready() -> void:
	seed(1)
	var sd := 1
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		match kv[0]:
			"v": _v = float(kv[1])
			"seed": sd = int(kv[1])
			"turn": _turn = kv[1] == "1"
			"secs": _secs = float(kv[1])
			"shots": _shots = kv[1]
			"vue": _view = kv[1]
	m = FakeMain.new()
	add_child(m)
	m.terrain = Terrain.new()
	# fond plat à 30 m partout (image trop petite : Terrain.height_fast rend -30)
	m.terrain.depth_img = Image.create(2, 2, false, Image.FORMAT_RGBAF)
	m.terrain.depth_img.fill(Color(-30.0, -1000.0, 0.0, 1.5708))
	m.terrain.depth_tex = ImageTexture.create_from_image(m.terrain.depth_img)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.terrain = m.terrain
	m.waves.rebuild(Settings.wind_to_dir(), 7.0, 0.5)
	m.ocean = Ocean.new()
	m.add_child(m.ocean)
	m.ocean.setup(m.waves, m.terrain, m.wind)
	m.camera = Camera3D.new()
	m.camera.far = 3000.0
	m.add_child(m.camera)
	m.camera.current = true
	_scene()
	ev = Dolphins.new()
	m.add_child(ev)
	ev.setup(m)
	ev._rng.seed = sd
	ev.tick(0.0)
	ev.start(true)

func _scene() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	we.environment.sky = Sky.new()
	we.environment.sky.sky_material = ProceduralSkyMaterial.new()
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	m.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 40, 0)
	m.add_child(sun)
	# planche et voile en volumes simples : repères de taille
	_board = Node3D.new()
	m.add_child(_board)
	var hull := MeshInstance3D.new()
	hull.mesh = BoxMesh.new()
	hull.mesh.size = Vector3(0.6, 0.1, 2.4)
	_board.add_child(hull)
	var sail := MeshInstance3D.new()
	sail.mesh = PrismMesh.new()
	sail.mesh.size = Vector3(1.9, 4.3, 0.03)
	sail.mesh.left_to_right = 0.0
	sail.position = Vector3(0.35, 2.4, 0.4)
	sail.rotation_degrees = Vector3(0, -65, 0)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.95, 0.45, 0.1)
	sail.material_override = sm
	_board.add_child(sail)

func _process(dt: float) -> void:
	var pl := m.player
	if not ev.active:
		ev.tick(0.0)
		if _t > 1.0:
			_report()
		return
	_t += dt
	m.time_s += dt
	if _turn:
		pl.yaw += (sin(_t * 0.7) * 0.35 + (1.2 if fmod(_t, 12.0) > 10.0 else 0.0)) * dt
	pl.vh = Vector3(-sin(pl.yaw), 0, -cos(pl.yaw)) * _v
	pl.pos += pl.vh * dt
	pl.pos.y = m.waves.sample(pl.pos.x, pl.pos.z, m.time_s).x
	_board.position = pl.pos + Vector3(0, 0.08, 0)
	_board.rotation.y = pl.yaw
	m.ocean.mat.set_shader_parameter("board_fx", Vector4(pl.pos.x, pl.pos.z, -sin(pl.yaw), -cos(pl.yaw)))
	_place_cam()
	m.ocean.tick(m.camera.global_position, m.time_s, Vector3(0.4, 0.6, 0.5))
	ev.tick(dt)
	_measure()
	if _shots != "":
		_shoot()
	if _t > _secs:
		_report()

func _place_cam() -> void:
	var pl := m.player
	var f := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
	var r := Vector3(cos(pl.yaw), 0, -sin(pl.yaw))
	var c := m.camera
	match _view:
		"poursuite":
			c.fov = 62.0
			c.look_at_from_position(pl.pos - f * 6.5 + r * 0.8 + Vector3(0, 2.4, 0), pl.pos + f * 4.0 + Vector3(0, 1.0, 0))
		"rapprochee":
			c.fov = 66.0
			c.look_at_from_position(pl.pos - f * 3.6 + r * 0.9 + Vector3(0, 2.0, 0), pl.pos + f * 4.0 + Vector3(0, 1.0, 0))
		"pov":
			c.fov = 92.0
			c.look_at_from_position(pl.pos - r * 0.7 - f * 0.3 + Vector3(0, 1.75, 0), pl.pos - r * 0.7 + f * 8.0 + Vector3(0, 0.9, 0))
		"impact":     # caméra fixe sur la dernière réception
			var at := _land_p if _land_t >= 0.0 else pl.pos
			c.fov = 55.0
			c.look_at_from_position(at + r * 8.0 - f * 3.0 + Vector3(0, 2.6, 0), at + Vector3(0, 0.6, 0))

func _measure() -> void:
	var pl := m.player
	var f := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	for d in ev.dolphins:
		var v := Vector2(d.pos.x - pl.pos.x, d.pos.z - pl.pos.z)
		var up: bool = d.st == 1
		if up and not _air.get(d.id, false):
			_jumps += 1
		if not up and _air.get(d.id, false) and _t > 4.0 and (_land_t < 0.0 or _t - _land_t > 4.5):
			_land_t = _t
			_land_p = d.pos
			_shot_i = 0
		_air[d.id] = up
		if up:
			_min_air = minf(_min_air, v.length())
		if _t > 6.0 and not ev._leaving:
			_dists.append(v.length())
			if v.dot(f) > 0.0:
				_front += 1

func _shoot() -> void:
	if _view == "impact":
		const AT := [0.13, 0.4, 0.75, 1.4, 2.6]
		if _land_t >= 0.0 and _shot_i < AT.size() and _t - _land_t >= AT[_shot_i]:
			_shot_i += 1
			_snap("impact_%d" % _shot_i)
			if _shot_i == AT.size():
				_report()
	elif _t > 7.0 + _shot_i * 0.4:
		_shot_i += 1
		_snap("%s_%d" % [_view, _shot_i])

func _snap(tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(_shots)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shots.path_join(tag + ".png"))

func _report() -> void:
	_dists.sort()
	if not _dists.is_empty():
		var n := _dists.size()
		print("DAUPHINS v=%.0f m/s nb=%d sauts=%d | distance min %.1f médiane %.1f 90%% %.1f max %.1f m | en saut min %.1f m | devant le planchiste %d%%" % [
			_v, ev.dolphins.size(), _jumps, _dists[0], _dists[n / 2], _dists[n * 9 / 10], _dists[n - 1], _min_air, 100 * _front / n])
	set_process(false)
	ev.stop()
	m.terrain.free()
	m.free()
	await get_tree().process_frame
	get_tree().quit()
