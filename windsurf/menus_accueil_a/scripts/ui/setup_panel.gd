class_name SetupPanel
extends Control
## Réglage du matériel : voile, bordure, aileron, pied de mât.
## Occupe la moitié droite de l'écran ; la moitié gauche reste libre pour la vue 3D en gros plan.

signal focus_part(name: String)
signal done
signal back

# remi 20h57 : plus de tailles, petites voiles comprises (sur deux rangées de 7)
const SAIL_SIZES := [3.3, 3.7, 4.0, 4.2, 4.5, 4.7, 5.0, 5.3, 5.8, 6.3, 6.8, 7.3, 7.8, 8.4]
const FIN_SIZES := [36.0, 40.0, 44.0, 48.0]
## remi 17 déc. : plus de marque dans les noms, juste la famille
const BOARD_LABELS := {"slalom": "SLALOM", "rocket": "FREERIDE", "wave": "WAVE", "foil": "FOIL"}
## Ailes avant du foil (cm²), voir Gear.FOIL_SIZES.
const WING_SIZES := [1250.0, 1450.0, 1750.0, 2000.0]
## Une ligne par famille (remi 13 déc.) : ce qui change vraiment sur l'eau.
const BOARD_HINTS := {
	"slalom": "Slalom : la plus rapide, nez qui vole, décolle facilement du clapot. Large en virage et nerveuse.",
	"rocket": "Freeride : colle à l'eau, déjauge tôt, stable et tolérante. Moins rapide qu'une slalom.",
	"wave": "Vague : courte et vive, tourne serré, saute haut et file sur la face des vagues. Lente en ligne droite.",
	"foil": "Foil : vole au-dessus de l'eau dès 8 à 10 nœuds de vitesse, très rapide et silencieuse. Technique : Espace cabre, il faut doser la hauteur.",
}
const SAIL_LABELS := {"slalom": "SHOTSAIL FREERIDE", "race": "SHOTSAIL RACE CAM", "rafale": "SHOTSAIL SLALOM CAM"}

var _s := 1.0
var _built_h := -1.0
var _estimator: Callable
var _est: Dictionary = {}

var _sail_btns: Array = []
var _fin_btns: Array = []
var _wing_btns: Array = []
var _wing_box: VBoxContainer
var _board_btns: Dictionary = {}  # modèle -> Button
var _vol_btns: Array = []         # volumes de la planche choisie (textes posés par _sync)
var _rig_btns: Dictionary = {}    # modèle -> Button
var _outhaul: HSlider
var _mast: HSlider
var _boom: HSlider
## Réglages fins (bordure, aileron, pied de mât, wishbone) dépliés ou non, gardé entre deux ouvertures.
static var _fine_open := false
var _hints: Dictionary = {}       # part -> Label
var _values: Dictionary = {}      # part -> Label
var _wind_label: Label
var _power: _PowerGauge
var _stats: Dictionary = {}       # clé -> Label ou _Meter
var _refresh_queued := false
var _forecast_src: Callable
var _fc: _ForecastStrip
var _ctx_title := ""
var _sail_lock := 0.0
var _board_lock := ""   # Foil Race : planche imposée, les autres boutons sont grisés
var _ctx_label: Label
const RIDER_KG := 70.0  # poids des IA (Windsurfer.RIDER_KG) ; le joueur : Settings.rider_kg

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	resized.connect(_on_resized)
	visibility_changed.connect(func() -> void:
		if visible:
			_sync()
			_refresh())
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)
	_build()

# --- API (contrat) -------------------------------------------------------

## c.call() -> {plane_min_kts, top_speed_kts, control, power, power_label, upwind, early_planing}
func set_estimator(c: Callable) -> void:
	_estimator = c
	_refresh()

## c.call() -> {"rows": [{hour, wind, gust, dir, swell, temp}], "now": index}
func set_forecast_source(c: Callable) -> void:
	_forecast_src = c

## Contexte de lancement : nom du mode et de la map, voile imposée (0 = libre).
func set_context(title: String, sail_lock: float, board_lock: String = "") -> void:
	_ctx_title = title
	_sail_lock = sail_lock
	_board_lock = board_lock
	if _ctx_label != null:
		_ctx_label.text = title
		_ctx_label.visible = title != ""
	_sync()
	_refresh_forecast()

## Ouvre l'écran (raccourci : visible = true fait la même chose).
func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# --- Construction -----------------------------------------------------------

func _on_resized() -> void:
	if absf(size.y - _built_h) > 1.0 and is_inside_tree():
		_build()
		_sync()
		_refresh()

func _p(v: float) -> float:
	return v * _s

func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l

func _hint() -> Label:
	var l := _label("", "DimLabel")
	l.visible = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", UITheme.px(15, _s))
	l.custom_minimum_size = Vector2(_p(200), 0)
	return l

