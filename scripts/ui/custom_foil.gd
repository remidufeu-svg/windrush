extends VBoxContainer
## Onglet FOIL de la page CUSTOM (scripts/ui/custom_page.gd le charge s'il existe) :
## couleurs de la planche de windfoil BABOU SKYFISH et de son foil, ou de la planche de
## wingfoil BABOU SKYWING et de son foil. Chaque choix est sauvé tout de suite (Custom,
## sections "foil" / "wingfoil") ; les matériaux suivent en direct (Gear.refresh_foil_design).
## make_preview() rend l'aperçu 3D que la page place à droite.

const FoilDesign := preload("res://scripts/player/foil_design.gd")
const CustomPage := preload("res://scripts/ui/custom_page.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const Shop := preload("res://scripts/core/shop.gd")

## [titre, clé, carbone permis]
const ROWS := {
	"foil": [["PONT, COULEUR 1", "deck_a", false], ["PONT, COULEUR 2", "deck_b", false],
		["POUPE", "tail", false], ["LOGOS", "logo", false], ["PADS", "pad", false],
		["AILE DU FOIL", "wing", true], ["MARQUAGES DE L'AILE", "wing_ink", false],
		["ÉTIQUETTE DU MÂT", "label", true]],
	"wingfoil": [["PONT", "deck_a", false], ["MARBRURE", "deck_b", false], ["POUPE", "tail", false],
		["LOGOS", "logo", false], ["PAD AVANT", "pad", false], ["PAD ARRIÈRE", "pad2", false],
		["AILE DU FOIL", "wing", true], ["MARQUAGES DE L'AILE", "wing_ink", false]],
}

## Réglages du mode BASIQUE de la page RUSHCUSTOM, par section (le reste en AVANCÉ).
const BASIC := {"foil": ["deck_a", "logo", "wing"], "wingfoil": ["deck_a", "logo", "wing"]}

var _s := 1.0
var _sec := "foil"
var _d: Dictionary = {}
var _sub_btns: Array[Button] = []
var _rows_box: VBoxContainer
var _swatches: Array = []
var _preview: _BoardPreview


func build(s: float) -> void:
	for c in get_children():
		c.queue_free()
	_s = s
	_sub_btns.clear()
	add_theme_constant_override("separation", roundi(_p(10)))
	var subs := HBoxContainer.new()
	subs.add_theme_constant_override("separation", roundi(_p(6)))
	add_child(subs)
	for i in 2:
		var sec: String = ["foil", "wingfoil"][i]
		var b := Button.new()
		b.text = ["Windfoil", "Wingfoil"][i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, _p(38))
		b.pressed.connect(func() -> void: _set_section(sec))
		subs.add_child(b)
		_sub_btns.append(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", roundi(_p(8)))
	scroll.add_child(_rows_box)
	add_child(_caps("STYLES"))
	var pr := HFlowContainer.new()
	pr.add_theme_constant_override("h_separation", roundi(_p(6)))
	pr.add_theme_constant_override("v_separation", roundi(_p(6)))
	add_child(pr)
	for i in FoilDesign.PRESETS.size():
		var k := i
		var pb := _small(pr, str(FoilDesign.PRESETS[i][0]), func() -> void: _set_all(FoilDesign.preset(_sec, k)))
		Shop.lock_style_button(pb, FoilDesign.preset(_sec, k))
	_small(pr, "Réinitialiser", func() -> void: _set_all(FoilDesign.defaults(_sec)))
	_set_section(_sec)


func refresh() -> void:
	_d = FoilDesign.player(_sec)
	_sync()


## Aperçu 3D de la planche et du foil, placé par la page dans la moitié droite.
func make_preview() -> Control:
	_preview = _BoardPreview.new()
	_preview.model = "foil" if _sec == "foil" else "wingfoil"
	return _preview


func _p(v: float) -> float:
	return v * _s


func _set_section(sec: String) -> void:
	_sec = sec
	for i in _sub_btns.size():
		_sub_btns[i].set_pressed_no_signal(["foil", "wingfoil"][i] == sec)
	for c in _rows_box.get_children():
		c.queue_free()
	_swatches.clear()
	for row: Array in ROWS[sec]:
		var cap := _caps(str(row[0]))
		_rows_box.add_child(cap)
		var sw = CustomPage._Swatches.new()
		sw.key = str(row[1])
		if not (BASIC[sec] as Array).has(sw.key):
			CustomPage.adv(cap)
			CustomPage.adv(sw)
		sw.carbon = bool(row[2])
		sw.sc = _s
		sw.picked.connect(func(k: String, val: String) -> void:
			UI_SFX.play("click")
			_set_key(k, val))
		_rows_box.add_child(sw)
		_swatches.append(sw)
	_d = FoilDesign.player(sec)
	_sync()
	if _preview != null:
		_preview.set_model("foil" if sec == "foil" else "wingfoil")
	SetupPanel.upper_buttons(self)


func _set_key(key: String, val: Variant) -> void:
	_d[key] = val
	FoilDesign.save_player(_sec, _d)
	_sync()


func _set_all(d: Dictionary) -> void:
	_d = d.duplicate()
	FoilDesign.save_player(_sec, _d)
	_sync()


func _sync() -> void:
	for sw in _swatches:
		sw.value = str(_d.get(sw.key, ""))
		sw.queue_redraw()


func _caps(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "CapsLabel"
	return l


func _small(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _p(38))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# =====================================================================================
## Aperçu : planche + foil du joueur (volume et aile de Matériel pour la SKYFISH) dans son
## propre monde, ciel clair, rotation lente ; glisser pour tourner autour.
class _BoardPreview extends SubViewportContainer:
	var model := "foil"
	var _vp: SubViewport
	var _pivot: Node3D
	var _board: Node3D
	var _cam: Camera3D
	var _yaw := 0.7
	var _drag := false
	var _idle := 0.0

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
		sun.rotation_degrees = Vector3(-42, -35, 0)
		sun.light_energy = 1.3
		_vp.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-20, 150, 0)
		fill.light_energy = 0.5
		_vp.add_child(fill)
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		_cam = Camera3D.new()
		_cam.fov = 32.0
		_vp.add_child(_cam)
		_cam.current = true
		set_model(model)

	func set_model(m: String) -> void:
		model = m
		if _pivot == null:
			return
		if _board != null:
			_board.queue_free()
		var vol := float(UITheme.sget("board_l", 0.0)) if str(UITheme.sget("board_model", "")) == m else 0.0
		var wing := float(UITheme.sget("foil_cm2", 0.0)) if m == "foil" else Gear.WFOIL_DEFAULT
		_board = Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, m, vol, wing)
		# la forme active de Gear sert au placement du rider de l'accueil : on la remet
		Gear.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))
		_pivot.add_child(_board)
		var mast := Gear.FOIL_MAST if m == "foil" else Gear.WFOIL_MAST
		var mid_z := 0.3 if m == "foil" else 0.45
		_board.position = Vector3(0.0, mast * 0.42, -mid_z)
		var dist := 5.6 if m == "foil" else 4.6
		_cam.position = Vector3(0.0, 1.35, dist)
		_cam.look_at(Vector3(0.0, 0.05, 0.0), Vector3.UP)

	func _process(dt: float) -> void:
		if not is_visible_in_tree() or _pivot == null:
			return
		_idle += dt
		if not _drag and _idle > 2.0:
			_yaw += dt * 0.3
		_pivot.rotation.y = _yaw

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_drag = (e as InputEventMouseButton).pressed
			_idle = 0.0
			accept_event()
		elif e is InputEventMouseMotion and _drag:
			_yaw += (e as InputEventMouseMotion).relative.x * 0.008
			_idle = 0.0
			accept_event()
