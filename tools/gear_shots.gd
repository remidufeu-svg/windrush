extends Node3D
## Banc du casque et du gilet IMPACT procéduraux : rendus rapprochés par tête, finition et motif.
##   godot --path . res://tools/gear_shots.tscn -- <dossier> [vues séparées par des virgules]
const RiderLook := preload("res://scripts/player/rider_look.gd")

var _out := "user://"
var _cam: Camera3D
var _holder: Node3D
var _env: Environment


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var want := args[1].split(",") if args.size() > 1 and args[1] != "" else PackedStringArray()
	var env := Environment.new()
	_env = env
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.22, 0.42, 0.75)
	psm.sky_horizon_color = Color(0.72, 0.8, 0.88)
	psm.ground_bottom_color = Color(0.05, 0.12, 0.2)
	psm.ground_horizon_color = Color(0.55, 0.66, 0.74)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -40.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 8.0
	add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 28.0
	_cam.near = 0.02
	add_child(_cam)
	_holder = Node3D.new()
	add_child(_holder)
	var shots := [
		# nom, look, cible, distance, azimut (deg, 0 = face), hauteur relative
		["casque_3q", {"head": "40", "helmet": true, "helmet_col": "#d42a2a"}, Vector3(0, 1.64, 0), 0.95, 55.0, 0.02],
		["casque_face", {"head": "40", "helmet": true, "helmet_col": "#d42a2a"}, Vector3(0, 1.64, 0), 0.95, 0.0, 0.0],
		["casque_profil", {"head": "50", "helmet": true, "helmet_col": "#1c6fd8", "helmet_pat": 1, "helmet_col2": "#f1f1ee"}, Vector3(0, 1.64, 0), 0.95, 90.0, 0.0],
		["casque_arriere", {"head": "30", "helmet": true, "helmet_col": "#f1f1ee", "helmet_pat": 3, "helmet_col2": "#101114", "helmet_finish": "satin"}, Vector3(0, 1.64, 0), 0.95, 145.0, 0.1],
		["casque_dessus", {"head": "21", "helmet": true, "helmet_col": "#f2c21b", "helmet_pat": 2, "helmet_finish": "matte"}, Vector3(0, 1.66, 0), 0.95, 30.0, 0.55],
		["casque_carbone", {"head": "21", "helmet": true, "helmet_col": "#101114", "helmet_finish": "carbon", "helmet_ears": false}, Vector3(0, 1.64, 0), 0.8, 60.0, 0.05],
		["casque_metal", {"head": "50", "helmet": true, "helmet_col": "#0f6e5c", "helmet_finish": "metal", "helmet_strap": "#101114"}, Vector3(0, 1.64, 0), 0.8, -50.0, 0.05],
		["casque_dessous", {"head": "40", "helmet": true, "helmet_col": "#d42a2a"}, Vector3(0, 1.60, 0), 0.9, 35.0, -0.35],
		["tetes_sans", {"helmet": false}, Vector3(0, 1.62, 0), 2.6, 0.0, 0.0],
		["cols_seuls", {"helmet": false, "_nohead": true}, Vector3(0, 1.5, 0), 1.6, 0.0, 0.15],
		["tetes_avec", {"helmet": true, "helmet_col": "#d42a2a"}, Vector3(0, 1.62, 0), 2.6, 0.0, 0.0],
		["gilet_face", {"head": "30", "vest": true, "vest_col": "#3c4047"}, Vector3(0, 1.26, 0), 1.9, 25.0, 0.05],
		["gilet_dos", {"head": "30", "vest": true, "vest_col": "#1c6fd8", "vest_pat": 1, "vest_col2": "#101114"}, Vector3(0, 1.26, 0), 1.9, 155.0, 0.05],
		["gilet_profil", {"head": "50", "vest": true, "helmet": true, "vest_col": "#d42a2a", "vest_pat": 2, "vest_col2": "#101114"}, Vector3(0, 1.3, 0), 2.2, 80.0, 0.05],
	]
	shots.append(["cap_3q", {"head": "30", "cap": true}, Vector3(0, 1.66, 0), 0.75, 40.0, 0.05])
	shots.append(["cap_face", {"head": "21", "cap": true, "glasses": true}, Vector3(0, 1.66, 0), 0.75, 0.0, 0.02])
	shots.append(["cap_arriere", {"head": "40", "cap": true}, Vector3(0, 1.66, 0), 0.75, 160.0, 0.15])
	shots.append(["cap_profil", {"head": "50", "cap": true, "glasses": true, "glasses_frame": "black", "glasses_lens": "smoke"}, Vector3(0, 1.66, 0), 0.75, -90.0, 0.0])
	shots.append(["lunettes_3q", {"head": "40", "glasses": true}, Vector3(0, 1.66, 0.05), 0.5, 30.0, 0.05])
	shots.append(["lunettes_face", {"head": "50", "glasses": true, "glasses_frame": "tortoise", "glasses_lens": "gold"}, Vector3(0, 1.66, 0.05), 0.5, 0.0, 0.0])
	shots.append(["card_helmet", {"head": "50", "helmet": true, "helmet_col": "#1c6fd8", "helmet_pat": 1, "helmet_col2": "#f1f1ee", "_only": "ImpactHelmet"}, Vector3(0, 1.66, 0.0), 0.75, 35.0, 0.12])
	shots.append(["card_vest", {"head": "50", "vest": true, "vest_col": "#3c4047", "vest_pat": 1, "vest_col2": "#101114", "_only": "ImpactVest"}, Vector3(0, 1.30, 0.0), 1.5, 28.0, 0.08])
	shots.append(["card_cap", {"head": "50", "cap": true, "_only": "RiderCap"}, Vector3(0, 1.70, 0.02), 0.62, 35.0, 0.12])
	shots.append(["card_glasses", {"head": "50", "glasses": true, "_only": "RiderGlasses"}, Vector3(0, 1.64, 0.06), 0.42, 30.0, 0.08])
	shots.append(["gl_front", {"head": "50", "glasses": true, "_only": "RiderGlasses"}, Vector3(0, 1.64, 0.06), 0.42, 0.0, 0.0])
	for az in [0, 45, 90, 135, 180, 225, 270, 315]:
		shots.append(["tourg_%03d" % az, {"head": "30", "glasses": true}, Vector3(0, 1.64, 0.01), 0.55, float(az), 0.04])
	shots.append(["tourg_dessus", {"head": "30", "glasses": true}, Vector3(0, 1.66, 0.01), 0.55, 20.0, 1.2])
	shots.append(["tourg_dessous", {"head": "30", "glasses": true}, Vector3(0, 1.63, 0.03), 0.55, 15.0, -0.5])
	shots.append(["tetes_acc", {"cap": true, "glasses": true}, Vector3(0, 1.64, 0), 2.6, 0.0, 0.0])
	for az in [0, 45, 90, 135, 180, 225, 270, 315]:
		shots.append(["tourc_%03d" % az, {"head": "30", "cap": true, "glasses": true}, Vector3(0, 1.65, 0.01), 0.62, float(az), 0.04])
		shots.append(["tourh_%03d" % az, {"head": "30", "helmet": true, "helmet_col": "#d42a2a", "glasses": true}, Vector3(0, 1.65, 0.01), 0.66, float(az), 0.04])
	shots.append(["tourc_dessus", {"head": "30", "cap": true, "glasses": true}, Vector3(0, 1.67, 0.01), 0.62, 20.0, 1.2])
	shots.append(["tourc_dessous", {"head": "30", "cap": true, "glasses": true}, Vector3(0, 1.64, 0.03), 0.62, 15.0, -0.5])
	shots.append(["tourh_dessus", {"head": "30", "helmet": true, "helmet_col": "#d42a2a", "glasses": true}, Vector3(0, 1.67, 0.01), 0.66, 20.0, 1.2])
	shots.append(["tourh_dessous", {"head": "30", "helmet": true, "helmet_col": "#d42a2a", "glasses": true}, Vector3(0, 1.64, 0.03), 0.66, 15.0, -0.5])
	for h in RiderLook.HEADS:
		shots.append(["pf_" + h.id, {"head": h.id, "helmet": true, "helmet_col": "#1c6fd8"}, Vector3(0, 1.64, 0), 0.95, 90.0, 0.0])
		shots.append(["ar_" + h.id, {"head": h.id, "helmet": true, "helmet_col": "#1c6fd8"}, Vector3(0, 1.62, 0), 0.95, 150.0, 0.05])
	# accessoires seuls, 6 angles (face, dos, gauche, droite, dessus, dessous)
	var solo := {
		"cap": [{"head": "30", "cap": true, "_only": "RiderCap"}, Vector3(0, 1.70, 0.02), 0.66],
		"gl": [{"head": "30", "glasses": true, "_only": "RiderGlasses"}, Vector3(0, 1.64, 0.03), 0.34],
		"casque": [{"head": "30", "helmet": true, "helmet_col": "#d42a2a", "_only": "ImpactHelmet"}, Vector3(0, 1.67, 0.0), 0.62],
	}
	var angs := [["face", 0.0, 0.0], ["dos", 180.0, 0.0], ["gauche", 90.0, 0.0], ["droite", -90.0, 0.0], ["dessus", 0.01, 1.52], ["dessous", 0.01, -1.52]]
	for k in solo:
		for an in angs:
			shots.append(["solo_%s_%s" % [k, an[0]], solo[k][0], solo[k][1], solo[k][2], an[1], an[2]])
	await get_tree().process_frame
	for sh in shots:
		if not want.is_empty() and not want.has(sh[0]):
			continue
		for c in _holder.get_children():
			c.queue_free()
		await get_tree().process_frame
		if str(sh[0]).begins_with("tetes"):
			var i := 0
			for h in RiderLook.HEADS:
				var lk: Dictionary = (sh[1] as Dictionary).duplicate()
				lk["head"] = h.id
				_spawn(lk, Vector3((float(i) - 1.5) * 0.34, 0.0, 0.0))
				i += 1
		else:
			_spawn(sh[1], Vector3.ZERO)
		var card := str(sh[0]).begins_with("card_") or str(sh[0]).begins_with("solo_")
		_env.background_mode = Environment.BG_CLEAR_COLOR if card else Environment.BG_SKY
		get_viewport().transparent_bg = card
		var az := deg_to_rad(float(sh[4]))
		var d: float = sh[3]
		var tgt: Vector3 = sh[2]
		_cam.position = tgt + Vector3(sin(az) * d * cos(float(sh[5])), d * sin(float(sh[5])), cos(az) * d * cos(float(sh[5])))
		_cam.look_at(tgt)
		for k in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out.path_join(str(sh[0]) + ".png"))
		print("shot ", sh[0])
	get_tree().quit()


func _spawn(look: Dictionary, at: Vector3) -> void:
	var sc: Node3D = (load(RiderLook.SCENE) as PackedScene).instantiate()
	sc.position = at
	_holder.add_child(sc)
	var t0 := Time.get_ticks_msec()
	RiderLook.apply(sc, look, load("res://shaders/rider_skin.gdshader"))
	if look.has("_only"):
		var keep := str(look._only).split(",")
		for n in sc.find_children("*", "MeshInstance3D", true, false):
			var ok := false
			var a: Node = n
			while a != null and a != sc:
				if keep.has(str(a.name)):
					ok = true
				a = a.get_parent()
			(n as MeshInstance3D).visible = ok
	if bool(look.get("_nohead", false)):
		for n in sc.find_children("Head_*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).visible = false
	print("apply ", look.get("head", "50"), " : ", Time.get_ticks_msec() - t0, " ms")