func _section(v: VBoxContainer, title: String, part: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := _label(title.to_upper(), "CapsLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var val := _label("", "ValueLabel")
	h.add_child(val)
	_values[part] = val
	v.add_child(h)
	return h

func _segmented(v: VBoxContainer, values: Array, fmt: Callable, part: String, per_row: int = 99) -> Array:
	var h: HBoxContainer = null
	var grp := ButtonGroup.new()
	var out: Array = []
	for i in values.size():
		var x = values[i]
		if i % per_row == 0:
			if h != null:
				v.add_child(h)
			h = HBoxContainer.new()
			h.add_theme_constant_override("separation", roundi(_p(6)))
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = fmt.call(x)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.pressed.connect(_on_choice.bind(part, float(x)))
		h.add_child(b)
		out.append(b)
	if h != null:
		v.add_child(h)
	return out

func _slider(v: VBoxContainer, _left: String, _right: String, part: String) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.custom_minimum_size = Vector2(0, _p(24))
	sl.value_changed.connect(_on_slide.bind(part))
	sl.drag_started.connect(func() -> void: focus_part.emit(part))
	v.add_child(sl)
	return sl

func _build() -> void:
	for c in get_children():
		c.queue_free()
	_sail_btns.clear()
	_fin_btns.clear()
	_hints.clear()
	_values.clear()
	_stats.clear()
	_s = UITheme.ui_scale(self)
	_built_h = size.y
	theme = UITheme.make(_s)
	_whiten(theme, _s)
	queue_redraw()

	# pas de panneau de fond : un dégradé sombre léger vers la droite (dessiné dans _draw)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.anchor_left = 0.42
	pc.anchor_right = 1.0
	pc.anchor_top = 0.0
	pc.anchor_bottom = 1.0
	pc.offset_left = 0.0
	pc.offset_right = -_p(64)
	pc.offset_top = _p(56)
	pc.offset_bottom = -_p(48)
	add_child(pc)

	# pas de défilement : tout tient à l'écran (titres et boutons seulement, sans descriptions)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", roundi(_p(8)))
	pc.add_child(v)

	_ctx_label = _label(_ctx_title, "CapsLabel")
	_ctx_label.visible = _ctx_title != ""
	v.add_child(_ctx_label)
	v.add_child(_label("MATÉRIEL", "HeaderLabel"))
	_wind_label = _label("", "DimLabel")
	_wind_label.visible = false
	v.add_child(_wind_label)
	v.add_child(_gap(14))

	# remi 13 déc. : moins d'infos et WindProphet bien plus grand. Le tableau des prévisions
	# prend toute la largeur en haut ; dessous, l'essentiel (planche, voile, taille) à gauche
	# et l'estimation courte à droite. Les réglages fins (bordure, aileron, pied de mât,
	# wishbone) sont repliés derrière un bouton.
	_fc = _ForecastStrip.new()
	_fc.s = _s
	_fc.custom_minimum_size = Vector2(0, _p(250))
	v.add_child(_fc)
	v.add_child(_gap(10))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", roundi(_p(64)))
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.7
	cols.add_child(scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", roundi(_p(7)))
	# marge à droite : la barre de défilement ne passe plus par-dessus le contenu
	var lm := MarginContainer.new()
	lm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lm.add_theme_constant_override("margin_right", roundi(_p(26)))
	scroll.add_child(lm)
	lm.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", roundi(_p(8)))
	cols.add_child(right)

	_section(left, "Planche", "board_model")
	_board_btns = _model_picker(left, "board_model", UITheme.class_const("Gear", "BOARD_MODELS", ["slalom", "rocket", "wave"]), BOARD_LABELS, "board")
	_hints["board_model"] = _hint()
	left.add_child(_hints["board_model"])
	left.add_child(_gap(8))

	# volume : 6 cases au plus, libellés selon le modèle (vague 60-100 L, autres 92-142 L)
	_section(left, "Volume", "board_l")
	_vol_btns = _vol_row(left)
	_hints["board_l"] = _hint()
	left.add_child(_hints["board_l"])
	left.add_child(_gap(8))

	# aile de foil : seulement avec la planche foil, juste sous le volume (réglage essentiel)
	_wing_box = VBoxContainer.new()
	_wing_box.add_theme_constant_override("separation", roundi(_p(7)))
	left.add_child(_wing_box)
	_section(_wing_box, "Aile de foil", "wing")
	_wing_btns = _segmented(_wing_box, WING_SIZES, func(x: float) -> String: return "%d cm²" % roundi(x), "wing")
	_hints["wing"] = _hint()
	_wing_box.add_child(_hints["wing"])
	_wing_box.add_child(_gap(8))

	_section(left, "Voile", "sail_model")
	_rig_btns = _model_picker(left, "sail_model", UITheme.class_const("SailRig", "SAIL_MODELS", ["slalom", "race", "rafale"]), SAIL_LABELS, "sail")
	_hints["sail_model"] = _hint()
	left.add_child(_hints["sail_model"])
	left.add_child(_gap(8))

	_section(left, "Taille de voile", "sail")
	_sail_btns = _segmented(left, SAIL_SIZES, func(x: float) -> String: return UITheme.fr(x), "sail", 7)
	_hints["sail"] = _hint()
	left.add_child(_hints["sail"])
	left.add_child(_gap(10))

	# réglages fins, repliés par défaut
	var fine := VBoxContainer.new()
	fine.add_theme_constant_override("separation", roundi(_p(7)))
	fine.visible = _fine_open
	var tg := Button.new()
	tg.text = ("▾  " if _fine_open else "▸  ") + tr("RÉGLAGES FINS")
	tg.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tg.flat = true
	tg.custom_minimum_size = Vector2(0, _p(36))
	tg.pressed.connect(func() -> void:
		_fine_open = not _fine_open
		fine.visible = _fine_open
		tg.text = ("▾  " if _fine_open else "▸  ") + tr("RÉGLAGES FINS"))
	left.add_child(tg)
	left.add_child(fine)

	_section(fine, "Bordure", "outhaul")
	_outhaul = _slider(fine, "Molle", "Dure", "outhaul")
	_hints["outhaul"] = _hint()
	fine.add_child(_hints["outhaul"])
	fine.add_child(_gap(8))

	_section(fine, "Aileron", "fin")
	_fin_btns = _segmented(fine, FIN_SIZES, func(x: float) -> String: return "%d cm" % roundi(x), "fin")
	_hints["fin"] = _hint()
	fine.add_child(_hints["fin"])
	fine.add_child(_gap(8))

	_section(fine, "Pied de mât", "mastfoot")
	_mast = _slider(fine, "Arrière", "Avant", "mastfoot")
	_hints["mastfoot"] = _hint()
	fine.add_child(_hints["mastfoot"])
	fine.add_child(_gap(8))

	_section(fine, "Hauteur du wishbone", "boom")
	_boom = _slider(fine, "Bas", "Haut", "boom")
	_hints["boom"] = _hint()
	fine.add_child(_hints["boom"])

	right.add_child(_label("ESTIMATION", "SubHeader"))
	_power = _PowerGauge.new()
	_power.s = _s
	_power.custom_minimum_size = Vector2(0, _p(78))
	right.add_child(_power)
	right.add_child(_gap(4))
	_stat_number(right, "plane_min_kts", "Vent mini pour planer")
	_stat_number(right, "top_speed_kts", "Vitesse max")
	_stat_number(right, "advised_sail", "Voile conseillée")
	right.add_child(_gap(4))
	_stat_meter(right, "turn", "Maniabilité")
	_stat_meter(right, "jump", "Saut")

	# actions en bas à droite : RETOUR (gris) puis NAVIGUER (bleu) tout à droite
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", roundi(_p(12)))
	v.add_child(foot)
	var bk := Button.new()
	bk.text = "RETOUR"
	bk.theme_type_variation = "BigButton"
	bk.custom_minimum_size = Vector2(_p(180), _p(54))
	bk.pressed.connect(func() -> void: back.emit())
	foot.add_child(bk)
	var go := Button.new()
	go.text = "NAVIGUER"
	go.theme_type_variation = "AccentButton"
	go.custom_minimum_size = Vector2(_p(260), _p(54))
	go.pressed.connect(func() -> void: done.emit())
	foot.add_child(go)
	upper_buttons(self)

## Écran Matériel : tout en blanc (boutons, textes, curseurs) et police du titre
## (Barlow Condensed gras italique) pour les titres et les boutons. Angles vifs, penchés.
static func _whiten(t: Theme, s: float) -> void:
	var title := UITheme.font_num()
	t.set_font("font", "HeaderLabel", UITheme.font_title())
	t.set_font_size("font_size", "HeaderLabel", UITheme.px(48, s))
	t.set_color("font_color", "HeaderLabel", Color.WHITE)
	t.set_color("font_color", "AccentLabel", Color.WHITE)
	t.set_color("font_color", "CapsLabel", Color(1, 1, 1, 0.72))
	t.set_color("font_color", "ValueLabel", Color.WHITE)
	t.set_color("font_color", "DimLabel", Color(1, 1, 1, 0.66))
	t.set_color("font_color", "Label", Color.WHITE)
	# titres de colonne (CHOIX, ESTIMATION) : police du titre, blanc
	t.set_type_variation("SubHeader", "Label")
	t.set_font("font", "SubHeader", UITheme.font_title())
	t.set_font_size("font_size", "SubHeader", UITheme.px(28, s))
	t.set_color("font_color", "SubHeader", Color.WHITE)
	style_buttons(t, s, ["Button", "BigButton", "AccentButton"])
	for typ in ["Button", "BigButton", "AccentButton"]:
		t.set_font("font", typ, title)
		t.set_font_size("font_size", typ, UITheme.px(22 if typ != "Button" else 19, s))
	var fill := UITheme._flat(Color(1, 1, 1, 0.9), Color(0, 0, 0, 0), s, 0.0, 0.0, 0.0, 2.0)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_stylebox("separator", "HSeparator", UITheme._line_box(Color(1, 1, 1, 0.22), 1.0, s))
	style_sliders(t, s)

const BLUE := Color(0.08, 0.47, 1.0)

## Boutons sans bordure : fond en dégradé léger (blanc translucide vers transparent),
## principal / sélectionné / focus en bleu électrique, texte blanc. Parallélogrammes penchés.
static func style_buttons(t: Theme, s: float, typs: Array) -> void:
	for typ in typs:
		var big: bool = typ != "Button"
		var mh: float = 26.0 if big else 16.0
		var mv: float = 13.0 if big else 8.0
		var accent: bool = typ == "AccentButton"
		var n := _GradBox.make(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.03), s, mh, mv)
		var h := _GradBox.make(Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.08), s, mh, mv)
		var on := _GradBox.make(BLUE, Color(BLUE.r, BLUE.g, BLUE.b, 0.78), s, mh, mv)
		var on_h := _GradBox.make(BLUE.lightened(0.15), Color(BLUE.r, BLUE.g, BLUE.b, 0.9), s, mh, mv)
		# choix sélectionné (bascule) : blanc, texte sombre ; seul le bouton principal est bleu
		var sel := _GradBox.make(Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.78), s, mh, mv)
		t.set_stylebox("normal", typ, on if accent else n)
		t.set_stylebox("hover", typ, on_h if accent else h)
		t.set_stylebox("pressed", typ, on if accent else sel)
		t.set_stylebox("hover_pressed", typ, on_h if accent else sel)
		t.set_stylebox("focus", typ, on if accent else _GradBox.make(Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.04), s, mh, mv))
		t.set_stylebox("disabled", typ, _GradBox.make(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.0), s, mh, mv))
		for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(c, typ, Color.WHITE)
		if not accent:
			t.set_color("font_pressed_color", typ, Color(0.04, 0.06, 0.1))
			t.set_color("font_hover_pressed_color", typ, Color(0.04, 0.06, 0.1))
		# texte des boutons : police du titre, gras
		t.set_font("font", typ, UITheme.font_num())
		t.set_color("font_disabled_color", typ, Color(1, 1, 1, 0.35))

