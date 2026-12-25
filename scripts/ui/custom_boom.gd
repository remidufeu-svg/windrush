extends VBoxContainer
## Onglet WISHBONE de la page CUSTOM (remi 25 déc. : le wishbone est un objet à part de la voile).
## Chaque wishbone possédé a ses propres couleurs, sauvées tout de suite (SailDesign.save_boom) ; le gréement
## du joueur suit en direct. Depuis MY RACK (set_space), un seul wishbone ; depuis CUSTOM, un bouton par modèle.
## Pas de class_name : chargé par load() depuis custom_page.gd.

const SailDesign := preload("res://scripts/player/sail_design.gd")
const Custom := preload("res://scripts/core/custom.gd")
const CustomBoard := preload("res://scripts/ui/custom_board.gd")
const ShopModels := preload("res://scripts/ui/shop_models.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const Shop := preload("res://scripts/core/shop.gd")
const PAGE_PATH := "res://scripts/ui/custom_page.gd"
## Réglages : [titre, clé du design, carbone au choix]
const ROWS := [["TUBE", "boom", true], ["POIGNÉES", "boom_grip", false], ["MARQUAGES", "boom_print", false]]

var _s := 1.0
var _model := "alu"
var _models_box: HBoxContainer
var _model_btns := {}      # modèle -> Button
var _swatches: Array = []
var _preview: Control


func build(s: float) -> void:
	_s = s
	add_theme_constant_override("separation", roundi(16.0 * s))
	_preview = _BoomPreview.new()
	_preview.top_level = true
	_preview.set("model", _model)
	add_child(_preview)
	_models_box = HBoxContainer.new()
	_models_box.add_theme_constant_override("separation", roundi(6.0 * s))
	add_child(_models_box)
	for i in SailDesign.BOOM_IDS.size():
		var id := str(SailDesign.BOOM_IDS[i])
		var b := _button(_models_box, str(SailDesign.BOOM_MODELS[i]), func() -> void: _set_model(id))
		b.toggle_mode = true
		_model_btns[id] = b
	var swatches: Script = (load(PAGE_PATH) as Script).get("_Swatches")
	for row: Array in ROWS:
		var cap := Label.new()
		cap.text = str(row[0])
		cap.theme_type_variation = "CapsLabel"
		add_child(cap)
		var sw = swatches.new()
		sw.key = str(row[1])
		sw.carbon = bool(row[2])
		sw.sc = s
		sw.picked.connect(_on_picked)
		add_child(sw)
		_swatches.append(sw)
	var reset := _button(self, "Réinitialiser", func() -> void: SailDesign.save_boom(_model, SailDesign.DEFAULT); refresh())
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	visibility_changed.connect(func() -> void: _preview.visible = is_visible_in_tree())
	_preview.visible = false
	set_space("")


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 38.0 * _s)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## Espace d'un wishbone de MY RACK ("" = page CUSTOM : choix parmi les wishbones possédés).
func set_space(model: String) -> void:
	_models_box.visible = model == ""
	var owned: Array = Shop.owned_models("boom_model")
	for id: String in _model_btns:
		(_model_btns[id] as Button).visible = owned.has(id)
	_set_model(model if model != "" else SailDesign.boom_id())


func _set_model(id: String) -> void:
	_model = id
	_preview.set("model", id)
	refresh()


func _on_picked(key: String, value: String) -> void:
	UI_SFX.play("click")
	var d := SailDesign.boom(_model)
	d[key] = value
	SailDesign.save_boom(_model, d)
	refresh()


## Relit la sauvegarde.
func refresh() -> void:
	var d := SailDesign.boom(_model)
	for id: String in _model_btns:
		(_model_btns[id] as Button).set_pressed_no_signal(id == _model)
	for sw in _swatches:
		sw.value = str(d[sw.key])
		sw.queue_redraw()
	if _preview.is_node_ready():
		_preview.call("rebuild")


## Aperçu 3D : celui des planches (glisser pour tourner), avec le wishbone seul.
class _BoomPreview extends CustomBoard._BoardPreview:
	func rebuild() -> void:
		_dirty = false
		if _board != null:
			_board.queue_free()
		_board = ShopModels.boom(_pivot, SailDesign.boom(model))
