extends Control
## Page CUSTOM de l'accueil (menu.gd, Page.CUSTOM) : personnalisation du joueur.
## Onglets VOILE (motif, couleurs, gréement, détails, numéro) et RIDER (scripts/ui/custom_rider.gd,
## ajouté seulement s'il existe). Chaque choix est sauvé tout de suite (Custom, une section par voile) ;
## le gréement du joueur et l'aperçu 3D à droite suivent en direct.
## Pas de class_name : const CustomPage = preload("res://scripts/ui/custom_page.gd").

signal back

const SailDesign := preload("res://scripts/player/sail_design.gd")
const Custom := preload("res://scripts/core/custom.gd")
const SH_THUMB := preload("res://shaders/sail_thumb.gdshader")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const RIDER_PATH := "res://scripts/ui/custom_rider.gd"
const BOARD_PATH := "res://scripts/ui/custom_board.gd"   # onglet PLANCHE (fil planche de vague)
const FOIL_PATH := "res://scripts/ui/custom_foil.gd"
const DECK_PATH := "res://scripts/ui/custom_deck.gd"     # onglet PLANCHE (slalom et freeride)
## Espaces de MY RACK des planches de slalom et freeride : id -> modèle. Un seul onglet (6) pour les trois.
const DECK_TABS := {6: "slalom", 7: "rocket", 8: "bernard"}
const BOOM_PATH := "res://scripts/ui/custom_boom.gd"     # onglet WISHBONE (objet à part de la voile)
## Espaces de MY RACK des wishbones : id -> modèle. Un seul onglet (9) pour les trois.
const BOOM_TABS := {9: "alu", 10: "carbon", 11: "pro"}
const SHOP_PATH := "res://scripts/ui/custom_shop.gd"     # onglet BOUTIQUE (niveau, FINS, achats) # BOUTIQUE
const Shop := preload("res://scripts/core/shop.gd")
const WING_PATH := "res://scripts/ui/custom_wing.gd"     # onglet WING (wing SHOTSAIL du mode WINGFOIL)

var _s := 1.0
var _d: Dictionary = {}
var _model := "slalom"     # voile en cours de personnalisation : celle qui est équipée
var _sail_lbl: Label       # son nom (page CUSTOM complète ; dans un espace, il est dans le titre)
var _tab := 0            # 0 voile, 1 rider, 2 foil, 3 wave
var _tab_ids: Array[int] = []
var _foil: Control
var _foil_prev: Control
var _sub := 0            # voile : 0 couleurs, 1 gréement, 2 détails
var _tab_btns: Array[Button] = []
var _tabs_box: Control     # rangée d'onglets (cachée dans l'espace de personnalisation)
var _title_lbl: Label
var _space := -1           # >= 0 : espace de personnalisation d'un objet de MY RACK (un seul onglet, sans barre)
var _sub_btns: Array[Button] = []
var _mode_btns: Array[Button] = []
var _sail_subs: Control

## Mode BASIQUE / AVANCÉ commun à tous les onglets (remi 14 déc.) : en basique, chaque onglet
## ne montre que ses 2 à 4 réglages principaux ; AVANCÉ ajoute les détails. Un onglet marque
## ses éléments avancés avec CustomPage.adv(node) (meta "rc_adv", visible seulement en avancé)
## et peut avoir set_advanced(on) s'il doit réorganiser autre chose (sous-onglets...).
## Choix sauvé dans Custom, section "ui", clé "advanced".
static var advanced := false
static var _adv_loaded := false
var _sail_root: Control
var _sub_boxes: Array[Control] = []
var _rider: Control
var _rider_prev: Control   # aperçu 3D du perso (onglet RIDER)
var _board: Control   # onglet WAVE (fil planche de vague)
var _boom: Control    # onglet WISHBONE
var _deck: Control    # onglet PLANCHE (slalom, starships, bernard)
var _wing: Control
var _shop: Control
var _wing_prev: Control
var _preview: Control
var _swatches: Array = []      # [_Swatches]
var _tiles: Array = []         # [_PatternTile]
var _segs := {}                # clé -> Array[Button]
var _num_toggle: CheckButton
var _country_lbl: Label
var _num_edit: LineEdit
var _num_line: Control


