extends Control
## Page TON MATÉRIEL avant une partie (refaite de zéro le 25 déc.) : le matériel complet au centre dans
## une lumière de studio (gear_stage.gd), les choix en images à gauche, l'effet sur l'eau à droite.
## Cliquer une pièce, sur la vue 3D ou dans les onglets, ouvre ses réglages et rapproche la caméra.
## Créée par SetupPanel, qui relaie les signaux et l'API vers main.
## Pas de class_name : const GearPage := preload("res://scripts/ui/gear_page.gd").

signal done
signal back
signal shop

const GearStage := preload("res://scripts/ui/gear_stage.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const GearThumbs := preload("res://scripts/ui/gear_thumbs.gd")
const Widgets := preload("res://scripts/ui/gear_widgets.gd")
const ForecastStrip := preload("res://scripts/ui/forecast_strip.gd")
const HomeScreenScript := preload("res://scripts/ui/home_screen.gd")
const Wallet := preload("res://scripts/core/wallet.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const ShopData := preload("res://scripts/core/shop.gd")
const JIBE_TUNE := "res://scripts/player/jibe_tune.gd"

const SailSizes := preload("res://scripts/core/sail_sizes.gd")
const SAIL_SIZES := [3.3, 3.7, 4.0, 4.2, 4.5, 4.7, 5.0, 5.3, 5.8, 6.3, 6.8, 7.3, 7.8, 8.4]
const FIN_SIZES := [36.0, 40.0, 44.0, 48.0]
const FOIL_SIZES := [1250.0, 1450.0, 1750.0, 2000.0]
## Wingfoil : 0 = réglé seul selon le vent (WingMode.gear_for).
const WING_M2 := [0.0, 3.0, 4.0, 5.0, 6.0, 7.0]
const WING_BOARD := [0.0, 85.0, 105.0, 125.0]
const WING_FOIL := [0.0, 1100.0, 1500.0, 1900.0, 2400.0]

const BOARD_LABELS := {"slalom": "SLALOM", "bernard": "BERNARD", "rocket": "FREERIDE", "wave": "WAVE", "foil": "SKYFISH"}
const SAIL_LABELS := {"slalom": "FREERIDE", "race": "RACE CAM", "rafale": "SLALOM CAM", "foil": "FOIL RACE", "wave": "WAVE"}
const BOOM_LABELS := {"alu": "ALU", "carbon": "CARBONE", "pro": "PRO"}

## Onglets par sport : [id, titre, pièce cadrée]
const PARTS := {
	"windsurf": [["board", "PLANCHE", "board"], ["fin", "AILERON", "fin"], ["sail", "VOILE", "sail"], ["boom", "WISHBONE", "boom"], ["fine", "RÉGLAGES FINS", ""]],
	"windfoil": [["board", "PLANCHE", "board"], ["foil", "FOIL", "foil"], ["sail", "VOILE", "sail"], ["boom", "WISHBONE", "boom"], ["fine", "RÉGLAGES FINS", ""]],
	"wingfoil": [["wing", "WING", "sail"], ["w_board", "PLANCHE", "board"], ["w_foil", "FOIL", "foil"]],
}
## Curseurs des réglages fins : [clé de Settings, titre, bout gauche, bout droit, pièce cadrée]
const FINE_RIG := [
	["outhaul", "Bordure", "Puissance", "Vitesse", "outhaul"],
	["mast_foot", "Pied de mât", "Planche libre", "Planche collée", "mastfoot"],
]
const BOOM_H := ["boom_h", "Hauteur du wishbone", "Contrôle", "Puissance", "boom"]
## Réglages de jibe : affichés seulement si les clés existent dans Settings.
const FINE_JIBE := [
	["jibe_edge", "Angle de la planche", "À plat", "Sur la tranche", "jibe"],
	["jibe_open", "Ouverture de la voile", "Fermée", "Ouverte", "jibe"],
	["jibe_rig", "Position de la voile", "Redressée", "Couchée", "jibe"],
	["jibe_flip", "Passage de la voile", "Lent", "Rapide", "jibe"],
	["jibe_exit", "Cap de sortie", "Vers le vent", "Vent arrière", "jibe"],
]
## Repères cliquables sur le matériel : [pièce, titre, onglet, côté du texte (-1 gauche, 1 droite)]
const SPOTS := {
	"windsurf": [["sail", "VOILE", "sail", 1], ["boom", "WISHBONE", "boom", 1], ["outhaul", "BORDURE", "fine", -1],
		["mastfoot", "PIED DE MÂT", "fine", 1], ["board", "PLANCHE", "board", 1], ["fin", "AILERON", "fin", 1]],
	"windfoil": [["sail", "VOILE", "sail", 1], ["boom", "WISHBONE", "boom", 1], ["outhaul", "BORDURE", "fine", -1],
		["mastfoot", "PIED DE MÂT", "fine", 1], ["board", "PLANCHE", "board", 1], ["foil", "FOIL", "foil", 1]],
	"wingfoil": [["sail", "WING", "wing", 1], ["board", "PLANCHE", "w_board", 1], ["foil", "FOIL", "w_foil", 1]],
}
const LEFT_X := 72.0
const LEFT_W := 456.0
const RIGHT_X := 64.0
const TOP_Y := BackArrow.POS.y   # les deux colonnes vont de la flèche de retour...
const FOOT_Y := TOP_Y            # ... au bas du bouton NAVIGUER, à la même distance des bords de l'écran
const FOOT_H := 82.0
const ADVICE_FINS := 500      # prix du réglage conseillé : dix chutes, ou plus de trois figures simples
const RIGHT_W := 456.0

static var _last_tab := {}       # sport -> onglet ouvert, gardé entre deux ouvertures

var sport := "windsurf"
var estimator: Callable
var forecast_src: Callable
var context_title := ""
var sail_lock := 0.0
var board_lock := ""
var go_label := "NAVIGUER"
var shop_on := true

var _s := 1.0
var _stage: GearStage
var _thumbs: GearThumbs
var _ctx: Label
var _tabs := {}                  # id -> Widgets.PartTab
var _panels := {}                # id -> Control
var _tab := ""
var _cards := {"board": {}, "sail": {}, "boom": {}}
var _sizes := {}                 # clé de Settings -> Widgets.SizePicker
var _sliders := {}               # clé de Settings -> Widgets.Tuner
var _hints := {}                 # id -> Label
var _spots: Array = []           # [Widgets.Spot, pièce]
var _fine_groups: Array = []     # [bouton, conteneur]
var _shop_btns: Array = []
var _go: HomeScreenScript._PlayButton
var _gauge: Widgets.PowerGauge
var _nums := {}
var _bars := {}
var _advice: Button
var _advice_miss: Label
var _advice_paid := -1.0      # voile conseillée déjà payée : gratuite tant que la page reste ouverte et que le conseil ne change pas
var _fc: Control
var _est := {}
var _refresh_pending := false
var _rebuild_pending := false


func _p(v: float) -> float:
	return v * _s


# --- API (appelée par SetupPanel) ---------------------------------------------------

func build(s: float) -> void:
	_s = s
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ShopData.fix_selection()   # un modèle non possédé repasse sur un modèle possédé
	add_child(Widgets.Backdrop.make())
	_stage = GearStage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.sail_lock = sail_lock
	add_child(_stage)
	_stage.add_to_group("pad_spin")
	_stage.build(sport)
	_thumbs = GearThumbs.new()
	add_child(_thumbs)
	_thumbs.setup(Vector2i(roundi(_p(150)), roundi(_p(170))))
	_thumbs.ready_for.connect(_on_thumb)
	_build_spots()
	_build_left()
	_build_right()
	_build_foot()
	SetupPanel.upper_buttons(self)
	_apply_shop()
	_layout_stage()
	resized.connect(_layout_stage)
	_stage.rebuild()
	_stage.snap()
	select(str(_last_tab.get(sport, "")))
	sync()
	_prepare_pics()
	refresh()
	if ScreenTransition.busy() and _thumbs.pending() > 0:
		# premières vignettes (ou couleurs changées) : prises écran couvert, sans la grande vue 3D
		_stage.visible = false
		var total := float(_thumbs.pending())
		ScreenTransition.wait_for(func() -> float:
			return 1.0 - _thumbs.pending() / total if is_inside_tree() else 1.0)


## Toutes les images de la page, éclaircies d'avance : sinon chaque onglet bloquait à sa première ouverture.
func _prepare_pics() -> void:
	for kind in _cards:
		for m in _cards[kind]:
			Widgets.Art.prepare((_cards[kind][m] as Widgets.ModelCard).thumb)
	for key in _sizes:
		for p: Array in (_sizes[key] as Widgets.SizePicker).pics.values():
			Widgets.Art.prepare(p[0])


func pad_first() -> Control:
	return _tabs.get(_tab)


## Modèles et décors relus à chaque ouverture (achat ou personnalisation entre deux).
func opened() -> void:
	_stage.sail_lock = sail_lock
	_stage.rebuild()
	_stage.reset_view()
	_stage.snap()
	sync()
	refresh()


func set_context(title: String, p_sail_lock: float, p_board_lock: String) -> void:
	context_title = title
	board_lock = p_board_lock
	if absf(p_sail_lock - sail_lock) > 0.01:
		sail_lock = p_sail_lock
		_stage.sail_lock = sail_lock
		_queue_rebuild()
	sync()
	refresh()


func set_go_label(t: String) -> void:
	go_label = t
	_go.label = t
	_go.queue_redraw()


func set_shop_visible(on: bool) -> void:
	shop_on = on
	_apply_shop()


func _apply_shop() -> void:
	for b in _shop_btns:
		(b as Control).visible = shop_on


## Un réglage a changé (ici ou ailleurs) : la vue 3D et les chiffres suivent, une seule fois par image.
func setting_changed(key: String) -> void:
	if _ctx == null:
		return   # build() en cours (ShopData.fix_selection) : la page lit les valeurs corrigées juste après
	if key in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "board_model", "board_l", "sail_model", "boom_model", "boom_h",
			"foil_cm2", "wing_m2", "wing_board_l", "wing_foil_cm2"]:
		_queue_rebuild()
	if key.begins_with("jibe_"):
		sync()
		_sync_jibe()
		return
	sync()
	_queue_refresh()


func _queue_rebuild() -> void:
	if not _rebuild_pending:
		_rebuild_pending = true
		(func() -> void:
			_rebuild_pending = false
			_stage.rebuild()).call_deferred()


func _queue_refresh() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		refresh.call_deferred()


# --- Construction ---------------------------------------------------------------------

func _label(text: String, variation: String, fs: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if fs > 0.0:
		l.add_theme_font_size_override("font_size", UITheme.px(fs, _s))
	return l


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _p(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _vbox(sep: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(_p(sep)))
	return v


func _layout_stage() -> void:
	if size.x < 10.0:
		return
	var x0 := _p(LEFT_X + LEFT_W + 24.0)
	var x1 := size.x - _p(RIGHT_X + RIGHT_W + 24.0)
	_stage.set_free_rect(Rect2(x0 / size.x, 0.05, maxf(x1 - x0, 50.0) / size.x, 0.87))


func _build_spots() -> void:
	for d in SPOTS[sport]:
		var sp := Widgets.Spot.new()
		sp.sc = _s
		sp.title = str(d[1])
		sp.side = int(d[3])
		var tab := str(d[2])
		var part := str(d[0])
		sp.pressed.connect(func() -> void:
			select(tab)
			_stage.set_focus(part if tab == "fine" else _part_of(tab)))
		add_child(sp)
		_spots.append([sp, part])


func _build_left() -> void:
	var lc := _vbox(8)
	lc.position = Vector2(_p(LEFT_X), _p(158))
	lc.size = Vector2(_p(LEFT_W), size.y - _p(158 + FOOT_Y))
	lc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(lc)
	_ctx = _label("", "HeaderLabel")   # police et couleur des titres (remi 26 déc.)
	var bk := BackArrow.new()
	bk.sc = _s
	bk.position = BackArrow.POS * _s   # même place que sur les autres pages
	bk.pressed.connect(func() -> void: back.emit())
	add_child(bk)
	var ht := _vbox(-4)
	ht.position = Vector2(_p(BackArrow.TITLE_X), _p(56))
	add_child(ht)
	ht.add_child(_ctx)
	# pas de titre (remi 26 déc.) : le nom de la course, centré sur la flèche
	ht.custom_minimum_size = Vector2(0, _p(104))
	ht.alignment = BoxContainer.ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(6)))
	lc.add_child(row)
	lc.add_child(_gap(10))
	var ids: Array = PARTS[sport].map(func(d: Array) -> String: return str(d[0]))
	for d in PARTS[sport]:
		var id := str(d[0])
		var t := Widgets.PartTab.new()
		t.sc = _s
		t.title = str(d[1])
		t.kind = id
		t.custom_minimum_size = Vector2(0, _p(104))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.pressed.connect(select.bind(id))
		row.add_child(t)
		_tabs[id] = t
		var v := _vbox(8)
		v.visible = false
		v.size_flags_vertical = Control.SIZE_EXPAND_FILL
		lc.add_child(v)
		_panels[id] = v
		match id:
			"board":
				_build_models(v, "board", "board_model")
				v.add_child(_gap(6))
				_add_sizes(v, "board_l", "Volume", [], 150)
			"sail":
				_build_models(v, "sail", "sail_model")
				v.add_child(_gap(6))
				_add_sizes(v, "sail_m2", "Taille de voile", SAIL_SIZES, 130)
			"fin":
				_add_sizes(v, "fin_cm", "Taille de l'aileron", FIN_SIZES, 215)
			"boom":
				_build_models(v, "boom", "boom_model")
				v.add_child(_gap(6))
				_add_tuner(v, BOOM_H, true)
			"foil":
				_add_sizes(v, "foil_cm2", "Aile de foil", FOIL_SIZES, 130)
			"wing":
				_add_sizes(v, "wing_m2", "Surface de la wing", WING_M2, 130)
			"w_board":
				_add_sizes(v, "wing_board_l", "Volume", WING_BOARD, 170)
			"w_foil":
				_add_sizes(v, "wing_foil_cm2", "Aile avant du foil", WING_FOIL, 130)
			"fine":
				_build_fine(v)
		if id == "w_board":
			_add_shop_button(v)
		elif id not in ["fine", "board"]:
			var h := _label("", "DimLabel", 17)
			h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h.custom_minimum_size = Vector2(_p(LEFT_W), 0)
			h.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
			v.add_child(h)
			_hints[id] = h
			if id in ["fin", "foil", "wing", "w_foil"]:
				_add_shop_button(v)
	PadUi.tab_row(row, ids.map(func(i: String) -> Control: return _tabs[i]),
		func() -> int: return maxi(ids.find(_tab), 0), func(i: int) -> void: select(ids[i]))


## Cartes des modèles possédés, puis l'accès au SURF SHOP.
func _build_models(v: VBoxContainer, kind: String, key: String) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", roundi(_p(8)))
	grid.add_theme_constant_override("v_separation", roundi(_p(8)))
	v.add_child(grid)
	var cw := (_p(LEFT_W) - 2.0 * roundi(_p(8))) / 3.0
	var ch := _p({"board": 184, "sail": 210}.get(kind, 166))
	for m in ShopData.owned_models(key):
		var mdl := str(m)
		if kind == "board" and (mdl == "wingfoil" or (mdl == "foil") != (sport == "windfoil")):
			continue
		var c := Widgets.ModelCard.new()
		c.sc = _s
		c.title = str(({"board": BOARD_LABELS, "sail": SAIL_LABELS, "boom": BOOM_LABELS}[kind] as Dictionary).get(mdl, mdl.to_upper()))
		if kind == "board":
			# nom de la planche, puis son type : « BERNARD SLALOM » devient BERNARD / SLALOM
			var it := ShopData.item("board_" + mdl)
			if not it.is_empty():
				c.kind_text = str(it.family)
				c.title = str(it.name).trim_suffix(" " + c.kind_text.to_upper())
		c.custom_minimum_size = Vector2(cw, ch)
		c.pressed.connect(_pick_model.bind(kind, key, mdl))
		grid.add_child(c)
		_cards[kind][mdl] = c
		c.thumb = _thumbs.get_thumb(kind, mdl)
		_thumbs.ask(kind, mdl)
	var sb := Widgets.ModelCard.new()
	sb.sc = _s
	sb.title = "SURF SHOP"
	sb.plus = true
	sb.custom_minimum_size = Vector2(cw, ch)
	sb.pressed.connect(func() -> void: shop.emit())
	grid.add_child(sb)
	_shop_btns.append(sb)
	PadUi.key(sb, JOY_BUTTON_Y)


func _add_shop_button(v: VBoxContainer) -> void:
	var b := Button.new()
	b.text = "+ SURF SHOP"
	b.theme_type_variation = "BigButton"
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void: shop.emit())
	v.add_child(b)
	_shop_btns.append(b)
	PadUi.key(b, JOY_BUTTON_Y)


