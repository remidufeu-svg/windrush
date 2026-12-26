extends Control
## Mode réglage (F4 en jeu, ou pause > Mode réglage). Le jeu est figé et l'on règle à la main :
##  - CAMÉRA : tous les paramètres de chaque vue (poursuite, rapprochée, POV), vus en direct
##    dans la vraie caméra du jeu ;
##  - PERSONNAGE : décalages de la pose (bassin, buste, tête, mains, coudes, genoux, pieds),
##    en translation (flèches X, Y, Z à glisser) ou en rotation (anneaux), caméra libre autour
##    du planchiste.
## Tout est enregistré (data/reglages.json) et réappliqué en jeu ; EXPORTER écrit un texte
## lisible (data/reglages_export.txt) et le copie dans le presse-papiers.
## Inactif, il ne coûte rien : ni _process, ni entrées, ni dessin.
## Script sans class_name : chargé par preload dans main.gd.

signal closed

const Tuning := preload("res://scripts/core/tuning.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const BLUE := Color(0.08, 0.47, 1.0)
const AX_COL := [Color(0.95, 0.32, 0.3), Color(0.38, 0.88, 0.42), Color(0.3, 0.6, 1.0)]
const AX_NAME := ["X  vers le vent", "Y  vers le haut", "Z  vers le nez"]
const ARROW_LEN := 0.32      # longueur des flèches du gizmo (m)
const RING_R := 0.22         # rayon des anneaux de rotation (m)
const PANEL_W := 500.0

var main: Node
var camera: Camera3D
var active := false

var _tab := "cam"            # "cam", "sail" ou "rider"
var _running := false       # jeu en marche pendant le réglage (on navigue, panneau ouvert)
var _run_btn: Button
var _sail_lbl: Label
var _sail_adv := false      # onglet voile : réglages avancés dépliés
var _rig_refresh_t := 0.0   # jeu en pause : réapplique la voile quelques instants après un changement
const SAIL_H := 2.4         # hauteur du point de la poignée voile sur le mât (m)
const SAIL_AX_COL := [Color(0.95, 0.32, 0.3), Color(0.3, 0.6, 1.0)]
const SAIL_AX_NAME := ["Penchée au vent (+) / sous le vent (-)", "Vers l'arrière (+) / vers l'avant (-)"]
var _view := 0               # mode de camera_rig réglé
var _profile := "planing"    # lent, planing, both
var _rsub := "corps"         # onglet personnage : "corps" (règles), "kf" (keyframes) ou "points" (retouches)
var _kf := "ws_1"            # keyframe réglée (onglet KEYFRAMES)
var _point := "bassin"
var _kind := "t"             # gizmo : t (déplacer) ou r (tourner)
var _saved := {}
var _s := 1.0
var _panel_on := true
var _dirty := false
var _rider_key := 0          # réglages du corps déjà appliqués au planchiste (voir _sync_rider)
# remi 22 déc. 22h30 : rien ne s'écrit sans ENREGISTRER ; retour en arrière (Ctrl+Z)
var _undo: Array = []        # copies des réglages avant chaque changement
var _cur: Array = []         # réglages au repos (avant le geste en cours)
var _base: Array = []        # réglages du fichier (ouverture ou dernier ENREGISTRER)
var _base_key := 0
var _cur_stale := false
var _chg_ms := 0
var _confirm: Control
var _undo_btn: Button
var _undo_all_btn: Button
var _toast_t := 0.0

# caméra libre (onglet personnage)
var _oyaw := 0.0
var _opitch := 0.25
var _odist := 3.2
var _orbiting := false
# gizmo
var _hover_axis := -1
var _drag_axis := -1
var _drag_last := Vector2.ZERO
var _hover_pt := ""

var _root: Control          # panneau
var _body: VBoxContainer    # contenu de l'onglet
var _catcher: Control       # reçoit la souris hors du panneau
var _overlay: Control       # gizmo et points
var _toast_lbl: Label
var _state_lbl: Label
var _spins := {}            # clé -> [HSlider, SpinBox]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	# outil en français : pas de traduction automatique (sinon « Avant » -> « Forward »)
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	set_process(false)
	set_process_unhandled_input(false)


# --- Entrée / sortie ----------------------------------------------------------------------

func open() -> void:
	if active or camera == null:
		return
	Tuning.ensure()
	active = true
	_base = Tuning.snapshot()
	_base_key = Tuning.snap_key(_base)
	_rider_key = Tuning.rider_key()
	_rig_refresh_t = 0.0
	_cur = _base
	_cur_stale = false
	_undo.clear()
	_dirty = false
	_confirm = null
	Tuning.edit_wing = _is_wing()   # chaque discipline a ses propres réglages
	if _is_wing() and Tuning.is_step(_profile):
		_profile = "planing"
	_saved = {
		"mode": camera.get("mode"),
		"fov": camera.fov,
		"xform": camera.global_transform,
		"h_offset": camera.h_offset,
		"mouse": Input.mouse_mode,
	}
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m: int = int(camera.get("mode"))
	_view = m if m in [0, 1, 4] else 0
	var r := _rider()
	if r != null and r.has_method("tune_state"):
		var k0: float = (r.call("tune_state") as Vector2).x
		_profile = "planing" if k0 > 0.5 else "lent"
	_s = UITheme.ui_scale(self)
	_running = false
	visible = true
	# taille imposée : un Control caché sous un CanvasLayer peut rester à 0x0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	_build()
	_panel_on = true
	_set_tab(_tab)
	set_process(true)
	set_process_unhandled_input(true)
	_msg("Mode réglage : le jeu est en pause")


## Quitter : s'il reste des changements non enregistrés on demande (enregistrer, abandonner,
## rester). Rien ne s'écrit jamais tout seul.
func close(force := false) -> void:
	if not active:
		return
	if not force:
		_sync_dirty()
		if _dirty:
			_ask_quit()
			return
	_confirm = null
	active = false
	if RiderLook.tune_show:
		_gear_show(false)
	set_process(false)
	set_process_unhandled_input(false)
	visible = false
	camera.set("tune_free", false)
	camera.set("tune_snap_fov", false)
	camera.set("mode", _saved["mode"])
	camera.h_offset = _saved["h_offset"]
	camera.fov = _saved["fov"]
	_sync_rider()
	Input.mouse_mode = _saved["mouse"]
	for c in get_children():
		c.queue_free()
	_spins.clear()
	closed.emit()


func _rider() -> Node:
	if main == null or main.get("player") == null:
		return null
	return main.player.get("rider")


# --- Interface ----------------------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		c.queue_free()
	_spins.clear()
	var s := _s
	var th := UITheme.make(s)
	SetupPanel.style_buttons(th, s, ["Button", "AccentButton"])
	SetupPanel.style_sliders(th, s)
	theme = th

	_catcher = Control.new()
	_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_catcher.gui_input.connect(_on_view_input)
	add_child(_catcher)

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	_root = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.05, 0.095, 0.97)
	sb.set_corner_radius_all(0)
	_root.add_theme_stylebox_override("panel", sb)
	_root.anchor_top = 0.0
	_root.anchor_bottom = 1.0
	_root.offset_left = 0.0
	_root.offset_right = PANEL_W * s
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	# rien ne sort du panneau (remi 22 déc. : boutons et titres débordaient sur le jeu)
	_root.clip_contents = true
	add_child(_root)

	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, roundi(18 * s))
	_root.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(8 * s))
	mc.add_child(v)

	var title := Label.new()
	title.text = "RÉGLAGES " + ("WINGFOIL" if _is_wing() else "WINDSURF")
	title.add_theme_font_override("font", UITheme.font_title(1))
	title.add_theme_font_size_override("font_size", roundi(38 * s))
	v.add_child(title)
	var hint := Label.new()
	hint.text = "Ces réglages ne touchent pas au %s.\nF4 ou Échap : quitter.  H : masquer le panneau." % ("windsurf" if _is_wing() else "wingfoil")
	hint.add_theme_font_size_override("font_size", roundi(15 * s))
	hint.modulate = Color(1, 1, 1, 0.6)
	v.add_child(hint)

	var tdefs := [["cam", "CAMÉRA"], ["sail", "WING" if _is_wing() else "VOILE"], ["rider", "PERSONNAGE"]]
	if _is_wing():
		tdefs.insert(2, ["board", "PLANCHE"])
	elif _tab == "board":
		_tab = "sail"
	var tabs := GridContainer.new()
	tabs.columns = 2 if tdefs.size() > 3 else 3   # à 4 sur une ligne PERSONNAGE était coupé
	tabs.add_theme_constant_override("h_separation", roundi(6 * s))
	tabs.add_theme_constant_override("v_separation", roundi(4 * s))
	v.add_child(tabs)
	for tdef in tdefs:
		var b := _toggle(tdef[1], _tab == tdef[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_tab.bind(tdef[0]))
		b.set_meta("tab", tdef[0])
		tabs.add_child(b)
	tabs.name = "Tabs"
	_run_btn = _toggle("", _running)
	_run_btn.clip_text = false
	_run_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_run_btn.add_theme_font_size_override("font_size", roundi(16 * s))
	_run_btn.pressed.connect(func() -> void: _set_running(not _running))
	v.add_child(_run_btn)
	_set_running(_running)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", roundi(5 * s))
	sc.add_child(_body)

	_toast_lbl = Label.new()
	_toast_lbl.add_theme_font_size_override("font_size", roundi(16 * s))
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.modulate = Color(1, 1, 1, 0.85)
	v.add_child(_toast_lbl)

	var back := HBoxContainer.new()
	back.add_theme_constant_override("separation", roundi(6 * s))
	v.add_child(back)
	_undo_btn = Button.new()
	_undo_btn.text = "RETOUR"
	_undo_btn.tooltip_text = "Annule le dernier changement (Ctrl+Z)"
	_undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_btn.clip_text = true
	_undo_btn.focus_mode = Control.FOCUS_NONE
	_undo_btn.pressed.connect(_undo_last)
	back.add_child(_undo_btn)
	_undo_all_btn = Button.new()
	_undo_all_btn.text = "TOUT ANNULER"
	_undo_all_btn.tooltip_text = "Revient aux réglages enregistrés"
	_undo_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_all_btn.clip_text = true
	_undo_all_btn.focus_mode = Control.FOCUS_NONE
	_undo_all_btn.pressed.connect(_revert_all)
	back.add_child(_undo_all_btn)
	_update_undo_btn()

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", roundi(6 * s))
	v.add_child(foot)
	var bs := Button.new()
	bs.text = "ENREGISTRER"
	bs.theme_type_variation = "AccentButton"
	bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bs.pressed.connect(_save_now)
	bs.clip_text = true
	# seul sur sa ligne (à trois sur la ligne le mot était coupé)
	v.add_child(bs)
	v.move_child(bs, foot.get_index())
	var be := Button.new()
	be.text = "EXPORTER"
	be.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	be.pressed.connect(_export)
	be.clip_text = true
	foot.add_child(be)
	var bq := Button.new()
	bq.text = "QUITTER"
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bq.pressed.connect(func() -> void: close())
	bq.clip_text = true
	foot.add_child(bq)


func _toggle(text: String, on: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	# un libellé trop long est coupé (…) au lieu d'élargir le panneau ; il reste en info-bulle
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = text
	return b


func _header(text: String) -> void:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", UITheme.font_title(1))
	l.add_theme_font_size_override("font_size", roundi(21 * _s))
	l.modulate = Color(1, 1, 1, 0.9)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6 * _s)
	_body.add_child(sp)
	_body.add_child(l)


func _small(text: String, alpha := 0.6) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", roundi(15 * _s))
	l.modulate = Color(1, 1, 1, alpha)
	_body.add_child(l)
	return l


## Ligne « libellé / curseur / valeur ». on_change(valeur).
func _row(key: String, label: String, value: float, lo: float, hi: float, step: float, unit: String, on_change: Callable, def := NAN) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", roundi(16 * _s))
	l.clip_text = true
	top.add_child(l)
	if not is_nan(def):
		var d := Label.new()
		d.text = "code " + Tuning._fmt(def)
		d.add_theme_font_size_override("font_size", roundi(13 * _s))
		d.modulate = Color(1, 1, 1, 0.4)
		top.add_child(d)
		l.modulate = Color(1, 1, 1, 1.0) if absf(value - def) > 0.00005 else Color(1, 1, 1, 0.78)
		l.set_meta("def", def)
	box.add_child(top)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", roundi(8 * _s))
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	# pas fin : les valeurs du code (ex. 5,73°) restent exactes ; les flèches gardent le pas prévu
	sl.step = minf(step, 0.01)
	sl.allow_greater = true
	sl.allow_lesser = true
	sl.value = value
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE
	bottom.add_child(sl)
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = minf(step, 0.01)
	sp.custom_arrow_step = step
	sp.allow_greater = true
	sp.allow_lesser = true
	sp.value = value
	sp.suffix = unit
	sp.custom_minimum_size = Vector2(118 * _s, 0)
	sp.select_all_on_focus = true
	sp.update_on_text_changed = false
	bottom.add_child(sp)
	box.add_child(bottom)
	_body.add_child(box)
	_spins[key] = [sl, sp, l]
	sl.value_changed.connect(func(x: float) -> void:
		sp.set_value_no_signal(x)
		_mark_label(l, x)
		on_change.call(x))
	sp.value_changed.connect(func(x: float) -> void:
		sl.set_value_no_signal(x)
		_mark_label(l, x)
		on_change.call(x))


func _mark_label(l: Label, x: float) -> void:
	if l.has_meta("def"):
		l.modulate = Color(1, 1, 1, 1.0) if absf(x - float(l.get_meta("def"))) > 0.00005 else Color(1, 1, 1, 0.78)


func _button_row(defs: Array) -> Container:
	# 3 boutons ou plus : grille à 2 colonnes (une ligne de 4 sortait du panneau)
	var h: Container
	if defs.size() > 2:
		var gr := GridContainer.new()
		gr.columns = 2
		gr.add_theme_constant_override("h_separation", roundi(6 * _s))
		gr.add_theme_constant_override("v_separation", roundi(4 * _s))
		h = gr
	else:
		h = HBoxContainer.new()
		h.add_theme_constant_override("separation", roundi(6 * _s))
	for d in defs:
		var b: Button = _toggle(d[0], d[1]) if d.size() > 3 else Button.new()
		if d.size() <= 3:
			b.text = d[0]
			b.focus_mode = Control.FOCUS_NONE
			b.clip_text = true
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.tooltip_text = d[0]
		if defs.size() > 2:
			b.add_theme_font_size_override("font_size", roundi(16 * _s))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(d[2])
		h.add_child(b)
	_body.add_child(h)
	return h


func _set_tab(t: String) -> void:
	_tab = t
	var tabs := _root.find_child("Tabs", true, false)
	if tabs:
		for b in tabs.get_children():
			(b as Button).set_pressed_no_signal(b.get_meta("tab") == t)
	_drag_axis = -1
	_orbiting = false
	if t == "cam":
		camera.set("tune_free", false)
		camera.set("tune_snap_fov", true)
		camera.set("mode", _view)
		camera.h_offset = 0.0
		if camera.has_method("reset"):
			# recadrage net sur la vue choisie (sans attendre le lissage)
			camera.set("_snap", true)
	else:
		camera.set("tune_free", true)
		camera.set("tune_snap_fov", false)
		var r := _rider()
		if r != null:
			if "hide_head" in r:
				r.hide_head = false
			_init_orbit()
			if t == "sail":
				_init_orbit_sail()
			elif t == "board":
				_init_orbit_board()
	_sync_rider()
	_fill()


func _fill() -> void:
	for c in _body.get_children():
		c.queue_free()
	_spins.clear()
	_state_lbl = null
	_sail_lbl = null
	if _tab == "cam":
		_fill_cam()
	elif _tab == "sail":
		_fill_sail()
	elif _tab == "board":
		_fill_board()
	else:
		_fill_rider()


func _fill_cam() -> void:
	var defs := []
	for vw in Tuning.VIEWS:
		defs.append([vw[1], _view == vw[0], _set_view.bind(vw[0]), true])
	_button_row(defs)
	# remi 25 déc. : réglage conseillé à essayer d'un clic, les siens restent de côté
	var adv := Tuning.cam_on_advice(_view)
	_button_row([["MES RÉGLAGES", not adv, _use_mine, true], ["CONSEILLÉ", adv, _use_advice, true]])
	_small("La vue du jeu s'affiche en direct derrière le panneau (H pour le masquer). Les valeurs en blanc diffèrent du code.")
	var vals := Tuning.cam_of(_view)
	for p in Tuning.cam_params(_view):
		if p[0] == "__":
			_header(p[1])
			continue
		var key: String = p[0]
		_row(key, p[1], float(vals[key]), p[2], p[3], p[4], p[5],
				func(x: float) -> void:
					Tuning.set_cam(_view, key, x)
					_changed(),
				float(Tuning.CAM_DEFAULTS[_view][key]))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	_button_row([["REMETTRE CETTE VUE AU CODE", false, _reset_view]])


func _is_wing() -> bool:
	return main != null and main.get("player") != null and main.player.has_method("is_wing") and bool(main.player.is_wing())


## Wingfoil : l'onglet WING règle la wing (position, angles) et la posture du corps.
func _fill_wing() -> void:
	_small("Wingfoil : position de la wing par rapport au rider et posture du corps. Tout bouge tout de suite, même en pause. Les valeurs « avec la vitesse » se voient jeu EN MARCHE.")
	_wing_rows(Tuning.WING_PARAMS)
	_button_row([["REMETTRE LA WING AU CODE", false, _reset_wing.bind(Tuning.WING_PARAMS)]])


## Wingfoil (remi 25 déc.) : onglet PLANCHE, position et angle de la planche sous le rider.
func _fill_board() -> void:
	_small("Position et angle de la planche sous le rider. Les pieds restent dessus, la wing ne bouge pas. Les valeurs « avec la vitesse » se voient jeu EN MARCHE. Clic droit : tourner autour, molette : zoom.")
	_wing_rows(Tuning.BOARD_PARAMS)
	_button_row([["REMETTRE LA PLANCHE AU CODE", false, _reset_wing.bind(Tuning.BOARD_PARAMS)]])


func _wing_rows(params: Array) -> void:
	var vals := Tuning.wing_of()
	for p in params:
		if p[0] == "__":
			_header(p[1])
			continue
		var key: String = p[0]
		_row("w_" + key, p[1], float(vals[key]), p[2], p[3], p[4], p[5],
				func(x: float) -> void:
					Tuning.set_wing(key, x)
					_changed(),
				float(Tuning.WING_DEFAULTS[key]))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)