## Texte de tous les boutons en MAJUSCULES (sauf les valeurs chiffrées : "5,8 m²", "44 cm").
static func upper_buttons(n: Node) -> void:
	if n is OptionButton:
		var ob := n as OptionButton
		for i in ob.item_count:
			ob.set_item_text(i, ob.get_item_text(i).to_upper())
		if ob.selected >= 0:
			ob.text = ob.get_item_text(ob.selected)
	elif n is Button:
		var b := n as Button
		if b.text != "" and not b.text.substr(0, 1).is_valid_int():
			b.text = b.text.to_upper()
	for c in n.get_children():
		upper_buttons(c)

## Curseurs : poignée en parallélogramme penché, piste fine ; interrupteurs penchés.
static func style_sliders(t: Theme, s: float) -> void:
	var g := _para_icon(UITheme.px(13, s), UITheme.px(24, s), Color.WHITE)
	var gh := _para_icon(UITheme.px(13, s), UITheme.px(24, s), BLUE.lightened(0.2))
	for typ in ["HSlider"]:
		t.set_icon("grabber", typ, g)
		t.set_icon("grabber_highlight", typ, gh)
		t.set_icon("grabber_disabled", typ, g)
	t.set_icon("checked", "CheckButton", switch_icon(true, s))
	t.set_icon("unchecked", "CheckButton", switch_icon(false, s))