## Tailles en images, toutes à la même échelle : clic, glissement ou flèches.
func _add_sizes(v: VBoxContainer, key: String, title: String, values: Array = [], h: float = 130.0) -> void:
	var sp := Widgets.SizePicker.new()
	sp.sc = _s
	sp.title = title
	sp.decimals = key == "sail_m2"
	if key in ["board_l", "wing_board_l"]:   # volumes : « 100 L » sous chaque planche, rien d'autre (remi 26 déc.)
		sp.headline = false
		sp.unit = " L"
	sp.custom_minimum_size = Vector2(0, _p(h + 62.0))
	for x in values:
		if ShopData.size_owned(key, float(x)):
			sp.values.append(float(x))
	sp.picked.connect(func(x: float) -> void: UITheme.sset(key, x))
	var models: Dictionary = _cards.get({"board_l": "board", "sail_m2": "sail"}.get(key, ""), {})
	if models.size() >= 3:   # deux rangées de cartes
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL   # la colonne finit au même niveau que NAVIGUER
	v.add_child(sp)
	_sizes[key] = sp


func _build_fine(v: VBoxContainer) -> void:
	var st := UITheme.settings()
	var jibe: Array = FINE_JIBE.filter(func(d: Array) -> bool: return st != null and str(d[0]) in st)
	var groups := [["GRÉEMENT", FINE_RIG]]
	if not jibe.is_empty():
		groups.append(["JIBE", jibe])
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", roundi(_p(8)))
	bar.visible = groups.size() > 1
	v.add_child(bar)
	var bg := ButtonGroup.new()
	for i in groups.size():
		var b := Button.new()
		b.text = str(groups[i][0])
		b.toggle_mode = true
		b.button_group = bg
		b.button_pressed = i == 0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_show_fine.bind(i))
		for sn in ["pressed", "hover_pressed"]:
			var f := StyleBoxFlat.new()
			f.bg_color = Widgets.PICK
			f.border_color = Widgets.EDGE
			f.set_border_width_all(maxi(1, roundi(_p(2))))
			f.skew = Vector2(UITheme.BUTTON_SKEW, 0.0)
			b.add_theme_stylebox_override(sn, f)
		for cn in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(cn, Widgets.SOFT)
		bar.add_child(b)
		var box := _vbox(6)
		box.visible = i == 0
		v.add_child(box)
		_fine_groups.append([b, box])
		for d in groups[i][1]:
			_add_tuner(box, d, i == 0)


