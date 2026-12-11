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
const BOARD_LABELS := {"slalom": "BABOU SLALOM", "rocket": "BABOU STARSHIPS"}
const SAIL_LABELS := {"slalom": "SHOTSAIL FREERIDE", "race": "SHOTSAIL RACE CAM", "rafale": "SHOTSAIL SLALOM CAM"}

var _s := 1.0
var _built_h := -1.0
var _estimator: Callable
var _est: Dictionary = {}

var _sail_btns: Array = []
var _fin_btns: Array = []
var _board_btns: Dictionary = {}  # modèle -> Button
var _rig_btns: Dictionary = {}    # modèle -> Button
var _outhaul: HSlider
var _mast: HSlider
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
var _ctx_label: Label
const RIDER_KG := 70.0  # identique à Windsurfer.RIDER_KG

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
func set_context(title: String, sail_lock: float) -> void:
	_ctx_title = title
	_sail_lock = sail_lock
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

	# CHOIX (colonne gauche) et ESTIMATION (colonne droite), bien séparés
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", roundi(_p(72)))
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	left.add_theme_constant_override("separation", roundi(_p(7)))
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", roundi(_p(10)))
	cols.add_child(right)
	left.add_child(_label("CHOIX", "SubHeader"))
	left.add_child(_gap(4))

	# poids fixe, le même pour tous les joueurs et les IA (remi 20h36) : affiché, pas réglable
	_section(left, "Poids du rider", "weight")
	left.add_child(_gap(10))

	_section(left, "Planche", "board_model")
	_board_btns = _model_picker(left, "board_model", UITheme.class_const("Gear", "BOARD_MODELS", ["slalom", "rocket"]), BOARD_LABELS, "board")
	_hints["board_model"] = _hint()
	left.add_child(_hints["board_model"])
	left.add_child(_gap(10))

	_section(left, "Voile", "sail_model")
	_rig_btns = _model_picker(left, "sail_model", UITheme.class_const("SailRig", "SAIL_MODELS", ["slalom", "race", "rafale"]), SAIL_LABELS, "sail")
	_hints["sail_model"] = _hint()
	left.add_child(_hints["sail_model"])
	left.add_child(_gap(10))

	_section(left, "Taille de voile", "sail")
	_sail_btns = _segmented(left, SAIL_SIZES, func(x: float) -> String: return UITheme.fr(x), "sail", 7)
	_hints["sail"] = _hint()
	left.add_child(_hints["sail"])
	left.add_child(_gap(10))

	_section(left, "Bordure", "outhaul")
	_outhaul = _slider(left, "Molle", "Dure", "outhaul")
	_hints["outhaul"] = _hint()
	left.add_child(_hints["outhaul"])
	left.add_child(_gap(10))

	_section(left, "Aileron", "fin")
	_fin_btns = _segmented(left, FIN_SIZES, func(x: float) -> String: return "%d cm" % roundi(x), "fin")
	_hints["fin"] = _hint()
	left.add_child(_hints["fin"])
	left.add_child(_gap(10))

	_section(left, "Pied de mât", "mastfoot")
	_mast = _slider(left, "Arrière", "Avant", "mastfoot")
	_hints["mastfoot"] = _hint()
	left.add_child(_hints["mastfoot"])

	right.add_child(_label("PRÉVISIONS", "SubHeader"))
	_fc = _ForecastStrip.new()
	_fc.s = _s
	_fc.custom_minimum_size = Vector2(0, _p(170))
	right.add_child(_fc)
	right.add_child(_gap(8))
	right.add_child(_label("ESTIMATION", "SubHeader"))
	right.add_child(_gap(4))
	_power = _PowerGauge.new()
	_power.s = _s
	_power.custom_minimum_size = Vector2(0, _p(78))
	right.add_child(_power)
	right.add_child(_gap(4))
	_stat_number(right, "plane_min_kts", "Vent mini pour planer")
	_stat_number(right, "top_speed_kts", "Vitesse max")
	_stat_number(right, "advised_sail", "Voile conseillée")
	right.add_child(_gap(4))
	_stat_meter(right, "early_planing", "Déjauge")
	_stat_meter(right, "upwind", "Remontée au vent")
	_stat_meter(right, "control", "Contrôle")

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
				UITheme.sset(key, str(mdl))
			_update_texts()
			_queue_refresh())
		h.add_child(b)
		out[str(mdl)] = b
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
	_outhaul.set_value_no_signal(float(UITheme.sget("outhaul", 0.5)))
	_mast.set_value_no_signal(float(UITheme.sget("mast_foot", 0.5)))
	_update_texts()

