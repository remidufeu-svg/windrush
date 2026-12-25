extends Control
## Atelier de MY RACK (remi 19 déc.) : tout le matériel possédé en 3D, les planches sur une
## ligne, les voiles sur une autre, posés sur un râtelier. Cliquer un objet ouvre sa fiche
## détail, celle du SURF SHOP (shop_popup.gd), d'où on l'équipe ; sous
## chaque objet personnalisable, un bouton CUSTOMISER ouvre l'espace de personnalisation.
## Le fond est celui de CUSTOM : la scène d'accueil floutée, vue 3D transparente par dessus.
## Pas de class_name : const RackWorkshop := preload("res://scripts/ui/rack_workshop.gd").

signal picked(kind: String, model: String)
signal customize(tab: int, title: String)
signal shop
signal studio

const Shop := preload("res://scripts/core/shop.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const ShopPopup := preload("res://scripts/ui/shop_popup.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")

## Onglet de CUSTOMISER par modèle (ids de CustomPage : 0 voile, 2 foil, 3 planche de vague, 6 à 8
## planches de slalom et freeride, voir CustomPage.DECK_TABS).
const BOARD_TAB := {"wave": 3, "foil": 2, "slalom": 6, "rocket": 7, "bernard": 8}
const SAIL_TAB := 0
## Taille d'affichage de chaque voile quand ce n'est pas la voile équipée (m²).
const SAIL_SHOW := {"slalom": 6.3, "race": 7.8, "rafale": 7.3, "foil": 6.8, "wave": 4.7}
const VIEW_H := 7.6            # hauteur du cadre à la distance de la rangée (m)
const CAM_DIST := 19.0
## Position verticale du sol de chaque rangée (fraction de la hauteur, 0 = haut) et hauteur max des objets (fraction)
const ROW_FLOOR := [0.31, 0.80]
const ROW_MAXH := [0.29, 0.27]
## Colonnes régulières alignées à gauche (maquette MY RACK v3, 176 px à 1080p ; 200 pour les voiles)
const COL_PX := [176.0, 200.0]
const TAG_PX := 172.0

var sport := "windsurf"
## MY RACK (accueil) : CUSTOMISER et SURF SHOP visibles ; MY SETUP (avant la partie) : choix du matériel seulement
var customizable := true
var _shop_on := true

var _s := 1.0
var _vp: SubViewport
var _cont: SubViewportContainer
var _cam: Camera3D
var _stage: Node3D
var _tiles: Array = []         # [{kind, model, name, spec, root, pivot, base, rig, tab, tag, btn}]
var _rails: Array = []
var _todo: Array = []          # [kind, model] : objets pas encore construits, un par image (la page s'ouvre tout de suite)
var _t := 0.0
var _layout_dirty := true
var _shop_btn: Button
var _studio_btn: Button
var _pop: Control               # fiche détail (shop_popup.gd)
var _pop_tile: Dictionary = {}


func build(s: float, sp: String) -> void:
	_s = s
	sport = sp
	for c in get_children():
		c.queue_free()
	_tiles.clear()
	_rails.clear()
	_todo.clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cont = SubViewportContainer.new()
	_cont.stretch = true
	_cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cont)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_cont.add_child(_vp)
	_build_world()
	_populate()
	_shop_btn = Button.new()
	_shop_btn.text = "+ SURF SHOP"
	_shop_btn.theme_type_variation = "BigButton"
	_shop_btn.custom_minimum_size = Vector2(0, _p(42))
	_shop_btn.pressed.connect(func() -> void: shop.emit())
	add_child(_shop_btn)
	_studio_btn = Button.new()
	_studio_btn.text = "STUDIO PHOTO"
	_studio_btn.theme_type_variation = "BigButton"
	_studio_btn.custom_minimum_size = Vector2(0, _p(42))
	_studio_btn.pressed.connect(func() -> void: studio.emit())
	add_child(_studio_btn)
	# fiche détail par-dessus tout l'écran (top_level : l'atelier n'est qu'une partie de la page)
	_pop = ShopPopup.new()
	_pop.top_level = true
	_pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pop.visible = false
	_pop.connect("closed", _on_pop_closed)
	_pop.connect("customize", func() -> void:
		picked.emit(_pop_tile.kind, _pop_tile.model)
		customize.emit(int(_pop_tile.tab), str(_pop_tile.name)))
	add_child(_pop)
	resized.connect(func() -> void: _layout_dirty = true)
	_layout_dirty = true
	_apply_buttons()


func _p(v: float) -> float:
	return v * _s


func set_shop_visible(on: bool) -> void:
	_shop_on = on
	_apply_buttons()