func build(s: float) -> void:
	for c in get_children():
		c.queue_free()
	_s = s
	_load_sail()
	_tab_btns.clear()
	_tab_ids.clear()
	_foil = null
	_foil_prev = null
	_rider_prev = null
	_wing = null
	_wing_prev = null
	_shop = null
	_sub_btns.clear()
	_sub_boxes.clear()
	_swatches.clear()
	_tiles.clear()
	_segs.clear()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := UITheme.make(s)
	SetupPanel._whiten(th, s)
	GameMenu._whiten_menu(th, s)
	_style_line_edit(th, s)
	theme = th

	# aperçu 3D (moitié droite)
	_preview = _Preview.new()
	_preview.anchor_left = 0.46
	_preview.anchor_right = 1.0
	_preview.anchor_top = 0.0
	_preview.anchor_bottom = 1.0
	add_child(_preview)

	# colonne gauche
	var col := VBoxContainer.new()
	col.anchor_top = 0.0
	col.anchor_bottom = 1.0
	col.offset_left = _p(110)
	col.offset_right = _p(110) + _p(660)
	col.offset_top = _p(BackArrow.CONTENT_Y)
	col.offset_bottom = -_p(48)
	col.add_theme_constant_override("separation", roundi(_p(18)))
	add_child(col)
	_title_lbl = _label("CUSTOM", "HeaderLabel")
	BackArrow.place_title(_title_lbl, _s)
	add_child(_title_lbl)
	BackArrow.attach(self, _s, func() -> void: back.emit())
	if not _adv_loaded:
		_adv_loaded = true
		advanced = bool(Custom.get_v("ui", "advanced", false))
	_mode_btns.clear()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", roundi(_p(18)))
	col.add_child(tabs)
	_tabs_box = tabs
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", roundi(_p(16)))
	for i in 2:
		var on := i == 1
		_mode_btns.append(_toggle(modes, ["Basique", "Avancé"][i], func() -> void: _set_advanced(on)))
	var shop_ok := false   # la boutique est la page SURF SHOP (surf_shop.gd)
	if shop_ok:
		_tab_btns.append(_toggle(tabs, "Boutique", func() -> void: _set_tab(5), "BigButton"))
		_tab_ids.append(5)
	_tab_btns.append(_toggle(tabs, "Voile", func() -> void: _set_tab(0), "BigButton"))
	_tab_ids.append(0)
	var rider_ok := ResourceLoader.exists(RIDER_PATH)
	if rider_ok:
		_tab_btns.append(_toggle(tabs, "Rider", func() -> void: _set_tab(1), "BigButton"))
		_tab_ids.append(1)
	var foil_ok := ResourceLoader.exists(FOIL_PATH)
	if foil_ok:
		_tab_btns.append(_toggle(tabs, "Foil", func() -> void: _set_tab(2), "BigButton"))
		_tab_ids.append(2)
	var board_ok := ResourceLoader.exists(BOARD_PATH)
	if board_ok:
		_tab_btns.append(_toggle(tabs, "Wave", func() -> void: _set_tab(3), "BigButton"))
		_tab_ids.append(3)
	var deck_ok := ResourceLoader.exists(DECK_PATH)
	if deck_ok:
		_tab_btns.append(_toggle(tabs, "Planche", func() -> void: _set_tab(6), "BigButton"))
		_tab_ids.append(6)
	_tab_btns.append(_toggle(tabs, "Wishbone", func() -> void: _set_tab(9), "BigButton"))
	_tab_ids.append(9)
	var wing_ok := ResourceLoader.exists(WING_PATH)
	if wing_ok:
		_tab_btns.append(_toggle(tabs, "Wing", func() -> void: _set_tab(4), "BigButton"))
		_tab_ids.append(4)

	# --- VOILE ---
	_sail_root = VBoxContainer.new()
	_sail_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sail_root.add_theme_constant_override("separation", roundi(_p(18)))
	col.add_child(_sail_root)
	_sail_lbl = _caps("")
	_sail_root.add_child(_sail_lbl)
	var subs := HBoxContainer.new()
	subs.add_theme_constant_override("separation", roundi(_p(16)))
	_sail_root.add_child(subs)
	_sail_subs = subs
	adv(subs)   # basique : seulement Couleurs (motif, principale, secondaire, accent)
	for i in 3:
		var k := i
		_sub_btns.append(_toggle(subs, ["Couleurs", "Gréement", "Détails"][i], func() -> void: _set_sub(k)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sail_root.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_sub_boxes.append(_make_colors())
	_sub_boxes.append(_make_rig())
	_sub_boxes.append(_make_details())
	for b in _sub_boxes:
		stack.add_child(b)
	# styles prêts à l'emploi + hasard + défaut
	_sail_root.add_child(_caps("STYLES"))
	var pr := HFlowContainer.new()
	pr.add_theme_constant_override("h_separation", roundi(_p(14)))
	pr.add_theme_constant_override("v_separation", roundi(_p(14)))
	_sail_root.add_child(pr)
	for i in SailDesign.PRESETS.size():
		var k := i
		var pb := _small(pr, str(SailDesign.PRESETS[i][0]), func() -> void: _set_all(SailDesign.preset(k)))
		Shop.lock_style_button(pb, SailDesign.preset(k))
	_small(pr, "Aléatoire", func() -> void:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var r := Shop.sanitize(SailDesign.random(rng), rng)   # seulement ce qui est débloqué
		# on garde le numéro du joueur
		for key in ["num_on", "country", "number"]:
			r[key] = _d.get(key, SailDesign.DEFAULT[key])
		_set_all(r))
	_small(pr, "Réinitialiser", func() -> void: _set_all(SailDesign.DEFAULT.duplicate(true)))

	# --- RIDER (fil personnage) ---
	if rider_ok:
		var scr: Script = load(RIDER_PATH)
		if scr != null:
			_rider = scr.new() as Control
		if _rider != null:
			_rider.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if _rider.has_method("build"):
				_rider.call("build", s)
			col.add_child(_rider)
			_rider_prev = null
			if _rider.has_method("make_preview"):
				_rider_prev = _rider.call("make_preview") as Control
			if _rider_prev != null:
				_rider_prev.anchor_left = 0.46
				_rider_prev.anchor_right = 1.0
				_rider_prev.anchor_top = 0.0
				_rider_prev.anchor_bottom = 1.0
				add_child(_rider_prev)
				move_child(_rider_prev, 0)

	# --- FOIL (planches foil, wingfoil et foils) ---
	if foil_ok:
		var fscr: Script = load(FOIL_PATH)
		if fscr != null:
			_foil = fscr.new() as Control
		if _foil != null:
			_foil.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_foil.call("build", s)
			col.add_child(_foil)
			_foil_prev = _foil.call("make_preview") as Control
			if _foil_prev != null:
				_foil_prev.anchor_left = 0.46
				_foil_prev.anchor_right = 1.0
				_foil_prev.anchor_top = 0.0
				_foil_prev.anchor_bottom = 1.0
				add_child(_foil_prev)
				move_child(_foil_prev, 0)

	# --- PLANCHE (planche de vague TRIOTONE, couleurs et straps) ---
	_board = null
	if board_ok:
		var bscr: Script = load(BOARD_PATH)
		if bscr != null:
			_board = bscr.new() as Control
		if _board != null:
			_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
			col.add_child(_board)
			if _board.has_method("build"):
				_board.call("build", s)

	# --- PLANCHE (slalom et freeride : BABOU SLALOM, STARSHIPS, BERNARD) ---
	_deck = null
	if deck_ok:
		_deck = (load(DECK_PATH) as Script).new() as Control
		_deck.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(_deck)
		_deck.call("build", s)

	# --- WISHBONE (KORRIG ALU, CARBONE, PRO) ---
	_boom = (load(BOOM_PATH) as Script).new() as Control
	_boom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_boom)
	_boom.call("build", s)

	# --- WING (wing SHOTSAIL du mode WINGFOIL) ---
	if wing_ok:
		var wscr: Script = load(WING_PATH)
		if wscr != null:
			_wing = wscr.new() as Control
		if _wing != null:
			_wing.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_wing.call("build", s)
			col.add_child(_wing)
			_wing_prev = _wing.call("make_preview") as Control
			if _wing_prev != null:
				_wing_prev.anchor_left = 0.40
				_wing_prev.anchor_right = 1.0
				_wing_prev.anchor_top = 0.0
				_wing_prev.anchor_bottom = 1.0
				add_child(_wing_prev)
				move_child(_wing_prev, 0)

	# --- BOUTIQUE (niveau du rider, FINS, achats) ---
	if shop_ok:
		var sscr: Script = load(SHOP_PATH)
		if sscr != null:
			_shop = sscr.new() as Control
		if _shop != null:
			_shop.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_shop.call("build", s)
			col.add_child(_shop)

	# bascule BASIQUE / AVANCÉ sous les onglets, pour tous
	col.add_child(modes)
	col.move_child(modes, tabs.get_index() + 1)

	_set_tab(_tab if _tab_ids.has(_tab) else 0)
	_set_sub(_sub)
	_sync()
	set_space(_space, _space_title)
	SetupPanel.upper_buttons(self)
	_apply_advanced()


## Marque un élément comme AVANCÉ : visible seulement en mode avancé. Pour les onglets :
## CustomPage.adv(label) ; CustomPage.adv(nuancier). Rend le nœud pour enchaîner.
static func adv(n: Control) -> Control:
	n.set_meta("rc_adv", true)
	n.visible = advanced
	return n


func _set_advanced(on: bool) -> void:
	advanced = on
	Custom.set_v("ui", "advanced", on)
	_apply_advanced()


func _apply_advanced() -> void:
	for i in _mode_btns.size():
		_mode_btns[i].set_pressed_no_signal((i == 1) == advanced)
	_walk_adv(self)
	if not advanced:
		_set_sub(0)
	for t in [_rider, _foil, _board, _deck, _wing]:
		if t != null and is_instance_valid(t) and t.has_method("set_advanced"):
			t.call("set_advanced", advanced)


func _walk_adv(n: Node) -> void:
	if n.has_meta("rc_adv") and n is CanvasItem:
		(n as CanvasItem).visible = advanced
	for c in n.get_children():
		_walk_adv(c)


## Espace de personnalisation (remi 19 déc.) : depuis un objet de MY RACK (bouton CUSTOMISER), la page
## n'est plus une barre d'onglets mais l'espace d'un seul objet. tab = id d'onglet (0 voile, 2 foil,
## 3 planche de vague, 4 wing, 6 à 8 planches de DECK_TABS, 9 à 11 wishbones de BOOM_TABS), -1 = page CUSTOM complète de l'accueil (tous les onglets).
var _space_title := ""

func set_space(tab: int, title: String = "") -> void:
	_space = tab
	_space_title = title
	if _tabs_box == null:
		return
	_tabs_box.visible = tab < 0
	_sail_lbl.visible = tab < 0
	_title_lbl.text = "CUSTOM" if tab < 0 else tr("CUSTOMISER") + "  ·  " + title
	if _deck != null:
		_deck.call("set_space", str(DECK_TABS.get(tab, "")))
	if DECK_TABS.has(tab):
		tab = 6
	if _boom != null:
		_boom.call("set_space", str(BOOM_TABS.get(tab, "")))
	if BOOM_TABS.has(tab):
		tab = 9
	if tab >= 0 and _tab_ids.has(tab):
		_set_tab(tab)


## Rafraîchit depuis la sauvegarde (à l'ouverture de la page).
func refresh() -> void:
	_load_sail()
	_sync()
	_preview.call("show_sail")
	if _rider != null and _rider.has_method("refresh"):
		_rider.call("refresh")
	if _foil != null and _foil.has_method("refresh"):
		_foil.call("refresh")
	if _board != null and _board.has_method("refresh"):
		_board.call("refresh")
	if _deck != null:
		_deck.call("refresh")
	if _boom != null:
		_boom.call("refresh")
	if _wing != null:
		_wing.call("refresh")
	if _shop != null:
		_shop.call("refresh")


func _load_sail() -> void:
	_model = str(UITheme.sget("sail_model", "slalom"))
	_d = SailDesign.player(_model)


func _p(v: float) -> float:
	return v * _s


# --- Construction des onglets ----------------------------------------------------

func _make_colors() -> Control:
	var v := _vbox()
	v.add_child(_caps("MOTIF"))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", roundi(_p(14)))
	grid.add_theme_constant_override("v_separation", roundi(_p(14)))
	v.add_child(grid)
	for i in SailDesign.PATTERNS.size():
		var t := _PatternTile.new()
		t.idx = i
		t.sc = _s
		t.custom_minimum_size = Vector2(_p(104), _p(112))
		t.pressed.connect(func() -> void:
			if not Shop.pattern_unlocked(t.idx):
				_sync()
				return
			_set_key("pattern", t.idx))
		grid.add_child(t)
		_tiles.append(t)
	_swatch_row(v, "COULEUR PRINCIPALE", "main", false)
	_swatch_row(v, "COULEUR SECONDAIRE", "sec", false)
	_swatch_row(v, "ACCENT (LATTES ET LISERÉS)", "acc", false)
	return v


func _make_rig() -> Control:
	var v := _vbox()
	_swatch_row(v, "FOURREAU", "sleeve", false)
	_swatch_row(v, "MÂT", "mast", true)
	return v


func _make_details() -> Control:
	var v := _vbox()
	_seg_row(v, "MONOFILM", "film", SailDesign.FILMS)
	_seg_row(v, "TEINTE DU FILM", "film_tint", SailDesign.FILM_TINTS)
	_seg_row(v, "MARQUAGES", "ink", SailDesign.INKS)
	_seg_row(v, "FINITION", "finish", SailDesign.FINISHES)
	v.add_child(_caps("NUMÉRO DE VOILE"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(18)))
	v.add_child(row)
	_num_toggle = CheckButton.new()
	_num_toggle.text = "Afficher"
	_num_toggle.toggled.connect(func(on: bool) -> void:
		_set_key("num_on", on)
		_num_line.modulate.a = 1.0 if on else 0.4)
	row.add_child(_num_toggle)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", roundi(_p(14)))
	_num_line = line
	row.add_child(line)
	_small(line, "<", func() -> void: _step_country(-1))
	_country_lbl = _label("FRA", "ValueLabel")
	_country_lbl.custom_minimum_size = Vector2(_p(62), 0)
	_country_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_country_lbl.add_theme_font_override("font", UITheme.font_num())
	_country_lbl.add_theme_font_size_override("font_size", UITheme.px(24, _s))
	line.add_child(_country_lbl)
	_small(line, ">", func() -> void: _step_country(1))
	_num_edit = LineEdit.new()
	_num_edit.max_length = 3
	_num_edit.custom_minimum_size = Vector2(_p(90), _p(40))
	_num_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_num_edit.text_changed.connect(_on_number)
	line.add_child(_num_edit)
	return v


func _swatch_row(v: VBoxContainer, title: String, key: String, carbon: bool) -> void:
	v.add_child(_caps(title))
	var sw := _Swatches.new()
	sw.key = key
	sw.carbon = carbon
	sw.sc = _s
	sw.picked.connect(func(k: String, val: String) -> void:
		UI_SFX.play("click")
		_set_key(k, val))
	v.add_child(sw)
	_swatches.append(sw)


func _seg_row(v: VBoxContainer, title: String, key: String, values: Array) -> void:
	v.add_child(_caps(title))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(14)))
	v.add_child(h)
	var list: Array[Button] = []
	for i in values.size():
		var k := i
		var b := _toggle(h, str(values[i]), func() -> void:
			if Shop.seg_unlocked(key, k):
				_set_key(key, k))
		b.custom_minimum_size.x = _p(118)
		if not Shop.seg_unlocked(key, i):
			b.text = "NIV. %d" % int((Shop.SEG_LEVEL[key] as Dictionary).get(i, 1))
			b.modulate.a = 0.55
		list.append(b)
	_segs[key] = list