## Curseur d'un réglage fin (d : voir FINE_RIG).
func _add_tuner(box: Control, d: Array, hint: bool) -> void:
	var key := str(d[0])
	var part := str(d[4])
	var t := Widgets.Tuner.new()
	box.add_child(t)
	t.build(_s, str(d[1]), str(d[2]), str(d[3]), hint)
	t.touched.connect(func() -> void: _stage.set_focus(part))
	t.moved.connect(func(x: float) -> void: UITheme.sset(key, x))
	_sliders[key] = t


func _show_fine(i: int) -> void:
	for k in _fine_groups.size():
		(_fine_groups[k][0] as Button).set_pressed_no_signal(k == i)
		(_fine_groups[k][1] as Control).visible = k == i
	_stage.set_focus("")
	_sync_jibe()


## Pendant les réglages de jibe, le matériel prend sa pose en pleine courbe.
func _sync_jibe() -> void:
	var on: bool = _tab == "fine" and _fine_groups.size() > 1 and (_fine_groups[1][1] as Control).visible
	if on and ResourceLoader.exists(JIBE_TUNE):
		_stage.set_jibe_pose((load(JIBE_TUNE) as Script).call("pose", float(UITheme.sget("jibe_edge", 0.5)),
			float(UITheme.sget("jibe_open", 0.5)), float(UITheme.sget("jibe_rig", 0.5))))
	else:
		_stage.set_jibe_pose({})