func set_customizable(on: bool) -> void:
	customizable = on
	_apply_buttons()


func _apply_buttons() -> void:
	if _shop_btn != null:
		_shop_btn.visible = _shop_on and customizable
	if _studio_btn != null:
		_studio_btn.visible = _shop_on and customizable
	for t in _tiles:
		if t.btn != null:
			(t.btn as Control).visible = _shop_on and customizable and int(t.tab) >= 0


## Rafraîchit après un changement de matériel (nom, taille, volume, sélection).
func refresh() -> void:
	var bm := str(UITheme.sget("board_model", "slalom"))
	var sm := str(UITheme.sget("sail_model", "slalom"))
	for t in _tiles:
		var sel: bool = (t.kind == "board" and t.model == bm) or (t.kind == "sail" and t.model == sm)
		t.tag.selected = sel
		t.tag.spec = _spec(t.kind, t.model, sel)
		t.tag.queue_redraw()
		if t.rig != null:
			_configure_sail(t, sel)
	for c in get_children():
		if c is _Tag:
			c.queue_redraw()
	queue_redraw()


func _spec(kind: String, model: String, sel: bool) -> String:
	# rack_rangees_a : taille affichée aussi dans MY RACK (maquette v3)
	if kind == "board":
		return "%d L" % roundi(_board_vol(model, sel))
	return "%s m²" % UITheme.fr(_sail_area(model, sel))


func _board_vol(model: String, sel: bool) -> float:
	return Gear.snap_volume(model, float(UITheme.sget("board_l", 0.0)) if sel else 0.0)


func _sail_area(model: String, sel: bool) -> float:
	return float(UITheme.sget("sail_m2", 7.8)) if sel else float(SAIL_SHOW.get(model, 6.3))


# --- Monde 3D ---------------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.3, 0.48, 0.78)
	ps.sky_horizon_color = Color(0.78, 0.82, 0.88)
	ps.ground_bottom_color = Color(0.1, 0.16, 0.24)
	ps.ground_horizon_color = Color(0.6, 0.68, 0.78)
	sky.sky_material = ps
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -28, 0)
	sun.light_energy = 1.3
	_vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-14, 155, 0)
	fill.light_energy = 0.5
	_vp.add_child(fill)
	_stage = Node3D.new()
	_vp.add_child(_stage)
	_cam = Camera3D.new()
	_cam.fov = rad_to_deg(2.0 * atan(VIEW_H * 0.5 / CAM_DIST))
	_cam.position = Vector3(0, 0, CAM_DIST)
	_vp.add_child(_cam)
	_cam.current = true


## Matériel possédé du sport : [planches, voiles].
static func _owned(sp: String) -> Array:
	var boards: Array = []
	for m in Shop.owned_models("board_model"):
		var mm := str(m)
		if sp == "windfoil":
			if mm == "foil":
				boards.append(mm)
		elif mm != "foil" and mm != "wingfoil":
			boards.append(mm)
	var sails: Array = []
	for m in Shop.owned_models("sail_model"):
		sails.append(str(m))
	return [boards, sails]


## Ce dont dépendent les objets construits : tant que c'est pareil, l'atelier resservira tel quel. Les couleurs
## n'y sont pas (elles suivent Custom en direct), sauf celles de la planche de vague, prises à la construction.
static func signature(sp: String) -> String:
	var wb: Script = load("res://scripts/player/wave_board.gd")
	return str([sp, _owned(sp), Gear.wave_strap_offsets(), wb.call("signature")])


## Atelier déjà construit qu'on montre à nouveau : comme à la première ouverture, sans rien refaire.
func reopen() -> void:
	_pop.visible = false
	_t = 0.0
	for t in _tiles:
		t["fitted"] = false
	_layout_dirty = true
	refresh()


func _populate() -> void:
	var own := _owned(sport)
	for m: String in own[0]:
		_todo.append(["board", m])
	for m: String in own[1]:
		_todo.append(["sail", m])
	for r in 2:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.07, 0.5)
		bar.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.07, 0.09, 0.12)
		mat.metallic = 0.7
		mat.roughness = 0.35
		bar.material_override = mat
		_stage.add_child(bar)
		_rails.append(bar)


## Construit l'objet suivant ; une rangée apparaît d'un coup, quand son dernier objet est prêt (même échelle pour tous).
func _build_next() -> void:
	var it: Array = _todo.pop_front()
	var kind := str(it[0])
	_add_tile(kind, str(it[1]))
	move_child(_pop, -1)
	var last: bool = _todo.is_empty() or _todo[0][0] != kind
	for t in _row_tiles(kind):
		(t.root as Node3D).visible = last
		(t.tag as Control).visible = last
		if t.btn != null:
			(t.btn as Control).modulate.a = 1.0 if last else 0.0
	if last:
		_apply_buttons()
		refresh()
		_layout_dirty = true