# --- État ---------------------------------------------------------------------------

func _set_tab(i: int) -> void:
	_tab = i
	for k in _tab_btns.size():
		_tab_btns[k].set_pressed_no_signal(_tab_ids[k] == i)
	_sail_root.visible = i == 0
	_preview.visible = i == 0 or i == 5
	if _shop != null:
		_shop.visible = i == 5
		if i == 5:
			_shop.call("refresh")
	if _rider != null:
		_rider.visible = i == 1
	if _rider_prev != null:
		_rider_prev.visible = i == 1
	if _foil != null:
		_foil.visible = i == 2
	if _foil_prev != null:
		_foil_prev.visible = i == 2
	if _board != null:
		_board.visible = i == 3
	if _deck != null:
		_deck.visible = i == 6
	if _boom != null:
		_boom.visible = i == 9
	if _wing != null:
		_wing.visible = i == 4
	if _wing_prev != null:
		_wing_prev.visible = i == 4
	queue_redraw()


func _set_sub(i: int) -> void:
	_sub = i
	for k in _sub_btns.size():
		_sub_btns[k].set_pressed_no_signal(k == i)
	for k in _sub_boxes.size():
		_sub_boxes[k].visible = k == i


func _set_key(key: String, val: Variant) -> void:
	_d[key] = val
	SailDesign.save_player(_d, _model)
	_sync()