func _on_setting_changed(key: String) -> void:
	if not visible:
		return
	if key in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "wind_kts", "wind_from_deg", "gust_pct", "board_model", "sail_model", "rider_kg"]:
		_sync()
		_queue_refresh()

func _on_choice(part: String, x: float) -> void:
	focus_part.emit(part)
	UITheme.sset("sail_m2" if part == "sail" else "fin_cm", x)
	_update_texts()
	_queue_refresh()

func _on_slide(x: float, part: String) -> void:
	focus_part.emit(part)
	UITheme.sset("outhaul" if part == "outhaul" else "mast_foot", x)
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
	for k in ["early_planing", "upwind", "control"]:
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
	var kg := RIDER_KG
	_set_value("weight", "%d kg  ·  identique pour tous" % roundi(kg))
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
	var bs = UITheme.static_call("Gear", "board_specs", [bm], {})
	if bs is Dictionary and not bs.is_empty():
		_set_value("board_model", "%d L" % roundi(float(bs.get("volume_l", 0.0))))
		var pros: Array = []
		if float(bs.get("plane_on_mult", 1.0)) < 0.99:
			pros.append("déjauge plus tôt")
		if float(bs.get("speed_mult", 1.0)) > 1.01:
			pros.append("plus rapide")
		if float(bs.get("drag_mult", 1.0)) < 0.99:
			pros.append("moins de traînée")
		var dims := "%d × %d cm" % [int(bs.get("length_cm", 0)), int(bs.get("width_cm", 0))]
		if pros.is_empty():
			_set_hint("board_model", "BABOU SLALOM, saine et polyvalente. %s." % dims)
		else:
			_set_hint("board_model", "Planche de course : %s. %s." % [", ".join(pros), dims])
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
			sail_t += " Ici, vous êtes sur-toilé : prenez plus petit."
		elif pw < -0.45:
			sail_t += " Ici, vous êtes sous-toilé : prenez plus grand."
	_set_hint("sail", sail_t)

	if oh < 0.35:
		_set_hint("outhaul", "Bordure molle : plus de puissance pour déjauger, moins de vitesse de pointe.")
	elif oh > 0.65:
		_set_hint("outhaul", "Bordure dure : voile plate, rapide et contrôlable, mais moins de reprise.")
	else:
		_set_hint("outhaul", "Bordure moyenne : creux équilibré, bon réglage pour commencer.")

	if fin >= 46.0:
		_set_hint("fin", "Grand aileron : déjauge plus tôt et remonte mieux, mais décroche moins vite au large et soulève la planche dans le clapot.")
	elif fin >= 42.0:
		_set_hint("fin", "Aileron moyen-grand : bonne remontée, appuis fermes. À réduire si la planche s'envole.")
	elif fin >= 38.0:
		_set_hint("fin", "Aileron moyen : planche plus libre et vive, un peu moins de cap au près.")
	else:
		_set_hint("fin", "Petit aileron : contrôle dans la brise et le clapot, mais spin-out plus fréquent et moins de remontée.")

	if mf > 0.65:
		_set_hint("mastfoot", "Pied de mât en avant : planche collée, contrôle dans le sur-toilé.")
	elif mf < 0.35:
		_set_hint("mastfoot", "Pied de mât en arrière : nez libre et planche qui décolle, idéal dans le petit temps.")
	else:
		_set_hint("mastfoot", "Pied de mât au milieu : compromis entre vitesse et contrôle.")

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
		UITheme.text(self, caps, Vector2(third * 2.5, y + h + 16.0 * s), "SUR-TOILÉ", fs, dim, 0)
		if not has_value:
			UITheme.text(self, UITheme.font(), Vector2(0, 22.0 * s), "Estimation indisponible.", UITheme.px(15, s), UITheme.TEXT_FAINT)
			return
		var x := w * (0.5 + 0.5 * clampf(value, -1.0, 1.0))
		draw_rect(Rect2(Vector2(x - 2.5 * s, y - 6.0 * s), Vector2(5.0 * s, h + 12.0 * s)), UITheme.TEXT)
		var col := Color.WHITE
		UITheme.text(self, UITheme.font_num(), Vector2(0, 22.0 * s), label, UITheme.px(22, s), col)