func _reset_wing(params: Array) -> void:
	Tuning.reset_wing(params)
	_changed()
	_fill()


func _fill_sail() -> void:
	if _is_wing():
		_fill_wing()
		return
	_button_row([
		["LENT", _profile == "lent", _set_profile.bind("lent"), true],
		["PLANING", _profile == "planing", _set_profile.bind("planing"), true],
		["LES DEUX", _profile == "both", _set_profile.bind("both"), true],
	])
	_small("Attrape la poignée sur le mât et glisse une des deux flèches : rouge = plus ou moins penchée au vent, bleue = plus ou moins vers l'arrière. La voile bouge tout de suite, même en pause. Clic droit : tourner autour, molette : zoom.")
	_sail_lbl = _small("", 0.85)
	var sp0 := Tuning.get_sail_pose(_profile)
	_header("Position de la voile (%s)" % ("les deux poses" if _profile == "both" else _profile))
	for i in 2:
		var ax := i
		_row("sp%d" % i, SAIL_AX_NAME[i], sp0[i], -30.0, 30.0, 0.5, "°",
				func(x: float) -> void:
					Tuning.set_sail_pose(_profile, ax, x)
					_changed())
		(_spins["sp%d" % i][2] as Label).add_theme_color_override("font_color", SAIL_AX_COL[i])
	_button_row([["REMETTRE LA POSITION À ZÉRO", false, _reset_sail_pose]])
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	_button_row([["RÉGLAGES AVANCÉS (selon la vitesse) : " + ("MASQUER" if _sail_adv else "AFFICHER"), _sail_adv, _toggle_sail_adv, true]])
	if not _sail_adv:
		return
	_small("Valeurs en blanc = différentes du code. Mets le jeu EN MARCHE pour voir l'effet de la vitesse.")
	var vals := Tuning.sail_of()
	for p in Tuning.SAIL_PARAMS:
		if p[0] == "__":
			_header(p[1])
			continue
		var key: String = p[0]
		_row("s_" + key, p[1], float(vals[key]), p[2], p[3], p[4], p[5],
				func(x: float) -> void:
					Tuning.set_sail(key, x)
					_changed(),
				float(Tuning.SAIL_DEFAULTS[key]))
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp2)
	_button_row([["REMETTRE LA VOILE AU CODE", false, _reset_sail]])


