class_name SetupPanel
extends Control
## Matériel. Deux écrans, choisis par set_rack :
## - CUSTOM (accueil), un onglet par sport et RIDER : l'atelier 3D de tout ce qu'on possède (rack_workshop.gd), à personnaliser ;
## - TON MATÉRIEL (avant une partie, ou depuis la pause) : gear_page.gd.
## Ce fichier est l'unique interlocuteur de main ; il garde aussi les styles de boutons communs.

signal done
signal back
## Lien « SURF SHOP » (menu uniquement, pas en pleine session)
signal shop
## Bouton CUSTOMISER d'un objet de l'atelier -> espace de personnalisation (id d'onglet de CustomPage, nom)
signal customize(tab: int, title: String)

const RackWorkshop := preload("res://scripts/ui/rack_workshop.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const GearPage := preload("res://scripts/ui/gear_page.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const HomeScreenScript := preload("res://scripts/ui/home_screen.gd")
const SetupBgScript := preload("res://scripts/ui/setup_bg.gd")
const ShopData := preload("res://scripts/core/shop.gd")
const ModeGear := preload("res://scripts/core/mode_gear.gd")
const RIDER_TAB := 1          # espace RIDER de CustomPage

var _s := 1.0
var _built_h := -1.0
var _estimator: Callable
var _forecast_src: Callable
var _ctx_title := ""
var _sail_lock := 0.0
var _board_lock := ""   # Foil Race : planche imposée
var _go_label := "NAVIGUER"
var _show_shop := true
var _rack := false
var _sport := "windsurf"      # windsurf | windfoil | wingfoil : chaque sport a ses pièces
var _page: GearPage           # TON MATÉRIEL, null dans CUSTOM
var _workshop: Control        # atelier de CUSTOM, sinon null
var _rack_sport := "windsurf" # onglet ouvert dans CUSTOM, gardé en revenant de la personnalisation d'un objet
var _fins: Control
var _rack_key := ""           # ce que montre l'atelier construit (RackWorkshop.signature et taille d'écran)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	PadUi.scope(self, 20)
	resized.connect(_on_resized)
	visibility_changed.connect(_on_visibility)
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)

# --- API --------------------------------------------------------------------

## c.call() -> {plane_min_kts, top_speed_kts, control, power, power_label, upwind, early_planing, turn, jump}
func set_estimator(c: Callable) -> void:
	_estimator = c

## c.call() -> {"rows": [{hour, wind, gust, dir, swell, temp}], "now": index}
func set_forecast_source(c: Callable) -> void:
	_forecast_src = c

## Contexte de lancement : nom du mode et de la map, voile imposée (0 = libre), planche imposée.
func set_context(title: String, sail_lock: float, board_lock: String = "") -> void:
	_ctx_title = title
	_sail_lock = sail_lock
	_board_lock = board_lock
	if _page != null:
		_page.set_context(title, sail_lock, board_lock)

## Texte du bouton principal (NAVIGUER, ou VALIDER quand on vient de l'accueil).
func set_go_label(t: String) -> void:
	_go_label = t
	if _page != null:
		_page.set_go_label(t)

## Le lien SURF SHOP n'a de sens que depuis le menu.
func set_shop_visible(on: bool) -> void:
	_show_shop = on
	if _workshop != null:
		_workshop.call("set_shop_visible", on)
	if _page != null:
		_page.set_shop_visible(on)

## CUSTOM (true, depuis l'accueil) ou TON MATÉRIEL (false). À poser avant open.
func set_rack(on: bool) -> void:
	if on != _rack:
		_rack = on
		_built_h = -1.0

## Sport dont on règle le matériel avant une partie (CUSTOM a ses propres onglets). À poser avant open.
func set_sport(sp: String) -> void:
	if sp != _sport:
		_sport = sp
		_built_h = -1.0

## Ouvre l'écran. TON MATÉRIEL est refait à chaque fois : achats et couleurs ont pu changer entre-temps.
## CUSTOM est resservi tel quel si le matériel possédé est le même (ses objets suivent les couleurs en direct).
func open() -> void:
	if _workshop != null and _rack and _rack_key == _rack_state():
		_built_h = size.y
		ShopData.fix_selection()
		_fins.call("refresh")
		_workshop.call("set_shop_visible", _show_shop)
		_workshop.call("reopen")
	else:
		_build()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# --- Manette (pad_ui.gd) ----------------------------------------------------

func pad_busy() -> bool:
	return _workshop != null and _rack and _workshop.pad_first() == null

func pad_first() -> Control:
	return _workshop.pad_first() if _rack else _page.pad_first()

func pad_hints() -> Array:
	if _rack:
		return [["b:0", "Voir"], ["b:1", "Retour"]]
	return [["b:0", "Valider"], ["b:1", "Retour"], ["stick_r", "Tourner l'objet"]]

## Start lance aussi la navigation, comme X.
func pad_press(b: int) -> bool:
	if b == JOY_BUTTON_START and _page != null:
		done.emit()
		return true
	return false

