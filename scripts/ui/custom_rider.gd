extends Control
## Onglet RIDER de la page CUSTOM (remi 14 déc.) : tête, peau, cheveux, barbe, combinaison
## (marque, haut, bas), casque et gilet d'impact. Seulement la liste des choix (colonne de gauche
## de la page CUSTOM). Aperçu : make_preview() rend un perso seul, sur fond neutre, qui tourne
## (remi 14 déc. soir : on ne voit plus la scène de l'accueil derrière la page). Instancié par custom_page.gd (fil voiles) :
## load("res://scripts/ui/custom_rider.gd").new(), puis build(s) avant add_child ; refresh() à
## chaque ouverture de la page.
## Sauvegarde immédiate dans Custom, section "rider" (rider_look.gd lit la même section).
## Pas de class_name (cache global de l'éditeur).

const StudioLight := preload("res://scripts/ui/studio_light.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const BLUE := Color(0.08, 0.47, 1.0)
const CustomPage := preload("res://scripts/ui/custom_page.gd")

var _s := 1.0
var _look := {}
var _built := false
var _rows := {}                 # clé -> Array de boutons / pastilles
var _scroll: ScrollContainer
var _list: VBoxContainer


func build(s: float) -> void:
	_s = s


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_look = RiderLook.player_look()
	_build_ui()
	_built = true
	_refresh()


## Page CUSTOM rouverte : relit la sauvegarde.
func refresh() -> void:
	_look = RiderLook.player_look()
	_refresh()
	if _prev != null and is_instance_valid(_prev):
		_prev.set_look(_look)


## Aperçu 3D du perso (à placer à droite par custom_page.gd, visible avec l'onglet RIDER).
var _prev: _RiderPreview = null
func make_preview() -> Control:
	_prev = _RiderPreview.new()
	return _prev


func _px(v: float) -> int:
	return maxi(1, roundi(v * _s))


func _custom() -> Variant:
	return load("res://scripts/core/custom.gd") if ResourceLoader.exists("res://scripts/core/custom.gd") else null


func _save(key: String, v: Variant) -> void:
	_look[key] = v
	var c = _custom()
	if c:
		c.set_v(RiderLook.SECTION, key, v)
	_refresh()
	if _prev != null and is_instance_valid(_prev):
		_prev.set_look(_look)


# --- Construction ----------------------------------------------------------------------

func _build_ui() -> void:
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", _px(6))
	_scroll.add_child(_list)

	var heads := []
	for h in RiderLook.HEADS:
		if RiderLook.has_part("Head_" + h.id):
			heads.append([h.label, h.id])
	if heads.size() > 1:
		_title("TÊTE", 1.0)
		_choice_row("head", heads, 1.0)
	_title("PEAU", 1.0)
	_swatch_row("skin", RiderLook.SKINS, _orig("skin"), 1.0)
	_title("CARRURE", 0.0)
	var builds := []
	for b in RiderLook.RiderBuild.BUILDS:
		builds.append([b.label, b.id])
	_choice_row("build", builds, 0.0)
	# BASIQUE (page RUSHCUSTOM) : tête, peau, marque et haut de la combi ; le reste en AVANCÉ
	var n0 := _list.get_child_count()
	_title("CHEVEUX", 1.0)
	_swatch_row("hair", RiderLook.HAIRS, _orig("hair"), 1.0)
	_title("BARBE", 1.0)
	_swatch_row("beard", RiderLook.HAIRS, _orig("beard"), 1.0)
	_adv_from(n0)
	_title("COMBINAISON", 0.0)
	var brands := []
	for b in RiderLook.BRANDS:
		brands.append([b.label, b.id])
	_choice_row("brand", brands, 0.0)
	_caps("HAUT DE LA COMBI")
	_swatch_row("top", RiderLook.SUITS, _orig("top"), 0.0)
	n0 = _list.get_child_count()
	_caps("MOTIF DU HAUT")
	_pattern_row("top_pat", RiderLook.TOP_PATTERNS)
	_swatch_row("top_pat_col", RiderLook.SUITS.slice(1), Color.WHITE, 0.0)
	_caps("BAS DE LA COMBI")
	_swatch_row("bottom", RiderLook.SUITS, _orig("bottom"), 0.0)
	_caps("MOTIF DES JAMBES")
	_pattern_row("leg_pat", RiderLook.LEG_PATTERNS)
	_swatch_row("leg_pat_col", RiderLook.SUITS.slice(1), Color.WHITE, 0.0)
	if RiderLook.has_part("Helmet"):
		_title("CASQUE IMPACT", 1.0)
		_toggle_row("helmet", 1.0)
		_swatch_row("helmet_col", RiderLook.GEAR, Color.WHITE, 1.0)
		# casque procédural (21 déc.) : finition, motif, oreillettes, sangles, logo
		_caps("FINITION DU CASQUE")
		var fins := []
		for f in RiderLook.ImpactHelmet.FINISHES:
			fins.append([f.label, f.id])
		_choice_row("helmet_finish", fins, 1.0)
		_caps("MOTIF DU CASQUE")
		_pattern_row("helmet_pat", RiderLook.ImpactHelmet.PATTERNS)
		_swatch_row("helmet_col2", RiderLook.GEAR, Color.WHITE, 1.0)
		_caps("OREILLETTES")
		_choice_row("helmet_ears", [["SANS", false], ["AVEC", true]], 1.0)
		_caps("SANGLES DU CASQUE")
		_swatch_row("helmet_strap", RiderLook.ImpactHelmet.STRAPS, Color.WHITE, 1.0)
		_caps("LOGO DU CASQUE")
		_choice_row("helmet_logo", [["SANS", false], ["AVEC", true]], 1.0)
	if RiderLook.has_part("Vest"):
		_title("GILET IMPACT", 0.0)
		_toggle_row("vest", 0.0)
		_swatch_row("vest_col", RiderLook.GEAR, Color.WHITE, 0.0)
		_caps("MOTIF DU GILET")
		_pattern_row("vest_pat", RiderLook.ImpactVest.PATTERNS)
		_swatch_row("vest_col2", RiderLook.GEAR, Color.WHITE, 0.0)
		_caps("SANGLES DU GILET")
		_choice_row("vest_straps", [["SANS", false], ["AVEC", true]], 0.0)
		_caps("LOGO DU GILET")
		_choice_row("vest_logo", [["SANS", false], ["AVEC", true]], 0.0)
	# casquette collector et lunettes PAOLO (21 déc., rider_acc.gd)
	_title("CASQUETTE WINDCHASERS LOVERS", 1.0)
	_toggle_row("cap", 1.0)
	_caps("COULEUR DE LA CASQUETTE")
	_swatch_row("cap_col", RiderLook.RiderAcc.CAP_COLS, Color.WHITE, 1.0)
	_caps("COULEUR DU FILET")
	_swatch_row("cap_mesh", RiderLook.RiderAcc.CAP_MESH, Color.WHITE, 1.0)
	_title("LUNETTES PAOLO", 1.0)
	_toggle_row("glasses", 1.0)
	_caps("MONTURE")
	var frs := []
	for f in RiderLook.RiderAcc.FRAMES:
		frs.append([f.label, f.id])
	_choice_row("glasses_frame", frs, 1.0)
	_caps("VERRES")
	var lns := []
	for l in RiderLook.RiderAcc.LENSES:
		lns.append([l.label, l.id])
	_choice_row("glasses_lens", lns, 1.0)
	_adv_from(n0)
	var gap := Control.new()
	gap.custom_minimum_size.y = _px(14)
	_list.add_child(gap)
	var reset := Button.new()
	reset.text = "RÉINITIALISER"
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(_reset)
	_list.add_child(reset)



## Éléments de la liste à partir de l'index n0 : réglages AVANCÉS (page RUSHCUSTOM).
func _adv_from(n0: int) -> void:
	for i in range(n0, _list.get_child_count()):
		CustomPage.adv(_list.get_child(i) as Control)


## Couleur d'origine de la texture pour une clé (pastille "d'origine").
func _orig(key: String) -> Color:
	match key:
		"skin":
			return Color("#c49274")
		"hair":
			return Color("#3b2c22")
		"beard":
			return Color("#a69a90")
		"top":
			return Color("#0f1f45")
		"bottom":
			return Color("#8f9094")
	return Color.WHITE


func _title(t: String, focus: float) -> void:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = "SubHeader"
	l.add_theme_font_size_override("font_size", _px(24))
	l.add_theme_color_override("font_color", Color.WHITE)
	var f = _ui_font()
	if f:
		l.add_theme_font_override("font", f)
	l.set_meta("focus", focus)
	var gap := Control.new()
	gap.custom_minimum_size.y = _px(8)
	_list.add_child(gap)
	_list.add_child(l)


func _caps(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", _px(17))
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.66))
	var f = _ui_font()
	if f:
		l.add_theme_font_override("font", f)
	_list.add_child(l)


