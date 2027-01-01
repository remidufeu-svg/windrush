extends Node
## Images de cartes de la SURF SHOP pour les wishbones et les ailerons, sur fond transparent, avec leur
## version verrouillée (bleu monochrome).
##   godot --path . res://tools/shop_part_images.tscn -- <dossier, par défaut assets/ui/shop>
const Shop := preload("res://scripts/core/shop.gd")
const ShopModels := preload("res://scripts/ui/shop_models.gd")
const GearStage := preload("res://scripts/ui/gear_stage.gd")
const LOCK := Color(0.30, 0.52, 0.85)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://assets/ui/shop")
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 1400)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	preload("res://scripts/ui/studio_light.gd").add(vp, Vector3(-30, 25, 0))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0, 0, 10)
	vp.add_child(cam)
	cam.current = true
	for it in Shop.items("boom") + Shop.items("fin"):
		var holder := Node3D.new()
		vp.add_child(holder)
		ShopModels.build(it, holder)
		if str(it.cat) == "boom":
			# couché, tête à gauche, légèrement basculé pour montrer l'épaisseur
			holder.basis = Basis.from_euler(Vector3(deg_to_rad(-25.0), 0.0, 0.0)) * Basis(Vector3.BACK, PI * 0.5)
		else:
			holder.basis = Basis.from_euler(Vector3(0.0, deg_to_rad(-25.0), 0.0))
		var bb := GearStage.bounds(holder, Transform3D.IDENTITY)
		holder.position -= bb.get_center()
		# les ailerons gardent leur taille relative (48 cm et son talon = plein cadre)
		cam.size = maxf(bb.size.x, bb.size.y) * 1.05 if str(it.cat) == "boom" else 0.57
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var r := img.get_used_rect()
		if str(it.cat) == "fin":
			r = Rect2i(r.position.x, 0, r.size.x, img.get_height())   # même cadre : un petit aileron paraît petit
		img = img.get_region(r)
		img.resize(roundi(img.get_width() * 0.5), roundi(img.get_height() * 0.5), Image.INTERPOLATE_LANCZOS)
		img.save_png(dir.path_join("%s.png" % it.id))
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				var l := 0.12 + 0.5 * c.get_luminance()
				img.set_pixel(x, y, Color(l * LOCK.r, l * LOCK.g, l * LOCK.b, c.a))
		img.save_png(dir.path_join("%s_lock.png" % it.id))
		holder.queue_free()
	get_tree().quit()
