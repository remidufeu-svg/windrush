extends Node
## Images détourées des planches et des voiles pour les cartes du SURF SHOP : mêmes modèles, même décor que la
## fiche, lumière de TON MATÉRIEL. Les photos de la première rangée viennent de tools/shop_shots_list.gd.
##   godot --path . res://tools/shop_closeups.tscn -- [dossier, par défaut assets/ui/shop]
const Shop := preload("res://scripts/core/shop.gd")
const ShopPopup := preload("res://scripts/ui/shop_popup.gd")
const StudioLight := preload("res://scripts/ui/studio_light.gd")
const GearStage := preload("res://scripts/ui/gear_stage.gd")

const LOCK := Color(0.30, 0.52, 0.85)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://assets/ui/shop")
	DirAccess.make_dir_recursive_absolute(dir)
	for it: Dictionary in Shop.ITEMS:
		var id := str(it.id)
		if id.begins_with("sail_") or id.begins_with("board_"):
			await _card(id, dir)
	get_tree().quit()


func _studio(px: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = px
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	return vp


func _item(id: String, vp: SubViewport) -> Node3D:
	var holder := Node3D.new()
	vp.add_child(holder)
	var pop: Control = ShopPopup.new()
	pop.call("_build_item", id, holder, ShopPopup._info_of(id))
	pop.free()
	return holder


func _grab(vp: SubViewport) -> Image:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()


## Image de carte : de face, au ras de l'objet, et sa version verrouillée (bleu monochrome).
func _card(id: String, dir: String) -> void:
	var vp := _studio(Vector2i(1200, 2000))
	StudioLight.add(vp, Vector3(-30, 25, 0))
	var holder := _item(id, vp)
	if id.begins_with("board_"):
		holder.rotation_degrees = Vector3(90, 0, 0)
	var bb := GearStage.bounds(holder, Transform3D.IDENTITY)
	holder.position -= bb.get_center()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0, 0, 10)
	cam.size = maxf(bb.size.y, bb.size.x * 2000.0 / 1200.0) * 1.03
	vp.add_child(cam)
	cam.current = true
	var img: Image = await _grab(vp)
	img = img.get_region(img.get_used_rect())
	img.resize(roundi(img.get_width() * 1000.0 / img.get_height()), 1000, Image.INTERPOLATE_LANCZOS)
	img.save_png(dir.path_join(id + ".png"))
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var l := 0.12 + 0.5 * c.get_luminance()
			img.set_pixel(x, y, Color(l * LOCK.r, l * LOCK.g, l * LOCK.b, c.a))
	img.save_png(dir.path_join(id + "_lock.png"))
	vp.queue_free()
