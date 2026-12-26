extends VBoxContainer
## Onglet PLANCHE de la page CUSTOM (custom_page.gd le charge s'il existe, comme custom_rider.gd) :
## planche de vague TRIOTONE TRIDENT. Couleurs (pont, carène, pads et straps) et placement des
## trois straps, sauvés tout de suite dans Custom (section "board", clés "wave_*").
## Aperçu 3D à droite (planche debout qui tourne ; glisser pour la tourner).
## Pas de class_name : chargé par load() depuis custom_page.gd.

const Custom := preload("res://scripts/core/custom.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const Shop := preload("res://scripts/core/shop.gd")
const PAGE_PATH := "res://scripts/ui/custom_page.gd"
const WB_PATH := "res://scripts/player/wave_board.gd"

const POS_LABELS := ["-6 cm", "-3 cm", "Standard", "+3 cm", "+6 cm"]   # - vers le nez, + vers la poupe
const WIDTH_LABELS := ["Serré", "Standard", "Large"]
## Réglages du mode BASIQUE de la page RUSHCUSTOM (le reste n'apparaît qu'en AVANCÉ).
const BASIC := ["deck", "accent", "bottom", "strap"]

var _s := 1.0
var _wb: Script
var _sub := 0
var _sub_btns: Array[Button] = []
var _boxes: Array[Control] = []
var _swatches: Array = []
var _segs := {}           # clé -> Array[Button]
var _preview: _BoardPreview


func build(s: float) -> void:
	for c in get_children():
		c.queue_free()
	_s = s
	_wb = load(WB_PATH)
	_sub_btns.clear()
	_boxes.clear()
	_swatches.clear()
	_segs.clear()
	add_theme_constant_override("separation", roundi(_p(10)))

	# aperçu 3D (moitié droite de l'écran, hors de la colonne)
	_preview = _BoardPreview.new()
	_preview.top_level = true
	add_child(_preview)

	var title := Label.new()
	title.text = "TRIOTONE TRIDENT · PLANCHE DE VAGUE"
	title.theme_type_variation = "CapsLabel"
	add_child(title)
	var subs := HBoxContainer.new()
	subs.add_theme_constant_override("separation", roundi(_p(6)))
	add_child(subs)
	_adv(subs)   # basique : pas de sous-onglets, les 4 réglages principaux en une liste
	for i in 3:
		var k := i
		_sub_btns.append(_toggle(subs, ["Pont", "Carène", "Pads et straps"][i], func() -> void: _set_sub(k)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)

	var deck := _vbox()
	_swatch_row(deck, "COULEUR DU PONT", "deck")
	_swatch_row(deck, "ACCENT (LISERÉS, LOSANGE, LOGO)", "accent")
	_swatch_row(deck, "LETTRAGE", "ink")
	_swatch_row(deck, "GRAND NOM", "name")
	var bottom := _vbox()
	_swatch_row(bottom, "COULEUR DE LA CARÈNE", "bottom")
	_swatch_row(bottom, "LISERÉS ET LOGO", "bottom_acc")
	_swatch_row(bottom, "GRAND NOM", "bottom_name")
	var pads := _vbox()
	_swatch_row(pads, "PADS", "pad")
	_swatch_row(pads, "LISERÉ DES PADS", "piping")
	_swatch_row(pads, "STRAPS", "strap")
	_seg_row(pads, "STRAPS AVANT (- NEZ / + POUPE)", "wave_front", POS_LABELS, -2)
	_seg_row(pads, "ÉCARTEMENT DES STRAPS AVANT", "wave_width", WIDTH_LABELS, -1)
	_seg_row(pads, "STRAP ARRIÈRE (- NEZ / + POUPE)", "wave_back", POS_LABELS, -2)
	for b in [deck, bottom, pads]:
		stack.add_child(b)
		_boxes.append(b)

	add_child(_caps("STYLES"))
	var pr := HFlowContainer.new()
	pr.add_theme_constant_override("h_separation", roundi(_p(6)))
	pr.add_theme_constant_override("v_separation", roundi(_p(6)))
	add_child(pr)
	var presets: Array = _wb.get("PRESETS")
	for i in presets.size():
		var k := i
		var pb := _small(pr, str(presets[i][0]), func() -> void: _apply_preset(k))
		var pdict := {}
		for key: String in _wb.get("COLOR_KEYS"):
			pdict[key] = "#" + str((presets[i][1] as Dictionary).get(key, (_wb.get("DEFAULTS") as Dictionary)[key]))
		Shop.lock_style_button(pb, pdict)
	_small(pr, "Aléatoire", _random)
	_small(pr, "Réinitialiser", func() -> void:
		var d := {}
		for key: String in _wb.get("COLOR_KEYS"):
			d["wave_" + key] = "#" + str(_wb.get("DEFAULTS")[key])
		d["wave_front"] = 0
		d["wave_width"] = 0
		d["wave_back"] = 0
		Custom.set_many("board", d)
		_sync())

	visibility_changed.connect(func() -> void:
		if _preview != null:
			_preview.visible = is_visible_in_tree())
	_set_sub(_sub)
	_sync()


## Rafraîchit depuis la sauvegarde (à l'ouverture de la page).
func refresh() -> void:
	_sync()
	if _preview != null:
		_preview.rebuild()


func _p(v: float) -> float:
	return v * _s


func _set_sub(i: int) -> void:
	_sub = i
	for k in _sub_btns.size():
		_sub_btns[k].set_pressed_no_signal(k == i)
	for k in _boxes.size():
		_boxes[k].visible = k == i
	if _preview != null:
		_preview.show_side(i == 1)


## Page RUSHCUSTOM, mode BASIQUE : sous-onglets masqués, tous les blocs affichés (seuls les
## réglages de BASIC y sont visibles) ; AVANCÉ : retour aux sous-onglets.
func set_advanced(on: bool) -> void:
	if on:
		_set_sub(_sub)
	else:
		for b in _boxes:
			b.visible = true
		if _preview != null:
			_preview.show_side(false)


func _adv(n: Control) -> void:
	var page: Script = load(PAGE_PATH)
	page.call("adv", n)


func _swatch_row(v: VBoxContainer, title: String, key: String) -> void:
	var cap := _caps(title)
	v.add_child(cap)
	var page: Script = load(PAGE_PATH)
	var sw = page.get("_Swatches").new()
	if not BASIC.has(key):
		_adv(cap)
		_adv(sw)
	sw.key = key
	sw.carbon = false
	sw.sc = _s
	sw.picked.connect(func(k: String, val: String) -> void:
		UI_SFX.play("click")
		Custom.set_v("board", "wave_" + k, val)
		_sync())
	v.add_child(sw)
	_swatches.append(sw)


func _seg_row(v: VBoxContainer, title: String, key: String, labels: Array, first: int) -> void:
	var cap := _caps(title)
	v.add_child(cap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(6)))
	v.add_child(h)
	_adv(cap)   # position des straps : réglage AVANCÉ
	_adv(h)
	var list: Array[Button] = []
	for i in labels.size():
		var val := first + i
		var b := _toggle(h, str(labels[i]), func() -> void:
			Custom.set_v("board", key, val)
			_sync())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 0.0   # 5 boutons tiennent dans la colonne
		list.append(b)
	_segs[key] = [list, first]


func _apply_preset(i: int) -> void:
	var presets: Array = _wb.get("PRESETS")
	var defs: Dictionary = _wb.get("DEFAULTS")
	var pd: Dictionary = presets[i][1]
	var d := {}
	for key: String in _wb.get("COLOR_KEYS"):
		d["wave_" + key] = "#" + str(pd.get(key, defs[key]))
	Custom.set_many("board", d)
	_sync()


## Couleurs au hasard : pont et carène contrastés, accent lisible sur le pont.
func _random() -> void:
	var SD: Script = load("res://scripts/player/sail_design.gd")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pick := func() -> String: return "#" + Shop.random_hex(rng)   # seulement les coloris débloqués
	var deck: String = pick.call()
	var lum := Color.html(deck).get_luminance()
	var d := {
		"wave_deck": deck,
		"wave_accent": pick.call(),
		"wave_ink": "#141619" if lum > 0.45 else "#f2f4f5",
		"wave_name": pick.call(),
		"wave_bottom": ["#141619", "#3a3f45", deck][rng.randi_range(0, 2)],
		"wave_bottom_acc": deck,
		"wave_bottom_name": "#b9c0c5",
		"wave_pad": ["#141619", "#3a3f45", "#f2f4f5"][rng.randi_range(0, 2)],
		"wave_piping": deck,
		"wave_strap": pick.call(),
	}
	if d["wave_bottom"] == deck:
		d["wave_bottom_acc"] = "#141619"
	Custom.set_many("board", d)
	_sync()


func _sync() -> void:
	var defs: Dictionary = _wb.get("DEFAULTS")
	for sw in _swatches:
		sw.value = str(Custom.get_v("board", "wave_" + str(sw.key), defs.get(sw.key, "")))
		sw.queue_redraw()
	for key in _segs:
		var list: Array = _segs[key][0]
		var first: int = _segs[key][1]
		var cur := int(Custom.get_v("board", key, 0))
		for i in list.size():
			(list[i] as Button).set_pressed_no_signal(first + i == cur)


# --- Petits éléments ------------------------------------------------------------------

func _vbox() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", roundi(_p(8)))
	return v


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


func _small(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _p(38))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# =====================================================================================
## Aperçu : la planche debout (nez en haut) dans son propre monde, qui pivote doucement autour
## du pont (ou de la carène) ; glisser pour la faire tourner. Reconstruite quand Custom change.
## Sert aussi aux planches de slalom et freeride (custom_deck.gd), dont les couleurs suivent seules.
class _BoardPreview extends SubViewportContainer:
	var model := "wave"
	var _vp: SubViewport
	var _pivot: Node3D
	var _board: Node3D
	var _yaw := 0.0
	var _target := 0.0
	var _drag := false
	var _idle := 9.0
	var _t := 0.0
	var _dirty := false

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
		sun.rotation_degrees = Vector3(-35, -30, 0)
		sun.light_energy = 1.2
		_vp.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-15, 160, 0)
		fill.light_energy = 0.55
		_vp.add_child(fill)
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		var cam := Camera3D.new()
		cam.fov = 30.0
		cam.position = Vector3(0.0, 0.0, 5.0)
		_vp.add_child(cam)
		cam.current = true
		_layout()
		get_viewport().size_changed.connect(_layout)
		Custom.bus().changed.connect(func(sec: String) -> void:
			if sec == "board" and model == "wave":
				_dirty = true)
		rebuild()

	func _layout() -> void:
		var r := get_viewport().get_visible_rect()
		position = Vector2(r.size.x * 0.46, 0.0)
		size = Vector2(r.size.x * 0.54, r.size.y)

	func show_side(bottom: bool) -> void:
		_target = PI if bottom else 0.0
		_idle = 9.0

	func rebuild() -> void:
		_dirty = false
		if _board != null:
			_board.queue_free()
		var vol := Gear.default_volume(model)
		if str(Settings.board_model) == model and float(Settings.board_l) > 0.0:
			vol = Gear.snap_volume(model, float(Settings.board_l))
		_board = Gear.build_board(Color(1.0, 0.42, 0.18), float(Settings.fin_cm), model, vol)
		# la forme active sert à placer les planchistes : on remet celle du joueur
		Gear.use_shape(str(Settings.board_model), float(Settings.board_l))
		# debout, nez en haut, pont vers la caméra, centrée sur sa longueur
		_board.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_board.position = Vector3(0.0, -0.06, -0.04)
		_pivot.add_child(_board)

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		if _dirty:
			rebuild()
		_t += dt
		_idle += dt
		if not _drag and _idle > 2.0:
			# revient vers la face choisie et oscille doucement autour
			var goal := _target + 0.45 * sin(_t * 0.5)
			_yaw = lerp_angle(_yaw, goal, minf(1.0, dt * 1.6))
		_pivot.rotation = Vector3(0.0, _yaw, 0.0)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_drag = (ev as InputEventMouseButton).pressed
			_idle = 0.0
			accept_event()
		elif ev is InputEventMouseMotion and _drag:
			_yaw += (ev as InputEventMouseMotion).relative.x * 0.01
			_idle = 0.0
			accept_event()
