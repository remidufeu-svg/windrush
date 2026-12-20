extends Node3D
## Banc des voiles procédurales (CUSTOM) : une rangée de gréements avec des décors différents.
##   godot --path . --resolution 1600x900 res://tools/sail_custom_shots.tscn -- <dossier>
const SailDesign := preload("res://scripts/player/sail_design.gd")
var _dir := "shots_sail"
var _frames := 0
var cam: Camera3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.contains("="):
			_dir = a
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.22, 0.45, 0.82)
	ps.sky_horizon_color = Color(0.7, 0.8, 0.9)
	ps.ground_bottom_color = Color(0.1, 0.25, 0.35)
	ps.ground_horizon_color = Color(0.6, 0.72, 0.82)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var designs: Array = []
	for i in SailDesign.PRESETS.size():
		designs.append(SailDesign.preset(i))
	for i in 4:
		designs.append(SailDesign.random(rng))
	var n := designs.size()
	for i in n:
		var r := SailRig.new()
		add_child(r)
		r.configure(5.8 if i % 2 == 0 else 7.8, 0.5, ["slalom", "race", "rafale"][i % 3], 0.5)
		r.set_design(designs[i], false)
		r.position = Vector3((i - (n - 1) * 0.5) * 3.2, 0, 0)
		r.rotation_degrees = Vector3(0, -90, 0)
		r.set_state(1.0, 0.25, 0.6, 0.3, 0.0, 0.0)
	cam = Camera3D.new()
	cam.fov = 50
	cam.position = Vector3(0, 2.6, 19.5)
	cam.look_at(Vector3(0, 2.4, 0))
	add_child(cam)
	cam.current = true

func _process(_dt: float) -> void:
	_frames += 1
	if _frames == 8:
		DirAccess.make_dir_recursive_absolute(_dir)
		get_viewport().get_texture().get_image().save_png(_dir.path_join("sails_front.png"))
		cam.position = Vector3(0, 2.6, -19.5)
		cam.look_at(Vector3(0, 2.4, 0))
	if _frames == 14:
		get_viewport().get_texture().get_image().save_png(_dir.path_join("sails_back.png"))
		get_tree().quit()