func _build_right() -> void:
	var rc := _vbox(12)
	rc.anchor_left = 1.0
	rc.anchor_right = 1.0
	rc.offset_left = -_p(RIGHT_X + RIGHT_W)
	rc.offset_right = -_p(RIGHT_X)
	# de la flèche de retour jusqu'au bouton NAVIGUER : la fiche prend la hauteur qui reste
	rc.anchor_bottom = 1.0
	rc.offset_top = _p(TOP_Y)
	rc.offset_bottom = -_p(FOOT_Y + FOOT_H + 12)
	rc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(rc)
	if sport != "wingfoil":
		rc.add_child(_build_perf())
	_fc = ForecastStrip.new()
	_fc.s = _s
	_fc.custom_minimum_size = Vector2(0, _p(236))
	rc.add_child(_fc)


## Espace souple : répartit la hauteur libre entre les blocs de la fiche.
func _stretch() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_perf() -> Control:
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := preload("res://scripts/ui/dark_card.gd").new()
	sb.set_content_margin_all(_p(20))
	card.add_theme_stylebox_override("panel", sb)
	var v := _vbox(10)
	card.add_child(v)
	_gauge = Widgets.PowerGauge.new()
	_gauge.sc = _s
	_gauge.custom_minimum_size = Vector2(0, _p(102))
	v.add_child(_gauge)
	v.add_child(_stretch())
	_advice = Button.new()
	_advice.theme_type_variation = "BigButton"
	_advice.pressed.connect(_apply_advice)
	v.add_child(_advice)
	_advice_miss = _label("", "", 17)
	_advice_miss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_advice_miss)
	v.add_child(_stretch())
	var nums := HBoxContainer.new()
	nums.add_theme_constant_override("separation", roundi(_p(12)))
	v.add_child(nums)
	v.add_child(_stretch())
	for d in [["top_speed_kts", "Vitesse max"], ["plane_min_kts", "Plane dès"]]:
		var n := Widgets.BigNumber.new()
		n.sc = _s
		n.title = str(d[1])
		n.lower_better = d[0] == "plane_min_kts"
		n.custom_minimum_size = Vector2(0, _p(80))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nums.add_child(n)
		_nums[d[0]] = n
	for d in [["early_planing", "Départ au planing"], ["upwind", "Remontée au vent"], ["control", "Contrôle"], ["turn", "Maniabilité"], ["jump", "Saut"]]:
		var b := Widgets.StatBar.new()
		b.sc = _s
		b.title = str(d[1])
		b.custom_minimum_size = Vector2(0, _p(24))
		v.add_child(b)
		_bars[d[0]] = b
	return card


