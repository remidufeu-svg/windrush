extends Node
# banc départ de traînée : vrai planchiste + vraie mer, sans carte. args : dossier
class FakeTerrain:
	func height_fast(_x: float, _z: float) -> float:
		return -20.0
	func slope_at(_x: float, _z: float) -> float:
		return 0.0

class FakeProps:
	var dyn_obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return []

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var ocean: Ocean
	var terrain = FakeTerrain.new()
	var props = FakeProps.new()
	var time_s := 20.0
	var camera: CameraRig
	var resets := 0
	func fall_fade(change: Callable) -> void:
		resets += 1
		change.call()
		camera.reset()

class FakeIn:
	var pad := -1
	var s := {}
	func strength(a: String) -> float:
		return float(s.get(a, 0.0))
	func held(a: String) -> bool:
		return strength(a) > 0.05
	func tapped(_a: String) -> bool:
		return false


const DT := 1.0 / 60.0
var m: FakeMain
var w: Windsurfer
var cam: Camera3D
var out := ""
func _ready() -> void:
	seed(7)
	out = OS.get_cmdline_user_args()[0]; DirAccess.make_dir_recursive_absolute(out)
	Settings.wind_kts = 20.0
	m = FakeMain.new(); add_child(m)
	m.wind = Wind.new(); m.waves = WaveField.new(); m.waves.wind = m.wind; m.waves.shore_on = false
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.6)
	m.ocean = Ocean.new(); m.add_child(m.ocean); m.ocean.setup(m.waves, Terrain.new(), m.wind)
	m.ocean.mat.set_shader_parameter("depth_rect", Vector4(-1e6, -1e6, 1, 1))
	var env := Environment.new(); var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.45, 0.7); sm.sky_horizon_color = Color(0.7, 0.8, 0.88); sm.ground_horizon_color = Color(0.7, 0.8, 0.88)
	sky.sky_material = sm; env.sky = sky; env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 60, 0); sun.light_energy = 1.3; add_child(sun)
	w = Windsurfer.new(); m.add_child(w); w.setup(m); w.inp = FakeIn.new()
	m.camera = CameraRig.new(); m.camera.player = w; m.camera.waves = m.waves; m.camera.main = m; m.add_child(m.camera)
	cam = Camera3D.new(); cam.fov = 45.0; add_child(cam)
	for i in 4: await get_tree().process_frame
	for bd in [float(OS.get_cmdline_user_args()[1])]:
		for kn in ([15.0, 20.0, 25.0] if OS.get_cmdline_user_args().size() < 3 else [float(OS.get_cmdline_user_args()[2])]):
			var v: float = kn * 0.5144
			var wd: Vector2 = m.wind.at(0.0, 0.0)
			w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(85.0 * float(bd))})
			w._fall_reset(); w.state = Windsurfer.S.SAILING; w.planing = 1.0; w.in_straps = 1.0
			RenderingServer.render_loop_enabled = false
			for i in 170:
				if w.state != Windsurfer.S.SAILING: w.state = Windsurfer.S.SAILING
				w.yaw_rate = 0.0
				var lw: float = deg_to_rad(4.0) * bd   # dérive
				w.vh = Vector3(-sin(w.yaw + lw), 0.0, -cos(w.yaw + lw)) * v; w.vf = v
				m.time_s += DT
				w.rider._sm_us = Time.get_ticks_usec() - int(DT * 1e6)
				w.tick(DT); m.camera.follow(DT)
				if i in [120, 145]:
					var a: PackedVector4Array = m.ocean.mat.get_shader_parameter("wake_pts")
					var tail: Vector3 = w.hull.global_transform * Vector3(0, 0, Gear.TAIL_Z)
					var l: Vector3 = w.hull.global_transform.affine_inverse() * Vector3(a[0].x, tail.y, a[0].y)
					print("RB ", bd, " ", kn, "nds r0=", snappedf(m.ocean.mat.get_shader_parameter("wake_r0"), 0.01), " depart x=", snappedf(l.x, 0.01), " z=", snappedf(l.z, 0.01), " (poupe z=", Gear.TAIL_Z, ") air poupe=", snappedf(tail.y - m.waves.sample(tail.x, tail.z, m.time_s).x, 0.01), " ", w._shape_model)
			var bz := Vector3(sin(w.yaw), 0, cos(w.yaw)); var rt := Vector3(cos(w.yaw), 0, -sin(w.yaw))
			RenderingServer.render_loop_enabled = true
			for view in ["dos", "haut"]:
				if view == "dos":
					cam.global_position = w.pos + bz * 5.5 - rt * 2.2 * bd + Vector3(0, 2.4, 0); cam.look_at(w.pos + bz * 0.8)
				else:
					cam.global_position = w.pos + bz * 2.0 + Vector3(0, 7.0, 0); cam.look_at(w.pos + bz * 2.0, -bz)
				cam.current = true
				m.ocean.tick(cam.global_position, m.time_s, Vector3(0.4, 0.6, 0.5))
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg("%s/%s_%d_%d.jpg" % [out, view, int(kn), int(bd)], 0.93)
	get_tree().quit()
