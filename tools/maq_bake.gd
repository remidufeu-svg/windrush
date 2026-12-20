extends SceneTree
## Rendu maquette de Port Gwen : perspective serrée, sans brouillard, eau stylisée.
## xvfb-run godot --path . --script res://tools/maq_bake.gd -- <prefixe> w h  nom:pitch:fov:dist:tx:tz ...

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var prefix: String = a[0]
	var w := int(a[1])
	var h := int(a[2])
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.mesh_lod_threshold = 0.0
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var ps := load("res://maps/porz_gwenn/porz_gwenn.tscn") as PackedScene
	if ps == null:
		print("SCENE NULL")
		quit()
		return
	var scn: Node3D = ps.instantiate()
	vp.add_child(scn)
	scn.scale.y = float(OS.get_environment("MAQ_YS")) if OS.get_environment("MAQ_YS") != "" else 1.0
	var we: WorldEnvironment = scn.get_node("Apercu_editeur/Ciel")
	var env: Environment = we.environment.duplicate()
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.98
	env.ssao_enabled = true
	env.ssao_radius = 6.0
	env.ssao_intensity = 2.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.08
	we.environment = env
	var sun: DirectionalLight3D = scn.get_node("Apercu_editeur/Soleil")
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 12000.0
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.25
	sun.rotation_degrees = Vector3(-29.0, 150.0, 0.0)
	var water: MeshInstance3D = scn.get_node("Apercu_editeur/Eau")
	var wm := ShaderMaterial.new()
	wm.shader = load("res://shaders/map_water.gdshader")
	water.material_override = wm
	var cam := Camera3D.new()
	cam.near = 100.0
	cam.far = 30000.0
	vp.add_child(cam)
	cam.current = true
	for i in range(3, a.size()):
		var v: PackedStringArray = a[i].split(":")
		var pitch := deg_to_rad(float(v[1]))
		var dist := float(v[3])
		var tgt := Vector3(float(v[4]), 0.0, float(v[5]))
		cam.fov = float(v[2])
		cam.look_at_from_position(tgt + Vector3(0.0, sin(pitch), cos(pitch)) * dist, tgt, Vector3.UP)
		for f in 10:
			await process_frame
		var img := vp.get_texture().get_image()
		if prefix.ends_with("/final_"):
			img.save_jpg(prefix + v[0] + ".jpg", 0.92)
		else:
			img.save_png(prefix + v[0] + ".png")
		print("OK ", v[0], " ", img.get_size())
	quit()