func _set_all(d: Dictionary) -> void:
	for k in d:
		if k != "name" and k != "boom_model" and not SailDesign.BOOM_KEYS.has(k):
			_d[k] = d[k]
	SailDesign.save_player(_d, _model)
	_sync()


func _step_country(dir: int) -> void:
	var list: Array = SailDesign.COUNTRIES
	var i := list.find(str(_d.get("country", "FRA")))
	_set_key("country", list[posmod(i + dir, list.size())])


func _on_number(t: String) -> void:
	var digits := ""
	for ch in t:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != t:
		_num_edit.text = digits
		_num_edit.caret_column = digits.length()
	if digits == "":
		return
	_d["number"] = int(digits)
	SailDesign.save_player(_d, _model)


func _sync() -> void:
	if _sail_lbl != null:
		_sail_lbl.text = str(SailRig.sail_specs(_model).name)
	for t in _tiles:
		t.design = _d
		t.button_pressed = int(_d.get("pattern", 0)) == t.idx
		t.refresh()
	for sw in _swatches:
		sw.value = str(_d.get(sw.key, ""))
		sw.queue_redraw()
	for key in _segs:
		var list: Array = _segs[key]
		for i in list.size():
			(list[i] as Button).set_pressed_no_signal(int(_d.get(key, 0)) == i)
	if _num_toggle != null:
		var on := bool(_d.get("num_on", true))
		_num_toggle.set_pressed_no_signal(on)
		_num_line.modulate.a = 1.0 if on else 0.4
		_country_lbl.text = str(_d.get("country", "FRA"))
		var n := str(int(_d.get("number", 77)))
		if _num_edit.text != n and not _num_edit.has_focus():
			_num_edit.text = n