func _ui_font() -> Font:
	return UITheme.font_title()


func _choice_row(key: String, items: Array, focus: float) -> void:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", _px(8))
	h.add_theme_constant_override("v_separation", _px(8))
	_list.add_child(h)
	var btns := []
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.toggle_mode = true
		b.set_meta("v", it[1])
		b.custom_minimum_size = Vector2(_px(110), _px(40))
		b.pressed.connect(func() -> void:
			_save(key, it[1]))
		h.add_child(b)
		btns.append(b)
	_rows[key] = btns


func _pattern_row(key: String, names: Array) -> void:
	var items := []
	for i in names.size():
		items.append([names[i], i])
	_choice_row(key, items, 0.0)


func _toggle_row(key: String, focus: float) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", _px(8))
	_list.add_child(h)
	var btns := []
	for it in [["SANS", false], ["AVEC", true]]:
		var b := Button.new()
		b.text = it[0]
		b.toggle_mode = true
		b.set_meta("v", it[1])
		b.custom_minimum_size = Vector2(_px(110), _px(40))
		b.pressed.connect(func() -> void:
			_save(key, it[1]))
		# BOUTIQUE : casque et gilet d'impact à acheter dans la SURF SHOP
		if bool(it[1]) and key in ["helmet", "vest", "cap", "glasses"] and not preload("res://scripts/core/shop.gd").owned("acc_" + key):
			b.disabled = true
			b.text = "SURF SHOP"
		h.add_child(b)
		btns.append(b)
	_rows[key] = btns


