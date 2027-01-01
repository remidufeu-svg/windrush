extends Control
## CUSTOM > RIDER, refaite de zéro (remi 1er janv. 2027 ; avant : une longue liste de boutons et de pastilles qui
## défilait). Un onglet par partie du corps ou pièce, tout tient sans défiler, et la caméra va sur ce qu'on règle.
## Les choix sont des photos du rider tel qu'il est (Booth) ; toucher un réglage d'une pièce retirée la fait porter.
## Instanciée par custom_page.gd : new(), build(s) avant add_child, make_preview() pour la vue 3D, refresh() à chaque
## ouverture. Sauvegarde immédiate dans Custom, section "rider" (rider_look.gd lit la même). Pas de class_name.

signal shop

const StudioLight := preload("res://scripts/ui/studio_light.gd")
const GearStage := preload("res://scripts/ui/gear_stage.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const RiderIdle := preload("res://scripts/ui/rider_idle.gd")
const Bar := preload("res://scripts/ui/race_page.gd").Bar
const FlatButton := preload("res://scripts/ui/gear_widgets.gd").FlatButton
const Draw := preload("res://scripts/ui/play_widgets.gd").Draw
const DarkCard := preload("res://scripts/ui/dark_card.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const Custom := preload("res://scripts/core/custom.gd")
const Shop := preload("res://scripts/core/shop.gd")

const TABS := [["face", "VISAGE"], ["body", "CORPS"], ["suit", "COMBI"], ["helmet", "CASQUE"], ["vest", "GILET"],
	["cap", "CASQUETTE"], ["glasses", "LUNETTES"]]
## Pièces qu'on porte ou non : clé du look -> titre.
const PIECES := {"helmet": "CASQUE IMPACT", "vest": "GILET IMPACT", "cap": "CASQUETTE WINDCHASERS LOVERS", "glasses": "LUNETTES PAOLO"}

## Cotes en px à 1080p.
const W := 760.0               # largeur de la colonne
const COL := 366.0             # demi-colonne
const COL2 := W - COL
const TAB_H := 54.0
const TOP := 94.0              # haut des réglages, sous les onglets
const HEAD := 34.0             # titre d'un réglage
const GAP := 26.0              # entre deux réglages

var _s := 1.0
var _look := {}
var _tab := "face"
var _tabs: Bar
var _pages := {}               # onglet -> Control
var _bodies := {}              # pièce -> réglages, cachés tant qu'elle n'est pas achetée
var _locks := {}               # pièce -> invitation au SURF SHOP
var _rows := {}                # clé du look -> Array de Bar, Tile ou Swatch
var _tiles: Array = []
var _only_pat := {}            # clé d'un motif -> éléments visibles seulement avec un motif
var _prev: Preview = null
var _booth: Booth
var _at: Control               # page en construction


func build(s: float) -> void:
	_s = s


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look = RiderLook.player_look()
	_booth = Booth.new()
	add_child(_booth)
	_build_ui()
	visibility_changed.connect(_sync_booth, CONNECT_DEFERRED)   # les tuiles ne se savent visibles qu'après
	_show_tab(_tab)
	_refresh()


## Page rouverte : relit la sauvegarde (un achat au SURF SHOP a pu débloquer une pièce).
func refresh() -> void:
	_look = RiderLook.player_look()
	_changed()


## Vue 3D du rider, posée à droite par custom_page.gd.
func make_preview() -> Control:
	_prev = Preview.new()
	_prev.shot(_tab, true)
	return _prev


func _save(key: String, v: Variant) -> void:
	var d := {key: v}
	# régler une pièce retirée la fait porter ; casque et casquette ne vont pas ensemble
	for p: String in PIECES:
		if key.begins_with(p + "_") and not bool(_look.get(p, false)):
			d[p] = true
	if bool(d.get("helmet", false)) and bool(_look.get("cap", false)):
		d["cap"] = false
	if bool(d.get("cap", false)) and bool(_look.get("helmet", false)):
		d["helmet"] = false
	Tile._contrast(d, key, _look)
	_look.merge(d, true)
	Custom.set_many(RiderLook.SECTION, d)
	_changed()


func _reset() -> void:
	Custom.clear_section(RiderLook.SECTION)
	_look = RiderLook.DEFAULTS.duplicate()
	_changed()


func _changed() -> void:
	_refresh()
	if _prev != null and is_instance_valid(_prev):
		_prev.set_look(_look)


# --- Construction ----------------------------------------------------------------------

func _build_ui() -> void:
	_tabs = Bar.new()
	_tabs.sc = _s
	_tabs.head = 0.0
	_tabs.set_opts(TABS, _tab)
	_tabs.picked.connect(func(v) -> void: _show_tab(str(v)))
	_put(self, _tabs, 0, 0, W, TAB_H)
	PadUi.tabs(_tabs, func(d: int) -> void: _tabs._take(posmod(_tabs._cur + d, TABS.size())))

	_page("face")
	var heads := []
	for h in RiderLook.HEADS:
		if RiderLook.has_part("Head_" + h.id):
			heads.append([h.id, h.label])
	heads.sort_custom(func(a, b) -> bool: return str(a[0]) < str(b[0]))
	var y := _tile_row("TÊTE", "head", heads, 0, TOP, W, 4, 250.0, "head")
	y = _swatch_row("CHEVEUX", "hair", RiderLook.HAIRS, 0, y, W, 9)
	_swatch_row("BARBE", "beard", RiderLook.HAIRS, 0, y, W, 9)

	_page("body")
	var builds := []
	for b in RiderLook.RiderBuild.BUILDS:
		builds.append([b.id, b.label])
	y = _tile_row("CARRURE", "build", builds, 0, TOP, W, 4, 400.0, "body")
	_swatch_row("PEAU", "skin", RiderLook.SKINS, 0, y, W, 7)

	_page("suit")
	var brands := []
	for b in RiderLook.BRANDS:
		brands.append([b.id, b.label])
	y = _tile_row("MARQUE", "brand", brands, 0, TOP, W, 4, 58.0, "")
	_suit_part("HAUT", "top", "top_pat", RiderLook.TOP_PATTERNS, 0.0, y, "chest")
	_suit_part("BAS", "bottom", "leg_pat", RiderLook.LEG_PATTERNS, COL2, y, "legs")

	y = _piece("helmet")
	var y2 := _swatch_row("COULEUR", "helmet_col", RiderLook.GEAR, 0, y, COL, 7)
	_pattern("helmet_pat", "helmet_col2", RiderLook.ImpactHelmet.PATTERNS, RiderLook.GEAR, 0, y2, "helmet")
	var fins := []
	for f in RiderLook.ImpactHelmet.FINISHES:
		fins.append([f.id, f.label])
	y2 = _tile_row("FINITION", "helmet_finish", fins, COL2, y, COL, 3, 100.0, "helmet")
	y2 = _swatch_row("SANGLES", "helmet_strap", RiderLook.ImpactHelmet.STRAPS, COL2, y2, COL, 7)
	y2 = _bar("OREILLETTES", "helmet_ears", COL2, y2, COL)
	_bar("LOGO", "helmet_logo", COL2, y2, COL)

	y = _piece("vest")
	y2 = _swatch_row("COULEUR", "vest_col", RiderLook.GEAR, 0, y, COL, 7)
	_pattern("vest_pat", "vest_col2", RiderLook.ImpactVest.PATTERNS, RiderLook.GEAR, 0, y2, "chest")
	y2 = _bar("SANGLES", "vest_straps", COL2, y, COL)
	_bar("LOGO", "vest_logo", COL2, y2, COL)

	y = _piece("cap")
	y = _swatch_row("COULEUR", "cap_col", RiderLook.RiderAcc.CAP_COLS, 0, y, W, 8)
	_swatch_row("FILET", "cap_mesh", RiderLook.RiderAcc.CAP_MESH, 0, y, W, 8)

	y = _piece("glasses")
	var frs := []
	for f in RiderLook.RiderAcc.FRAMES:
		frs.append([f.id, f.label])
	y = _tile_row("MONTURE", "glasses_frame", frs, 0, y, W, 5, 140.0, "glasses")
	var lns := []
	for l in RiderLook.RiderAcc.LENSES:
		lns.append([l.id, l.label])
	_tile_row("VERRES", "glasses_lens", lns, 0, y, W, 5, 140.0, "glasses")

	var reset := Button.new()
	reset.text = "RÉINITIALISER"
	reset.pressed.connect(_reset)
	add_child(reset)
	reset.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	reset.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _put(to: Control, c: Control, x: float, y: float, w: float, h: float) -> void:
	c.position = Vector2(x, y) * _s
	c.size = Vector2(w, h) * _s
	to.add_child(c)


func _group(to: Control) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	to.add_child(c)
	return c


func _page(id: String) -> void:
	_at = _group(self)
	_pages[id] = _at


## Page d'une pièce à porter ; rend le haut de ses réglages.
func _piece(id: String) -> float:
	_page(id)
	var page := _at
	if id in ["helmet", "vest"] and not RiderLook.has_part(id.capitalize()):
		return TOP
	var lock := _group(page)
	_locks[id] = lock
	_head_label(lock, PIECES[id], 0, TOP)
	var t := _tile(lock, id, true, "", 0, TOP + HEAD, COL, 330.0, {"glasses": "glasses", "vest": "chest"}.get(id, "helmet"))
	t.pressed.connect(func() -> void: shop.emit())
	var b := Button.new()
	b.text = "SURF SHOP"
	b.pressed.connect(func() -> void: shop.emit())
	_put(lock, b, 0, TOP + HEAD + 330.0 + 18.0, 190, 46)
	_bodies[id] = _group(page)
	_at = _bodies[id]
	return _bar(PIECES[id], id, 0, TOP, W)


func _head_label(to: Control, t: String, x: float, y: float) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", UITheme.font_title())
	l.add_theme_font_size_override("font_size", UITheme.px(25, _s))
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	_put(to, l, x, y - 3.0, 10, HEAD)
	return l


## Réglage SANS / AVEC.
func _bar(title: String, key: String, x: float, y: float, w: float) -> float:
	var b := Bar.new()
	b.sc = _s
	b.head = HEAD
	b.fs_max = 24.0
	b.title = title
	b.set_opts([[false, "SANS"], [true, "AVEC"]], bool(_look.get(key, false)))
	b.picked.connect(func(v) -> void: _save(key, v))
	_put(_at, b, x, y, w, HEAD + 48.0)
	_rows[key] = [b]
	return y + HEAD + 48.0 + GAP


func _swatch_row(title: String, key: String, colors: Array, x: float, y: float, w: float, per: int, only := "") -> float:
	if title != "":
		_head_label(_at, title, x, y)
		y += HEAD
	var g := 7.0
	var sz := Vector2((w - g * float(per - 1)) / float(per), 40.0 if w < W else 48.0)
	sz.x = minf(sz.x, 82.0)
	var out := []
	for i in colors.size():
		var c: String = colors[i]
		var sw := Swatch.new()
		sw.s = _s
		sw.col = _orig(key) if c == "" else Color(c)
		sw.orig = c == ""
		sw.set_meta("v", c)
		sw.picked.connect(func() -> void: _save(key, c))
		_put(_at, sw, x + float(i % per) * (sz.x + g), y + float(i / per) * (sz.y + g), sz.x, sz.y)
		out.append(sw)
		if only != "":
			_only_pat[only].append(sw)
	_rows[key] = out
	var n := ceili(float(colors.size()) / float(per))
	return y + float(n) * sz.y + float(n - 1) * g + GAP


func _tile_row(title: String, key: String, items: Array, x: float, y: float, w: float, per: int, h: float, view: String) -> float:
	if title != "":
		_head_label(_at, title, x, y)
		y += HEAD
	var g := 10.0
	var tw := (w - g * float(per - 1)) / float(per)
	var out := []
	for i in items.size():
		var v: Variant = items[i][0]
		var t := _tile(_at, key, v, items[i][1], x + float(i % per) * (tw + g), y + float(i / per) * (h + g), tw, h, view)
		t.pressed.connect(func() -> void: _save(key, v))
		out.append(t)
	_rows[key] = out
	var n := ceili(float(items.size()) / float(per))
	return y + float(n) * h + float(n - 1) * g + GAP


func _tile(to: Control, key: String, v: Variant, label: String, x: float, y: float, w: float, h: float, view: String) -> Tile:
	var t := Tile.new()
	t.sc = _s
	t.key = key
	t.val = v
	t.label = label
	t.view = view
	t.set_meta("v", v)
	if key == "brand":
		t.logo = load(RiderLook.DIR + "brand_%s.png" % v)
	_put(to, t, x, y, w, h)
	if view != "":
		_booth.frame(t)
		_tiles.append(t)
	return t


func _pattern(key: String, col_key: String, names: Array, colors: Array, x: float, y: float, view: String) -> void:
	var items := []
	for i in names.size():
		items.append([i, names[i]])
	y = _tile_row("MOTIF", key, items, x, y, COL, 2, 132.0, view) - GAP + 14.0
	_only_pat[key] = []
	_swatch_row("", col_key, colors, x, y, COL, 7, key)


func _suit_part(title: String, key: String, pat: String, names: Array, x: float, y: float, view: String) -> void:
	y = _swatch_row(title, key, RiderLook.SUITS, x, y, COL, 7)
	_pattern(pat, pat + "_col", names, RiderLook.SUITS.slice(1), x, y, view)


## Couleur d'origine de la texture (première pastille).
func _orig(key: String) -> Color:
	return Color({"skin": "#c49274", "hair": "#3b2c22", "beard": "#a69a90", "top": "#0f1f45", "bottom": "#8f9094"}.get(key, "#ffffff"))


# --- État ------------------------------------------------------------------------------

func _show_tab(id: String) -> void:
	_tab = id
	for k: String in _pages:
		_pages[k].visible = k == id
	var p: Control = _pages[id]
	p.modulate.a = 0.0
	create_tween().tween_property(p, "modulate:a", 1.0, 0.16)
	if _prev != null and is_instance_valid(_prev):
		_prev.shot(id)
	_sync_booth()


func _refresh() -> void:
	for p: String in _locks:
		var own := Shop.owned("acc_" + p)
		_locks[p].visible = not own
		_bodies[p].visible = own
	for key: String in _rows:
		var v: Variant = _look.get(key, RiderLook.DEFAULTS.get(key))
		for n in _rows[key]:
			if n is Bar:
				n.set_val(bool(v))
			else:
				n.selected = str(n.get_meta("v")) == str(v)
				n.queue_redraw()
	for key: String in _only_pat:
		for n in _only_pat[key]:
			n.visible = int(_look.get(key, 0)) > 0
	_sync_booth()


## Photos de l'onglet ouvert seulement, et seulement celles que le dernier réglage change.
func _sync_booth() -> void:
	if not is_visible_in_tree():
		_booth.queue.clear()
		return
	_booth.queue = _tiles.filter(func(t: Tile) -> bool: return t.is_visible_in_tree() and t.want(_look))


# =======================================================================================
## Choix en image : photo du rider avec ce choix, nom dessous.
class Tile extends FlatButton:
	const LABEL := 30.0
	const DROP := {"helmet": false, "cap": false, "glasses": false, "vest": false}

	var key := ""
	var val: Variant
	var label := ""
	var view := ""
	var logo: Texture2D
	var vp: SubViewport
	var selected := false
	var shown := {}              # look de la photo prise
	var look := {}               # look demandé

	func _ready() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	## Look à photographier ; false si la photo est déjà bonne. Seule la pièce réglée est portée, pour bien la voir.
	func want(cur: Dictionary) -> bool:
		look = cur.duplicate()
		look.merge(DROP, true)
		var piece := key.get_slice("_", 0)
		if DROP.has(piece):
			look[piece] = true
		look[key] = val
		_contrast(look, key, cur)
		# ce qui ne se voit pas sur cette photo ne la fait pas refaire
		for k: String in look:
			var hidden := k.get_slice("_", 0) in DROP.keys() and k.get_slice("_", 0) != piece
			if view in ["head", "helmet", "glasses"]:
				hidden = hidden or k.begins_with("leg_") or k in ["bottom", "brand", "build"]
			elif view != "body":
				hidden = hidden or k in ["head", "hair", "beard"]
			if hidden:
				look[k] = RiderLook.DEFAULTS.get(k)
		if view not in ["head", "helmet", "glasses", "body"]:
			look["head"] = cur.get("head", "50")
		return look != shown

	## Motif choisi dans la couleur du fond : il ne se verrait pas, il prend une teinte qui tranche.
	static func _contrast(d: Dictionary, key: String, cur: Dictionary) -> void:
		var c: Array = {"top_pat": ["top", "top_pat_col"], "leg_pat": ["bottom", "leg_pat_col"],
			"helmet_pat": ["helmet_col", "helmet_col2"], "vest_pat": ["vest_col", "vest_col2"]}.get(key, [])
		if not c.is_empty() and int(d[key]) > 0 and str(cur.get(c[0])) == str(cur.get(c[1])):
			d[c[1]] = "#101114" if str(cur.get(c[0])) == "#f1f1ee" else "#f1f1ee"

	func pad_shape(g: float) -> PackedVector2Array:
		return Draw.para(get_global_rect().grow(g), _k())

	func _k() -> float:
		return minf(size.y * UITheme.BUTTON_SKEW, 18.0 * sc)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := _k()
		DarkCard.paint(self, Draw.para(r, k), 1.0 if selected else 0.6 * hot, 1.25)
		if vp != null and not shown.is_empty():
			# photo coupée par les bords penchés, à l'échelle 1
			var pts := Draw.para(r, k)
			var uv := PackedVector2Array()
			for p in pts:
				uv.append(p / size)
			draw_polygon(pts, PackedColorArray([Color.WHITE]), uv, vp.get_texture())
		elif logo != null:
			var w := size.x * 0.84
			var h := w * logo.get_size().y / logo.get_size().x
			draw_texture_rect(logo, Rect2((size - Vector2(w, h)) * 0.5, Vector2(w, h)), false, Color(1, 1, 1, 1.0 if selected else 0.8))
		var f := UITheme.font_title()
		if label != "" and logo == null:
			var lh := LABEL * sc
			var kl := k * lh / size.y
			var band := Draw.para(Rect2(0, size.y - lh, size.x - k + kl, lh), kl)
			draw_colored_polygon(band, Color(0.95, 0.97, 1.0, 0.96) if selected else Color(0.02, 0.06, 0.15, 0.72))
			var t := tr(label)
			var fs := Draw.fit(f, t, UITheme.px(21, sc), size.x - k - 14.0 * sc)
			UITheme.text_mid(self, f, Vector2((size.x - k + kl) * 0.5, size.y - lh * 0.5 - sc), t, fs,
				Bar.INK if selected else Color(1, 1, 1, 0.86 + 0.14 * hot), 0)
		if selected or hot > 0.0:
			var o := Draw.para(r.grow(-1.5 * sc), k)
			o.append(o[0])
			draw_polyline(o, Color(0.95, 0.97, 1.0, 0.96 if selected else 0.4 * hot), (3.0 if selected else 2.0) * sc, true)


# =======================================================================================
## Pastille de couleur penchée ; la couleur choisie a un cadre clair, celle d'origine un trait.
class Swatch extends FlatButton:
	signal picked
	var col := Color.WHITE
	var orig := false
	var selected := false
	var s := 1.0

	func _ready() -> void:
		sc = s
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "D'ORIGINE" if orig else ""
		pressed.connect(func() -> void: picked.emit())

	func pad_shape(g: float) -> PackedVector2Array:
		return Draw.para(get_global_rect().grow(g), Draw.skew(size.y))

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := Draw.skew(size.y)
		if selected or hot > 0.0:
			draw_colored_polygon(Draw.para(r, k), Color(0.95, 0.97, 1.0, 1.0 if selected else 0.5 * hot))
		var m := 3.0 * s if selected else 1.5 * s * hot
		var q := r.grow(-m)
		if selected:
			# filet sombre : une pastille claire se distingue de son cadre
			draw_colored_polygon(Draw.para(q, Draw.skew(q.size.y)), Bar.INK)
			q = q.grow(-2.0 * s)
		draw_colored_polygon(Draw.para(q, Draw.skew(q.size.y)), col)
		if orig:
			var c := Color(1, 1, 1, 0.85) if col.get_luminance() < 0.5 else Color(0, 0, 0, 0.55)
			draw_line(Vector2(size.x * 0.5 + size.y * 0.14, size.y * 0.26), Vector2(size.x * 0.5 - size.y * 0.14, size.y * 0.74), c, maxf(1.5, 2.0 * s), true)


# =======================================================================================
## Cabine photo des choix : un seul rider caché, une photo par image du jeu, directement dans la texture de la tuile
## (rien n'est relu depuis la carte graphique).
class Booth extends Node:
	## Vue : centre, hauteur vue (m), angle.
	const VIEWS := {"head": [Vector3(0, 1.625, 0.01), 0.37, 0.32], "helmet": [Vector3(0, 1.655, 0), 0.38, 0.6],
		"glasses": [Vector3(0, 1.625, 0.05), 0.2, 0.35], "chest": [Vector3(0, 1.26, 0), 0.64, 0.4],
		"legs": [Vector3(0, 0.49, 0), 1.06, 0.4], "body": [Vector3(0, 1.17, 0), 1.36, 0.7]}
	const DIST := 6.0

	var queue: Array = []
	var _world: World3D
	var _host: SubViewport
	var _char: Node3D
	var _idle: RiderIdle
	var _warm := 0

	func _init() -> void:
		_world = World3D.new()
		_host = SubViewport.new()
		_host.world_3d = _world
		_host.size = Vector2i(2, 2)
		_host.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_host)

	## Donne à la tuile sa texture et sa caméra.
	func frame(t: Tile) -> void:
		var v: Array = VIEWS[t.view]
		t.vp = SubViewport.new()
		t.vp.size = Vector2i(maxi(roundi(t.size.x), 2), maxi(roundi(t.size.y), 2))
		t.vp.world_3d = _world
		t.vp.transparent_bg = true
		t.vp.msaa_3d = Viewport.MSAA_4X
		t.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		t.add_child(t.vp)
		var cam := Camera3D.new()
		t.vp.add_child(cam)
		# le nom couvre le bas de la tuile : le sujet est centré au-dessus
		var band := Tile.LABEL * t.sc / t.size.y if t.label != "" else 0.0
		var h := float(v[1]) / (1.0 - band)
		cam.fov = rad_to_deg(2.0 * atan(h * 0.5 / DIST))
		cam.v_offset = -h * band * 0.5
		var dir := Vector3(sin(float(v[2])), 0.06, cos(float(v[2])))
		cam.look_at_from_position(v[0] + dir * DIST, v[0])
		cam.current = true

	func _process(_dt: float) -> void:
		if queue.is_empty() or ScreenTransition.busy():
			return
		if _char == null:
			if not ResourceLoader.exists(RiderLook.SCENE):
				queue.clear()
				return
			StudioLight.add(_host, Vector3(-32, 48, 0))
			_char = (load(RiderLook.SCENE) as PackedScene).instantiate()
			_host.add_child(_char)
			_warm = 3
		if _warm > 0:            # le rider à peine arrivé n'est pas encore dessiné : photo vide
			_warm -= 1
			return
		var t: Tile = queue.pop_front()
		RiderLook.apply(_char, t.look, load("res://shaders/rider_skin.gdshader"))
		RiderLook.apply_gear_tune(_char)
		if _idle == null:
			_idle = RiderIdle.new()
			_idle.setup(_char.find_children("*", "Skeleton3D", true, false)[0], 5, 0)
			_idle.update(0.0)
		t.shown = t.look
		t.vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		t.queue_redraw()


# =======================================================================================
## Le rider, debout, qui vit (rider_idle.gd). La caméra va sur la partie réglée. Glisser = tourner, molette = zoom.
class Preview extends SubViewportContainer:
	## Onglet -> hauteur regardée (m), hauteur vue (m), angle du rider.
	const SHOTS := {"face": [1.555, 0.72, 0.32], "body": [0.9, 2.16, 0.3], "suit": [0.9, 2.16, 0.42], "helmet": [1.58, 0.72, 0.55],
		"vest": [1.25, 1.16, 0.35], "cap": [1.58, 0.68, 0.55], "glasses": [1.6, 0.48, 0.4]}
	## Ce qui cacherait la partie réglée est retiré de la vue (pas de la tenue).
	const HIDE := {"face": ["helmet", "cap", "glasses"], "body": ["vest"], "suit": ["vest"]}
	const FOV := 24.0
	const CLOSE := 1.3           # hauteur vue (m) sous laquelle c'est un gros plan

	var _vp: SubViewport
	var _pivot: Node3D
	var _char: Node3D
	var _cam: Camera3D
	var _idle: RiderIdle
	var _look := {}
	var _worn := {}              # tenue montrée
	var _hide: Array = []
	var _y := 0.9
	var _h := 2.16
	var _yaw := 0.3
	var _to := [0.9, 2.16, 0.3]
	var _zoom := 1.0
	var _drag := false
	var _turn := 0.0             # élan laissé par la souris

	func _ready() -> void:
		stretch = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_to_group("pad_spin")
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		StudioLight.quality(_vp)
		add_child(_vp)
		GearStage.add_studio(_vp)
		# de près, l'épaule s'efface avant la colonne des réglages au lieu d'être coupée net
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
void fragment() {
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= smoothstep(0.02, 0.17, UV.x);
}
"""
		var m := ShaderMaterial.new()
		m.shader = sh
		material = m
		# contre-jour léger : détache les combis sombres du fond bleu
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-24, 205, 0)
		rim.light_energy = 0.7
		rim.shadow_enabled = true   # sinon il traverse la tête et fait briller le nez
		rim.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		rim.directional_shadow_max_distance = 12.0
		rim.light_color = Color(0.8, 0.9, 1.0)
		_vp.add_child(rim)
		GearStage.add_floor(_vp, 3.4)
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		_cam = Camera3D.new()
		_cam.fov = FOV
		_cam.near = 0.1
		_cam.far = 40.0
		_vp.add_child(_cam)
		_cam.current = true
		if ResourceLoader.exists(RiderLook.SCENE):
			_char = (load(RiderLook.SCENE) as PackedScene).instantiate()
			_pivot.add_child(_char)
			set_look(_look if not _look.is_empty() else RiderLook.player_look())
			var sks := _char.find_children("*", "Skeleton3D", true, false)
			if not sks.is_empty():
				_idle = RiderIdle.new()
				if not _idle.setup(sks[0], randi(), 0):
					_idle = null
		_place()

	func set_look(lk: Dictionary) -> void:
		_look = lk.duplicate()
		var w := _look.duplicate()
		for p: String in _hide:
			w[p] = false
		if _char != null and w != _worn:
			_worn = w
			RiderLook.apply(_char, _worn, load("res://shaders/rider_skin.gdshader"))
			RiderLook.apply_gear_tune(_char)

	func shot(id: String, now := false) -> void:
		_to = SHOTS[id]
		_hide = HIDE.get(id, [])
		if not _look.is_empty():
			set_look(_look)
		_zoom = 1.0
		_turn = 0.0
		_yaw = wrapf(_yaw, _to[2] - PI, _to[2] + PI)
		if now:
			_y = _to[0]
			_h = _to[1]
			_yaw = _to[2]
		_back = true
		if _idle != null:
			_idle._look_to(Vector2(-float(_to[2]), 0.0), 3.0)   # il regarde vers nous

	var _back := true            # revient à l'angle de la vue, jusqu'à ce qu'on tourne le rider

	func _place() -> void:
		_pivot.rotation.y = _yaw
		var d := _h * 0.5 / tan(deg_to_rad(FOV * 0.5))
		_cam.look_at_from_position(Vector3(0, _y + d * 0.03, d), Vector3(0, _y, 0))

	func _process(dt: float) -> void:
		if not is_visible_in_tree() or _pivot == null:
			return
		var k := 1.0 - exp(-5.0 * dt)
		var h := clampf(float(_to[1]) * _zoom, 0.42, 2.3)
		# zoom : d'un plan en pied, on monte vers le visage
		var y := lerpf(1.6, float(_to[0]), clampf((h - 0.42) / maxf(float(_to[1]) - 0.42, 0.01), 0.0, 1.0))
		_y = lerpf(_y, y, k)
		_h = lerpf(_h, h, k)
		if _back:
			_yaw = lerpf(_yaw, _to[2], k)
		elif not _drag:
			_yaw += _turn * dt
			_turn *= exp(-4.0 * dt)
		if _idle != null:
			_idle.set_looks([clampf(-wrapf(_yaw, -PI, PI), -0.9, 0.9)])
			_idle.update(dt)
			if float(_to[1]) < CLOSE:
				# de près il ne baisse pas la tête et ne se détourne pas
				var e := _idle._lk_to
				_idle._lk_to = Vector2(_idle._looks[0] + clampf(e.x - _idle._looks[0], -0.3, 0.3), clampf(e.y, -0.08, 0.08))
		_place()

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			if ev.button_index == MOUSE_BUTTON_LEFT:
				_drag = ev.pressed
				accept_event()
			elif ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_zoom = clampf(_zoom * (0.85 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.18), 0.2, 1.1)
				accept_event()
		elif ev is InputEventMouseMotion and _drag:
			_back = false
			_yaw += ev.relative.x * 0.008
			_turn = clampf(ev.relative.x * 0.3, -4.0, 4.0)
			accept_event()