# --- Petits éléments ------------------------------------------------------------------

func _vbox() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", roundi(_p(16)))
	return v


func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l


func _caps(text: String) -> Label:
	var l := _label(text, "CapsLabel")
	l.add_theme_constant_override("margin_top", 0)
	return l


func _toggle(parent: Control, text: String, cb: Callable, variation: String = "Button") -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.theme_type_variation = variation
	b.custom_minimum_size = Vector2(_p(150 if variation != "Button" else 0), _p(46 if variation != "Button" else 38))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _small(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _p(38))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


static func _style_line_edit(t: Theme, s: float) -> void:
	var n := SetupPanel._GradBox.make(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.03), s, 12.0, 6.0)
	var f := SetupPanel._GradBox.make(Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.08), s, 12.0, 6.0)
	t.set_stylebox("normal", "LineEdit", n)
	t.set_stylebox("focus", "LineEdit", f)
	t.set_stylebox("read_only", "LineEdit", n)
	t.set_font("font", "LineEdit", UITheme.font_num())
	t.set_font_size("font_size", "LineEdit", UITheme.px(24, s))
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_color("caret_color", "LineEdit", Color.WHITE)


func _draw() -> void:
	# remi 19 déc. : plus de fond opaque, la scène d'accueil floutée et assombrie (menu.gd, _pause_blur,
	# comme la pause) passe derrière la page.
	pass