func _toggle_sail_adv() -> void:
	_sail_adv = not _sail_adv
	_fill()


func _reset_sail_pose() -> void:
	for i in 2:
		Tuning.set_sail_pose(_profile, i, 0.0)
	_changed()
	_fill()


func _reset_sail() -> void:
	Tuning.reset_sail()
	_changed()
	_fill()
	_msg("Voile remise aux valeurs du code")


func _update_sail_label() -> void:
	if _sail_lbl == null or main == null or main.get("player") == null:
		return
	var pl: Node = main.player
	var vh: Vector3 = pl.get("vh") if pl.get("vh") != null else Vector3.ZERO
	var kts := Vector2(vh.x, vh.z).length() / 0.514444
	var pln := float(pl.get("planing")) if pl.get("planing") != null else 0.0
	var tilt := rad_to_deg(float(pl.get("_rig_tilt"))) if pl.get("_rig_tilt") != null else 0.0
	var op := rad_to_deg(float(pl.get("_sa_vis"))) if pl.get("_sa_vis") != null else 0.0
	_sail_lbl.text = "Maintenant : %d nds, planing %d %%, inclinaison %.0f°, ouverture %.0f°" % [roundi(kts), roundi(pln * 100.0), tilt, op]


func _set_running(on: bool) -> void:
	_running = on
	if main != null:
		main.paused = not on
	if _run_btn != null:
		_run_btn.set_pressed_no_signal(on)
		_run_btn.text = "JEU EN MARCHE : tu navigues (cliquer pour pause)" if on else "JEU EN PAUSE (cliquer pour naviguer panneau ouvert)"
	# un champ de saisie garderait le clavier : on rend la main au jeu
	get_viewport().gui_release_focus()


