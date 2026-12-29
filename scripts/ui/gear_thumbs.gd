extends Node
## Vignettes de la page TON MATÉRIEL : photos du matériel réel du joueur (couleurs et motifs de CUSTOM
## compris), prises une par une dans un petit studio caché. En attendant, l'image du SURF SHOP.
## Pas de class_name : const GearThumbs := preload("res://scripts/ui/gear_thumbs.gd").

signal ready_for(kind: String, model: String, tex: Texture2D)

const GearStage := preload("res://scripts/ui/gear_stage.gd")
const StudioLight := preload("res://scripts/ui/studio_light.gd")
const ShopModels := preload("res://scripts/ui/shop_models.gd")
const SailDesign := preload("res://scripts/player/sail_design.gd")
const Custom := preload("res://scripts/core/custom.gd")
const Art := preload("res://scripts/ui/gear_widgets.gd").Art
## Photos gardées sur le disque d'une partie à l'autre. À augmenter si le modèle 3D d'un objet ou la lumière change.
const DIR := "user://vignettes"
const VERSION := 1
const SETTLE := 5              # images laissées à la voile et à son décor avant la photo
const SAIL_M2 := 6.3
const SHOP_DIR := "res://assets/ui/shop/"
const SHOP_BOARD := {"rocket": "board_rocket", "slalom": "board_slalom", "bernard": "board_bernard", "wave": "board_wave", "foil": "board_foil"}
const SHOP_SAIL := {"slalom": "sail_freeride", "rafale": "sail_slalom", "race": "sail_race", "foil": "sail_foil", "wave": "sail_wave"}
const SHOP_BOOM := {"alu": "boom_alu", "carbon": "boom_carbon", "pro": "boom_pro"}

## Image de la boutique par taille (clé de Settings) ; dans une même série, toutes sont à la même échelle.
const SHOP_SIZE := {"fin_cm": {36: "fin_brise", 40: "fin_babou", 44: "fin_babou", 48: "fin_large"},
	"foil_cm2": "foil_%d", "wing_foil_cm2": "wfoil_%d", "wing_m2": "wing_%d", "wing_board_l": "board_skywing_%d"}
static var _cut := {}          # images de la boutique rognées au ras de l'objet : nom -> Texture2D

var _vp: SubViewport
var _cam: Camera3D
var _queue: Array = []
static var _kept := {}         # vignettes déjà prises, gardées entre deux ouvertures : clé de _key -> Texture2D
static var _shop := {}         # images de la boutique gardées : chemin -> Texture2D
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
	StudioLight.add(_vp, Vector3(-30, 25, 0))   # presque de face : couleurs pleines même en petit
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.position = Vector3(0, 0, 10)
	_vp.add_child(_cam)
	_cam.current = true


func ask(kind: String, model: String) -> void:
	if not _kept.has(_key(kind, model)):
		_queue.append([kind, model])


## Photos encore à prendre.
func pending() -> int:
	return _queue.size()


func _prefix(kind: String, model: String) -> String:
	return "%s_%s_%dx%d_" % [kind, model, _vp.size.x, _vp.size.y]


func _file(kind: String, model: String, key: String) -> String:
	return "%s/%s%s.bin" % [DIR, _prefix(kind, model), ("%d|%s" % [VERSION, key]).md5_text()]


static func _read(path: String) -> Image:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if FileAccess.file_exists(path) else null
	if f == null:
		return null
	var w := f.get_32()
	var h := f.get_32()
	if w < 1 or h < 1 or w > 4096 or h > 4096:
		return null
	var data := f.get_buffer(w * h * 4)
	if data.size() != w * h * 4:
		return null
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	return img


## Une seule photo par objet et par taille d'écran sur le disque : l'ancienne est effacée.
func _write(kind: String, model: String, key: String, img: Image) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for n in DirAccess.get_files_at(DIR):
		if n.begins_with(_prefix(kind, model)):
			DirAccess.remove_absolute(DIR.path_join(n))
	var f := FileAccess.open_compressed(_file(kind, model, key), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	var raw := img.duplicate() as Image
	raw.clear_mipmaps()
	raw.convert(Image.FORMAT_RGBA8)
	f.store_32(raw.get_width())
	f.store_32(raw.get_height())
	f.store_buffer(raw.get_data())


## Une vignette reste bonne tant que la taille et les couleurs de l'objet ne changent pas.
func _key(kind: String, model: String) -> String:
	var look := ""
	if kind == "sail":
		look = str(SailDesign.player(model))   # chaque voile a son décor, et porte le wishbone équipé
	elif kind == "boom":
		look = str(SailDesign.boom(model))
	else:
		for s: String in ["board", "deck_" + model, model]:
			look += str(Custom.section(s))
	return "%s/%s|%s|%s" % [kind, model, _vp.size, look.md5_text()]


## Un seul look par objet en mémoire.
func _keep(kind: String, model: String, t: Texture2D) -> void:
	for k: String in _kept.keys():
		if k.begins_with("%s/%s|" % [kind, model]):
			Art.forget(_kept[k])
			_kept.erase(k)
	_kept[_key(kind, model)] = t


func get_thumb(kind: String, model: String) -> Texture2D:
	var k := _key(kind, model)
	if _kept.has(k):
		return _kept[k]
	var img := _read(_file(kind, model, k))
	if img != null:
		_install(kind, model, img)
		return _kept[k]
	var path := SHOP_DIR + str(({"board": SHOP_BOARD, "sail": SHOP_SAIL, "boom": SHOP_BOOM}[kind] as Dictionary).get(model, "")) + ".png"
	if not _shop.has(path):
		_shop[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _shop[path]


func _install(kind: String, model: String, img: Image) -> Texture2D:
	var t := ImageTexture.create_from_image(img)
	Art.prepare(t, img)
	_keep(kind, model, t)
	return t


## [image rognée, dimensions relatives] d'une taille d'aileron, de foil, de wing ou de planche de wing.
static func size_pic(key: String, v: float) -> Array:
	var n := roundi(v)
	var f = SHOP_SIZE.get(key, "")
	var id: String = str(f.get(n, "")) if f is Dictionary else str(f) % n
	if not _cut.has(id):
		var path := SHOP_DIR + id + ".png"
		if not ResourceLoader.exists(path):
			return [null, Vector2.ONE]
		var img := (load(path) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img = img.get_region(img.get_used_rect())
		img.generate_mipmaps()
		_cut[id] = ImageTexture.create_from_image(img)
		Art.prepare(_cut[id], img)
	var t: Texture2D = _cut[id]
	# le 40 cm et le 44 cm partagent la photo du 44
	return [t, t.get_size() * (40.0 / 44.0 if key == "fin_cm" and n == 40 else 1.0)]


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
		StudioLight.sail(rig)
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
	var t := _install(str(item[0]), str(item[1]), img)
	_write(str(item[0]), str(item[1]), _key(str(item[0]), str(item[1])), img)
	ready_for.emit(str(item[0]), str(item[1]), t)