# =====================================================================================
## Nuancier : 25 couleurs de voile (+ CARBONE pour le wishbone et le mât), 13 par rangée.
## Même style que les pastilles de l'onglet RIDER (custom_rider._Swatch) : parallélogrammes
## penchés comme les boutons, 36 x 30, cadre blanc sur la couleur choisie, voile blanc au survol.
## Utilisé aussi par l'onglet FOIL (custom_foil.gd).
class _Swatches extends Control:
	signal picked(key: String, value: String)
	var key := ""
	var value := ""
	var carbon := false
	var sc := 1.0
	var _hover := -1
	const PER_ROW := 13
	const W := 36.0
	const H := 30.0
	const GX := 5.0
	const GY := 6.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_NONE
		mouse_exited.connect(func() -> void:
			_hover = -1
			queue_redraw())
		var rows := ceili(float(_count()) / PER_ROW)
		custom_minimum_size = Vector2(0, (rows * H + (rows - 1) * GY) * sc)

	func _count() -> int:
		return SailDesign.PALETTE.size() + (1 if carbon else 0)

	func _rect(i: int) -> Rect2:
		return Rect2(Vector2((i % PER_ROW) * (W + GX), (i / PER_ROW) * (H + GY)) * sc, Vector2(W, H) * sc)

	func _at(p: Vector2) -> int:
		for i in _count():
			if _rect(i).has_point(p):
				return i
		return -1

	func _val(i: int) -> String:
		if i >= SailDesign.PALETTE.size():
			return SailDesign.CARBON
		return "#" + str(SailDesign.PALETTE[i][1])

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			var h := _at((e as InputEventMouseMotion).position)
			if h != _hover:
				_hover = h
				tooltip_text = "" if h < 0 else _name(h)
				queue_redraw()
		elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var i := _at((e as InputEventMouseButton).position)
			if i >= 0 and i < SailDesign.PALETTE.size() and not Shop.color_unlocked(i):
				accept_event()
				return
			if i >= 0:
				picked.emit(key, _val(i))
				accept_event()

	func _name(i: int) -> String:
		if i >= SailDesign.PALETTE.size():
			return tr("Carbone")
		return tr(str(SailDesign.PALETTE[i][0]))

	static func _para(r: Rect2, m: float) -> PackedVector2Array:
		var k := 0.24 * r.size.y
		var p := r.position
		var sz := r.size
		return PackedVector2Array([p + Vector2(k + m, m), p + Vector2(sz.x - m, m), p + Vector2(sz.x - k - m, sz.y - m), p + Vector2(m, sz.y - m)])

	func _draw() -> void:
		var sel := value.to_lower().trim_prefix("#")
		for i in _count():
			var r := _rect(i)
			var v := _val(i).trim_prefix("#")
			var on := v == sel
			if on or i == _hover:
				draw_colored_polygon(_para(r, 0.0), Color(1, 1, 1, 1.0 if on else 0.45))
			var q := _para(r, 3.0 * sc if on else 0.0)
			if v == SailDesign.CARBON:
				draw_colored_polygon(q, Color(0.07, 0.075, 0.08))
				# tissage carbone : traits obliques fins dans la pastille
				var ins := r.grow(-(3.0 * sc if on else 0.0))
				for k in 4:
					var t := (k + 0.5) / 4.0
					var x := ins.position.x + ins.size.x * (0.15 + 0.7 * t)
					draw_line(Vector2(x + ins.size.y * 0.12, ins.position.y + 2.0), Vector2(x - ins.size.y * 0.12, ins.end.y - 2.0), Color(1, 1, 1, 0.16), maxf(1.0, sc))
			else:
				draw_colored_polygon(q, SailDesign.color_of(_val(i)))
			if i < SailDesign.PALETTE.size() and not Shop.color_unlocked(i):
				draw_colored_polygon(q, Color(0.05, 0.07, 0.1, 0.72))
				var lf := UITheme.font_num()
				var lfs := UITheme.px(11, sc)
				var lt := str(int(Shop.COLOR_LEVEL.get(i, 1)))
				var lw := lf.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
				draw_string(lf, r.position + Vector2((r.size.x - lw) * 0.5, r.size.y * 0.5 + lfs * 0.35), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, Color(1, 1, 1, 0.8))