func _set_view(m: int) -> void:
	_view = m
	camera.set("mode", m)
	camera.set("_snap", true)
	_fill()


func _use_advice() -> void:
	if not Tuning.cam_on_advice(_view):
		Tuning.cam_advise(_view)
		_changed()
		_msg("Réglage conseillé : les tiens sont gardés. ENREGISTRER pour l'adopter")
	_fill()


func _use_mine() -> void:
	if Tuning.cam_back(_view):
		_changed()
		_msg("Tes réglages sont revenus")
	_fill()


func _reset_view() -> void:
	Tuning.reset_view(_view)
	_changed()
	_fill()
	_msg("Vue remise aux valeurs du code")


func _fill_rider() -> void:
	_button_row([
		["CORPS", _rsub == "corps", _set_rsub.bind("corps"), true],
		["KEYFRAMES", _rsub == "kf", _set_rsub.bind("kf"), true],
		["PAR POINT", _rsub == "points", _set_rsub.bind("points"), true],
		["ÉQUIPEMENT", _rsub == "gear", _set_rsub.bind("gear"), true],
	])
	if _rsub == "gear":
		_fill_gear()
		return
	if _rsub == "kf":
		_fill_kf()
		return
	_button_row([
		["LENT", _profile == "lent", _set_profile.bind("lent"), true],
		["PLANING", _profile == "planing", _set_profile.bind("planing"), true],
		["LES DEUX", _profile == "both", _set_profile.bind("both"), true],
	])
	if _rsub == "corps":
		_fill_body()
		return
	# remi 13 déc. : poses par étape des manœuvres (ajoutées à la pose normale)
	# (windsurf seulement : le wingfoil a ses propres manœuvres)
	if not _is_wing():
		_header("Manœuvres par étape")
		for m in Tuning.MAN_STEPS:
			var defs := []
			for e in Tuning.MAN_STEPS[m]:
				var lbl: String = e[1]
				defs.append([lbl.get_slice(":", 0).strip_edges() + " " + lbl.get_slice(":", 1).strip_edges().to_lower(), _profile == e[0], _set_profile.bind(e[0]), true])
			_button_row(defs)
	if Tuning.is_step(_profile):
		var info: Array = Tuning.step_info(_profile)
		_small("Étape réglée : %s. Ces décalages s'ajoutent à la pose normale pendant la manœuvre (fondu entre les étapes)." % _step_label(_profile), 0.85)
		var on := Tuning.freeze_step == _profile
		_button_row([["FIGER LE JEU À CETTE ÉTAPE : " + ("OUI" if on else "NON"), on, _toggle_freeze, true]])
		_small("Ferme le mode réglage (F4) et fais la manœuvre : le jeu se fige tout seul à cette étape et le mode réglage s'ouvre dessus.", 0.75)
	_state_lbl = _small("", 0.7)
	_update_state_label()
	_button_row([
		["DÉPLACER (flèches)", _kind == "t", _set_kind.bind("t"), true],
		["TOURNER (anneaux)", _kind == "r", _set_kind.bind("r"), true],
	])
	_header("Point du corps")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", roundi(6 * _s))
	grid.add_theme_constant_override("v_separation", roundi(4 * _s))
	for p in Tuning.POINTS:
		var b := _toggle(p[1], _point == p[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_point.bind(p[0]))
		var e := Tuning.get_point(_profile, p[0])
		if e["t"] != Vector3.ZERO or e["r"] != Vector3.ZERO:
			b.text += " *"
		grid.add_child(b)
	_body.add_child(grid)
	var pdef := _pdef(_point)
	var e := Tuning.get_point(_profile, _point)
	if "t" in pdef[2]:
		_header("%s : position (cm)" % pdef[1])
		for i in 3:
			var ax := i
			_row("t%d" % i, AX_NAME[i], (e["t"] as Vector3)[i] * 100.0, -80.0, 80.0, 0.5, " cm",
					func(x: float) -> void:
						Tuning.set_point(_profile, _point, "t", ax, x / 100.0)
						_changed())
			(_spins["t%d" % i][2] as Label).add_theme_color_override("font_color", AX_COL[i])
	if "r" in pdef[2]:
		_header("%s : rotation (degrés)" % pdef[1])
		for i in 3:
			var ax := i
			_row("r%d" % i, Tuning.rot_labels(_point)[i],
					(e["r"] as Vector3)[i], -90.0, 90.0, 0.5, "°",
					func(x: float) -> void:
						Tuning.set_point(_profile, _point, "r", ax, x)
						_changed())
			(_spins["r%d" % i][2] as Label).add_theme_color_override("font_color", AX_COL[i])
	if not ("r" in pdef[2]) and _kind == "r":
		_small("Ce point se règle seulement en position.")
	if not ("t" in pdef[2]):
		_small("Ce point se règle seulement en rotation (anneaux). Les doigts (hors pouce) se règlent ensemble, collés.")
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	_button_row([["REMETTRE CE POINT À ZÉRO", false, _reset_point]])
	_button_row([["TOUT LE PERSONNAGE À ZÉRO", false, _reset_pose]])
	_small("Clic sur un point du corps pour le choisir. Glisser une flèche (ou un anneau) pour le régler. Clic droit ou molette enfoncée + souris : tourner autour. Molette : zoom.")


## remi 13 déc. : règles du corps (harnais de longueur fixe, genoux, buste qui suit la voile,
## regard). Communes en haut, puis par pose (LENT / PLANING / LES DEUX).
func _fill_body() -> void:
	if Tuning.legacy_pose_dropped and not _is_wing():
		_small("Nouveau calcul de pose (22 déc.) : tes anciens réglages du corps et retouches par point ne sont plus appliqués (ils visaient l'ancien calcul). Ils sont gardés dans data/reglages_avant_pose_v4.json.", 0.85)
	_state_lbl = _small("", 0.7)
	_update_state_label()
	_small("Valeurs en blanc = différentes du code. " + ("La position du bassin et du buste se règle dans l'onglet WING." if _is_wing() else "Ordre du calcul : pieds dans les straps, corps assis dans le harnais (distance X), puis bras, puis jambes. Les mains ne déplacent jamais le corps."))
	var skip := false
	for p in Tuning.BODY_G_PARAMS:
		# pas de harnais ni de waterstart de planche à voile en wingfoil
		if p[0] == "__":
			skip = _is_wing() and p[1] in ["Harnais", "Waterstart"]
		if skip:
			continue
		if p[0] == "__":
			_header(p[1])
			continue
		var key: String = p[0]
		_row("bg_" + key, p[1], float(Tuning.body_g_of()[key]), p[2], p[3], p[4], p[5],
				func(x: float) -> void:
					Tuning.set_body_g(key, x)
					_changed(),
				float(Tuning.BODY_G_DEFAULTS[key]))
	var pr := "lent" if _profile == "both" or Tuning.is_step(_profile) else _profile
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	_small("Pose réglée ci-dessous : %s." % ("LES DEUX (décale lent et planing du même écart)" if pr != _profile else _profile.to_upper()), 0.85)
	for p in Tuning.BODY_PARAMS:
		if p[0] == "__":
			_header(p[1])
			continue
		var key: String = p[0]
		_row("b_" + key, p[1], Tuning.get_body(_profile, key), p[2], p[3], p[4], p[5],
				func(x: float) -> void:
					Tuning.set_body(_profile, key, x)
					_changed(),
				float(Tuning.BODY_DEFAULTS[pr][key]))
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp2)
	_button_row([["REMETTRE LE CORPS AU CODE", false, _reset_body]])


