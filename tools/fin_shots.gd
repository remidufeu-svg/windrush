extends Node
## Banc d'images des ailerons, sans la carte : les trois modèles seuls (deux faces, gros plan du talon) et montés sous
## les planches. environ 20 s.
##   godot --path . res://tools/fin_shots.tscn -- <dossier>
const ShopModels := preload("res://scripts/ui/shop_models.gd")
const GearS := preload("res://scripts/player/gear.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if not args.is_empty() else "user://"
	var vp := SubViewport.new()
	vp.size = Vector2i(1800, 1400)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	preload("res://scripts/ui/studio_light.gd").add(vp, Vector3(-30, 25, 0))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0, 0, 10)
	vp.add_child(cam)
	cam.current = true
	# [nom, angle, taille du cadre, centre]
	for v: Array in [["cote_a", -22.0, 0.66, Vector3(0, 0, 0)], ["cote_b", 158.0, 0.66, Vector3(0, 0, 0)], ["talon", -22.0, 0.15, Vector3(-0.27, 0.2, 0)],
			["pointe", -22.0, 0.2, Vector3(0, -0.2, 0)]]:
		var holder := Node3D.new()
		vp.add_child(holder)
		var x := -0.27
		for cm: float in [44.0, 36.0, 48.0]:
			var h := Node3D.new()
			holder.add_child(h)
			var mi := ShopModels.fin(h, cm)
			mi.position.y = 0.19
			h.basis = Basis(Vector3.UP, deg_to_rad(float(v[1])))
			h.position = Vector3(x, 0, 0)
			x += 0.27
		cam.size = v[2]
		cam.position = Vector3(0, 0, 10) + v[3]
		await _save(vp, dir.path_join("fin_%s.png" % v[0]))
		holder.queue_free()
		await get_tree().process_frame
	# sous la planche, vue de trois quarts arrière
	for b: Array in [["rocket", 44.0], ["slalom", 36.0], ["bernard", 48.0], ["wave", 44.0]]:
		var bd := GearS.build_board(Color(1.0, 0.42, 0.18), b[1], b[0], -1.0, GearS.FOIL_DEFAULT, false)
		vp.add_child(bd)
		bd.rotation_degrees = Vector3(0, -62, 0)
		bd.rotate_x(deg_to_rad(-28))
		cam.size = 0.75
		cam.position = Vector3(0, 0, 10) + bd.transform * Vector3(0, -0.12, 0.8) * Vector3(1, 1, 0)
		await _save(vp, dir.path_join("fin_board_%s.png" % b[0]))
		bd.queue_free()
		await get_tree().process_frame
	get_tree().quit()


func _save(vp: SubViewport, path: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)