func _item_name(kind: String, model: String) -> String:
	var key := "board_model" if kind == "board" else "sail_model"
	for it in Shop.items(kind):
		if (it.set as Dictionary).get(key, "") == model:
			return str(it.name)
	return model.to_upper()


func _item_id(kind: String, model: String) -> String:
	var key := "board_model" if kind == "board" else "sail_model"
	for it in Shop.items(kind):
		if (it.set as Dictionary).get(key, "") == model:
			return str(it.id)
	return ""


## Fiche détail de l'objet cliqué, avec la taille et le décor du joueur. Hors catalogue : on l'équipe directement.
func _open_detail(t: Dictionary) -> void:
	var kind := str(t.kind)
	var model := str(t.model)
	var id := _item_id(kind, model)
	if id == "":
		picked.emit(kind, model)
		return
	_pop_tile = t
	var sel: bool = model == str(UITheme.sget("board_model" if kind == "board" else "sail_model", "slalom"))
	var opts := {"mine": true, "custom": customizable and int(t.tab) >= 0,
		"equip": func() -> void: picked.emit(kind, model)}
	if kind == "board":
		opts["vol"] = _board_vol(model, sel)
	else:
		opts["area"] = _sail_area(model, sel)
	UI_SFX.play("click")
	_pop.call("open", id, opts)


func _on_pop_closed() -> void:
	if is_visible_in_tree() and not _pop_tile.is_empty():
		(_pop_tile.tag as Control).grab_focus()


func _add_tile(kind: String, model: String) -> void:
	var t := {"kind": kind, "model": model, "name": _item_name(kind, model), "rig": null}
	var root := Node3D.new()
	var pivot := Node3D.new()
	root.add_child(pivot)
	_stage.add_child(root)
	t["root"] = root
	t["pivot"] = pivot
	var tab := -1
	if kind == "board":
		var vol := Gear.snap_volume(model, 0.0)
		var b: Node3D = Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, model, vol)
		# la forme active de Gear sert à placer le rider : on remet celle du joueur
		Gear.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))
		if b != null:
			b.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			pivot.add_child(b)
			t["body"] = b
		tab = int(BOARD_TAB.get(model, -1))
	else:
		var rig := SailRig.new()
		pivot.add_child(rig)
		rig.rotation_degrees = Vector3(0, -90, 0)
		t["rig"] = rig
		_configure_sail(t, model == str(UITheme.sget("sail_model", "slalom")))
		rig.set_state(1.0, 0.25, 0.6, 0.3, 0.0, 0.0)
		t["body"] = rig
		tab = SAIL_TAB
	t["tab"] = tab
	var tag := _Tag.new()
	tag.sc = _s
	tag.title = str(t.name)
	tag.pressed.connect(_open_detail.bind(t))
	add_child(tag)
	t["tag"] = tag
	var btn: Button = null
	if tab >= 0:
		btn = Button.new()
		btn.text = "CUSTOMISER"
		btn.theme_type_variation = "BigButton"
		btn.custom_minimum_size = Vector2(_p(170), _p(36))
		btn.pressed.connect(func() -> void:
			picked.emit(kind, model)
			customize.emit(tab, str(t["name"])))
		add_child(btn)
	t["btn"] = btn
	_tiles.append(t)
	t["fitted"] = false


## Taille et réglages d'une voile, seulement s'ils ont changé.
func _configure_sail(t: Dictionary, sel: bool) -> void:
	var cfg := [_sail_area(t.model, sel), float(UITheme.sget("outhaul", 0.5)), float(UITheme.sget("boom_h", 0.5))]
	if t.get("cfg") == cfg:
		return
	t["cfg"] = cfg
	(t.rig as SailRig).configure(cfg[0], cfg[1], t.model, cfg[2])


## Boîte englobante d'un objet 3D, dans le repère de son parent (maillages visibles).
static func _bounds(n: Node3D, xf: Transform3D, out: Array) -> void:
	var t := xf * n.transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and n.visible:
		var bb: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if out.is_empty():
			out.append(bb)
		else:
			out[0] = (out[0] as AABB).merge(bb)
	for c in n.get_children():
		if c is Node3D:
			_bounds(c as Node3D, t, out)


# --- Mise en page -----------------------------------------------------------------

func _row_tiles(kind: String) -> Array:
	var out: Array = []
	for t in _tiles:
		if t.kind == kind:
			out.append(t)
	return out


