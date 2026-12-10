extends Node3D
## Rendus des assets (planches, gréements, rider) sans lancer le jeu.
## godot --path . res://tools/showcase.tscn  -> shots/asset_*.png

var _cam: Camera3D
var _sets: Array = []
var _i := 0
var _frames := 0
var _root: Node3D

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.74, 0.84)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.88)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(35), 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-20), deg_to_rad(200), 0)
	fill.light_energy = 0.35
	add_child(fill)
	_cam = Camera3D.new()
	add_child(_cam)
	_sets = [
		["asset_1_rafalesail_rider", _scene_full.bind("rafale", "rocket"), Vector3(8.0, 3.0, 4.2), Vector3(0, 2.7, 0.7), 52.0],
		["asset_2_voiles_slalom_course_rafale", _scene_sails, Vector3(11.0, 3.0, -2.0), Vector3(0, 2.7, 1.0), 50.0],
		["asset_3_wishbone_dessus", _scene_full.bind("rafale", "slalom", false), Vector3(-2.2, 8.5, 0.9), Vector3(0, 1.0, 0.9), 26.0],
		["asset_4_planches_100L", _scene_boards, Vector3(0.0, 5.6, -0.1), Vector3(0, 0, -0.11), 42.0],
		["asset_6_bouees_barge", _scene_buoys, Vector3(-2.5, 4.5, 17.0), Vector3(-1.0, 2.2, -2.0), 64.0],
		["asset_7_pads_gros_plan", _scene_boards, Vector3(0.05, 0.45, 1.25), Vector3(-0.47, 0.0, 0.55), 38.0],
		["asset_8_voile_profil", _scene_one_sail, Vector3(7.2, 2.6, 1.4), Vector3(0, 2.6, 1.1), 50.0],
		["asset_9_carenes", _scene_boards_bottom, Vector3(0.0, 5.6, -0.1), Vector3(0, 0, -0.11), 42.0],
		["asset_10_bouts_harnais", _scene_full.bind("slalom", "slalom", false, true), Vector3(1.6, 0.55, 1.9), Vector3(0.1, 0.9, 0.5), 40.0],
		["asset_5_rider_cheveux_straps", _scene_full.bind("race", "rocket"), Vector3(2.3, 1.75, 2.0), Vector3(0.1, 1.05, 0.35), 48.0],
		["asset_11_pied_de_mat", _scene_full.bind("slalom", "slalom", false), Vector3(0.26, 0.33, -0.36), Vector3(0, 0.18, -0.135), 32.0],
		["asset_12_tete_wishbone", _scene_full.bind("slalom", "slalom", false), Vector3(0.55, 1.75, -0.55), Vector3(0, 1.44, -0.12), 34.0],
		["asset_14_meshy_planing_3q", _scene_meshy, Vector3(4.2, 2.2, -3.2), Vector3(0.3, 1.0, 0.2), 50.0],
		["asset_15_meshy_planing_face", _scene_meshy, Vector3(4.6, 1.3, 0.6), Vector3(0.4, 1.0, 0.1), 45.0],
		["asset_16_meshy_planing_arriere", _scene_meshy, Vector3(2.4, 1.8, 4.4), Vector3(0.4, 1.0, 0.0), 48.0],
		["asset_17_meshy_planing_gros_plan", _scene_meshy, Vector3(1.9, 1.5, -0.9), Vector3(0.45, 1.05, 0.25), 42.0],
		["asset_19_meshy_planing_profil", _scene_meshy, Vector3(0.45, 1.15, 4.8), Vector3(0.45, 1.0, 0.0), 40.0],
		["asset_20_meshy_main_avant", _scene_meshy, Vector3(1.25, 1.75, -0.35), Vector3(0.36, 1.33, 0.45), 30.0],
		["asset_21_meshy_pied_avant", _scene_meshy, Vector3(0.75, 0.75, -0.15), Vector3(0.2, 0.2, 0.32), 34.0],
		["asset_22_meshy_pieds_dessus", _scene_meshy, Vector3(0.15, 1.9, 0.75), Vector3(0.15, 0.15, 0.6), 34.0],
		["asset_18_meshy_saut_groupe", _scene_meshy.bind(1.0), Vector3(4.6, 2.4, 0.9), Vector3(0.3, 2.2, 0.2), 48.0],
		["asset_13_bout_wishbone", _scene_full.bind("slalom", "slalom", false, true), Vector3(1.7, 1.55, 1.3), Vector3(0, 1.4, 1.7), 36.0],
	]
	var only := OS.get_environment("SHOW_ONLY")
	if only != "":
		var keep: Array = []
		for ent: Array in _sets:
			for k in only.split(","):
				if str(ent[0]).contains(k):
					keep.append(ent)
					break
		_sets = keep
	_next()