func _build_foot() -> void:
	_go = HomeScreenScript._PlayButton.new()   # texte à gauche, flèche à droite, comme SOLO sur l'accueil
	_go.sc = _s
	_go.fs_k = 0.46
	_go.label = go_label
	_go.anchor_left = 1.0
	_go.anchor_right = 1.0
	_go.anchor_top = 1.0
	_go.anchor_bottom = 1.0
	_go.offset_left = -_p(RIGHT_X + RIGHT_W)
	_go.offset_right = -_p(RIGHT_X)
	_go.offset_top = -_p(FOOT_Y + FOOT_H)
	_go.offset_bottom = -_p(FOOT_Y)
	_go.pressed.connect(func() -> void: done.emit())
	add_child(_go)


# --- Choix ------------------------------------------------------------------------------

func _part_of(tab: String) -> String:
	for d in PARTS[sport]:
		if str(d[0]) == tab:
			return str(d[2])
	return ""


## Ouvre l'onglet d'une pièce ("" = le premier, vue d'ensemble).
func select(tab: String) -> void:
	var whole := tab == ""
	if whole:
		tab = str(PARTS[sport][0][0])
	else:
		_last_tab[sport] = tab
	_tab = tab
	for id in _tabs:
		(_tabs[id] as Widgets.PartTab).selected = id == tab
		(_tabs[id] as Control).queue_redraw()
		(_panels[id] as Control).visible = id == tab
	_stage.set_focus("" if whole else _part_of(tab))
	_sync_jibe()


func _pick_model(kind: String, key: String, mdl: String) -> void:
	if kind == "board" and board_lock != "" and mdl != board_lock:
		return
	_stage.set_focus(kind)
	if str(UITheme.sget(key, "")) == mdl:
		return
	if kind == "board":
		# garde le volume s'il existe dans la gamme, sinon prend le volume habituel du modèle
		var vols: Array = Gear.BOARD_VOLUMES.get(mdl, [])
		if not vols.has(float(UITheme.sget("board_l", 0.0))):
			UITheme.sset("board_l", Gear.default_volume(mdl))
	UITheme.sset(key, mdl)


func _wind() -> float:
	return float(UITheme.sget("wind_kts", 18.0))