# =====================================================================================
## Vignette d'un motif : la silhouette de voile aux couleurs du joueur, nom dessous.
class _PatternTile extends Button:
	var idx := 0
	var sc := 1.0
	var design: Dictionary = {}
	var _art: ColorRect
	var _mat: ShaderMaterial

	func _ready() -> void:
		toggle_mode = true
		flat = true
		focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_mat = ShaderMaterial.new()
		_mat.shader = SH_THUMB
		_art = ColorRect.new()
		_art.material = _mat
		_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_art)
		resized.connect(_layout)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		_layout()
		refresh()

	func _layout() -> void:
		if _art == null:
			return
		var lab_h := 26.0 * sc
		_art.position = Vector2(4, 4) * sc
		_art.size = Vector2(size.x - 8.0 * sc, size.y - lab_h - 6.0 * sc)

	func refresh() -> void:
		if _mat == null or design.is_empty():
			return
		var d := design.duplicate()
		d["pattern"] = idx
		SailDesign.apply(_mat, d, SailRig.size_text)
		queue_redraw()

	func _draw() -> void:
		var on := button_pressed
		var hot := is_hovered()
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.16 if on else (0.1 if hot else 0.05)))
		if on:
			draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0 * sc), Color.WHITE, false, maxf(2.0, 2.0 * sc))
		var f := UITheme.font_num()
		var fs := UITheme.px(15, sc)
		var locked := not Shop.pattern_unlocked(idx)
		if locked:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.09, 0.62))
		var txt := tr(str(SailDesign.PATTERNS[idx])).to_upper() if not locked else "%s %d" % [tr("NIV."), int(Shop.PATTERN_LEVEL.get(idx, 1))]
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2((size.x - w) * 0.5, size.y - 8.0 * sc), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE if (on or hot) else Color(1, 1, 1, 0.75 if not locked else 0.5))