## Prévisions compactes (WindProphet) : vent, rafales, direction, houle, puis barres heure par heure.
class _ForecastStrip extends Control:
	var rows: Array = []
	var now := 0
	var s := 1.0

	func _draw() -> void:
		var w := size.x
		var dim := Color(1, 1, 1, 0.6)
		var caps := UITheme.font_caps(UITheme.px(2, s))
		var num := UITheme.font_num()
		if rows.is_empty():
			UITheme.text(self, UITheme.font(), Vector2(0, 22.0 * s), "Prévisions indisponibles.", UITheme.px(15, s), dim)
			return
		var cur: Dictionary = rows[clampi(now, 0, rows.size() - 1)]
		# chiffres du moment
		var cols := [
			["VENT", "%d nds" % roundi(float(cur.get("wind", 0.0)))],
			["RAFALES", "%d nds" % roundi(float(cur.get("gust", 0.0)))],
			["DIRECTION", UITheme.cardinal(float(cur.get("dir", 0.0)))],
			["HOULE", UITheme.fr(float(cur.get("swell", 0.0))) + " m"],
		]
		var cw := w / cols.size()
		for i in cols.size():
			UITheme.text(self, caps, Vector2(cw * i, 14.0 * s), cols[i][0], UITheme.px(11, s), dim)
			UITheme.text(self, num, Vector2(cw * i, 42.0 * s), cols[i][1], UITheme.px(26, s), Color.WHITE)
		# évolution : barres de vent moyen, trait des rafales, heure dessous
		var top := 84.0 * s
		var base := size.y - 20.0 * s
		var hmax := 0.0
		for r in rows:
			hmax = maxf(hmax, float(r.get("gust", 0.0)))
		hmax = maxf(hmax, 10.0)
		var n := rows.size()
		var bw := w / n
		for i in n:
			var r: Dictionary = rows[i]
			var x := bw * i
			var hw := (base - top) * float(r.get("wind", 0.0)) / hmax
			var hg := (base - top) * float(r.get("gust", 0.0)) / hmax
			var a := 0.95 if i == now else 0.38
			draw_rect(Rect2(Vector2(x + bw * 0.18, base - hw), Vector2(bw * 0.64, hw)), Color(1, 1, 1, a))
			draw_line(Vector2(x + bw * 0.18, base - hg), Vector2(x + bw * 0.82, base - hg), Color(1, 1, 1, a * 0.9), maxf(1.0, 2.0 * s))
			if i == now:
				UITheme.text(self, num, Vector2(x + bw * 0.5, base - hg - 6.0 * s), "%d" % roundi(float(r.get("wind", 0.0))), UITheme.px(14, s), Color.WHITE, 0)
			UITheme.text(self, caps, Vector2(x + bw * 0.5, size.y - 4.0 * s), "%dh" % int(r.get("hour", 0)), UITheme.px(10, s), Color(1, 1, 1, 0.9 if i == now else 0.5), 0)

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