func _clear() -> void:
	if _root:
		_root.queue_free()
	_root = Node3D.new()
	add_child(_root)

func _next() -> void:
	_clear()
	var s: Array = _sets[_i]
	(s[1] as Callable).call()
	_cam.position = s[2]
	_cam.fov = s[4]
	_cam.look_at(s[3], Vector3.UP)
	_frames = 0

func _process(_d: float) -> void:
	_frames += 1
	if _frames == 8:
		var img := get_viewport().get_texture().get_image()
		var dir := ProjectSettings.globalize_path("res://shots")
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_png(dir.path_join(str(_sets[_i][0]) + ".png"))
		print("ASSET ", _sets[_i][0])
		_i += 1
		if _i >= _sets.size():
			get_tree().quit()
		else:
			_next()

func _rig(model: String, parent: Node3D, at: Vector3, sheet: float, flutter: float) -> SailRig:
	var r := SailRig.new()
	parent.add_child(r)
	r.configure(7.8, 0.6, model)
	r.head_flick = 1.3   # vent apparent fort : haut de voile qui vrille
	r.transform = Transform3D(Basis(Vector3.BACK, -0.22) * Basis(Vector3.RIGHT, 0.12), at)
	r.set_state(1.0, sheet, 0.6, 0.3, flutter, 0.0)
	r.set_state(1.0, sheet, 0.6, 0.3, flutter, 0.15)
	return r

func _scene_full(sail: String, board_model: String, rider_on := true, show_sail := false) -> void:
	var hull := Node3D.new()
	_root.add_child(hull)
	var b := Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, board_model)
	hull.add_child(b)
	Gear.set_mast_foot(b, 0.5)
	var mf := Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, 0.5)
	var r := _rig(sail, hull, mf, 0.35, 0.5)
	if not rider_on:
		r.get_node("Turn/Sail").visible = show_sail
		r.transform = Transform3D(Basis.IDENTITY, mf)
		r.set_state(1.0, 0.0, 0.6, 0.3, 0.0, 0.0)
		return
	r.set_hooked(true)
	r.set_state(1.0, 0.35, 0.6, 0.3, 0.5, 0.0)
	var rd := Rider.new()
	hull.add_child(rd)
	var hands := r.hand_targets(1.0)
	var hp := r.harness_points(1.0)
	rd.update_pose({"side": 1.0, "front_foot": Gear.STRAP_FRONT, "back_foot": Gear.STRAP_BACK,
		"front_hand": hull.to_local(hands["front"]), "back_hand": hull.to_local(hands["back"]),
		"hip_out": 0.9, "hang": 0.9, "hooked": true, "crouch": 0.0, "back_lean": 0.0,
		"harness": [hull.to_local(hp[0]), hull.to_local(hp[1])]})

func _scene_meshy(tuck := 0.0) -> void:
	var hull := Node3D.new()
	_root.add_child(hull)
	hull.position.y = tuck * 0.32 + tuck * 1.2
	hull.rotation.x = -0.25 * tuck
	var b := Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, "rocket")
	hull.add_child(b)
	Gear.set_mast_foot(b, 0.5)
	var mf := Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, 0.5)
	var r := _rig("slalom", hull, mf, 0.35, 0.5)
	r.set_hooked(true)
	r.set_state(1.0, 0.35, 0.6, 0.3, 0.5, 0.0)
	var rd: Node3D = preload("res://scripts/player/meshy_rider.gd").new()
	hull.add_child(rd)
	var hands := r.hand_targets(1.0)
	var hp := r.harness_points(1.0)
	rd.update_pose({"side": 1.0, "front_foot": Gear.STRAP_FRONT, "back_foot": Gear.STRAP_BACK,
		"front_hand": hull.to_local(hands["front"]), "back_hand": hull.to_local(hands["back"]),
		"hip_out": 0.9, "hang": 0.9, "hooked": tuck == 0.0, "crouch": 0.75 * tuck, "tuck": 0.32 * tuck,
		"back_lean": 0.4 * tuck,
		"harness": [hull.to_local(hp[0]), hull.to_local(hp[1])]})
	print("IK mains ", rd.get("reach_error"), " pieds ", rd.get("foot_error"), " prises ", hull.to_local(hands["front"]), hull.to_local(hands["back"]))