## Parallélogramme plein penché vers la droite (même pente que les boutons).
static func _para_icon(w: int, h: int, col: Color) -> ImageTexture:
	var k := UITheme.BUTTON_SKEW * h * 0.5
	var W := w + ceili(k * 2.0)
	var img := Image.create(W, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var sh := k * (1.0 - 2.0 * (y + 0.5) / h) + k
		for x in W:
			var a := clampf(minf(x + 0.5 - sh, sh + w - (x + 0.5)) + 0.5, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, col.a * a))
	return ImageTexture.create_from_image(img)

## Interrupteur penché : piste en parallélogramme, curseur penché blanc (bleu quand actif).
static func switch_icon(on: bool, s: float) -> ImageTexture:
	var w := UITheme.px(40, s)
	var h := UITheme.px(18, s)
	var k := UITheme.BUTTON_SKEW * h * 0.5
	var W := w + ceili(k * 2.0)
	var img := Image.create(W, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var m := maxf(2.0, 2.0 * s)
	var kw := (h - 2.0 * m) * 1.1
	var x0 := (w - m - kw) if on else m
	var track := Color(BLUE.r, BLUE.g, BLUE.b, 0.9) if on else Color(1, 1, 1, 0.16)
	var knob := Color.WHITE if on else Color(1, 1, 1, 0.6)
	for y in h:
		var sh := k * (1.0 - 2.0 * (y + 0.5) / h) + k
		for x in W:
			var xx := x + 0.5 - sh
			if xx < 0.0 or xx > w:
				continue
			var c := track
			if y >= m and y < h - m and xx >= x0 and xx <= x0 + kw:
				c = knob
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

## Dégradé sombre léger qui fonce vers la droite, sous les réglages.
func _draw() -> void:
	var w := size.x
	var h := size.y
	var x0 := w * 0.28
	var c0 := Color(0.0, 0.02, 0.05, 0.0)
	var c1 := Color(0.0, 0.02, 0.05, 0.78)
	draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(w, 0), Vector2(w, h), Vector2(x0, h)]),
		PackedColorArray([c0, c1, c1, c0]))

## Deux boutons ou plus pour choisir un modèle (planche ou voile).
func _model_picker(v: VBoxContainer, key: String, models: Array, labels: Dictionary, part: String) -> Dictionary:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var out := {}
	for mdl in models:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = str(labels.get(mdl, str(mdl).capitalize()))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.pressed.connect(func() -> void:
			focus_part.emit(part)
			if str(UITheme.sget(key, "")) != str(mdl):
				if key == "board_model":
					_fit_volume(str(mdl))
				UITheme.sset(key, str(mdl))
			_update_texts()
			_queue_refresh())
		h.add_child(b)
		out[str(mdl)] = b
	v.add_child(h)
	return out

## Garde le volume s'il existe dans la gamme du modèle, sinon prend son volume habituel.
func _fit_volume(mdl: String) -> void:
	var vols: Array = _volumes(mdl)
	var cur := float(UITheme.sget("board_l", 0.0))
	for v in vols:
		if absf(float(v) - cur) < 0.5:
			return
	UITheme.sset("board_l", float(UITheme.static_call("Gear", "default_volume", [mdl], 100.0)))

func _volumes(mdl: String) -> Array:
	var all = UITheme.class_const("Gear", "BOARD_VOLUMES", {})
	if all is Dictionary and all.has(mdl):
		return all[mdl]
	return []

func _vol_row(v: VBoxContainer) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var out: Array = []
	for i in 6:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.pressed.connect(func() -> void:
			var vols := _volumes(str(UITheme.sget("board_model", "slalom")))
			if i < vols.size():
				focus_part.emit("board")
				UITheme.sset("board_l", float(vols[i]))
				_update_texts()
				_queue_refresh())
		h.add_child(b)
		out.append(b)
	v.add_child(h)
	return out

func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _p(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _stat_number(v: VBoxContainer, key: String, title: String) -> void:
	var h := HBoxContainer.new()
	var l := _label(title)
	l.add_theme_font_size_override("font_size", UITheme.px(15, _s))
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.66))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var val := _label("—", "ValueLabel")
	val.add_theme_font_size_override("font_size", UITheme.px(22, _s))
	h.add_child(val)
	v.add_child(h)
	_stats[key] = val