func _do_layout() -> void:
	_layout_dirty = false
	var sz := _cont.size
	if sz.x < 10.0 or sz.y < 10.0:
		_layout_dirty = true
		return
	var view_w := VIEW_H * sz.x / sz.y
	# rangées placées par ROW_FLOOR, même échelle pour tous les objets d'une rangée
	for r in 2:
		var kind := "board" if r == 0 else "sail"
		var row := _row_tiles(kind)
		var n := row.size()
		var rail: MeshInstance3D = _rails[r]
		rail.visible = false   # rack_fixe_a : plus de lignes sous les rangées
		var y_floor: float = (0.5 - float(ROW_FLOOR[r])) * VIEW_H
		(rail.mesh as BoxMesh).size = Vector3(view_w * 0.9, 0.07, 0.5)
		rail.position = Vector3(0, y_floor - 0.04, -0.2)
		var row_sc := 99.0
		for t in row:
			if not t.fitted:
				_fit(t)
			row_sc = minf(row_sc, float(t.scale))
		for t in row:
			t["scale"] = row_sc
		for i in n:
			var t: Dictionary = row[i]
			# colonnes de COL_PX depuis le bord gauche ; si ça ne tient pas, on resserre
			var wpp := VIEW_H / sz.y
			var col := minf(_p(float(COL_PX[r])) * wpp, view_w * 0.9 / float(maxi(n, 1)))
			var x := -view_w * 0.45 + col * (float(i) + 0.5)
			var root: Node3D = t.root
			if not t.fitted:
				_fit(t)
			var low: float = t.low
			root.position = Vector3(x, y_floor - low * float(t.scale), 0.0)
			root.scale = Vector3.ONE * float(t.scale)
			t["x3"] = x
			t["y_floor"] = y_floor
			_place_tag(t)
	# lien SURF SHOP à droite de la rangée des planches
	_shop_btn.size = _shop_btn.get_combined_minimum_size()
	_studio_btn.size = _studio_btn.get_combined_minimum_size()
	_studio_btn.position = Vector2(size.x - _studio_btn.size.x - _p(4), _p(4))
	_shop_btn.position = Vector2(_studio_btn.position.x - _shop_btn.size.x - _p(12), _p(4))


func _screen(p: Vector3) -> Vector2:
	return _cam.unproject_position(p)


## Fond de l'objet équipé (remi 25 déc. : plus de cadre au trait) : panneau penché sans contour, lumière qui
## monte du bas et se perd vers le haut, halo bleu doux derrière l'objet. Le survol en donne une version légère.
## Dessiné sur l'atelier lui-même, donc derrière la vue 3D : l'objet garde ses vraies couleurs.
func _draw() -> void:
	for t in _tiles:
		var tag: _Tag = t.tag
		var a: float = 1.0 if tag.selected else 0.35 * tag._hot
		if a <= 0.0 or tag.size.y < 10.0:
			continue
		var c := tag.position + Vector2(tag.size.x * 0.5, tag.foot * 0.52)
		var h := Vector2(tag.size.x * 1.7, tag.foot * 1.5)
		draw_texture_rect(_halo_tex(), Rect2(c - h * 0.5, h), false, Color(0.42, 0.68, 1.0, 0.5 * a))
		# élargi autour du nom, et décalé pour que le bas du panneau penché reste centré sur le texte
		var k := _p(26)
		var g := _p(6.0 if t.kind == "board" else 22.0)
		var r := Rect2(tag.position + Vector2(k * 0.33 - g, 0.0), tag.size + Vector2(g * 2.0, _p(4)))
		var top := Color(1, 1, 1, 0.0)
		var bot := Color(1, 1, 1, 0.17 * a)
		draw_polygon(ShopStyle.para(r, k), PackedColorArray([top, top, bot, bot]))


static var _halo: GradientTexture2D

static func _halo_tex() -> GradientTexture2D:
	if _halo == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.0)])
		_halo = GradientTexture2D.new()
		_halo.gradient = g
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1.0, 0.5)
		_halo.width = 128
		_halo.height = 128
	return _halo


## Échelle de l'objet pour tenir dans sa rangée, et point bas dans son repère.
func _fit(t: Dictionary) -> void:
	var pivot: Node3D = t.pivot
	var out: Array = []
	_bounds(pivot, Transform3D.IDENTITY, out)
	var h := 2.6
	var low := 0.0
	var sc := 1.0
	if not out.is_empty():
		var bb: AABB = out[0]
		low = bb.position.y
		h = bb.size.y
		var cx := bb.position.x + bb.size.x * 0.5
		# centre sur l'axe vertical du pivot
		(t.body as Node3D).position.x -= cx
		var max_h := VIEW_H * float(ROW_MAXH[0 if t.kind == "board" else 1])
		# tous à la même échelle dans une rangée (tailles relatives vraies), plafonnée par la hauteur permise
		sc = max_h / maxf(h, 0.1)
		sc = minf(sc, 1.5 if t.kind == "board" else 1.0)
	t["low"] = low
	t["height"] = h
	t["scale"] = sc
	t["fitted"] = true