## remi 22 déc. : keyframes des manœuvres. Une keyframe = quelques curseurs ; le calcul de pose
## fait le reste, et entre deux keyframes tout est interpolé.
func _fill_kf() -> void:
	if _is_wing():
		_small("Les keyframes règlent les manœuvres de planche à voile (le wingfoil a les siennes).")
		return
	_small("Choisis une keyframe, règle ses curseurs. Tout est à 0 = la pose normale. Entre deux keyframes la pose est calculée toute seule.", 0.85)
	for m in Tuning.MAN_STEPS:
		_header(String(Tuning.MAN_NAMES.get(m, m)))
		var defs := []
		for e in Tuning.MAN_STEPS[m]:
			var lbl: String = e[1]
			var nm := lbl.get_slice(":", 0).strip_edges()
			var short := nm.get_slice(" ", nm.get_slice_count(" ") - 1) + " " + lbl.get_slice(":", 1).strip_edges().to_lower()
			if not Tuning.kf_is_zero(e[0]):
				short += " *"
			defs.append([short, _kf == e[0], _set_kf.bind(e[0]), true])
		_button_row(defs)
	_header(_step_label(_kf))
	var on := Tuning.freeze_step == _kf
	_button_row([["FIGER LE JEU SUR CETTE KEYFRAME : " + ("OUI" if on else "NON"), on, _toggle_freeze_kf, true]])
	_small("Sur OUI : ferme le réglage (F4) et fais la manœuvre, le jeu se fige tout seul sur cette keyframe et le réglage s'ouvre dessus.", 0.75)
	for p in Tuning.KF_PARAMS:
		var key: String = p[0]
		_row("kf_" + key, p[1], Tuning.get_kf(_kf, key), p[2], p[3], p[4], p[5],
				func(x: float) -> void:
					Tuning.set_kf(_kf, key, x)
					_changed(),
				0.0)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	_button_row([["REMETTRE CETTE KEYFRAME À ZÉRO", false, _reset_kf]])


func _set_kf(k: String) -> void:
	_kf = k
	_fill()


func _toggle_freeze_kf() -> void:
	Tuning.freeze_step = "" if Tuning.freeze_step == _kf else _kf
	_fill()


func _reset_kf() -> void:
	Tuning.reset_kf(_kf)
	_changed()
	_fill()


func _set_rsub(t: String) -> void:
	_rsub = t
	_gear_show(t == "gear")
	_fill()


## remi 14 déc. : casque, harnais et gilet replacés à la main (position, rotation, déformation).
var _gear_item := "helmet"
func _fill_gear() -> void:
	var defs := []
	for it in Tuning.GEAR_ITEMS:
		var lbl: String = it[1]
		if not Tuning.gear_is_zero(it[0]):
			lbl += " *"
		defs.append([lbl, _gear_item == it[0], _set_gear_item.bind(it[0]), true])
	_button_row(defs.slice(0, 3))
	_button_row(defs.slice(3))
	_small("La pièce choisie est affichée tant que cet onglet est ouvert (même si elle est désactivée dans CUSTOM). Mêmes réglages pour toutes les têtes et pour les IA. L'équipement est commun au windsurf et au wingfoil.", 0.8)
	var e := Tuning.get_gear(_gear_item)
	_header("Position (cm)")
	for i in 3:
		var ax := i
		_row("gt%d" % i, ["X  sa gauche", "Y  vers le haut", "Z  devant lui"][i], (e["t"] as Vector3)[i] * 100.0, -15.0, 15.0, 0.1, " cm",
				func(x: float) -> void:
					Tuning.set_gear(_gear_item, "t", ax, x / 100.0)
					_changed(), 0.0)
		(_spins["gt%d" % i][2] as Label).add_theme_color_override("font_color", AX_COL[i])
	_header("Rotation (degrés)")
	for i in 3:
		var ax := i
		_row("gr%d" % i, ["Tangage (X)", "Lacet (Y)", "Roulis (Z)"][i], (e["r"] as Vector3)[i], -45.0, 45.0, 0.5, "°",
				func(x: float) -> void:
					Tuning.set_gear(_gear_item, "r", ax, x)
					_changed(), 0.0)
		(_spins["gr%d" % i][2] as Label).add_theme_color_override("font_color", AX_COL[i])
	_header("Déformation (échelle, %)")
	for i in 3:
		var ax := i
		_row("gs%d" % i, ["Largeur (X)", "Hauteur (Y)", "Profondeur (Z)"][i], (e["s"] as Vector3)[i] * 100.0, 60.0, 140.0, 0.5, " %",
				func(x: float) -> void:
					Tuning.set_gear(_gear_item, "s", ax, x / 100.0)
					_changed(), 100.0)
		(_spins["gs%d" % i][2] as Label).add_theme_color_override("font_color", AX_COL[i])
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	_button_row([["REMETTRE CETTE PIÈCE À ZÉRO", false, _reset_gear]])


func _set_gear_item(it: String) -> void:
	_gear_item = it
	RiderLook.tune_item = it
	_refresh_rider()
	_fill()


func _reset_gear() -> void:
	Tuning.reset_gear(_gear_item)
	_changed()
	_fill()


func _gear_show(on: bool) -> void:
	RiderLook.tune_show = on
	RiderLook.tune_item = _gear_item
	_refresh_rider()


func _reset_body() -> void:
	Tuning.reset_body()
	_changed()
	_fill()
	_msg("Corps remis aux valeurs du code")


## Gizmo du point : flèches (t) ou anneaux (r) ; un point qui ne se règle qu'en rotation a
## toujours ses anneaux.
func _gkind() -> String:
	var k: String = _pdef(_point)[2]
	if not ("t" in k):
		return "r"
	if not ("r" in k):
		return "t"
	return _kind


func _pdef(pt: String) -> Array:
	for p in Tuning.POINTS:
		if p[0] == pt:
			return p
	return Tuning.POINTS[0]


func _set_profile(p: String) -> void:
	_profile = p
	if Tuning.is_step(p):
		_kf = p
	# la voile n'a pas de pose par étape : l'onglet voile reste sur la pose de base
	if (_tab == "sail" or _is_wing()) and Tuning.is_step(p):
		_profile = "planing"
	_fill()


func _step_label(p: String) -> String:
	for m in Tuning.MAN_STEPS:
		for e in Tuning.MAN_STEPS[m]:
			if e[0] == p:
				return e[1]
	return p


func _toggle_freeze() -> void:
	Tuning.freeze_step = "" if Tuning.freeze_step == _profile else _profile
	_fill()


func _set_kind(k: String) -> void:
	_kind = k
	_fill()


func _set_point(p: String) -> void:
	_point = p
	_rsub = "points"
	_fill()


func _reset_point() -> void:
	Tuning.reset_point(_profile, _point)
	_changed()
	_fill()


func _reset_pose() -> void:
	Tuning.reset_pose()
	_changed()
	_fill()
	_msg("Personnage remis à la pose du code")