func _scene_sails() -> void:
	var models := ["slalom", "race", "rafale"]
	for k in 3:
		var n := Node3D.new()
		_root.add_child(n)
		n.position = Vector3(0, 0, (k - 1) * 3.4)
		var r := SailRig.new()
		n.add_child(r)
		r.configure(7.8, 0.6, models[k])
		r.set_state(1.0, 0.0, 0.6, 0.3, 0.6, 0.0)
		r.set_state(1.0, 0.0, 0.6, 0.3, 0.6, 0.2)

func _scene_one_sail() -> void:
	var r := SailRig.new()
	_root.add_child(r)
	r.configure(7.8, 0.6, "slalom")
	r.set_state(1.0, 0.0, 0.6, 0.3, 0.6, 0.0)
	r.set_state(1.0, 0.0, 0.6, 0.3, 0.6, 0.2)

func _scene_boards_bottom() -> void:
	var models := ["slalom", "rocket"]
	for k in 2:
		var b := Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, models[k])
		_root.add_child(b)
		b.position = Vector3((k - 0.5) * 0.95, 0.1, 0)
		b.rotation = Vector3(0, 0, PI)

func _scene_boards() -> void:
	var models := ["slalom", "rocket"]
	for k in 2:
		var b := Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, models[k])
		_root.add_child(b)
		b.position = Vector3((k - 0.5) * 0.95, 0, 0)
		Gear.set_mast_foot(b, 0.0 if k == 0 else 1.0)

func _scene_buoys() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.05, 0.25, 0.27, 0.75)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.1
	water.material_override = wm
	_root.add_child(water)
	var pr := Props.new()
	_root.add_child(pr)
	pr._danger_buoys()
	var bi := 0
	for d: Dictionary in pr._danger:
		var n: Node3D = d["node"]
		n.position = Vector3(-12.0 + bi * 4.4, 0, -5.0)
		n.rotation = Vector3.ZERO
		print("BUOY ", n.name)
		bi += 1
	pr.set_process(false)
	var yellow := Props._paint(Color(1.0, 0.76, 0.02), 0.42, 0.7, 3.0)
	var mesh := Props._pear_mesh()
	for k in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = yellow
		mi.position = Vector3(2.0 + k * 1.1, 0, 1.5 - k * 0.9)
		mi.rotation.y = k * 1.3
		_root.add_child(mi)
	pr._barges()
	var bk := 0
	for b: Dictionary in pr._barge:
		var bn: Node3D = b["node"]
		bn.position = Vector3(6.5, 0.0, 6.0 + bk * 30.0)
		bn.rotation = Vector3(0.0, 0.35, 0.0)
		bk += 1
	var race_script: GDScript = load("res://scripts/game/race.gd")
	var ym := Props._paint(Color(1.0, 0.82, 0.02), 0.16, 0.18, 5.0, 0.0)
	var k2 := 0
	for hw: Vector2 in [Vector2(0.75, 0.8), Vector2(0.58, 0.62)]:
		var rb := MeshInstance3D.new()
		rb.mesh = race_script.inflatable_mesh(hw.x, hw.y)
		rb.material_override = ym
		rb.position = Vector3(-1.0 + k2 * 2.2, hw.y - 0.3, 3.4 - k2 * 0.6)
		rb.rotation.y = 0.5 + k2 * 0.4
		rb.set_instance_shader_parameter("y_off", hw.y)
		_root.add_child(rb)
		k2 += 1
