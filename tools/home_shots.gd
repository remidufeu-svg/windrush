extends Node3D
## Banc de l'écran d'accueil sans le jeu : scène home_scene seule (ciel simple, mer plate).
##   godot --path . --resolution 1600x900 res://tools/home_shots.tscn -- <dossier> [t=0,2,4]
const HomeScene := preload("res://scripts/world/home_scene.gd")
var home: Node3D
var cam: Camera3D
var _t := 0.0
var _times: Array = [0.0, 3.0, 6.0]
var _i := 0
var _dir := "shots_home"
var _frames := 0

func _ready() -> void:
	_setup_world()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("t="):
			_times = []
			for v in a.substr(2).split(","):
				_times.append(float(v))
		elif a.begins_with("cam="):
			var v := a.substr(4).split(",")
			home.cam_pos = Vector3(float(v[0]), float(v[1]), float(v[2]))
			home.cam_look = Vector3(float(v[3]), float(v[4]), float(v[5]))
		elif not a.contains("="):
			_dir = a

func _setup_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.22, 0.45, 0.82)
	ps.sky_horizon_color = Color(0.7, 0.8, 0.9)
	ps.ground_horizon_color = Color(0.7, 0.8, 0.9)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.35, 0.0)
	sun.shadow_enabled = true
	sun.light_energy = 1.25
	add_child(sun)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	sea.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.05, 0.35, 0.45)
	sm.roughness = 0.08
	sm.metallic = 0.3
	sea.material_override = sm
	add_child(sea)
	home = HomeScene.new()
	add_child(home)
	home.setup(null)
	home.place(Vector3(0, 0.35, 0), Vector3(0, 0, 1))
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = HomeScene.CAM_FOV
	var sk: Skeleton3D = home._sk
	var names := []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	print("BONES ", names)

func _process(_d: float) -> void:
	_frames += 1
	var dt := 1.0 / 30.0
	_t += dt
	home.tick(dt)
	cam.global_transform = home.cam_global()
	if _frames < 4:
		return
	if _i < _times.size() and _t >= float(_times[_i]):
		await RenderingServer.frame_post_draw
		var d := ProjectSettings.globalize_path("res://" + _dir)
		DirAccess.make_dir_recursive_absolute(d)
		get_viewport().get_texture().get_image().save_png(d.path_join("home_%d.png" % _i))
		print("SHOT ", _i)
		_i += 1
		if _i >= _times.size():
			get_tree().quit()