func _sail() -> float:
	return sail_lock if sail_lock > 0.0 else float(UITheme.sget("sail_m2", 7.8))


static func _nearest(v: float, opts: Array) -> float:
	var best := float(opts[0])
	for o in opts:
		if absf(float(o) - v) < absf(best - v):
			best = float(o)
	return best


func _advised_sail() -> float:
	return SailSizes.nearest(str(UITheme.sget("sail_model", "slalom")),
			SetupPanel.advised_sail(float(UITheme.sget("rider_kg", 75.0)), _wind()), SAIL_SIZES)


## Aileron accordé à la voile : grande voile, grand aileron.
static func advised_fin(sail: float) -> float:
	return 36.0 if sail <= 5.0 else (40.0 if sail <= 6.3 else (44.0 if sail <= 7.8 else 48.0))


## Aileron conseillé parmi ceux qu'on possède.
static func _advised_owned_fin(sail: float) -> float:
	return _nearest(advised_fin(sail), FIN_SIZES.filter(func(x: float) -> bool: return ShopData.size_owned("fin_cm", x)))


func _advice_sail() -> float:
	return _sail() if sail_lock > 0.0 else _advised_sail()


func _advice_bought() -> bool:
	return absf(_advice_paid - _advice_sail()) < 0.05


func _apply_advice() -> void:
	var a := _advice_sail()
	if not _advice_bought():
		if not Wallet.spend(ADVICE_FINS):
			sync()
			return
		_advice_paid = a
	if sail_lock <= 0.0:
		UITheme.sset("sail_m2", a)
	if sport == "windsurf":
		UITheme.sset("fin_cm", _advised_owned_fin(a))
	_stage.set_focus("")
	_sync_jibe()


# --- Synchronisation ----------------------------------------------------------------------

## « RACE / DOWNWIND SLALOM / PORT GWEN », réduit pour ne pas dépasser la colonne de gauche.
func _sync_title() -> void:
	var parts: Array = []
	for t in context_title.split("·", false):
		parts.append(tr(t.strip_edges()))
	_ctx.text = " / ".join(parts)
	var w := _p(LEFT_X + LEFT_W - BackArrow.TITLE_X)
	var fs := UITheme.px(BackArrow.TITLE_PX, _s)
	_ctx.add_theme_font_size_override("font_size", Widgets.Art.fit(_ctx.get_theme_font("font"), _ctx.text, fs, w))


func sync() -> void:
	var bm := str(UITheme.sget("board_model", "slalom"))
	var sm := str(UITheme.sget("sail_model", "slalom"))
	_sync_title()
	for m in _cards.board:
		var c: Widgets.ModelCard = _cards.board[m]
		c.selected = m == bm
		c.disabled = board_lock != "" and m != board_lock
		c.queue_redraw()
	for m in _cards.sail:
		var c: Widgets.ModelCard = _cards.sail[m]
		c.selected = m == sm
		c.queue_redraw()
	var wb := str(UITheme.sget("boom_model", "alu"))
	for m in _cards.boom:
		var c: Widgets.ModelCard = _cards.boom[m]
		c.selected = m == wb
		c.queue_redraw()
	var adv := _advised_sail()
	for key in _sizes:
		var sp: Widgets.SizePicker = _sizes[key]
		var cur := float(UITheme.sget(key, 0.0))
		match key:
			"board_l":
				sp.values = (Gear.BOARD_VOLUMES.get(bm, []) as Array).duplicate()
				cur = Gear.snap_volume(bm, cur)
				sp.value_text = "%d L" % roundi(cur)
			"sail_m2":
				cur = _sail()
				sp.locked = sail_lock > 0.0
				# gamme de la voile montée ; surface imposée : elle seule
				sp.values = [cur] if sp.locked else SAIL_SIZES.filter(func(x: float) -> bool: return SailSizes.fits(sm, x))
				sp.value_text = "%s m²" % UITheme.fr(cur)
				sp.detail = "IMPOSÉE" if sp.locked else ""
				sp.advised = adv if _advice_bought() and not sp.locked else -1.0   # repère montré une fois le conseil payé
			"fin_cm":
				sp.value_text = "%d cm" % roundi(cur)
				sp.advised = _advised_owned_fin(_sail()) if _advice_bought() else -1.0
			"wing_m2":
				sp.value_text = "AUTO" if cur <= 0.0 else "%s m²" % UITheme.fr(cur, 0)
			"wing_board_l":
				sp.value_text = "AUTO" if cur <= 0.0 else "%d L" % roundi(cur)
			_:
				sp.value_text = "AUTO" if cur <= 0.0 else "%d cm²" % roundi(cur)
		sp.current = cur
		_sync_pics(key, sp)
		sp.queue_redraw()
	for key in _sliders:
		var x := float(UITheme.sget(key, 0.5))
		(_sliders[key] as Widgets.Tuner).show_value(x, _fine_value(key, x), _fine_hint(key, x))
	_sync_tabs(bm, sm)
	_sync_hints()
	if _advice != null:
		var fin_ok := sport != "windsurf" or absf(float(UITheme.sget("fin_cm", 44.0)) - _advised_owned_fin(_sail() if sail_lock > 0.0 else adv)) < 0.5
		var ok := fin_ok and (sail_lock > 0.0 or absf(_sail() - adv) < 0.05)
		var miss := 0 if ok or _advice_bought() else maxi(0, ADVICE_FINS - Wallet.get_balance())
		_advice.disabled = ok or miss > 0
		if ok:
			_advice.text = tr("RÉGLAGE CONSEILLÉ EN PLACE")
		elif _advice_bought():
			_advice.text = tr("METTRE LE RÉGLAGE CONSEILLÉ")
		else:
			_advice.text = tr("RÉGLAGE CONSEILLÉ : %s FINS") % ShopData.fmt(ADVICE_FINS)
		_advice_miss.visible = miss > 0
		_advice_miss.text = tr("Il manque %s FINS") % ShopData.fmt(miss)