func _stat_meter(v: VBoxContainer, key: String, title: String) -> void:
	var l := _label(title.to_upper(), "CapsLabel")
	v.add_child(l)
	var mt := _Meter.new()
	mt.s = _s
	mt.custom_minimum_size = Vector2(0, _p(10))
	v.add_child(mt)
	_stats[key] = mt

# --- Synchronisation ----------------------------------------------------------

func _sync() -> void:
	if _outhaul == null:
		return
	var sail := float(UITheme.sget("sail_m2", 7.8))
	var fin := float(UITheme.sget("fin_cm", 44.0))
	var bm := str(UITheme.sget("board_model", "slalom"))
	for k in _board_btns:
		(_board_btns[k] as Button).set_pressed_no_signal(k == bm)
		(_board_btns[k] as Button).disabled = _board_lock != "" and k != _board_lock
	var vols := _volumes(bm)
	var bl := float(UITheme.static_call("Gear", "snap_volume", [bm, float(UITheme.sget("board_l", 0.0))], 0.0))
	for i in _vol_btns.size():
		var vb := _vol_btns[i] as Button
		vb.visible = i < vols.size()
		if i < vols.size():
			vb.text = "%d L" % roundi(float(vols[i]))
			vb.set_pressed_no_signal(absf(float(vols[i]) - bl) < 0.5)
	var sm := str(UITheme.sget("sail_model", "slalom"))
	for k in _rig_btns:
		(_rig_btns[k] as Button).set_pressed_no_signal(k == sm)
	if _sail_lock > 0.0:
		sail = _sail_lock
	for i in _sail_btns.size():
		var b := _sail_btns[i] as Button
		b.set_pressed_no_signal(absf(SAIL_SIZES[i] - sail) < 0.05)
		b.disabled = _sail_lock > 0.0
		b.visible = _sail_lock <= 0.0
	for i in _fin_btns.size():
		(_fin_btns[i] as Button).set_pressed_no_signal(absf(FIN_SIZES[i] - fin) < 0.5)
	var wg := float(UITheme.sget("foil_cm2", 1750.0))
	for i in _wing_btns.size():
		(_wing_btns[i] as Button).set_pressed_no_signal(absf(WING_SIZES[i] - wg) < 1.0)
	if _wing_box != null:
		_wing_box.visible = bm == "foil"
	_outhaul.set_value_no_signal(float(UITheme.sget("outhaul", 0.5)))
	_mast.set_value_no_signal(float(UITheme.sget("mast_foot", 0.5)))
	_boom.set_value_no_signal(float(UITheme.sget("boom_h", 0.5)))
	_update_texts()

func _on_setting_changed(key: String) -> void:
	if not visible:
		return
	if key in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "wind_kts", "wind_from_deg", "gust_pct", "board_model", "board_l", "sail_model", "rider_kg", "boom_h", "foil_cm2"]:
		_sync()
		_queue_refresh()

func _on_choice(part: String, x: float) -> void:
	focus_part.emit(part)
	UITheme.sset({"sail": "sail_m2", "wing": "foil_cm2"}.get(part, "fin_cm"), x)
	_update_texts()
	_queue_refresh()

func _on_slide(x: float, part: String) -> void:
	focus_part.emit(part)
	UITheme.sset({"outhaul": "outhaul", "boom": "boom_h"}.get(part, "mast_foot"), x)
	_update_texts()
	_queue_refresh()

func _queue_refresh() -> void:
	# main reconstruit le matériel sur Settings.changed : on lit l'estimation juste après.
	if not _refresh_queued:
		_refresh_queued = true
		call_deferred("_refresh")

func _refresh() -> void:
	_refresh_queued = false
	_est = {}
	if _estimator.is_valid():
		var r = _estimator.call()
		if r is Dictionary:
			_est = r
	_update_texts()
	_refresh_forecast()
	if _power == null:
		return
	_power.value = float(_est.get("power", 0.0))
	_power.label = str(_est.get("power_label", ""))
	_power.has_value = _est.has("power")
	_power.queue_redraw()
	var pm: Label = _stats.get("plane_min_kts")
	if pm != null:
		pm.text = ("%d nds" % roundi(float(_est.plane_min_kts))) if _est.has("plane_min_kts") else "—"
	var ts: Label = _stats.get("top_speed_kts")
	if ts != null:
		ts.text = ("%d nds" % roundi(float(_est.top_speed_kts))) if _est.has("top_speed_kts") else "—"
	for k in ["early_planing", "upwind", "control", "turn", "jump"]:
		var mt: _Meter = _stats.get(k)
		if mt != null:
			mt.value = clampf(float(_est.get(k, 0.0)), 0.0, 1.0)
			mt.queue_redraw()

# --- Textes d'explication -------------------------------------------------------