func _place_tag(t: Dictionary) -> void:
	var x: float = t.x3
	var yf: float = t.y_floor
	var h: float = float(t.height) * float(t.scale)
	var foot := _screen(Vector3(x, yf, 0))
	var top := _screen(Vector3(x, yf + h, 0))
	var wpx := _p(TAG_PX)
	var tag: _Tag = t.tag
	tag.position = Vector2(foot.x - wpx * 0.5, top.y - _p(8))
	tag.size = Vector2(wpx, foot.y - top.y + _p(84))
	tag.foot = foot.y - top.y + _p(8)
	tag.queue_redraw()
	queue_redraw()
	var b: Button = t.btn
	if b != null:
		b.size = b.get_combined_minimum_size()
		b.position = Vector2(foot.x - b.size.x * 0.5, foot.y + _p(94))


func _process(dt: float) -> void:
	if not is_visible_in_tree() or _cam == null:
		return
	if not _todo.is_empty():
		_build_next()
		_t = 0.0
	_t += dt
	if _layout_dirty or _cont.size != _last_size:
		_last_size = _cont.size
		_do_layout()
	var bm := str(UITheme.sget("board_model", "slalom"))
	var sm := str(UITheme.sget("sail_model", "slalom"))
	for t in _tiles:
		var piv: Node3D = t.pivot
		var tag: _Tag = t.tag
		# rack_fixe_a (remi 20 déc.) : objets immobiles, face caméra ; 15° au survol seulement
		var goal := deg_to_rad(15.0) if tag.is_hovered() else 0.0
		var cur: float = float(t.get("yaw", 0.0))
		if absf(cur - goal) > 0.0005:
			cur = move_toward(cur, goal, dt * 2.5)
			t["yaw"] = cur
			piv.rotation.y = cur
		# voile figée (plus de battement) : on laisse juste le temps à la forme de se poser
		if t.rig != null and _t < 1.5:
			(t.rig as SailRig).set_state(1.0, 0.25, 0.6, 0.3, 0.0, dt)


var _last_size := Vector2.ZERO


# =====================================================================================
## Zone cliquable d'un objet : nom et réglage dessous, trait blanc sous l'objet équipé.
class _Tag extends Button:
	var sc := 1.0
	var title := ""
	var spec := ""
	var selected := false
	var foot := 0.0
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _process(dt: float) -> void:
		var n := move_toward(_hot, 1.0 if is_hovered() else 0.0, dt * 8.0)
		if n != _hot:
			_hot = n
			queue_redraw()
			(get_parent() as Control).queue_redraw()

	func _draw() -> void:
		var w := size.x
		var y := foot + 8.0 * sc
		# le fond de l'objet équipé ou survolé est dessiné derrière la vue 3D (RackWorkshop._draw)
		var ink := Color.WHITE if selected else Color(1, 1, 1, 0.55 + 0.45 * _hot)
		# socle : parallélogramme penché, blanc si équipé
		var k := 8.0 * sc
		var bw := w * (0.8 if selected else 0.6)
		var x0 := (w - bw) * 0.5
		var pts := PackedVector2Array([Vector2(x0 + k, y - 6.0 * sc), Vector2(x0 + bw, y - 6.0 * sc), Vector2(x0 + bw - k, y), Vector2(x0, y)])
		var c := Color(1, 1, 1, 0.95) if selected else Color(1, 1, 1, 0.22 + 0.3 * _hot)
		if false:   # rack_fixe_a : plus de trait sous l'objet
			draw_colored_polygon(pts, c)
		UITheme.text(self, UITheme.font_num(), Vector2(w * 0.5, y + 24.0 * sc), title, int(21.0 * sc), ink, 0)
		UITheme.text(self, UITheme.font_caps(2), Vector2(w * 0.5, y + 42.0 * sc), spec, int(14.0 * sc), Color(1, 1, 1, 0.62 if not selected else 0.85), 0)
		if selected:
			UITheme.text(self, UITheme.font_caps(2), Vector2(w * 0.5, y + 62.0 * sc), tr("ÉQUIPÉE"), int(13.0 * sc), Color(0.62, 0.82, 1.0), 0)