func _swatch_row(key: String, colors: Array, orig: Color, focus: float) -> void:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", _px(5))
	h.add_theme_constant_override("v_separation", _px(6))
	_list.add_child(h)
	var sws := []
	for c in colors:
		var sw := _Swatch.new()
		sw.col = orig if c == "" else Color(c)
		sw.orig = c == ""
		sw.s = _s
		sw.set_meta("v", c)
		sw.custom_minimum_size = Vector2(_px(36), _px(30))
		sw.tooltip_text = "D'ORIGINE" if c == "" else ""
		sw.picked.connect(func() -> void:
			_save(key, c))
		h.add_child(sw)
		sws.append(sw)
	_rows[key] = sws


func _reset() -> void:
	var c = _custom()
	if c:
		c.clear_section(RiderLook.SECTION)
	_look = RiderLook.DEFAULTS.duplicate()
	_refresh()
	if _prev != null and is_instance_valid(_prev):
		_prev.set_look(_look)


func _refresh() -> void:
	if not _built:
		return
	for key in _rows:
		for n in _rows[key]:
			var on: bool = str(n.get_meta("v")) == str(_look.get(key, RiderLook.DEFAULTS.get(key)))
			if n is Button:
				(n as Button).set_pressed_no_signal(on)
			else:
				n.selected = on
				n.queue_redraw()
	# couleurs du casque / gilet grisées s'ils sont désactivés
	for k in [["helmet", "helmet_col"], ["vest", "vest_col"], ["helmet", "helmet_finish"], ["helmet", "helmet_pat"],
			["helmet", "helmet_ears"], ["helmet", "helmet_strap"], ["helmet", "helmet_logo"],
			["vest", "vest_pat"], ["vest", "vest_straps"], ["vest", "vest_logo"],
			["cap", "cap_col"], ["cap", "cap_mesh"], ["glasses", "glasses_frame"], ["glasses", "glasses_lens"]]:
		for n in _rows.get(k[1], []):
			n.modulate.a = 1.0 if bool(_look.get(k[0], false)) else 0.35
	for k in [["helmet", "helmet_pat", "helmet_col2"], ["vest", "vest_pat", "vest_col2"]]:
		for n in _rows.get(k[2], []):
			n.modulate.a = 1.0 if bool(_look.get(k[0], false)) and int(_look.get(k[1], 0)) > 0 else 0.35
	for k in [["top_pat", "top_pat_col"], ["leg_pat", "leg_pat_col"]]:
		for n in _rows.get(k[1], []):
			n.modulate.a = 1.0 if int(_look.get(k[0], 0)) > 0 else 0.35


