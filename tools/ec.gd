extends "res://tools/rb.gd"
# args : dossier bord nds vue,vue...
func _ready() -> void:
	seed(7); RenderingServer.render_loop_enabled = false
	var ar := OS.get_cmdline_user_args()
	out = ar[0]; DirAccess.make_dir_recursive_absolute(out)
	var bd := float(ar[1]); var kn := float(ar[2])
	Settings.apply_preset(3); Settings.wind_kts = kn; Settings.q["render_auto"] = false
	Terrain._set_id("bretagne")
	m = FakeMain.new(); add_child(m)
	m.wind = Wind.new(); m.waves = WaveField.new(); m.waves.wind = m.wind; m.waves.shore_on = false
	if OS.get_environment("STORM") != "" and "rage" in m.waves:
		m.waves.rage = 1.0
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.6)
	m.ocean = Ocean.new(); m.add_child(m.ocean); m.ocean.setup(m.waves, Terrain.new(), m.wind)
	m.ocean.apply_settings(); m.ocean.update_waves()
	var mt: ShaderMaterial = m.ocean.mat
	mt.set_shader_parameter("depth_rect", Vector4(-1e6, -1e6, 1, 1))
	mt.set_shader_parameter("sun_k", 1.0)
	if OS.get_environment("RAW") != "" and mt.get_shader_parameter("foam_mat") != null:
		var im: Image = (mt.get_shader_parameter("foam_mat") as Texture2D).get_image()
		im.decompress(); im.clear_mipmaps(); im.convert(Image.FORMAT_RGBA8); im.generate_mipmaps()
		mt.set_shader_parameter("foam_mat", ImageTexture.create_from_image(im))
	if OS.get_environment("STORM") != "":
		mt.set_shader_parameter("storm", 1.0); mt.set_shader_parameter("sun_k", 0.1)
	var env := Environment.new(); var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.45, 0.7); sm.sky_horizon_color = Color(0.62, 0.74, 0.86); sm.ground_horizon_color = Color(0.62, 0.74, 0.86)
	if OS.get_environment("STORM") != "":
		sm.sky_top_color = Color(0.25, 0.28, 0.32); sm.sky_horizon_color = Color(0.5, 0.54, 0.57); sm.ground_horizon_color = Color(0.5, 0.54, 0.57)
	sky.sky_material = sm; env.sky = sky; env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 60, 0); sun.light_energy = 1.3; add_child(sun)
	w = Windsurfer.new(); m.add_child(w); w.setup(m); w.inp = FakeIn.new()
	m.camera = CameraRig.new(); m.camera.player = w; m.camera.waves = m.waves; m.camera.main = m; m.add_child(m.camera)
	cam = Camera3D.new(); cam.fov = 60.0; cam.far = 6000.0; add_child(cam)
	get_window().size = Vector2i(1120, 700); get_viewport().scaling_3d_scale = 1.0; get_viewport().msaa_3d = 0
	for i in 4: await get_tree().process_frame
	var v: float = 22.0 * 0.5144
	var wd: Vector2 = m.wind.at(0.0, 0.0)
	w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(85.0 * bd)})
	w._fall_reset(); w.state = Windsurfer.S.SAILING; w.planing = 1.0; w.in_straps = 1.0
	RenderingServer.render_loop_enabled = false
	for i in 170:
		w.state = Windsurfer.S.SAILING; w.yaw_rate = 0.0
		w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v; w.vf = v
		m.time_s += DT
		w.rider._sm_us = Time.get_ticks_usec() - int(DT * 1e6)
		w.tick(DT); m.camera.follow(DT)
	var bz := Vector3(sin(w.yaw), 0, cos(w.yaw)); var rt := Vector3(cos(w.yaw), 0, -sin(w.yaw))
	RenderingServer.render_loop_enabled = true
	m.ocean.update_rig_reflect(w, null)
	mt.set_shader_parameter("rf_lit", Color(0.9, 0.9, 0.9))
	for view: String in ar[3].split(","):
		cam.fov = 60.0
		var n := 1
		match view:
			"rel": cam.global_position = w.pos + rt * 6.5 * bd + bz * 2.5 + Vector3(0, 5.5, 0); cam.look_at(w.pos + Vector3(0, 0.3, 0))
			"relb": cam.global_position = w.pos - rt * 6.5 * bd + bz * 2.5 + Vector3(0, 5.5, 0); cam.look_at(w.pos + Vector3(0, 0.3, 0))
			"mer": cam.global_position = w.pos + Vector3(60, 5.0, 40); cam.look_at(cam.global_position + Vector3(wd.y, -0.16, -wd.x) * 40.0)
			"vent": cam.global_position = w.pos + Vector3(60, 5.0, 40); cam.look_at(cam.global_position + Vector3(-wd.x, -0.2, -wd.y) * 40.0)
			"face": cam.global_position = w.pos + Vector3(60, 9.0, 40); cam.look_at(cam.global_position + Vector3(-wd.x, -0.12, -wd.y) * 40.0)
			"cote": cam.global_position = w.pos + Vector3(-90, 12.0, 70); cam.look_at(cam.global_position + Vector3(wd.y, -0.2, -wd.x) * 40.0)
			"drone": cam.global_position = w.pos + Vector3(60, 45.0, 40); cam.look_at(cam.global_position + Vector3(wd.x, -1.0, wd.y) * 40.0)
			"pres": cam.global_position = w.pos + Vector3(60, 2.6, 40); cam.look_at(cam.global_position + Vector3(wd.y, -0.45, -wd.x) * 20.0)
			"film": n = 6; cam.global_position = w.pos + Vector3(60, 9.0, 40); cam.look_at(cam.global_position + Vector3(-wd.x, -0.6, -wd.y) * 20.0)
		cam.current = true
		for f in n:
			m.ocean.tick(cam.global_position, m.time_s + f * 0.25, Vector3(0.4, 0.6, 0.5))
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if f == 0:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%d%s.jpg" % [out, view, int(kn), "" if n == 1 else "_%d" % f], 0.93)
	if OS.get_environment("TIMING") != "":
		var t0 := Time.get_ticks_usec()
		for f in 12:
			m.ocean.tick(cam.global_position, m.time_s + f * 0.1, Vector3(0.4, 0.6, 0.5))
			await RenderingServer.frame_post_draw
		print("RB ms/image ", (Time.get_ticks_usec() - t0) / 12000.0)
	get_tree().quit()