## Vraies images des tailles : le modèle choisi du joueur pour la planche et la voile, la boutique pour le reste.
func _sync_pics(key: String, sp: Widgets.SizePicker) -> void:
	sp.pics.clear()
	for x in sp.values:
		var v := float(x)
		if v <= 0.0:
			continue
		match key:
			"board_l":
				var bm := str(UITheme.sget("board_model", "slalom"))
				var bs := Gear.board_specs(bm, v)
				sp.pics[v] = [_thumbs.get_thumb("board", bm), Vector2(float(bs.width_cm), float(bs.length_cm))]
			"sail_m2":
				var t := _thumbs.get_thumb("sail", str(UITheme.sget("sail_model", "slalom")))
				if t != null:
					# mât et wishbone suivent la racine de la surface (SailRig)
					sp.pics[v] = [t, t.get_size() / t.get_size().y * sqrt(v)]
			_:
				sp.pics[v] = GearThumbs.size_pic(key, v)
	sp.queue_redraw()


## Image de la taille en cours (celle du milieu en AUTO).
func _size_tex(key: String) -> Texture2D:
	var sp: Widgets.SizePicker = _sizes[key]
	var ks := sp.pics.keys()
	if ks.is_empty():
		return null
	return sp.pics.get(sp.current, sp.pics[ks[ks.size() / 2]])[0]


func _sync_tabs(bm: String, sm: String) -> void:
	for id in _tabs:
		var t: Widgets.PartTab = _tabs[id]
		match id:
			"board":
				t.value = (_sizes["board_l"] as Widgets.SizePicker).value_text
				t.thumb = _thumbs.get_thumb("board", bm)
			"sail":
				t.value = (_sizes["sail_m2"] as Widgets.SizePicker).value_text
				t.thumb = _thumbs.get_thumb("sail", sm)
			"boom":
				var wb := str(UITheme.sget("boom_model", "alu"))
				t.value = str(BOOM_LABELS.get(wb, wb.to_upper()))
				t.thumb = _thumbs.get_thumb("boom", wb)
			"fine":
				var neutral := _sliders.keys().all(func(k: String) -> bool:
					return k == "boom_h" or absf((_sliders[k] as Widgets.Tuner).value() - 0.5) < 0.01)
				t.value = "NEUTRE" if neutral else "PERSO"
			"fin":
				t.value = (_sizes["fin_cm"] as Widgets.SizePicker).value_text
				t.thumb = _size_tex("fin_cm")
			"foil":
				t.value = (_sizes["foil_cm2"] as Widgets.SizePicker).value_text
				t.thumb = _size_tex("foil_cm2")
			"wing":
				t.value = (_sizes["wing_m2"] as Widgets.SizePicker).value_text
				t.thumb = _size_tex("wing_m2")
			"w_board":
				t.value = (_sizes["wing_board_l"] as Widgets.SizePicker).value_text
				t.thumb = _size_tex("wing_board_l")
			"w_foil":
				t.value = (_sizes["wing_foil_cm2"] as Widgets.SizePicker).value_text
				t.thumb = _size_tex("wing_foil_cm2")
		t.queue_redraw()


func _on_thumb(kind: String, mdl: String, tex: Texture2D) -> void:
	if _cards.has(kind) and _cards[kind].has(mdl):
		var c: Widgets.ModelCard = _cards[kind][mdl]
		c.thumb = tex
		c.queue_redraw()
	var key := str({"board": "board_l", "sail": "sail_m2"}.get(kind, ""))
	if _sizes.has(key):
		_sync_pics(key, _sizes[key])
	_sync_tabs(str(UITheme.sget("board_model", "slalom")), str(UITheme.sget("sail_model", "slalom")))


func refresh() -> void:
	_refresh_pending = false
	_fc.rows = []
	if forecast_src.is_valid():
		var r = forecast_src.call()
		if r is Dictionary:
			_fc.rows = r.get("rows", [])
			_fc.now = int(r.get("now", 0))
	_fc.queue_redraw()
	if _gauge == null or not estimator.is_valid():
		return
	var e = estimator.call()
	if not (e is Dictionary) or e.is_empty():
		return
	_est = e
	_gauge.value = float(_est.get("power", 0.0))
	_gauge.label = str(_est.get("power_label", ""))
	_gauge.wind = _wind()
	_gauge.queue_redraw()
	for k in _nums:
		(_nums[k] as Widgets.BigNumber).set_value(roundi(float(_est.get(k, 0.0))))
	for k in _bars:
		(_bars[k] as Widgets.StatBar).set_value(clampf(float(_est.get(k, 0.0)), 0.0, 1.0))