## Pastille de couleur penchée (même pente que les boutons), blanche quand elle est choisie.
class _Swatch extends Control:
	signal picked
	var col := Color.WHITE
	var orig := false
	var selected := false
	var s := 1.0
	var _hover := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_ALL
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw())

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			picked.emit()
			accept_event()
		elif e.is_action_pressed("ui_accept"):
			picked.emit()
			accept_event()

	func pad_shape(g: float) -> PackedVector2Array:
		var r := get_global_rect().grow(g)
		var k := 0.24 * r.size.y
		return PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x, r.end.y)])

	func _draw() -> void:
		var k := 0.24 * size.y
		var m := 3.0 * s if selected else 0.0
		var p := PackedVector2Array([Vector2(k, 0), Vector2(size.x, 0), Vector2(size.x - k, size.y), Vector2(0, size.y)])
		if selected or _hover or has_focus():
			draw_colored_polygon(p, Color(1, 1, 1, 1.0 if selected else 0.45))
		var q := PackedVector2Array([Vector2(k + m, m), Vector2(size.x - m, m), Vector2(size.x - k - m, size.y - m), Vector2(m, size.y - m)])
		draw_colored_polygon(q, col)
		if orig:
			# couleur d'origine : petit trait oblique blanc
			var c := Color(1, 1, 1, 0.85) if col.get_luminance() < 0.6 else Color(0, 0, 0, 0.6)
			draw_line(Vector2(size.x * 0.62, size.y * 0.22), Vector2(size.x * 0.38, size.y * 0.78), c, maxf(1.5, 2.0 * s), true)



## Perso seul dans son propre monde 3D (fond transparent : le dégradé de la page derrière),
## bras le long du corps, qui tourne doucement ; glisser = tourner, molette = zoom sur le visage.
class _RiderPreview extends SubViewportContainer:
	const RL := preload("res://scripts/player/rider_look.gd")
	var _vp: SubViewport
	var _pivot: Node3D
	var _char: Node3D
	var _cam: Camera3D
	var _yaw := 0.35
	var _zoom := 0.0          # 0 = en pied, 1 = visage
	var _zoom_t := 0.0
	var _drag := false
	var _idle := 0.0
	var _look := {}
	const HeroRig := preload("res://scripts/ui/hero_rig.gd")
	var _hero = null

	func _ready() -> void:
		stretch = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_to_group("pad_spin")
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		StudioLight.quality(_vp)
		add_child(_vp)
		StudioLight.add(_vp, Vector3(-35, 25, 0))
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		if ResourceLoader.exists(RL.SCENE):
			_char = (load(RL.SCENE) as PackedScene).instantiate()
			_pivot.add_child(_char)
			if HeroRig.ON:   # home_hero_a : une main posée sur la planche wave dressée, idle
				_hero = HeroRig.new()
				_hero.attach(_pivot, _char)
				_yaw = 1.1
			else:
				_arms_down()
		_cam = Camera3D.new()
		_cam.fov = 30.0
		_vp.add_child(_cam)
		_cam.current = true
		set_look(_look if not _look.is_empty() else RL.player_look())
		_place_cam()

	func set_look(lk: Dictionary) -> void:
		_look = lk.duplicate()
		if _char != null and is_inside_tree():
			RL.apply(_char, _look, load("res://shaders/rider_skin.gdshader"))
			RL.apply_gear_tune(_char)

	func _arms_down() -> void:
		var sks := _char.find_children("*", "Skeleton3D", true, false)
		if sks.is_empty():
			return
		var sk := sks[0] as Skeleton3D
		for d in [["LeftArm", -1.25], ["RightArm", 1.25], ["LeftForeArm", -0.12], ["RightForeArm", 0.12]]:
			var i := sk.find_bone(d[0])
			if i >= 0:
				sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3(0, 0, 1), d[1]))

	func _place_cam() -> void:
		var k := smoothstep(0.0, 1.0, _zoom)
		var hero := HeroRig.ON and _hero != null
		var look := Vector3(lerpf(0.25, 0.0, k) if hero else 0.0, lerpf(1.08 if hero else 0.98, 1.6, k), 0)
		var dist := lerpf(6.0 if hero else 4.6, 1.15, k)
		_cam.look_at_from_position(look + Vector3(0, lerpf(0.12, 0.03, k), dist), look)

	func _process(dt: float) -> void:
		if not is_visible_in_tree() or _pivot == null:
			return
		_idle += dt
		if not _drag and _idle > 2.0:
			_yaw += dt * 0.22
		_pivot.rotation.y = _yaw
		if _hero != null:
			_hero.tick(dt)
		_zoom = lerpf(_zoom, _zoom_t, 1.0 - exp(-dt * 8.0))
		_place_cam()

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_drag = mb.pressed
				_idle = 0.0
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom_t = clampf(_zoom_t + 0.15, 0.0, 1.0)
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_t = clampf(_zoom_t - 0.15, 0.0, 1.0)
				accept_event()
		elif ev is InputEventMouseMotion and _drag:
			_yaw += (ev as InputEventMouseMotion).relative.x * 0.008
			_idle = 0.0
			accept_event()
