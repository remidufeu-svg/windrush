extends Node3D
## Planche de rendus du balisage : godot --path . res://tools/beacon_sheet.tscn -- <dossier> [export] [only=variant:mark]
## Écrit un PNG par balise (vue 3/4) ; avec "export" : gabarits UV (couleurs + fil de fer), GLB et OBJ.

const Kit := preload("res://scripts/world/beacon_kit.gd")
var _dir := ""
var _export := false
var _only := ""
var _vp: SubViewport
var _cam: Camera3D
var _root: Node3D

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "/tmp/beacons"
	_export = args.has("export")
	for a in args:
		if a.begins_with("only="):
			_only = a.substr(5)
	DirAccess.make_dir_recursive_absolute(_dir)
	get_window().size = Vector2i(480, 760)
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.32, 0.5, 0.78)
	psm.sky_horizon_color = Color(0.7, 0.8, 0.9)
	psm.ground_horizon_color = Color(0.45, 0.55, 0.62)
	psm.ground_bottom_color = Color(0.1, 0.2, 0.3)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	sea.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.05, 0.17, 0.27)
	sm.roughness = 0.18
	sea.material_override = sm
	add_child(sea)
	_cam = Camera3D.new()
	_cam.fov = 28.0
	add_child(_cam)
	_cam.current = true
	_root = Node3D.new()
	add_child(_root)
	await get_tree().process_frame
	await _run()
	get_tree().quit()

func _jobs() -> Array:
	var jobs: Array = []
	for mark in [Kit.Mark.DANGER, Kit.Mark.NORD, Kit.Mark.EST, Kit.Mark.SUD, Kit.Mark.OUEST, Kit.Mark.BABORD, Kit.Mark.TRIBORD]:
		for variant in [Kit.Variant.PERCHE, Kit.Variant.PETITE, Kit.Variant.GROSSE, Kit.Variant.ROCHER]:
			jobs.append([variant, mark])
	jobs.append([Kit.Variant.PETITE, Kit.Mark.EAUX_SAINES])
	jobs.append([Kit.Variant.PETITE, Kit.Mark.SPECIALE])
	return jobs

func _run() -> void:
	var report := []
	for j in _jobs():
		var variant: int = j[0]
		var mark: int = j[1]
		var nm := Kit.tex_name(variant, mark)
		if _only != "" and _only != nm:
			continue
		var t0 := Time.get_ticks_usec()
		var b := Kit.build(variant, mark, 4.0, true)
		var dt := (Time.get_ticks_usec() - t0) / 1000.0
		var mesh: ArrayMesh = b.mesh
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var mat := Kit.material(variant, mark, 1.0)
		mi.material_override = mat
		mi.set_instance_shader_parameter("glow", 0.0)
		_root.add_child(mi)
		var top := Kit.lamp_y(variant, mark) + 1.4
		var oy := 1.25 if variant == Kit.Variant.ROCHER and mark < Kit.Mark.EAUX_SAINES else 0.0
		mi.position.y = oy
		var h := top + oy
		var dist := h * 0.5 / tan(deg_to_rad(_cam.fov * 0.5)) * 1.25 + 2.0
		var ang := deg_to_rad(32.0)
		_cam.position = Vector3(sin(ang) * dist, h * 0.46 + 0.6, cos(ang) * dist)
		_cam.look_at(Vector3(0, h * 0.44, 0))
		for i in 4:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [_dir, nm])
		report.append("%s tris=%d dens=%.0f build=%.0fms lods=%d" % [nm, b.tris, b.density, dt, mesh.get_surface_count()])
		if _export:
			_export_one(variant, mark, nm)
		mi.queue_free()
		await get_tree().process_frame
	var f := FileAccess.open(_dir + "/rapport.txt", FileAccess.WRITE)
	f.store_string("\n".join(report))
	f.close()
	print("\n".join(report))

func _export_one(variant: int, mark: int, nm: String) -> void:
	DirAccess.make_dir_recursive_absolute(_dir + "/uv")
	DirAccess.make_dir_recursive_absolute(_dir + "/modeles")
	Kit.atlas_image(variant, mark, false).save_png("%s/uv/%s_couleurs.png" % [_dir, nm])
	Kit.atlas_image(variant, mark, true).save_png("%s/uv/%s_gabarit_uv.png" % [_dir, nm])
	var b := Kit.build(variant, mark, 4.0, false)
	# GLB
	var root := Node3D.new()
	root.name = nm
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = b.mesh
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	sm.roughness = 0.6
	mi.mesh.surface_set_material(0, sm)
	root.add_child(mi)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_scene(root, st)
	doc.write_to_filesystem(st, "%s/modeles/%s.glb" % [_dir, nm])
	root.free()
	# OBJ (groupes par pièce, V inversé, triangles en sens anti-horaire)
	var mb = b.mb
	var o := PackedStringArray()
	o.append("# WINDCHASERS balisage %s : unités = mètres, origine = ligne de flottaison (ou pied)" % nm)
	o.append("mtllib %s.mtl" % nm)
	for p in mb.v:
		o.append("v %.5f %.5f %.5f" % [p.x, p.y, p.z])
	for t in mb.uv:
		o.append("vt %.6f %.6f" % [t.x, 1.0 - t.y])
	for n in mb.n:
		o.append("vn %.4f %.4f %.4f" % [n.x, n.y, n.z])
	var gi := 0
	for part in mb.parts:
		gi += 1
		o.append("g %02d_%s" % [gi, part.name])
		o.append("usemtl atlas")
		for k in range(int(part["from"]), int(part["to"]), 3):
			var a: int = mb.idx[k] + 1
			var c2: int = mb.idx[k + 1] + 1
			var d: int = mb.idx[k + 2] + 1
			o.append("f %d/%d/%d %d/%d/%d %d/%d/%d" % [a, a, a, d, d, d, c2, c2, c2])
	var fo := FileAccess.open("%s/modeles/%s.obj" % [_dir, nm], FileAccess.WRITE)
	fo.store_string("\n".join(o))
	fo.close()
	var fm := FileAccess.open("%s/modeles/%s.mtl" % [_dir, nm], FileAccess.WRITE)
	fm.store_string("newmtl atlas\nKd 1 1 1\nmap_Kd ../uv/%s_couleurs.png\n" % nm)
	fm.close()