# --- Textes ---------------------------------------------------------------------------------

func _set_hint(id: String, t: String) -> void:
	if _hints.has(id):
		(_hints[id] as Label).text = t


func _sync_hints() -> void:
	var a := _sail()
	if a <= 6.0:
		_set_hint("sail", "Petite voile : maniable et facile à tenir dans la brise, mais il faut du vent pour planer.")
	elif a <= 7.0:
		_set_hint("sail", "Voile polyvalente : bon compromis entre puissance et contrôle.")
	elif a <= 8.0:
		_set_hint("sail", "Grande voile : déjauge tôt dans le petit temps, plus physique quand ça rentre.")
	else:
		_set_hint("sail", "Très grande voile : plane dans peu de vent, mais lourde à tenir dans les rafales.")
	var fin := float(UITheme.sget("fin_cm", 44.0))
	if fin >= 46.0:
		_set_hint("fin", "Grand aileron : déjauge plus tôt et remonte mieux, mais décroche moins vite au large et soulève la planche dans le clapot.")
	elif fin >= 42.0:
		_set_hint("fin", "Aileron moyen-grand : bonne remontée, appuis fermes. À réduire si la planche s'envole.")
	elif fin >= 38.0:
		_set_hint("fin", "Aileron moyen : planche plus libre et vive, un peu moins de cap au près.")
	else:
		_set_hint("fin", "Petit aileron : contrôle dans la brise et le clapot, mais spin-out plus fréquent et moins de remontée.")
	_set_hint("boom", str({"alu": "Aluminium, simple et solide.", "carbon": "Carbone tissé, à laquer dans CUSTOM.",
		"pro": "Carbone de course : la bordure se règle en navigation."}.get(str(UITheme.sget("boom_model", "alu")), "")))
	var f := float(UITheme.sget("foil_cm2", 1750.0))
	if f >= 1900.0:
		_set_hint("foil", "Grande aile : décolle très tôt et porte beaucoup, stable mais lente et freinée au large.")
	elif f >= 1600.0:
		_set_hint("foil", "Aile polyvalente : décollage facile vers 9 nœuds de vitesse, bonne vitesse en vol.")
	elif f >= 1400.0:
		_set_hint("foil", "Aile rapide : décolle plus tard, plus vive et plus rapide, demande du vent.")
	else:
		_set_hint("foil", "Petite aile de vitesse : décollage tardif, très rapide et nerveuse, pour la brise.")
	_set_hint("wing", "AUTO : la wing se choisit seule selon le vent (grande dans le petit temps, petite dans la brise).")
	_set_hint("w_foil", "Grande aile : décolle tôt, stable mais lente. Petite aile : plus rapide, demande du vent.")


func _fine_value(key: String, x: float) -> String:
	if key == "boom_h":
		return "%d cm" % roundi(lerpf(SailRig.BOOM_LO, SailRig.BOOM_HI, x) * 100.0)
	if key.begins_with("jibe_") and ResourceLoader.exists(JIBE_TUNE):
		return str((load(JIBE_TUNE) as Script).call("value_text", key, x))
	return "%d %%" % roundi(x * 100.0)


func _fine_hint(key: String, x: float) -> String:
	var i := 0 if x < 0.35 else (2 if x > 0.65 else 1)
	match key:
		"outhaul":
			return ["Bordure molle : plus de puissance pour déjauger, moins de vitesse de pointe.",
				"Bordure moyenne : creux équilibré, bon réglage pour commencer.",
				"Bordure dure : voile plate, rapide et contrôlable, mais moins de reprise."][i]
		"mast_foot":
			return ["Pied de mât en arrière : nez libre et planche qui décolle, idéal dans le petit temps.",
				"Pied de mât au milieu : compromis entre vitesse et contrôle.",
				"Pied de mât en avant : planche collée, contrôle dans le surtoilé."][i]
		"boom_h":
			return ["Wishbone bas : poids sur la planche, plus de contrôle dans la brise et le clapot, déjauge un peu plus tard.",
				"Wishbone à hauteur d'épaules : compromis entre puissance et contrôle.",
				"Wishbone haut : la voile soulage la planche, déjauge plus tôt et un peu plus de vitesse, mais plus dur à tenir surtoilé et dans le clapot."][i]
	return ""


# --- Repères sur la vue 3D ----------------------------------------------------------------------

func _process(_dt: float) -> void:
	if not is_visible_in_tree():
		return
	if not _stage.visible and (_thumbs.pending() == 0 or not ScreenTransition.busy()):
		_stage.visible = true
		_stage.snap()
	var x0 := _p(LEFT_X + LEFT_W + 8.0)
	var x1 := size.x - _p(RIGHT_X + RIGHT_W + 8.0)
	for d in _spots:
		var sp: Widgets.Spot = d[0]
		var p := _stage.anchor2(str(d[1]))
		sp.place(p)
		var r := Rect2(sp.position, sp.size)
		sp.visible = not _stage.in_jibe() and r.position.x > x0 and r.end.x < x1 and p.y > _p(20) and p.y < size.y - _p(90)