# =====================================================================================
## Aperçu 3D : le gréement du joueur (taille et modèle de Matériel) dans son propre monde,
## ciel clair, rotation lente ; glisser pour tourner autour. Suit Custom en direct
## (SailRig.follow_player).
class _Preview extends SubViewportContainer:
	var _vp: SubViewport
	var _rig: SailRig
	var _pivot: Node3D
	var _cam: Camera3D
	var _yaw := -0.5
	var _drag := false
	var _idle := 0.0
	var _t := 0.0

	func _ready() -> void:
		stretch = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		_vp.msaa_3d = Viewport.MSAA_4X
		add_child(_vp)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		var sky := Sky.new()
		var ps := ProceduralSkyMaterial.new()
		ps.sky_top_color = Color(0.22, 0.45, 0.82)
		ps.sky_horizon_color = Color(0.7, 0.8, 0.9)
		ps.ground_bottom_color = Color(0.1, 0.25, 0.35)
		ps.ground_horizon_color = Color(0.6, 0.72, 0.82)
		sky.sky_material = ps
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = e
		_vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-38, -35, 0)
		sun.light_energy = 1.25
		_vp.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-20, 150, 0)
		fill.light_energy = 0.45
		_vp.add_child(fill)
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		_rig = SailRig.new()
		_pivot.add_child(_rig)
		_cam = Camera3D.new()
		_cam.fov = 34.0
		_vp.add_child(_cam)
		_cam.current = true
		show_sail()

	## Monte la voile équipée et cadre dessus (à l'ouverture de la page : elle a pu changer).
	func show_sail() -> void:
		if _rig == null:
			return
		var area := float(UITheme.sget("sail_m2", 7.8))
		_rig.configure(area, float(UITheme.sget("outhaul", 0.5)), str(UITheme.sget("sail_model", "slalom")), float(UITheme.sget("boom_h", 0.5)))
		_rig.rotation_degrees = Vector3(0, -90, 0)
		_rig.position = Vector3(0, 0, 0)
		_rig.set_state(1.0, 0.25, 0.6, 0.3, 0.0, 0.0)
		# cadrage sur la voile réelle (taille de Matériel) : elle occupe environ 80 % de la hauteur de l'aperçu
		# (remi 20 déc. : aperçu plus grand, qui utilise la place libre à droite)
		var bb := _bounds(_rig, Transform3D.IDENTITY)
		var hgt := maxf(bb.size.y, 3.0)
		var cy := bb.get_center().y if bb.size.y > 0.5 else 2.4
		var dist := (hgt / 0.74) * 0.5 / tan(deg_to_rad(34.0 * 0.5))
		_cam.look_at_from_position(Vector3(-0.1, cy, dist), Vector3(-0.1, cy, 0))

	func _bounds(n: Node3D, xf: Transform3D) -> AABB:
		var t := xf * n.transform
		var out := AABB()
		var got := false
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
			out = t * (n as MeshInstance3D).get_aabb()
			got = true
		for c in n.get_children():
			if c is Node3D:
				var sub := _bounds(c as Node3D, t)
				if sub.size != Vector3.ZERO:
					out = sub if not got else out.merge(sub)
					got = true
		return out

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		_t += dt
		_idle += dt
		if not _drag and _idle > 2.0:
			_yaw += dt * 0.25
		_pivot.rotation.y = _yaw
		_rig.set_state(1.0, 0.25, 0.6, 0.3, 0.06 * sin(_t * 1.3), dt)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_drag = (e as InputEventMouseButton).pressed
			_idle = 0.0
			accept_event()
		elif e is InputEventMouseMotion and _drag:
			_yaw += (e as InputEventMouseMotion).relative.x * 0.008
			_idle = 0.0
			accept_event()