func _update_state_label() -> void:
	if _state_lbl == null:
		return
	var r := _rider()
	var st := Vector2(0, 1)
	if r != null and r.has_method("tune_state"):
		st = r.call("tune_state")
	var txt := "Pose affichée : %d %% planing, %d %% lent." % [roundi(st.x * 100.0), roundi((1.0 - st.x) * 100.0)]
	if st.y <= 0.0 and not Tuning.pose_is_zero():
		txt += " En chute ou à l'eau, les décalages ne s'appliquent pas."
	elif _profile == "planing" and st.x < 0.3:
		txt += " Tu règles la pose PLANING : elle se voit voile bordée, borde puis mets pause."
	elif _profile == "lent" and st.x > 0.7:
		txt += " Tu règles la pose ARRÊT : elle se voit voile choquée, choque puis mets pause."
	_state_lbl.text = txt


# --- Changements, sauvegarde ----------------------------------------------------------------

func _changed() -> void:
	# nouveau geste (plus de 0,7 s après le précédent) : l'état d'avant va dans la pile de retour
	var now := Time.get_ticks_msec()
	if now - _chg_ms > 700 and not _cur.is_empty():
		_undo.append(_cur)
		if _undo.size() > 80:
			_undo.pop_front()
	_chg_ms = now
	_cur_stale = true
	_dirty = true
	_update_undo_btn()
	# caméra : le planchiste n'est pas recalculé. En pause la pose repartait sans ses lissages : il
	# bougeait de plusieurs cm à chaque curseur, et les autres vues le montraient déplacé.
	if _tab == "cam":
		return
	_rider_key = 0   # corps modifié : RETOUR devra le recalculer
	if _tab == "sail" or _is_wing() or (_tab == "rider" and _rsub == "corps"):
		# wingfoil : la pose du rider est recalculée par wing_mode (tune_refresh_rig)
		# CORPS : le départ des bouts de harnais se voit tout de suite, jeu en pause
		_rig_refresh_t = 0.8
	_refresh_rider()


## Recalcule le planchiste seulement si un réglage autre que la caméra a changé depuis la dernière fois.
func _sync_rider() -> void:
	var k := Tuning.rider_key()
	if k != _rider_key:
		_rider_key = k
		_rig_refresh_t = 0.8
		_refresh_rider()
	elif _overlay:
		_overlay.queue_redraw()


func _refresh_rider() -> void:
	var r := _rider()
	if r != null and r.has_method("tune_refresh"):
		r.call("tune_refresh")
	if _overlay:
		_overlay.queue_redraw()


func _save_now() -> void:
	var paths := Tuning.save()
	if paths.size() > 0:
		_base = Tuning.snapshot()
		_base_key = Tuning.snap_key(_base)
		_dirty = false
	_update_undo_btn()
	_msg("Enregistré : " + (", ".join(paths) if paths.size() > 0 else "échec d'écriture"))


func _sync_dirty() -> void:
	_dirty = Tuning.snap_key(Tuning.snapshot()) != _base_key


func _update_undo_btn() -> void:
	if _undo_btn != null and is_instance_valid(_undo_btn):
		_undo_btn.disabled = _undo.is_empty()
		_undo_btn.text = "RETOUR" if _undo.is_empty() else "RETOUR (%d)" % _undo.size()
	if _undo_all_btn != null and is_instance_valid(_undo_all_btn):
		_undo_all_btn.disabled = not _dirty


func _after_restore(msg: String) -> void:
	_cur_stale = false
	_chg_ms = 0
	_sync_dirty()
	_sync_rider()
	_fill()
	_update_undo_btn()
	_msg(msg)


## Annule le dernier changement (un geste de curseur, une flèche tirée, une remise à zéro).
func _undo_last() -> void:
	if _undo.is_empty():
		_msg("Rien à annuler")
		return
	var d: Array = _undo.pop_back()
	Tuning.restore(d)
	_cur = d
	_after_restore("Dernier changement annulé")


## Revient aux réglages enregistrés (ouverture de F4 ou dernier ENREGISTRER). RETOUR le défait.
func _revert_all() -> void:
	_sync_dirty()
	if not _dirty:
		_msg("Aucun changement à annuler")
		return
	_undo.append(Tuning.snapshot())
	Tuning.restore(_base)
	_cur = Tuning.snapshot()
	_after_restore("Retour aux réglages enregistrés (RETOUR pour revenir)")


func _ask_quit() -> void:
	if _confirm != null and is_instance_valid(_confirm):
		return
	var s := _s
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_confirm = dim
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.05, 0.095, 0.98)
	sb.set_content_margin_all(22 * s)
	pc.add_theme_stylebox_override("panel", sb)
	pc.set_anchors_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(460 * s, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(10 * s))
	pc.add_child(v)
	var t := Label.new()
	t.text = "CHANGEMENTS NON ENREGISTRÉS"
	t.add_theme_font_override("font", UITheme.font_title(1))
	t.add_theme_font_size_override("font_size", roundi(24 * s))
	v.add_child(t)
	var l := Label.new()
	l.text = "Tu as modifié des réglages sans les enregistrer."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", roundi(16 * s))
	v.add_child(l)
	var b1 := Button.new()
	b1.text = "ENREGISTRER ET QUITTER"
	b1.theme_type_variation = "AccentButton"
	b1.pressed.connect(func() -> void:
		Tuning.save()
		close(true))
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = "QUITTER SANS ENREGISTRER"
	b2.pressed.connect(func() -> void:
		Tuning.restore(_base)
		close(true))
	v.add_child(b2)
	var b3 := Button.new()
	b3.text = "RESTER"
	b3.pressed.connect(_cancel_quit)
	v.add_child(b3)


func _cancel_quit() -> void:
	if _confirm != null and is_instance_valid(_confirm):
		_confirm.queue_free()
	_confirm = null


func _export() -> void:
	var paths := Tuning.export()
	_msg("Exporté (copié dans le presse-papiers) : " + (paths[0] if paths.size() > 0 else "?"))


func _msg(t: String) -> void:
	_toast_t = 5.0
	if _toast_lbl:
		_toast_lbl.text = t


# --- Boucle ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		size = vs
	if not active:
		return
	# geste terminé depuis 0,5 s : cet état devient celui d'avant le prochain changement
	if _cur_stale and Time.get_ticks_msec() - _chg_ms > 500:
		_cur = Tuning.snapshot()
		_cur_stale = false
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast_lbl:
			_toast_lbl.text = ""
	if _tab != "cam":
		_place_orbit()
	if _rig_refresh_t > 0.0:
		_rig_refresh_t -= delta
		if not _running and main != null and main.get("player") != null and main.player.has_method("tune_refresh_rig"):
			main.player.tune_refresh_rig()
	if _tab == "rider":
		_update_state_label()
	elif _tab == "sail":
		_update_sail_label()
	_overlay.queue_redraw()


func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).physical_keycode
		if _confirm != null and is_instance_valid(_confirm):
			# question « quitter » ouverte : Échap = rester
			if k == KEY_ESCAPE:
				_cancel_quit()
			get_viewport().set_input_as_handled()
		elif k == KEY_ESCAPE or k == KEY_F4:
			close()
			get_viewport().set_input_as_handled()
		elif (e as InputEventKey).keycode == KEY_Z and (e as InputEventKey).ctrl_pressed:
			_undo_last()
			get_viewport().set_input_as_handled()
		elif k == KEY_H:
			_panel_on = not _panel_on
			_root.visible = _panel_on
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_B:
		close()


# --- Caméra libre autour du planchiste ------------------------------------------------------

