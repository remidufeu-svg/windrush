extends Node3D
## Banc du rider (matières, visage, carrures) : rendus au soleil du jeu (AgX, soleil à 1,7), sans la carte.
##   godot --path . res://tools/rider_shots.tscn -- <dossier> [vues séparées par des virgules]
## Vues : face_<id>, profil_<id>, dos, jambes, pied_face, mouille, ia (10 adversaires), expr (expressions).
const RiderLook := preload("res://scripts/player/rider_look.gd")
const FACE := "res://scripts/player/rider_face.gd"

var _out := "user://"
var _cam: Camera3D
var _holder: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var want := args[1].split(",") if args.size() > 1 else PackedStringArray()
	_light()
	_cam = Camera3D.new()
	_cam.near = 0.02
	add_child(_cam)
	_holder = Node3D.new()
	add_child(_holder)
	# nom, look, cible, distance, azimut (0 = face), hauteur relative, champ
	var shots := []
	for h in RiderLook.HEADS:
		shots.append(["face_" + h.id, {"head": h.id}, Vector3(0, 1.63, 0.03), 0.95, 28.0, 0.03, 20.0])
		shots.append(["profil_" + h.id, {"head": h.id}, Vector3(0, 1.63, 0.0), 0.95, 80.0, 0.03, 20.0])
	shots.append(["pied_face", {"head": "50", "bottom": "#101114"}, Vector3(0, 0.95, 0), 4.4, 30.0, 0.05, 28.0])
	shots.append(["dos", {"head": "50", "bottom": "#101114"}, Vector3(0, 1.3, 0), 2.2, 150.0, 0.12, 28.0])
	shots.append(["jambes", {"head": "50", "bottom": "#101114"}, Vector3(0, 0.55, 0), 2.2, 40.0, 0.12, 28.0])
	shots.append(["mouille", {"head": "50", "bottom": "#101114", "_wet": 1.0}, Vector3(0, 0.95, 0), 4.4, 30.0, 0.05, 28.0])
	shots.append(["ia", {}, Vector3(0, 0.95, 0), 9.5, 12.0, 0.08, 30.0])
	shots.append(["ia_dos", {}, Vector3(0, 0.95, 0), 9.5, 192.0, 0.08, 30.0])
	shots.append(["carrures", {}, Vector3(0, 0.95, 0), 7.5, 35.0, 0.06, 22.0])
	shots.append(["carrures_dos", {}, Vector3(0, 0.95, 0), 5.2, 160.0, 0.06, 28.0])
	for h in RiderLook.HEADS:
		for a in [0, 50, 110, 180]:
			shots.append(["cou_%s_%d" % [h.id, a], {"head": h.id}, Vector3(0, 1.52, -0.02), 0.95, float(a), 0.06, 20.0])
		# tête tournée et penchée : le col doit suivre sans trou
		shots.append(["cou_%s_tourne" % h.id, {"head": h.id, "_turn": Vector3(0.25, 0.8, 0.0)}, Vector3(0, 1.52, -0.02), 0.95, 35.0, 0.06, 20.0])
		shots.append(["cou_%s_casque" % h.id, {"head": h.id, "helmet": true, "_turn": Vector3(-0.25, -0.7, 0.0)}, Vector3(0, 1.58, -0.02), 1.05, 35.0, 0.06, 20.0])
	for i in 10:
		shots.append(["tete_ia_%d" % i, {"_ia": i}, Vector3(0, 1.63, 0.03), 0.95, 20.0, 0.03, 20.0])
	if ResourceLoader.exists(FACE):
		for h in RiderLook.HEADS:
			for e in ["repos", "yeux_fermes", "plisse", "effort", "sourire", "regard_g", "regard_d"]:
				shots.append(["expr_%s_%s" % [h.id, e], {"head": h.id, "_expr": e}, Vector3(0, 1.63, 0.03), 0.62, 12.0, 0.02, 20.0])
	await get_tree().process_frame
	for sh in shots:
		var ok := want.is_empty()
		for w in want:
			ok = ok or str(sh[0]).match(w)
		if not ok:
			continue
		for c in _holder.get_children():
			c.queue_free()
		await get_tree().process_frame
		var look: Dictionary = sh[1]
		if str(sh[0]) in ["ia", "ia_dos"]:
			for i in 10:
				_spawn(RiderLook.ai_look(1000 + i * 37), Vector3((i - 4.5) * 0.72, 0, 0))
		elif str(sh[0]).begins_with("carrures"):
			var j := 0
			for b in ["sec", "normal", "costaud", "solide"]:
				_spawn({"build": b, "bottom": "#101114", "vest": j == 3 and str(sh[0]).ends_with("dos")}, Vector3((j - 1.5) * 0.85, 0, 0))
				j += 1
		elif look.has("_ia"):
			_spawn(RiderLook.ai_look(1000 + int(look._ia) * 37), Vector3.ZERO)
		else:
			_spawn(look, Vector3.ZERO)
		var az := deg_to_rad(float(sh[4]))
		var d: float = sh[3]
		_cam.fov = sh[6]
		_cam.position = sh[2] + Vector3(sin(az) * d, d * float(sh[5]), cos(az) * d)
		_cam.look_at(sh[2])
		for k in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out.path_join(str(sh[0]) + ".png"))
		print("vue ", sh[0])
	get_tree().quit()


func _light() -> void:
	var env := Environment.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.2, 0.36, 0.62)
	psm.sky_horizon_color = Color(0.66, 0.75, 0.84)
	psm.ground_bottom_color = Color(0.05, 0.13, 0.17)
	psm.ground_horizon_color = Color(0.3, 0.42, 0.5)
	psm.sun_angle_max = 3.0
	var sky := Sky.new()
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.92
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36.0, 62.0, 0.0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.96, 0.89)
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.6
	sun.directional_shadow_max_distance = 14.0
	add_child(sun)


func _spawn(look: Dictionary, at: Vector3) -> void:
	var sc: Node3D = (load(RiderLook.SCENE) as PackedScene).instantiate()
	sc.position = at
	_holder.add_child(sc)
	RiderLook.apply(sc, look, load("res://shaders/rider_skin.gdshader"))
	var sk := sc.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for d in [["LeftArm", -1.2], ["RightArm", 1.2], ["LeftForeArm", -0.12], ["RightForeArm", 0.12]]:
		var i := sk.find_bone(d[0])
		sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3(0, 0, 1), d[1]))
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(s) as ShaderMaterial
			if m != null and look.has("_wet"):
				m.set_shader_parameter("wet_x", look._wet)
	if look.has("_turn"):
		for b in [["neck", 0.4], ["Head", 0.6]]:
			var i := sk.find_bone(b[0])
			sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion.from_euler((look._turn as Vector3) * float(b[1])))
	if look.has("_expr"):
		load(FACE).bench_pose(sc, str(look._expr))