# --- Construction -----------------------------------------------------------

func _on_resized() -> void:
	if visible and absf(size.y - _built_h) > 1.0 and is_inside_tree():
		_build()

## La page a son propre monde 3D et couvre tout l'écran : celui du jeu n'est plus dessiné dessous.
func _on_visibility() -> void:
	if not is_inside_tree():
		return
	if not visible:
		if _workshop == null:   # CUSTOM reste prêt pour la prochaine ouverture
			_clear()
	elif _built_h < 0.0:
		_build()
	get_viewport().disable_3d = visible and _page != null

func _exit_tree() -> void:
	if _page != null:
		get_viewport().disable_3d = false

func _clear() -> void:
	for c in get_children():
		c.queue_free()
	_page = null
	_workshop = null
	_fins = null
	_rack_key = ""
	_built_h = -1.0

func _p(v: float) -> float:
	return v * _s

func _build() -> void:
	_clear()
	_s = UITheme.ui_scale(self)
	_built_h = size.y
	# thème réglé avant d'être posé : chaque retouche d'un thème déjà en place refait la mise en page de tout l'écran
	var th := UITheme.make(_s)
	_whiten(th, _s)
	theme = th
	queue_redraw()
	if _rack:
		_build_rack()
	else:
		_page = GearPage.new()
		_page.sport = _sport
		_page.estimator = _estimator
		_page.forecast_src = _forecast_src
		_page.context_title = _ctx_title
		_page.sail_lock = _sail_lock
		_page.board_lock = _board_lock
		_page.go_label = _go_label
		_page.shop_on = _show_shop
		_page.done.connect(func() -> void: done.emit())
		_page.back.connect(func() -> void: back.emit())
		_page.shop.connect(func() -> void: shop.emit())
		add_child(_page)
		_page.build(_s)
	if visible:
		get_viewport().disable_3d = _page != null

func _rack_state() -> String:
	return "%s|%s|%s" % [RackWorkshop.signature(_rack_sport), size, UITheme.ui_scale(self)]

func _build_rack() -> void:
	_rack_key = _rack_state()
	if not GameMenu.ALL_BLUE:
		add_child(GameMenu.make_blur())
	ShopData.fix_selection()   # un modèle non possédé repasse sur un modèle possédé
	var lc := VBoxContainer.new()
	lc.set_anchors_preset(Control.PRESET_FULL_RECT)
	lc.offset_left = _p(BackArrow.MARGIN)
	lc.offset_right = -_p(64)
	lc.offset_top = _p(BackArrow.CONTENT_Y - 14.0)
	lc.offset_bottom = -_p(40)
	lc.add_theme_constant_override("separation", roundi(_p(7)))
	lc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(lc)
	BackArrow.attach(self, _s, func() -> void: back.emit())
	var ttl := Label.new()
	ttl.text = "CUSTOM"
	ttl.theme_type_variation = "HeaderLabel"
	BackArrow.place_title(ttl, _s)
	add_child(ttl)
	_build_rack_tabs(BackArrow.TITLE_X * _s + ttl.get_combined_minimum_size().x + _p(66))
	_workshop = RackWorkshop.new()
	_workshop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workshop.custom_minimum_size = Vector2(0, _p(380))
	_workshop.call("build", _s, _rack_sport)
	_workshop.connect("picked", _on_workshop_pick)
	_workshop.connect("customize", func(tab: int, title: String) -> void: customize.emit(tab, title))
	_workshop.connect("shop", func() -> void: shop.emit())
	lc.add_child(_workshop)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, _p(23))
	lc.add_child(gap)

	_fins = HomeScreenScript._FinsChip.new()
	_fins.sc = _s
	_fins.anchor_left = 1.0
	_fins.anchor_right = 1.0
	_fins.offset_right = -_p(BackArrow.MARGIN)
	_fins.offset_left = _fins.offset_right - _p(640)
	_fins.offset_top = _p(BackArrow.MID_Y - 35.0)
	_fins.offset_bottom = _p(BackArrow.MID_Y + 35.0)
	add_child(_fins)

	upper_buttons(self)
	_workshop.call("set_shop_visible", _show_shop)
	_workshop.call("refresh")

## Onglets de CUSTOM, à droite du titre : le matériel d'un sport, ou le rider (qui n'est pas un objet de l'atelier).
func _build_rack_tabs(x: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(14)))
	row.position = Vector2(x, _p(BackArrow.POS.y + (BackArrow.BOX.y - 46.0) * 0.5))
	PadUi.tabs(row, func(d: int) -> void:
		var l := ["windsurf", "windfoil", "wingfoil"]
		_rack_sport = l[posmod(l.find(_rack_sport) + d, 3)]
		_build())
	for d in [["windsurf", "PLANCHE À VOILE"], ["windfoil", "WINDFOIL"], ["wingfoil", "WINGFOIL"], ["rider", "RIDER"]]:
		var id: String = d[0]
		var b := Button.new()
		b.text = d[1]
		b.theme_type_variation = "BigButton"
		b.custom_minimum_size = Vector2(_p(150), _p(46))
		if id == "rider":
			b.pressed.connect(func() -> void: customize.emit(RIDER_TAB, "RIDER"))
		else:
			b.toggle_mode = true
			b.set_pressed_no_signal(id == _rack_sport)
			b.pressed.connect(func() -> void:
				_rack_sport = id
				_build())
		row.add_child(b)
	add_child(row)