func _update_texts() -> void:
	if _wind_label == null:
		return
	var w := float(UITheme.sget("wind_kts", 18.0))
	var dir := float(UITheme.sget("wind_from_deg", 250.0))
	var g := float(UITheme.sget("gust_pct", 25.0))
	_wind_label.text = "Vent actuel : %d nds de %s, rafales à %d nds." % [roundi(w), UITheme.cardinal(dir), roundi(w * (1.0 + g / 100.0))]

	var sail := float(UITheme.sget("sail_m2", 7.8))
	if _sail_lock > 0.0:
		sail = _sail_lock
	var kg := float(UITheme.sget("rider_kg", 75.0))
	_set_value("weight", "%d kg" % roundi(kg))
	var bk := float(UITheme.sget("boom_h", 0.5))
	_set_value("boom", "%d cm" % roundi(lerpf(SailRig.BOOM_LO, SailRig.BOOM_HI, bk) * 100.0))
	var oh := float(UITheme.sget("outhaul", 0.5))
	var fin := float(UITheme.sget("fin_cm", 44.0))
	var mf := float(UITheme.sget("mast_foot", 0.5))
	_set_value("sail", UITheme.fr(sail) + " m²" + ("  ·  IMPOSÉE" if _sail_lock > 0.0 else ""))
	var adv: Label = _stats.get("advised_sail")
	if adv != null:
		adv.text = UITheme.fr(advised_sail(kg, w)) + " m²"
	_set_value("outhaul", "%d %%" % roundi(oh * 100.0))
	_set_value("fin", "%d cm" % roundi(fin))
	_set_value("mastfoot", "%d %%" % roundi(mf * 100.0))

	# Modèles : fiches lues dans Gear.board_specs / SailRig.sail_specs
	var bm := str(UITheme.sget("board_model", "slalom"))
	var bs = UITheme.static_call("Gear", "board_specs", [bm, float(UITheme.sget("board_l", 0.0))], {})
	if bs is Dictionary and not bs.is_empty():
		var bl := float(bs.get("volume_l", 0.0))
		_set_value("board_model", str(bs.get("family", "")).to_upper())
		_set_hint("board_model", tr(str(BOARD_HINTS.get(bm, ""))))
		_set_value("board_l", "%d L  ·  %d × %d cm" % [roundi(bl), int(bs.get("length_cm", 0)), int(bs.get("width_cm", 0))])
		var dv := float(UITheme.static_call("Gear", "default_volume", [bm], bl))
		if bl + 0.5 < kg + 10.0:
			_set_hint("board_l", "Planche qui coule à l'arrêt : waterstart obligatoire, très vive au planing.")
		elif bl > dv + 5.0:
			_set_hint("board_l", "Plus de volume : déjauge plus tôt et plus stable, mais moins rapide et moins vive.")
		elif bl < dv - 5.0:
			_set_hint("board_l", "Moins de volume : plus vive et plus facile à tenir dans le vent fort, déjauge plus tard.")
		else:
			_set_hint("board_l", "Volume habituel de cette planche.")
	else:
		_set_value("board_model", "")
		_set_hint("board_model", "")
	var sm := str(UITheme.sget("sail_model", "slalom"))
	var ss = UITheme.static_call("SailRig", "sail_specs", [sm], {})
	if ss is Dictionary and not ss.is_empty():
		var spw := float(ss.get("power_mult", 1.0))
		_set_value("sail_model", ("+%d %% puissance" % roundi((spw - 1.0) * 100.0)) if spw > 1.005 else "")
		var sp: Array = []
		if spw > 1.005:
			sp.append("plus de puissance")
		if float(ss.get("top_speed_mult", 1.0)) > 1.005:
			sp.append("plus de vitesse")
		if float(ss.get("flutter_mult", 1.0)) < 0.95:
			sp.append("plus rigide, faseye moins")
		if sp.is_empty():
			_set_hint("sail_model", "SHOTSAIL FREERIDE : tolérante et facile à régler.")
		else:
			_set_hint("sail_model", "Voile de course : %s." % ", ".join(sp))
	else:
		_set_value("sail_model", "")
		_set_hint("sail_model", "")

	var sail_t: String
	if sail <= 6.0:
		sail_t = "Petite voile : maniable et facile à tenir dans la brise, mais il faut du vent pour planer."
	elif sail <= 7.0:
		sail_t = "Voile polyvalente : bon compromis entre puissance et contrôle."
	elif sail <= 8.0:
		sail_t = "Grande voile : déjauge tôt dans le petit temps, plus physique quand ça rentre."
	else:
		sail_t = "Très grande voile : plane dans peu de vent, mais lourde à tenir dans les rafales."
	var pw := float(_est.get("power", 0.0))
	if _est.has("power"):
		if pw > 0.45:
			sail_t += " Ici, vous êtes surtoilé : prenez plus petit."
		elif pw < -0.45:
			sail_t += " Ici, vous êtes sous-toilé : prenez plus grand."
	_set_hint("sail", sail_t)

	if oh < 0.35:
		_set_hint("outhaul", "Bordure molle : plus de puissance pour déjauger, moins de vitesse de pointe.")
	elif oh > 0.65:
		_set_hint("outhaul", "Bordure dure : voile plate, rapide et contrôlable, mais moins de reprise.")
	else:
		_set_hint("outhaul", "Bordure moyenne : creux équilibré, bon réglage pour commencer.")

	var wg := float(UITheme.sget("foil_cm2", 1750.0))
	_set_value("wing", "%d cm²" % roundi(wg))
	if wg >= 1900.0:
		_set_hint("wing", "Grande aile : décolle très tôt et porte beaucoup, stable mais lente et freinée au large.")
	elif wg >= 1600.0:
		_set_hint("wing", "Aile polyvalente : décollage facile vers 9 nœuds de vitesse, bonne vitesse en vol.")
	elif wg >= 1400.0:
		_set_hint("wing", "Aile rapide : décolle plus tard, plus vive et plus rapide, demande du vent.")
	else:
		_set_hint("wing", "Petite aile de vitesse : décollage tardif, très rapide et nerveuse, pour la brise.")
	if fin >= 46.0:
		_set_hint("fin", "Grand aileron : déjauge plus tôt et remonte mieux, mais décroche moins vite au large et soulève la planche dans le clapot.")
	elif fin >= 42.0:
		_set_hint("fin", "Aileron moyen-grand : bonne remontée, appuis fermes. À réduire si la planche s'envole.")
	elif fin >= 38.0:
		_set_hint("fin", "Aileron moyen : planche plus libre et vive, un peu moins de cap au près.")
	else:
		_set_hint("fin", "Petit aileron : contrôle dans la brise et le clapot, mais spin-out plus fréquent et moins de remontée.")

	if mf > 0.65:
		_set_hint("mastfoot", "Pied de mât en avant : planche collée, contrôle dans le surtoilé.")
	elif mf < 0.35:
		_set_hint("mastfoot", "Pied de mât en arrière : nez libre et planche qui décolle, idéal dans le petit temps.")
	else:
		_set_hint("mastfoot", "Pied de mât au milieu : compromis entre vitesse et contrôle.")

	if bk > 0.65:
		_set_hint("boom", "Wishbone haut : la voile soulage la planche, déjauge plus tôt et un peu plus de vitesse, mais plus dur à tenir surtoilé et dans le clapot.")
	elif bk < 0.35:
		_set_hint("boom", "Wishbone bas : poids sur la planche, plus de contrôle dans la brise et le clapot, déjauge un peu plus tard.")
	else:
		_set_hint("boom", "Wishbone à hauteur d'épaules : compromis entre puissance et contrôle.")