func _focus() -> Vector3:
	var r := _rider()
	if r != null and r.has_method("tune_point_global"):
		return r.call("tune_point_global", "bassin")
	return main.player.global_position + Vector3(0, 1.0, 0)


func _init_orbit() -> void:
	var r := _rider()
	var ax := Basis.IDENTITY
	if r != null and r.has_method("tune_axes_global"):
		ax = r.call("tune_axes_global")
	# trois quarts avant, côté au vent (ax.z = nez) : la voile reste derrière le rider
	var d: Vector3 = (ax.x * 0.8 + ax.z * 0.6).normalized()
	_oyaw = atan2(d.x, d.z)
	_opitch = 0.22
	_odist = 3.4


func _init_orbit_sail() -> void:
	var r := _rider()
	var ax := Basis.IDENTITY
	if r != null and r.has_method("tune_axes_global"):
		ax = r.call("tune_axes_global")
	# trois quarts arrière, côté au vent, assez loin pour voir tout le gréement
	var d: Vector3 = (ax.x * 0.55 - ax.z * 0.85).normalized()
	_oyaw = atan2(d.x, d.z)
	_opitch = 0.2
	_odist = 7.5


func _init_orbit_board() -> void:
	var r := _rider()
	var ax := Basis.IDENTITY
	if r != null and r.has_method("tune_axes_global"):
		ax = r.call("tune_axes_global")
	# trois quarts arrière au vent, assez loin pour voir la planche, le foil et le rider
	var d: Vector3 = (ax.x * 0.8 - ax.z * 0.6).normalized()
	_oyaw = atan2(d.x, d.z)
	_opitch = 0.15
	_odist = 4.5


func _place_orbit() -> void:
	var f := _focus()
	var dir := Vector3(sin(_oyaw) * cos(_opitch), sin(_opitch), cos(_oyaw) * cos(_opitch))
	camera.global_position = f + dir * _odist
	camera.look_at(f, Vector3.UP)
	camera.fov = 50.0
	# le panneau couvre la gauche : le planchiste est décalé vers la droite de l'écran
	camera.h_offset = -_odist * 0.2 if _panel_on else 0.0


# --- Souris dans la vue ---------------------------------------------------------------------

func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if _tab != "cam" and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_odist = maxf(0.8, _odist * 0.9)
		elif _tab != "cam" and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_odist = minf(25.0, _odist * 1.1)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbiting = mb.pressed and _tab != "cam"
		elif mb.button_index == MOUSE_BUTTON_LEFT and _tab == "sail" and not _is_wing():
			if mb.pressed:
				var sa := _sail_axis_at(mb.position)
				if sa >= 0:
					_drag_axis = sa
					_drag_last = mb.position
			elif _drag_axis >= 0:
				_drag_axis = -1
				_fill()
		elif mb.button_index == MOUSE_BUTTON_LEFT and _tab == "rider":
			if mb.pressed:
				var ax := _axis_at(mb.position) if _rsub == "points" else -1
				if ax >= 0:
					_drag_axis = ax
					_drag_last = mb.position
				else:
					var pt := _point_at(mb.position)
					if pt != "":
						_point = pt
						_rsub = "points"
						_fill()
			else:
				if _drag_axis >= 0:
					_drag_axis = -1
					_fill()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _orbiting:
			_oyaw -= mm.relative.x * 0.008
			_opitch = clampf(_opitch + mm.relative.y * 0.006, -0.6, 1.45)
		elif _drag_axis >= 0 and _tab == "sail":
			_sail_drag(mm.position)
		elif _drag_axis >= 0:
			_drag(mm.position)
		elif _tab == "sail" and not _is_wing():
			_hover_axis = _sail_axis_at(mm.position)
		elif _tab == "rider":
			_hover_axis = _axis_at(mm.position) if _rsub == "points" else -1
			_hover_pt = _point_at(mm.position) if _hover_axis < 0 else ""


# --- Poignée de la voile (onglet VOILE) ------------------------------------------------------

## Point de la poignée sur le mât et les deux directions : 0 = au vent, 1 = vers l'arrière.
func _sail_gizmo() -> Dictionary:
	if main == null or main.get("player") == null:
		return {}
	var rig: Node3D = main.player.get("rig")
	var r := _rider()
	if rig == null or r == null or not r.has_method("tune_axes_global"):
		return {}
	var mz := 0.0
	if rig.has_method("mast_z"):
		mz = float(rig.call("mast_z", SAIL_H))
	var p := rig.to_global(Vector3(0.0, SAIL_H, mz))
	var b: Basis = r.call("tune_axes_global")
	return {"p": p, "d": [b.x.normalized(), -b.z.normalized()]}


func _sail_axis_at(mp: Vector2) -> int:
	var g := _sail_gizmo()
	if g.is_empty() or camera.is_position_behind(g["p"]):
		return -1
	var p0 := camera.unproject_position(g["p"])
	var best := -1
	var bd := 12.0 * _s
	for i in 2:
		var p1 := camera.unproject_position(g["p"] + (g["d"][i] as Vector3) * ARROW_LEN * 2.0)
		var d := _seg_dist(mp, p0, p1)
		if d < bd:
			bd = d
			best = i
	return best


func _sail_drag(mp: Vector2) -> void:
	var g := _sail_gizmo()
	if g.is_empty():
		return
	var L := ARROW_LEN * 2.0
	var p0 := camera.unproject_position(g["p"])
	var p1 := camera.unproject_position(g["p"] + (g["d"][_drag_axis] as Vector3) * L)
	var d := p1 - p0
	if d.length() < 4.0:
		return
	var meters := (mp - _drag_last).dot(d.normalized()) * L / d.length()
	# déplacement de la poignée (m) -> angle du mât autour de son pied
	var deg := rad_to_deg(atan(meters / SAIL_H))
	var w := _visible_weight()
	Tuning.add_sail_pose(_profile, _drag_axis, deg / w)
	_drag_last = mp
	_changed()
	var v := Tuning.get_sail_pose(_profile)
	for i in 2:
		if _spins.has("sp%d" % i):
			(_spins["sp%d" % i][0] as HSlider).set_value_no_signal(v[i])
			(_spins["sp%d" % i][1] as SpinBox).set_value_no_signal(v[i])


