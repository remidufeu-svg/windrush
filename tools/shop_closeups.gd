extends Node
## Gros plans de la SÉLECTION du SURF SHOP (remi 26 déc.) : planches, voiles, foils et wings vus de près, un
## angle différent par objet, fond transparent, lumière de TON MATÉRIEL. Sujet à droite, texte de la carte à gauche.
## Refait aussi les images des cartes (cards) : mêmes modèles, même décor que la fiche, même lumière.
##   godot --path . res://tools/shop_closeups.tscn -- <dossier, par défaut assets/ui/shop/gros> [ids...]
##   godot --path . res://tools/shop_closeups.tscn -- <dossier, assets/ui/shop> cards
const Shop := preload("res://scripts/core/shop.gd")
const ShopPopup := preload("res://scripts/ui/shop_popup.gd")
const StudioLight := preload("res://scripts/ui/studio_light.gd")
const GearStage := preload("res://scripts/ui/gear_stage.gd")

const LOCK := Color(0.30, 0.52, 0.85)
const PX := Vector2i(2000, 1000)
const OUT := Vector2i(1400, 700)
## Point visé (0 à 1 dans la boîte de l'objet), cap et hauteur de la caméra (degrés), distance en part de la
## plus grande dimension, champ, inclinaison. Planche : nez vers -Z, pont vers +Y. Voile : à plat face à +Z, mât vertical.
const SHOTS := {
	"board_rocket": [Vector3(0.45, 0.6, 0.17), 205.0, 36.0, 0.34, 34.0, -10.0],
	"board_slalom": [Vector3(0.5, 0.6, 0.82), 28.0, 34.0, 0.3, 34.0, 10.0],
	"board_bernard": [Vector3(0.5, 0.6, 0.2), 150.0, 34.0, 0.26, 38.0, 4.0],
	"board_wave": [Vector3(0.5, 0.6, 0.72), 330.0, 48.0, 0.32, 34.0, -22.0],
	"board_foil": [Vector3(0.5, 0.92, 0.72), 40.0, 24.0, 0.38, 36.0, 0.0],
	"wboard_skywing": [Vector3(0.5, 0.95, 0.4), 200.0, 34.0, 0.36, 36.0, -14.0],
	"sail_freeride": [Vector3(0.55, 0.76, 0.5), 28.0, -20.0, 0.29, 40.0, -6.0],
	"sail_slalom": [Vector3(0.6, 0.36, 0.5), -32.0, 8.0, 0.29, 38.0, 8.0],
	"sail_race": [Vector3(0.55, 0.42, 0.5), -36.0, -14.0, 0.29, 40.0, -10.0],
	"sail_foil": [Vector3(0.5, 0.64, 0.5), 32.0, 10.0, 0.28, 40.0, 14.0],
	"sail_wave": [Vector3(0.55, 0.4, 0.5), 25.0, 14.0, 0.3, 38.0, 10.0],
	"foil_babou": [Vector3(0.5, 0.04, 0.1), 205.0, 52.0, 0.3, 36.0, -14.0],
	"foil_speed": [Vector3(0.5, 0.04, 0.1), 150.0, 40.0, 0.3, 38.0, 16.0],
	"wfoil_skywing": [Vector3(0.5, 0.04, 0.12), 215.0, 34.0, 0.37, 36.0, 10.0],
	"wfoil_speed": [Vector3(0.5, 0.04, 0.12), 160.0, 48.0, 0.36, 38.0, -12.0],
	"wing_shotsail": [Vector3(0.5, 0.45, 0.5), 28.0, -18.0, 0.36, 38.0, -10.0],
	"wing_pro": [Vector3(0.17, 0.5, 0.5), 30.0, 42.0, 0.36, 38.0, 14.0],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://assets/ui/shop/gros")
	DirAccess.make_dir_recursive_absolute(dir)
	if args.size() > 1 and args[1] == "cards":
		for id: String in SHOTS:
			if id.begins_with("sail_") or id.begins_with("board_"):
				await _card(id, dir)
		get_tree().quit()
		return
	for id: String in (args.slice(1) if args.size() > 1 else SHOTS.keys()):
		await _shot(id, dir)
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


func _shot(id: String, dir: String) -> void:
	var sh: Array = SHOTS[id]
	var vp := _studio(PX)
	var holder := _item(id, vp)
	var bb := GearStage.bounds(holder, Transform3D.IDENTITY)
	var big := maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	var at := bb.position + bb.size * (sh[0] as Vector3)
	var b := Basis.from_euler(Vector3(deg_to_rad(-float(sh[2])), deg_to_rad(float(sh[1])), 0.0))
	var dist := big * float(sh[3])
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.fov = float(sh[4])
	cam.near = 0.02
	cam.basis = b * Basis(Vector3.BACK, deg_to_rad(float(sh[5])))
	cam.position = at + b.z * dist
	# sujet au tiers droit
	cam.position -= cam.basis.x * dist * tan(deg_to_rad(cam.fov * 0.5)) * 2.0 * 0.22 * float(PX.x) / float(PX.y)
	cam.current = true
	var key := StudioLight.add(vp, Vector3.ZERO)
	key.basis = Basis.from_euler(Vector3(deg_to_rad(-float(sh[2]) - 28.0), deg_to_rad(float(sh[1]) + 24.0), 0.0))
	var img: Image = await _grab(vp)
	img.resize(OUT.x, OUT.y, Image.INTERPOLATE_LANCZOS)
	img.save_webp(dir.path_join(id + ".webp"), true, 0.9)
	vp.queue_free()