## Taille de voile conseillée : poids du rider et vent moyen.
## Calée sur la physique du jeu (windsurfer.estimate) : la voile conseillée donne « bien toilé »
## (indice de toilage ~0) au travers. 18 nds -> 7,4 ; 22 -> 5,6 ; 26 -> 4,4 ; 30 -> 3,6 (remi 20h53).
static func advised_sail(kg: float, wind_kts: float) -> float:
	return clampf(kg / 70.0 * 451.0 / pow(maxf(wind_kts, 6.0), 1.42), 3.3, 9.0)

func _refresh_forecast() -> void:
	if _fc == null:
		return
	_fc.rows = []
	if _forecast_src.is_valid():
		var r = _forecast_src.call()
		if r is Dictionary:
			_fc.rows = r.get("rows", [])
			_fc.now = int(r.get("now", 0))
	_fc.queue_redraw()

func _set_hint(part: String, t: String) -> void:
	var l: Label = _hints.get(part)
	if l != null:
		l.text = t

func _set_value(part: String, t: String) -> void:
	var l: Label = _values.get(part)
	if l != null:
		l.text = t

func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		back.emit()
		get_viewport().set_input_as_handled()

# --- Petits widgets dessinés -----------------------------------------------------

class _Meter extends Control:
	var value := 0.0
	var s := 1.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(1, 1, 1, 0.12))
		var col := Color(1, 1, 1, 0.9)
		draw_rect(Rect2(r.position, Vector2(r.size.x * value, r.size.y)), col)
		for k in range(1, 5):
			var x := r.size.x * k / 5.0
			draw_line(Vector2(x, 0), Vector2(x, r.size.y), Color(0, 0, 0, 0.4), 1.0)

class _PowerGauge extends Control:
	var value := 0.0
	var label := ""
	var has_value := false
	var s := 1.0

	func _draw() -> void:
		var w := size.x
		var y := 34.0 * s
		var h := 12.0 * s
		var third := w / 3.0
		draw_rect(Rect2(Vector2(0, y), Vector2(third, h)), Color(1, 1, 1, 0.18))
		draw_rect(Rect2(Vector2(third, y), Vector2(third, h)), Color(1, 1, 1, 0.4))
		draw_rect(Rect2(Vector2(third * 2.0, y), Vector2(third, h)), Color(1, 1, 1, 0.18))
		var caps := UITheme.font_caps(UITheme.px(2, s))
		var fs := UITheme.px(10, s)
		var dim := Color(1, 1, 1, 0.66)
		UITheme.text(self, caps, Vector2(third * 0.5, y + h + 16.0 * s), "SOUS-TOILÉ", fs, dim, 0)
		UITheme.text(self, caps, Vector2(third * 1.5, y + h + 16.0 * s), "BIEN TOILÉ", fs, dim, 0)
		UITheme.text(self, caps, Vector2(third * 2.5, y + h + 16.0 * s), "SURTOILÉ", fs, dim, 0)
		if not has_value:
			UITheme.text(self, UITheme.font(), Vector2(0, 22.0 * s), "Estimation indisponible.", UITheme.px(15, s), UITheme.TEXT_FAINT)
			return
		var x := w * (0.5 + 0.5 * clampf(value, -1.0, 1.0))
		draw_rect(Rect2(Vector2(x - 2.5 * s, y - 6.0 * s), Vector2(5.0 * s, h + 12.0 * s)), UITheme.TEXT)
		var col := Color.WHITE
		UITheme.text(self, UITheme.font_num(), Vector2(0, 22.0 * s), label, UITheme.px(22, s), col)