func _draw_sail_gizmo() -> void:
	var g := _sail_gizmo()
	if g.is_empty() or camera.is_position_behind(g["p"]):
		return
	var s := _s
	var f := UITheme.font_bold()
	var p0 := camera.unproject_position(g["p"])
	for i in 2:
		var col: Color = SAIL_AX_COL[i]
		var hot := i == _hover_axis or i == _drag_axis
		if hot:
			col = col.lightened(0.45)
		var wdt := (5.0 if hot else 4.0) * s
		var p1 := camera.unproject_position(g["p"] + (g["d"][i] as Vector3) * ARROW_LEN * 2.0)
		_overlay.draw_line(p0, p1, Color(0, 0, 0, 0.5), wdt + 2.0 * s)
		_overlay.draw_line(p0, p1, col, wdt)
		var dd := p1 - p0
		if dd.length() > 2.0:
			var n := dd.normalized()
			var o := Vector2(-n.y, n.x)
			var hs := 13.0 * s
			_overlay.draw_colored_polygon(PackedVector2Array([p1 + n * hs, p1 + o * hs * 0.55, p1 - o * hs * 0.55]), col)
			_overlay.draw_string(f, p1 + n * hs * 1.7 + Vector2(-8, 6) * s, ["AU VENT", "ARRIÈRE"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(17 * s), col)
	_overlay.draw_circle(p0, 7.0 * s, Color(0, 0, 0, 0.55))
	_overlay.draw_circle(p0, 5.0 * s, Color.WHITE)


func _gizmo() -> Dictionary:
	var r := _rider()
	if r == null or not r.has_method("tune_point_global"):
		return {}
	var p: Vector3 = r.call("tune_point_global", _point)
	var b: Basis = r.call("tune_axes_global")
	return {"p": p, "b": b}


func _axis_at(mp: Vector2) -> int:
	var g := _gizmo()
	if g.is_empty() or camera.is_position_behind(g["p"]):
		return -1
	var kind := _gkind()
	var p0 := camera.unproject_position(g["p"])
	var best := -1
	var bd := 11.0 * _s
	for i in 3:
		var ax: Vector3 = (g["b"] as Basis)[i]
		if kind == "t":
			var p1 := camera.unproject_position(g["p"] + ax * ARROW_LEN)
			var d := _seg_dist(mp, p0, p1)
			if d < bd:
				bd = d
				best = i
		else:
			var pts := _ring(g["p"], g["b"], i)
			for j in pts.size() - 1:
				var d := _seg_dist(mp, pts[j], pts[j + 1])
				if d < bd:
					bd = d
					best = i
	return best


func _point_at(mp: Vector2) -> String:
	var r := _rider()
	if r == null or not r.has_method("tune_point_global"):
		return ""
	var best := ""
	var bd := 14.0 * _s
	for p in Tuning.POINTS:
		var w: Vector3 = r.call("tune_point_global", p[0])
		if camera.is_position_behind(w):
			continue
		var d := camera.unproject_position(w).distance_to(mp)
		if d < bd:
			bd = d
			best = p[0]
	return best


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _ring(c: Vector3, b: Basis, i: int) -> PackedVector2Array:
	var u: Vector3 = b[(i + 1) % 3]
	var w: Vector3 = b[(i + 2) % 3]
	var out := PackedVector2Array()
	for k in 49:
		var a := float(k) / 48.0 * TAU
		out.append(camera.unproject_position(c + (u * cos(a) + w * sin(a)) * RING_R))
	return out


func _drag(mp: Vector2) -> void:
	var g := _gizmo()
	if g.is_empty():
		return
	var ax: Vector3 = (g["b"] as Basis)[_drag_axis]
	var kind := _gkind()
	var p0 := camera.unproject_position(g["p"])
	if kind == "t":
		var p1 := camera.unproject_position(g["p"] + ax * ARROW_LEN)
		var d := p1 - p0
		if d.length() < 4.0:
			return
		var meters := (mp - _drag_last).dot(d.normalized()) * ARROW_LEN / d.length()
		# le point bouge du décalage seulement si la pose affichée en tient compte : on vise un
		# déplacement visible égal à celui de la souris
		Tuning.add_point(_profile, _point, "t", _drag_axis, meters / _visible_weight())
	else:
		var a0 := (_drag_last - p0).angle()
		var a1 := (mp - p0).angle()
		var da := wrapf(a1 - a0, -PI, PI)
		var toward := ax.dot(camera.global_position - (g["p"] as Vector3)) > 0.0
		var deg := -rad_to_deg(da) * (1.0 if toward else -1.0)
		Tuning.add_point(_profile, _point, "r", _drag_axis, deg / _visible_weight())
	_drag_last = mp
	_changed()
	_sync_point_rows()


## Part du réglage visible dans la pose affichée (fondu lent/planing), bornée pour ne pas
## exploser quand on règle la pose qui ne s'affiche pas.
func _visible_weight() -> float:
	var r := _rider()
	if r == null or not r.has_method("tune_state"):
		return 1.0
	var k: float = (r.call("tune_state") as Vector2).x
	var w := 1.0
	if _profile == "planing":
		w = k
	elif _profile == "lent":
		w = 1.0 - k
	elif Tuning.is_step(_profile):
		var mw = r.get("_mw")
		w = float((mw as Dictionary).get(_profile, 0.0)) if mw is Dictionary else 0.0
	return clampf(w, 0.35, 1.0)


func _sync_point_rows() -> void:
	var e := Tuning.get_point(_profile, _point)
	for i in 3:
		if _spins.has("t%d" % i):
			var tv := (e["t"] as Vector3)[i] * 100.0
			(_spins["t%d" % i][0] as HSlider).set_value_no_signal(tv)
			(_spins["t%d" % i][1] as SpinBox).set_value_no_signal(tv)
		if _spins.has("r%d" % i):
			var rv := (e["r"] as Vector3)[i]
			(_spins["r%d" % i][0] as HSlider).set_value_no_signal(rv)
			(_spins["r%d" % i][1] as SpinBox).set_value_no_signal(rv)


# --- Dessin du gizmo ------------------------------------------------------------------------

func _draw_overlay() -> void:
	if active and _tab == "sail":
		if not _is_wing():
			_draw_sail_gizmo()
		return
	if not active or _tab != "rider":
		return
	var r := _rider()
	if r == null or not r.has_method("tune_point_global"):
		return
	var s := _s
	var f := UITheme.font_bold()
	# points du corps
	for p in Tuning.POINTS:
		var w: Vector3 = r.call("tune_point_global", p[0])
		if camera.is_position_behind(w):
			continue
		var sp := camera.unproject_position(w)
		var sel: bool = p[0] == _point
		var hov: bool = p[0] == _hover_pt
		var rad := (7.0 if sel else 5.0) * s
		_overlay.draw_circle(sp, rad + 2.0 * s, Color(0, 0, 0, 0.55))
		_overlay.draw_circle(sp, rad, BLUE if sel else (Color.WHITE if hov else Color(1, 1, 1, 0.75)))
		if hov or sel:
			_overlay.draw_string(f, sp + Vector2(10, -8) * s, p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(16 * s), Color.WHITE)
	if _rsub != "points":
		return
	var g := _gizmo()
	if g.is_empty() or camera.is_position_behind(g["p"]):
		return
	var kind := _gkind()
	var p0 := camera.unproject_position(g["p"])
	for i in 3:
		var ax: Vector3 = (g["b"] as Basis)[i]
		var col: Color = AX_COL[i]
		if i == _hover_axis or i == _drag_axis:
			col = col.lightened(0.45)
		var wdt := (4.0 if (i == _hover_axis or i == _drag_axis) else 3.0) * s
		if kind == "t":
			var p1 := camera.unproject_position(g["p"] + ax * ARROW_LEN)
			_overlay.draw_line(p0, p1, Color(0, 0, 0, 0.5), wdt + 2.0 * s)
			_overlay.draw_line(p0, p1, col, wdt)
			var d := (p1 - p0)
			if d.length() > 2.0:
				var n := d.normalized()
				var o := Vector2(-n.y, n.x)
				var hs := 11.0 * s
				_overlay.draw_colored_polygon(PackedVector2Array([p1 + n * hs, p1 + o * hs * 0.55, p1 - o * hs * 0.55]), col)
				_overlay.draw_string(f, p1 + n * hs * 1.6 + Vector2(-5, 6) * s, ["X", "Y", "Z"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(18 * s), col)
		else:
			var pts := _ring(g["p"], g["b"], i)
			_overlay.draw_polyline(pts, Color(0, 0, 0, 0.45), wdt + 2.0 * s)
			_overlay.draw_polyline(pts, col, wdt)
			_overlay.draw_string(f, pts[6] + Vector2(6, -6) * s, ["X", "Y", "Z"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(18 * s), col)
	_overlay.draw_circle(p0, 4.0 * s, Color.WHITE)