## Clic sur un objet de l'atelier : il est équipé, avec un volume de sa gamme pour une planche.
func _on_workshop_pick(kind: String, model: String) -> void:
	if model == "foil" and kind == "board":
		return   # la planche de windfoil se monte seule dans ce sport, elle ne remplace pas la planche à voile
	if kind == "fin" or kind == "wboard" or kind == "wing":
		ShopData.equip(model)
		return
	if kind == "boom":
		UITheme.sset("boom_model", model)
		return
	var key := "board_model" if kind == "board" else "sail_model"
	if str(UITheme.sget(key, "")) == model:
		return
	if kind == "board" and not (Gear.BOARD_VOLUMES.get(model, []) as Array).has(float(UITheme.sget("board_l", 0.0))):
		UITheme.sset("board_l", Gear.default_volume(model))
	UITheme.sset(key, model)
	ModeGear.prefer(key, model)

func _on_setting_changed(key: String) -> void:
	if not visible:
		return
	if _page != null:
		_page.setting_changed(key)
	if _workshop != null:
		_workshop.call("refresh")

func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		back.emit()
		get_viewport().set_input_as_handled()

# --- Styles communs -----------------------------------------------------------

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

const BLUE := preload("res://scripts/ui/shop_style.gd").BLUE

## Boutons sans bordure : fond en dégradé léger (blanc translucide vers transparent),
## principal / sélectionné / focus en bleu électrique, texte blanc. Parallélogrammes penchés.
## compact < 1 : marges des boutons réduites (panneaux denses comme le Ciné Studio).
static func style_buttons(t: Theme, s: float, typs: Array, compact: float = 1.0) -> void:
	for typ in typs:
		var big: bool = typ != "Button"
		var mh: float = (26.0 if big else 16.0) * compact
		var mv: float = (13.0 if big else 8.0) * compact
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

## Fond de CUSTOM, assombri sur les bords (TON MATÉRIEL dessine le sien).
func _draw() -> void:
	if not _rack:
		return
	var w := size.x
	var h := size.y
	if GameMenu.ALL_BLUE:   # home_blue_a : CUSTOM = fond bleu dégradé + texture carte (l'atelier est dans sa SubViewport)
		draw_texture_rect(SetupBgScript.blue_tex(), Rect2(Vector2.ZERO, size), false)
		if ResourceLoader.exists("res://assets/ui/chart_tex.png"):
			var ct: Texture2D = load("res://assets/ui/chart_tex.png")
			var cc := maxf(w / ct.get_size().x, h / ct.get_size().y)
			var cr := ct.get_size() * cc
			draw_texture_rect(ct, Rect2((size - cr) * 0.5, cr), false, Color(1, 1, 1, 0.10))
	elif SetupBgScript.ON:   # setup_bg_a : CUSTOM = fond du SURF SHOP (l'atelier est dans sa propre SubViewport)
		var bt: Texture2D = SetupBgScript.texture()
		if bt != null:
			var cs := maxf(w / bt.get_size().x, h / bt.get_size().y)
			var rs := bt.get_size() * cs
			draw_texture_rect(bt, Rect2((size - rs) * 0.5, rs), false, SetupBgScript.TINT)
			draw_rect(Rect2(Vector2.ZERO, size), SetupBgScript.VEIL)
	var c0 := Color(0.0, 0.02, 0.05, 0.0)
	var c1 := Color(0.0, 0.02, 0.05, 0.72)
	var xl := w * 0.34
	var xr := w * 0.68
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(xl, 0), Vector2(xl, h), Vector2(0, h)]),
		PackedColorArray([c1, c0, c0, c1]))
	draw_polygon(PackedVector2Array([Vector2(xr, 0), Vector2(w, 0), Vector2(w, h), Vector2(xr, h)]),
		PackedColorArray([c0, c1, c1, c0]))

## Taille de voile conseillée : poids du rider et vent moyen.
## Calée sur la physique du jeu (windsurfer.estimate) : la voile conseillée donne « bien toilé »
## (indice de toilage ~0) au travers. 18 nds -> 7,4 ; 22 -> 5,6 ; 26 -> 4,4 ; 30 -> 3,6 (remi 20h53).
static func advised_sail(kg: float, wind_kts: float) -> float:
	return clampf(kg / 70.0 * 451.0 / pow(maxf(wind_kts, 6.0), 1.42), 3.3, 9.0)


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
