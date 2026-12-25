extends Node
## Vignettes de la page TON MATÉRIEL : photos du matériel réel du joueur (couleurs et motifs de CUSTOM
## compris), prises une par une dans un petit studio caché. En attendant, l'image du SURF SHOP.
## Pas de class_name : const GearThumbs := preload("res://scripts/ui/gear_thumbs.gd").

signal ready_for(kind: String, model: String, tex: Texture2D)

const GearStage := preload("res://scripts/ui/gear_stage.gd")
const ShopModels := preload("res://scripts/ui/shop_models.gd")
const SailDesign := preload("res://scripts/player/sail_design.gd")
const SETTLE := 5              # images laissées à la voile et à son décor avant la photo
const SAIL_M2 := 6.3
const SHOP_DIR := "res://assets/ui/shop/"
const SHOP_BOARD := {"rocket": "board_rocket", "slalom": "board_slalom", "bernard": "board_bernard", "wave": "board_wave", "foil": "board_foil"}
const SHOP_SAIL := {"slalom": "sail_freeride", "rafale": "sail_slalom", "race": "sail_race", "foil": "sail_foil", "wave": "sail_wave"}
const SHOP_BOOM := {"alu": "boom_alu", "carbon": "boom_carbon", "pro": "boom_pro"}

var _vp: SubViewport
var _cam: Camera3D
var _queue: Array = []
var _tex := {}
var _obj: Node3D
var _wait := 0
var _busy := false


func setup(px: Vector2i) -> void:
	_vp = SubViewport.new()
	_vp.size = px * 2          # suréchantillonné : contours propres une fois réduit
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	GearStage.add_studio(_vp, false)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.position = Vector3(0, 0, 10)
	_vp.add_child(_cam)
	_cam.current = true


func ask(kind: String, model: String) -> void:
	_queue.append([kind, model])


func get_thumb(kind: String, model: String) -> Texture2D:
	var k := kind + "/" + model
	if _tex.has(k):
		return _tex[k]
	var path := SHOP_DIR + str(({"board": SHOP_BOARD, "sail": SHOP_SAIL, "boom": SHOP_BOOM}[kind] as Dictionary).get(model, "")) + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _process(dt: float) -> void:
	if _busy:
		return
	if _obj == null:
		if not _queue.is_empty():
			_build(str(_queue[0][0]), str(_queue[0][1]))
		return
	if _obj is SailRig:
		(_obj as SailRig).set_state(1.0, 0.1, 0.3, 0.3, 0.0, maxf(dt, 0.05))
	_wait -= 1
	if _wait <= 0:
		_busy = true
		_take()


func _build(kind: String, model: String) -> void:
	if kind == "board":
		_obj = Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, model, -1.0)
		Gear.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))
		_obj.rotation_degrees = Vector3(90, 0, 0)
	elif kind == "boom":
		_obj = Node3D.new()
		_vp.add_child(_obj)
		ShopModels.boom(_obj, SailDesign.boom(model))
	else:
		var rig := SailRig.new()
		rig.configure(SAIL_M2, 0.5, model, 0.5)
		rig.set_state(1.0, 0.1, 0.3, 0.3, 0.0, 0.0)
		rig.rotation_degrees = Vector3(0, -90, 0)
		_obj = rig
	if _obj.get_parent() == null:
		_vp.add_child(_obj)
	var bb := GearStage.bounds(_obj, Transform3D.IDENTITY)
	var c := bb.get_center()
	_obj.position -= Vector3(c.x, c.y, c.z)
	var asp := float(_vp.size.x) / float(_vp.size.y)
	_cam.size = maxf(bb.size.y, bb.size.x / asp) * 1.03
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_wait = SETTLE


func _take() -> void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img := _vp.get_texture().get_image()
	var item: Array = _queue.pop_front()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_obj.queue_free()
	_obj = null
	_busy = false
	if img == null or img.is_empty() or img.is_invisible():
		return
	img = img.get_region(img.get_used_rect())   # au ras de l'objet, comme les images de la boutique
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex["%s/%s" % item] = t
	ready_for.emit(str(item[0]), str(item[1]), t)
