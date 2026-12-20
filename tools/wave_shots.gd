extends Node3D
## Banc de rendu de la planche de vague : godot --path . res://tools/wave_shots.tscn -- <dossier> [modèle] [volume] [front,width,back]

var out := "/tmp/wp/shots"
var model := "wave"
var vol := 80.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	if args.size() > 1: model = args[1]
	if args.size() > 2: vol = float(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	var C = preload("res://scripts/core/custom.gd")
	if args.size() > 3:
		var p := args[3].split(",")
		C.set_many("board", {"wave_front": int(p[0]), "wave_width": int(p[1]), "wave_back": int(p[2])})
	else:
		C.set_many("board", {"wave_front": 0, "wave_width": 0, "wave_back": 0})
	var WB = load("res://scripts/player/wave_board.gd")
	var cols := {}
	for k: String in WB.COLOR_KEYS:
		cols["wave_" + k] = WB.DEFAULTS[k]
	var pi := OS.get_environment("PRESET")
	if pi != "":
		var pd: Dictionary = WB.PRESETS[int(pi)][1]
		for k in pd:
			cols["wave_" + k] = pd[k]
	C.set_many("board", cols)
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.35, 0.5, 0.7)
	sm.sky_horizon_color = Color(0.75, 0.8, 0.85)
	sm.ground_bottom_color = Color(0.3, 0.3, 0.32)
	sm.ground_horizon_color = Color(0.6, 0.62, 0.65)
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.87, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(40, -140, 0)
	fill.light_energy = 0.45
	add_child(fill)
	var t0 := Time.get_ticks_msec()
	var b := Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, model, vol)
	print("build ms ", Time.get_ticks_msec() - t0, " deck_y mast ", Gear.deck_y(0, Gear.MAST_FOOT.z), " straps ", Gear.strap_front(), Gear.strap_back())
	add_child(b)
	var cam := Camera3D.new()
	cam.fov = 30
	add_child(cam)
	cam.current = true
	var views := {
		"1_pont": [Vector3(0, 3.0, 0.0), Vector3(0, 0, 0.0), 0.0, 1.0],
		"2_carene": [Vector3(0, -3.0, 0.0), Vector3(0, 0, 0.0), 0.0, -1.0],
		"3_trois_quarts": [Vector3(1.3, 1.1, 1.9), Vector3(0, 0.05, 0.1), 0.0, 0.0],
		"4_rail": [Vector3(0.75, 0.12, 0.55), Vector3(0.0, 0.05, 0.2), 0.0, 0.0],
		"5_poupe_dessous": [Vector3(0.75, -0.55, 1.6), Vector3(0.0, -0.05, 0.75), 0.0, 0.0],
		"6_pads": [Vector3(0.55, 0.85, 1.25), Vector3(0.0, 0.1, 0.55), 0.0, 0.0],
		"7_profil": [Vector3(3.2, 0.06, -0.05), Vector3(0, 0.02, -0.05), 0.0, 0.0],
		"8_section_poupe": [Vector3(0.0, 0.06, 2.2), Vector3(0, 0.03, 0.0), 0.0, 0.0],
	}
	if OS.get_environment("PRES") != "":
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 2.42
		for k in ["pres_pont", "pres_carene"]:
			var up: bool = k == "pres_pont"
			cam.position = Vector3(0, 3.0 if up else -3.0, -0.06)
			cam.look_at(Vector3(0, 0, -0.06), Vector3(0, 0, -1))
			for i in 4:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join(k + ".png"))
			print("shot ", k)
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	var only := OS.get_environment("VIEWS")
	for k in views:
		if only != "" and not only.contains(k.substr(0, 1)):
			continue
		var v: Array = views[k]
		b.rotation_degrees = Vector3(0, 0, v[2])
		if k == "1_pont" or k == "2_carene":
			cam.fov = 42
			cam.position = v[0]
			cam.look_at(v[1], Vector3(v[3], 0, 0))
		else:
			cam.fov = 30 if k != "4_rail" else 40
			cam.position = v[0]
			cam.look_at(v[1], Vector3.UP)
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(k + ".png"))
		print("shot ", k)
	get_tree().quit()