## Prévisions compactes (WindProphet) : vent, rafales, direction, houle, puis barres heure par heure.
class _ForecastStrip extends Control:
	## Tableau WindProphet de l'écran Matériel : mêmes lignes, couleurs et logo que celui de la
	## carte (forecast.gd) : heures, vent, rafales, direction, vagues, température ; colonne de
	## l'heure de départ éclairée.
	var rows: Array = []
	var now := 0
	var s := 1.0
	var _logo: Texture2D
	const FC := preload("res://scripts/ui/forecast.gd")

	func _fs(v: float) -> int:
		return UITheme.px(v, s)

	func _draw() -> void:
		var w := size.x
		var dim := Color(1, 1, 1, 0.6)
		# fond : dégradé sombre léger, angles vifs
		var c0 := Color(0.02, 0.03, 0.05, 0.55)
		var c1 := Color(0.02, 0.03, 0.05, 0.25)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, size.y)]), PackedColorArray([c0, c1, c1, c0]))
		var pad := 12.0 * s
		var ly := pad + 24.0 * s
		if _logo == null and ResourceLoader.exists(FC.LOGO_PATH):
			_logo = load(FC.LOGO_PATH)
		if _logo != null:
			var lh := 24.0 * s
			var lw := lh * float(_logo.get_width()) / maxf(1.0, float(_logo.get_height()))
			draw_texture_rect(_logo, Rect2(Vector2(pad, ly - 20.0 * s), Vector2(lw, lh)), false)
		else:
			UITheme.text(self, UITheme.font_title(), Vector2(pad, ly), "WindProphet", _fs(22), Color.WHITE)
		UITheme.text(self, UITheme.font(), Vector2(w - pad, ly - 2.0 * s), "Prévisions du jour", _fs(15), Color(1, 1, 1, 0.8), 1)
		if rows.is_empty():
			UITheme.text(self, UITheme.font(), Vector2(pad, ly + 40.0 * s), "Prévisions indisponibles.", _fs(15), dim)
			return
		var top := ly + 14.0 * s
		var label_w := 110.0 * s
		var head_h := 30.0 * s
		var row_h := (size.y - top - head_h - pad) / float(FC.ROWS.size())
		var x0 := pad + label_w
		var cw := (w - pad * 2.0 - label_w) / float(rows.size())
		var gap := maxf(1.0, 1.5 * s)
		var fb := UITheme.font_bold()
		# remi 13 déc. : tableau agrandi, chiffres à l'échelle des cases (lisibles d'un coup d'œil)
		var ts := clampf(minf(cw / (36.0 * s), row_h / (30.0 * s)), 0.85, 1.7)
		# colonne de l'heure de départ
		var ni := clampi(now, 0, rows.size() - 1)
		draw_rect(Rect2(Vector2(x0 + cw * ni, top), Vector2(cw, head_h + row_h * FC.ROWS.size())).grow(gap), Color(1, 1, 1, 0.14))
		for i in rows.size():
			var hc := Color.WHITE if i == ni else Color(1, 1, 1, 0.7)
			UITheme.text_mid(self, fb, Vector2(x0 + cw * (i + 0.5), top + head_h * 0.5), "%dh" % int(rows[i].get("hour", 0)), _fs(15 * ts), hc, 0)
		for r in FC.ROWS.size():
			var key: String = FC.ROWS[r]
			var yc := top + head_h + row_h * (r + 0.5)
			var lab: Array = FC.ROW_LABELS[key]
			var lt := str(lab[0]).capitalize() + ((" (" + str(lab[1]) + ")") if lab[1] != "" else "")
			UITheme.text_mid(self, UITheme.font(), Vector2(pad, yc), lt, _fs(14 * minf(ts, 1.25)), Color(1, 1, 1, 0.9))
			for i in rows.size():
				var d: Dictionary = rows[i]
				var cr := Rect2(Vector2(x0 + cw * i, top + head_h + row_h * r), Vector2(cw, row_h)).grow(-gap * 0.5)
				var c := cr.get_center()
				match key:
					"wind", "gust":
						var v := float(d.get(key, 0.0))
						var bg: Color = FC._windy(v)
						draw_rect(cr, bg)
						UITheme.text_mid(self, fb, c, str(roundi(v)), _fs((17.0 if key == "wind" else 15.0) * ts), UITheme.ink_on(bg), 0)
					"dir":
						var b := deg_to_rad(float(d.get("dir", 0.0)) + 180.0)
						UITheme.arrow(self, c, Vector2(sin(b), -cos(b)), minf(18.0 * s * ts, row_h * 0.7), 5.0 * s * ts, UITheme.TEXT)
					"swell":
						UITheme.text_mid(self, fb, c, UITheme.fr(float(d.get("swell", 0.0))), _fs(15 * ts), Color.WHITE, 0)
					"temp":
						UITheme.text_mid(self, fb, c, str(roundi(float(d.get("temp", 0.0)))) + "°", _fs(15 * ts), Color.WHITE, 0)
		draw_rect(Rect2(Vector2(x0 + cw * ni, top), Vector2(cw, head_h + row_h * FC.ROWS.size())).grow(gap), Color(1, 1, 1, 0.9), false, maxf(1.0, 2.0 * s))

## Fond de bouton en parallélogramme penché, dégradé horizontal (gauche -> droite), sans bordure.
class _GradBox extends StyleBox:
	var c0 := Color.WHITE
	var c1 := Color.WHITE

	static func make(a: Color, b: Color, s: float, mh: float, mv: float) -> _GradBox:
		var g := _GradBox.new()
		g.c0 = a
		g.c1 = b
		g.content_margin_left = (mh + 8.0) * s
		g.content_margin_right = (mh + 8.0) * s
		g.content_margin_top = mv * s
		g.content_margin_bottom = mv * s
		return g

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		# parallélogramme dessiné DANS le rectangle du bouton (rien ne dépasse à gauche ni à droite)
		var k := UITheme.BUTTON_SKEW * rect.size.y
		var p := rect.position
		var sz := rect.size
		var pts := PackedVector2Array([p + Vector2(k, 0), p + Vector2(sz.x, 0), p + Vector2(sz.x - k, sz.y), p + Vector2(0, sz.y)])
		RenderingServer.canvas_item_add_polygon(to_canvas_item, pts, PackedColorArray([c0, c1, c1, c0]))
