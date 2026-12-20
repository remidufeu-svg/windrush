extends SceneTree
## Vue de dessus orthographique de Porz Gwenn (plan, sans perspective ni brouillard).
## xvfb-run godot --path . --script res://tools/porz_top.gd -- <fichier.png> [m_par_pixel]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/porz_top.png"
	var mpp := float(args[1]) if args.size() > 1 else 2.0
	var x0 := -1736.0
	var x1 := 1736.0
	var z0 := -2296.0
	var z1 := 1336.0
	var vp := SubViewport.new()
	vp.size = Vector2i(int((x1 - x0) / mpp), int((z1 - z0) / mpp))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.mesh_lod_threshold = 0.0
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var scn: Node3D = (load("res://maps/porz_gwenn/porz_gwenn.tscn") as PackedScene).instantiate()
	vp.add_child(scn)
	var we: WorldEnvironment = scn.get_node("Apercu_editeur/Ciel")
	var env: Environment = we.environment.duplicate()
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 6.0
	env.ssao_intensity = 2.5
	we.environment = env
	var sun: DirectionalLight3D = scn.get_node("Apercu_editeur/Soleil")
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 8000.0
	sun.rotation_degrees = Vector3(-35.0, 135.0, 0.0)   # soleil du nord-ouest : relief lisible
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = z1 - z0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 10.0
	cam.far = 6000.0
	scn.add_child(cam)
	cam.look_at_from_position(Vector3((x0 + x1) * 0.5, 3000.0, (z0 + z1) * 0.5), Vector3((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5), Vector3(0, 0, -1))
	cam.current = true
	for f in 12:
		await process_frame
	var img := vp.get_texture().get_image()
	img.save_png(out)
	print("vue de dessus ", img.get_size(), " -> ", out)
	quit()
