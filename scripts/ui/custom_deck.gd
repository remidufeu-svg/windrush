extends VBoxContainer
## Onglet PLANCHE de la page CUSTOM : couleurs des planches BABOU SLALOM, BABOU STARSHIPS et
## BERNARD SLALOM (remi 25 déc.). Pont, carène, pads et patch des straps, sauvés tout de suite
## (scripts/player/deck_design.gd) ; les planches déjà en scène suivent en direct.
## set_space choisit la planche à montrer.
## Aperçu 3D à droite : celui de la planche de vague (custom_board.gd).
## Pas de class_name : chargé par load() depuis custom_page.gd.

const DeckDesign := preload("res://scripts/player/deck_design.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const CustomBoard := preload("res://scripts/ui/custom_board.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const Shop := preload("res://scripts/core/shop.gd")
const PAGE_PATH := "res://scripts/ui/custom_page.gd"

const NAMES := {"slalom": "BABOU SLALOM", "rocket": "BABOU STARSHIPS", "bernard": "BERNARD SLALOM"}
## Réglages par sous-onglet (pont, carène, pads et straps) : [titre, clé]. Les zones du pont
## portent le nom de ce qu'elles couvrent sur chaque livrée.
const DECK_ROWS := {
	"slalom": [["NEZ", "deck_a"], ["BANDE DU MILIEU", "deck_b"], ["ARRIÈRE", "deck_c"],
		["LISERÉS ET HEXAGONES", "accent"], ["LETTRAGE", "logo"]],
	"rocket": [["NEZ", "deck_a"], ["BANDES", "deck_b"], ["ARRIÈRE", "deck_c"],
		["LISERÉS ET HEXAGONES", "accent"], ["LETTRAGE", "logo"]],
	"bernard": [["PEINTURE CLAIRE", "deck_a"], ["PEINTURE FONCÉE", "deck_c"], ["CARBONE", "deck_b"],
		["LISERÉS ET COURBES", "accent"], ["LETTRAGE", "logo"]],
}
const BOTTOM_ROWS := [["COULEUR DE LA CARÈNE", "bottom"], ["LETTRAGE DE LA CARÈNE", "bottom_logo"]]
const PAD_ROWS := [["PADS AVANT", "pad"], ["PAD ARRIÈRE", "pad2"], ["PATCH DES STRAPS", "strap"]]
## Réglages du mode BASIQUE (le reste n'apparaît qu'en AVANCÉ).
const BASIC := ["deck_a", "deck_c", "bottom", "pad"]

var _s := 1.0
var _model := "slalom"
var _d: Dictionary = {}
var _sub := 0
var _advanced := false
var _models_box: Control
var _model_btns := {}      # modèle -> Button
var _name_lbl: Label
var _sub_btns: Array[Button] = []
var _boxes: Array[VBoxContainer] = []
var _styles: Control
var _swatches: Array = []
var _preview: Control


func build(s: float) -> void:
	for c in get_children():
		c.queue_free()
	_s = s
	_model_btns.clear()
	_sub_btns.clear()
	_boxes.clear()
	add_theme_constant_override("separation", roundi(_p(10)))
	_preview = CustomBoard._BoardPreview.new()
	_preview.top_level = true
	_preview.set("model", _model)
	add_child(_preview)

	_models_box = _hbox(self)
	for m: String in DeckDesign.MODELS:
		_model_btns[m] = _toggle(_models_box, str(NAMES[m]), func() -> void: set_model(m))
	_name_lbl = _caps("")
	add_child(_name_lbl)
	var subs := _hbox(self)
	_page().call("adv", subs)
	for i in 3:
		_sub_btns.append(_toggle(subs, ["Pont", "Carène", "Pads et straps"][i], func() -> void: _set_sub(i)))
	PadUi.tab_row(subs, _sub_btns, func() -> int: return _sub, _set_sub)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	for i in 3:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", roundi(_p(8)))
		stack.add_child(v)
		_boxes.append(v)

	add_child(_caps("STYLES"))
	_styles = HFlowContainer.new()
	_styles.add_theme_constant_override("h_separation", roundi(_p(6)))
	_styles.add_theme_constant_override("v_separation", roundi(_p(6)))
	add_child(_styles)
	visibility_changed.connect(func() -> void: _preview.visible = is_visible_in_tree())
	_preview.visible = false
	set_model(_model)


## Rafraîchit depuis la sauvegarde (à l'ouverture de la page).
func refresh() -> void:
	set_model(_model)


## Planche à montrer ("" : aucune choisie, un bouton par planche possédée).
func set_space(model: String) -> void:
	_models_box.visible = model == ""
	var owned: Array = Shop.owned_models("board_model")
	for m: String in _model_btns:
		(_model_btns[m] as Button).visible = owned.has(m)
	if model == "" and not owned.has(_model):
		for m: String in _model_btns:
			if owned.has(m):
				model = m
				break
	set_model(model if model != "" else _model)


func set_model(model: String) -> void:
	_model = model
	_d = DeckDesign.player(model)
	_name_lbl.text = str(NAMES[model])
	_name_lbl.visible = not _models_box.visible
	for m: String in _model_btns:
		(_model_btns[m] as Button).set_pressed_no_signal(m == model)
	_swatches.clear()
	var rows := [DECK_ROWS[model], BOTTOM_ROWS, PAD_ROWS]
	for i in _boxes.size():
		_clear(_boxes[i])
		for row: Array in rows[i]:
			_swatch_row(_boxes[i], str(row[0]), str(row[1]))
	_clear(_styles)
	for i in DeckDesign.PRESETS.size():
		var b := _small(str(DeckDesign.PRESETS[i][0]), func() -> void: _set_all(DeckDesign.preset(_model, i)))
		if i > 0:
			Shop.lock_style_button(b, DeckDesign.PRESETS[i][1])
	_small("Aléatoire", _random)
	SetupPanel.upper_buttons(self)
	if str(_preview.get("model")) != model:
		_preview.set("model", model)
	if _preview.is_node_ready():
		_preview.call("rebuild")
	set_advanced(_advanced)
	_sync()


## Mode BASIQUE : pas de sous-onglets, les réglages principaux en une liste ; AVANCÉ : tout.
func set_advanced(on: bool) -> void:
	_advanced = on
	if on:
		_set_sub(_sub)
		return
	for b in _boxes:
		b.visible = true
	_preview.call("show_side", false)


func _set_sub(i: int) -> void:
	_sub = i
	for k in _boxes.size():
		_sub_btns[k].set_pressed_no_signal(k == i)
		_boxes[k].visible = k == i
	_preview.call("show_side", i == 1)


func _swatch_row(v: VBoxContainer, title: String, key: String) -> void:
	var cap := _caps(title)
	v.add_child(cap)
	var sw = _page().get("_Swatches").new()
	if not BASIC.has(key):
		_page().call("adv", cap)
		_page().call("adv", sw)
	sw.key = key
	sw.sc = _s
	sw.picked.connect(func(k: String, val: String) -> void:
		UI_SFX.play("click")
		_preview.call("show_side", k.begins_with("bottom"))
		_d[k] = val
		_set_all(_d))
	v.add_child(sw)
	_swatches.append(sw)


func _set_all(d: Dictionary) -> void:
	DeckDesign.save_player(_model, d)
	_d = DeckDesign.player(_model)
	_sync()


## Couleurs au hasard parmi celles débloquées, lettrage lisible sur le nez et sur la carène.
func _random() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var d := {}
	for k in _d:
		d[k] = Shop.random_hex(rng)
	d["logo"] = _ink_on(d["deck_a"])
	d["bottom_logo"] = _ink_on(d["bottom"])
	_set_all(d)


static func _ink_on(hex: String) -> String:
	return "141619" if Color.html(hex).get_luminance() > 0.45 else "f2f4f5"


func _sync() -> void:
	for sw in _swatches:
		sw.value = str(_d.get(sw.key, ""))
		sw.queue_redraw()


# --- Petits éléments ------------------------------------------------------------------

func _p(v: float) -> float:
	return v * _s


func _page() -> Script:
	return load(PAGE_PATH)


static func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _hbox(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(6)))
	parent.add_child(h)
	return h


func _caps(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "CapsLabel"
	return l


func _toggle(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, _p(38))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _small(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _p(38))
	b.pressed.connect(cb)
	_styles.add_child(b)
	return b
