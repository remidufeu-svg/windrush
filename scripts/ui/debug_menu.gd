class_name DebugMenu
extends Control
## Menu debug (F3) : mesures de performance et bascule de chaque clé de Settings.q.

const HISTORY := 120
const STATS_EVERY := 0.25

const LABELS := {
	"ocean_detail": "Détail de la mer",
	"ocean_foam": "Écume",
	"ocean_sss": "Lumière à travers les vagues",
	"ocean_micro": "Rides fines",
	"ocean_refraction": "Transparence et réfraction",
	"ocean_caustics": "Caustiques sur le fond",
	"gust_patches": "Risées sur l'eau",
	"shore_waves": "Vagues de bord",
	"ocean_ssr": "Reflets nets dans l'eau",
	"breakers_3d": "Déferlantes 3D",
	"clouds": "Nuages",
	"clouds_hq": "Nuages haute qualité",
	"rig_reflect": "Reflet de la voile",
	"fog": "Brume",
	"volumetric_fog": "Brouillard volumétrique",
	"volfog_dist": "Distance du brouillard volumétrique",
	"shadows": "Ombres",
	"ssao": "Occlusion ambiante (SSAO)",
	"glow": "Halo lumineux",
	"auto_exposure": "Exposition automatique",
	"grading": "Étalonnage couleur",
	"vignette": "Vignettage",
	"grain": "Grain de film",
	"chromatic": "Aberration chromatique",
	"speed_lines": "Lignes de vitesse",
	"spray": "Gerbes de la planche",
	"wake": "Sillage",
	"camera_shake": "Tremblement de caméra",
	"rider": "Planchiste",
	"props": "Éléments du décor",
	"rocks_detail": "Rochers détaillés",
	"veg_trees": "Pins et feuillus",
	"veg_mass": "Feuillus massifs",
	"veg_oyat": "Oyats des dunes",
	"veg_debris": "Branchages sur la plage",
	"rocks_coast": "Rochers de la côte",
	"veg_bush": "Maquis et ajoncs",
	"shore_blocks": "Blocs au pied des îles",
	"msaa": "Anticrénelage MSAA",
	"fxaa": "Anticrénelage FXAA",
	"taa": "Anticrénelage TAA",
	"render_scale": "Échelle de rendu",
	"vsync": "Synchronisation verticale",
	"fullscreen": "Plein écran (F11)",
	"show_fps": "Afficher les FPS",
	"weather_fx": "Pluie, embruns et gouttes",
	"sun_rays": "Rayons de soleil",
	"droplets": "Gouttelettes",
	"dbg_ocean": "Mer (tout le plan d'eau)",
	"dbg_terrain": "Terrain (plage, fonds)",
	"dbg_cliffs": "Falaises",
	"dbg_sky": "Ciel (shader et reflets du ciel)",
	"dbg_sun": "Soleil (lumière directe)",
	"dbg_post": "Post-traitement (tout)",
	"dbg_hud": "Interface en jeu (HUD)",
	"dbg_audio": "Son",
	"photo_fx": "EFFETS PHOTORÉALISTES",
	"dbg_sail": "Voile et gréement",
	"dbg_board": "Planche",
}

const GROUPS := [
	["Mer", ["ocean_detail", "ocean_foam", "ocean_sss", "ocean_micro", "ocean_refraction", "ocean_caustics", "gust_patches", "shore_waves", "breakers_3d", "ocean_ssr", "rig_reflect"]],
	["Ciel et lumière", ["clouds", "clouds_hq", "fog", "volumetric_fog", "volfog_dist", "shadows", "ssao", "glow", "auto_exposure"]],
	["Image", ["photo_fx", "grading", "vignette", "grain", "chromatic", "msaa", "fxaa", "taa", "render_scale", "vsync", "fullscreen", "show_fps"]],
	["Effets et scène", ["speed_lines", "spray", "wake", "droplets", "camera_shake", "rider", "props", "rocks_detail", "veg_trees", "veg_mass", "veg_bush", "veg_oyat", "veg_debris", "rocks_coast", "shore_blocks", "weather_fx", "sun_rays"]],
	["Blocs entiers (debug)", ["dbg_ocean", "dbg_terrain", "dbg_cliffs", "dbg_sky", "dbg_sun", "dbg_post", "dbg_hud", "dbg_audio", "dbg_sail", "dbg_board"]],
]

var _s := 1.0
var _built_h := -1.0
var _panel: PanelContainer
var _scroll: ScrollContainer
var _graph: Control
var _stat_labels: Dictionary = {}
var _controls: Dictionary = {}      # clé -> Control
var _scale_label: Label
var _ms := PackedFloat32Array()
var _ms_i := 0
var _stats_t := 0.0
var _prev_mouse := Input.MOUSE_MODE_VISIBLE

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_ms.resize(HISTORY)
	_ms.fill(0.0)
	resized.connect(_on_resized)
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)
	_build()

# --- API (contrat) -------------------------------------------------------

func toggle() -> void:
	visible = not visible
	if is_inside_tree():
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), visible)
	if visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_sync_all()
		_update_stats()
	else:
		Input.mouse_mode = _prev_mouse

# --- Construction -----------------------------------------------------------

func _on_resized() -> void:
	if absf(size.y - _built_h) > 1.0 and is_inside_tree():
		var sv := _scroll.scroll_vertical if _scroll != null else 0
		_build()
		_scroll.set_deferred("scroll_vertical", sv)

func _p(v: float) -> float:
	return v * _s

func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l

func _build() -> void:
	for c in get_children():
		c.queue_free()
	_stat_labels.clear()
	_controls.clear()
	_s = UITheme.ui_scale(self)
	_built_h = size.y
	theme = UITheme.make(_s)

	_panel = PanelContainer.new()
	_panel.theme_type_variation = "DeepPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_right = -_p(24)
	_panel.offset_left = -_p(24) - _p(450)
	_panel.offset_top = _p(24)
	_panel.offset_bottom = -_p(24)
	add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(_p(8)))
	_panel.add_child(v)

	var head := HBoxContainer.new()
	var title := _label("DEBUG", "HeaderLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_label("F3 POUR FERMER", "CapsLabel"))
	v.add_child(head)

	# Mesures
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", roundi(_p(10)))
	g.add_theme_constant_override("v_separation", roundi(_p(2)))
	v.add_child(g)
	for st in [["fps", "FPS"], ["ms", "MS / IMAGE"], ["cpu", "CPU MS"], ["gpu", "GPU MS"],
			["draws", "APPELS DE RENDU"], ["prims", "PRIMITIVES"], ["vram", "MÉMOIRE VIDÉO"], ["objs", "OBJETS"]]:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap := _label(st[1], "CapsLabel")
		cap.add_theme_font_size_override("font_size", UITheme.px(10, _s))
		cell.add_child(cap)
		var val := _label("—", "ValueLabel")
		cell.add_child(val)
		g.add_child(cell)
		_stat_labels[st[0]] = val

	_graph = Control.new()
	_graph.custom_minimum_size = Vector2(0, _p(78))
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph.draw.connect(_draw_graph)
	v.add_child(_graph)
	v.add_child(HSeparator.new())

	# Réglages
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", roundi(_p(2)))
	_scroll.add_child(list)

	_add_dev(list)
	var q: Dictionary = UITheme.qget_all()
	var done := {}
	for grp in GROUPS:
		var keys: Array = []
		for k in grp[1]:
			if q.has(k):
				keys.append(k)
		if keys.is_empty():
			continue
		_add_group(list, str(grp[0]))
		for k in keys:
			_add_row(list, k, q[k])
			done[k] = true
	var rest: Array = []
	for k in q:
		if not done.has(k):
			rest.append(k)
	if not rest.is_empty():
		_add_group(list, "Autres")
		for k in rest:
			_add_row(list, k, q[k])

## Outils de développement : gameplay simplifié, départ et relevé directs, téléportations.
func _add_dev(list: VBoxContainer) -> void:
	_add_group(list, "Trouver ce qui rame")
	var cut := HBoxContainer.new()
	cut.add_theme_constant_override("separation", roundi(_p(6)))
	list.add_child(cut)
	for a in [["Tout couper", func() -> void: Settings.cut_all()], ["Tout remettre", func() -> void: Settings.restore_all()]]:
		var bt := Button.new()
		bt.text = a[0]
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.pressed.connect(a[1])
		cut.add_child(bt)
	var tip := _label("Coupe tout (vsync compris), puis rallume un élément à la fois en regardant les FPS et le GPU MS. F9 en jeu : banc automatique dans perf_log.txt.")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", UITheme.px(13, _s))
	tip.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	list.add_child(tip)
	_add_group(list, "Développement")
	for opt in [["Gameplay simplifié (pas de chute)", "dbg_easy"], ["Relevé direct après une chute", "dbg_autoup"]]:
		var cb := CheckButton.new()
		cb.text = opt[0]
		cb.button_pressed = Windsurfer.dbg_easy if opt[1] == "dbg_easy" else Windsurfer.dbg_autoup
		var key: String = opt[1]
		cb.toggled.connect(func(on: bool) -> void:
			if key == "dbg_easy":
				Windsurfer.dbg_easy = on
			else:
				Windsurfer.dbg_autoup = on)
		list.add_child(cb)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", roundi(_p(6)))
	row.add_theme_constant_override("v_separation", roundi(_p(6)))
	list.add_child(row)
	var acts: Array = [
		["Caméra libre (Ctrl+T)", _free_cam],
		["Partir au planing", func() -> void: _player_call("dbg_plane")],
		["Se relever", func() -> void: _player_call("dbg_up")],
		["TP départ libre", func() -> void: _tp("free")],
		["TP vagues de bord", func() -> void: _tp("surf")],
		["TP départ régate", func() -> void: _tp("race")],
		["TP large (houle)", func() -> void: _tp("off")],
		["TP 150 m devant", func() -> void: _tp("ahead")],
		["Zodiac devant", func() -> void: _zodiac("ahead")],
		["Retirer les zodiacs", func() -> void: _zodiac("clear")],
		["Ferry devant", _ferry],
		["Lancer les dauphins", func() -> void: _dolphins(true)],
		["Arrêter les dauphins", func() -> void: _dolphins(false)],
	]
	for a2 in acts:
		var b := Button.new()
		b.text = a2[0]
		b.pressed.connect(a2[1])
		row.add_child(b)

func _main() -> Node:
	return get_tree().current_scene if is_inside_tree() else null

## Caméra libre : ce menu se ferme et la souris passe à la caméra.
func _free_cam() -> void:
	var m := _main()
	if m == null or not m.has_method("open_free_cam"):
		return
	toggle()
	m.open_free_cam(m.paused)

func _player_call(fn: String) -> void:
	var m := _main()
	if m == null or m.get("player") == null:
		return
	m.player.call(fn)

## Événement dauphins : lancé à la main (eau de 3 m minimum), ou arrêté.
func _dolphins(on: bool) -> void:
	var m := _main()
	if m == null or m.get("dolphins") == null:
		return
	if on:
		m.dolphins.start(true)
	else:
		m.dolphins.stop()

## Amène un ferry à 200 ou 300 m devant le joueur.
func _ferry() -> void:
	var m := _main()
	if m == null or m.get("ferries") == null:
		return
	if not m.ferries.call_ahead() and m.get("hud") != null:
		m.hud.notify("Pas de place pour un ferry ici", "warn")

func _zodiac(what: String) -> void:
	var m := _main()
	if m == null or m.get("zodiacs") == null:
		return
	if what == "ahead":
		m.zodiacs.spawn_ahead()
	else:
		m.zodiacs.clear_all()

func _tp(where: String) -> void:
	var m := _main()
	if m == null or m.get("player") == null:
		return
	var pl = m.player
	var p: Vector3 = pl.pos
	match where:
		"free":
			p = (m.free_spawn() as Dictionary).get("pos", p)
		"surf":
			var x := 0.0
			p = Vector3(x, 0.0, m.terrain.shore_smooth_z(x) - 140.0)
		"race":
			var sc: Vector2 = m.race.start_c
			p = Vector3(sc.x, 0.0, sc.y + 60.0)
		"off":
			p = Vector3(-80.0, 0.0, -1080.0)
		"ahead":
			p += Vector3(-sin(pl.yaw), 0.0, -cos(pl.yaw)) * 150.0
	pl.dbg_teleport(p)
	if m.get("camera") != null:
		m.camera.reset()

func _add_group(list: VBoxContainer, nm: String) -> void:
	if list.get_child_count() > 0:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(0, _p(8))
		list.add_child(sp)
	var l := _label(nm.to_upper(), "AccentLabel")
	l.add_theme_font_size_override("font_size", UITheme.px(12, _s))
	list.add_child(l)

func _add_row(list: VBoxContainer, key: String, value: Variant) -> void:
	var text: String = LABELS.get(key, key.capitalize())
	if key == "ocean_detail" or key == "msaa":
		var h := HBoxContainer.new()
		var l := _label(text)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", UITheme.px(16, _s))
		h.add_child(l)
		var ob := OptionButton.new()
		var names := ["Non", "2x", "4x"] if key == "msaa" else ["Bas", "Moyen", "Haut"]
		for i in 3:
			ob.add_item(names[i], i)
		ob.custom_minimum_size = Vector2(_p(120), 0)
		ob.select(clampi(int(value), 0, 2))
		ob.item_selected.connect(func(i: int) -> void: UITheme.sset(key, i))
		h.add_child(ob)
		list.add_child(h)
		_controls[key] = ob
	elif key == "render_scale":
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", roundi(_p(2)))
		var h2 := HBoxContainer.new()
		var l2 := _label(text)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l2.add_theme_font_size_override("font_size", UITheme.px(16, _s))
		h2.add_child(l2)
		_scale_label = _label("", "ValueLabel")
		h2.add_child(_scale_label)
		vb.add_child(h2)
		var sl := HSlider.new()
		sl.min_value = 0.5
		sl.max_value = 1.0
		sl.step = 0.05
		sl.custom_minimum_size = Vector2(0, _p(22))
		sl.set_value_no_signal(float(value))
		_scale_label.text = "%d %%" % roundi(float(value) * 100.0)
		sl.value_changed.connect(func(x: float) -> void:
			_scale_label.text = "%d %%" % roundi(x * 100.0)
			UITheme.sset(key, x))
		vb.add_child(sl)
		list.add_child(vb)
		_controls[key] = sl
	elif value is bool:
		var cb := CheckButton.new()
		cb.text = text
		cb.button_pressed = value
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(func(on: bool) -> void: UITheme.sset(key, on))
		list.add_child(cb)
		_controls[key] = cb
	elif value is int or value is float:
		var h3 := HBoxContainer.new()
		var l3 := _label(text)
		l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l3.add_theme_font_size_override("font_size", UITheme.px(16, _s))
		h3.add_child(l3)
		var sp := SpinBox.new()
		sp.step = 1.0 if value is int else 0.05
		sp.min_value = -1000.0
		sp.max_value = 1000.0
		sp.value = float(value)
		sp.value_changed.connect(func(x: float) -> void:
			if value is int:
				UITheme.sset(key, int(x))
			else:
				UITheme.sset(key, x))
		h3.add_child(sp)
		list.add_child(h3)
		_controls[key] = sp
	else:
		var l4 := _label("%s : %s" % [text, str(value)], "DimLabel")
		list.add_child(l4)

# --- Synchronisation avec Settings -------------------------------------------

func _on_setting_changed(key: String) -> void:
	if visible:
		if key == "all":
			_sync_all()
		else:
			_sync_key(key)

func _sync_all() -> void:
	for k in _controls:
		_sync_key(k)

func _sync_key(key: String) -> void:
	var c: Control = _controls.get(key)
	if c == null:
		return
	var v: Variant = UITheme.qget(key)
	if v == null:
		return
	if c is CheckButton:
		(c as CheckButton).set_pressed_no_signal(bool(v))
	elif c is OptionButton:
		(c as OptionButton).select(clampi(int(v), 0, 2))
	elif c is HSlider:
		(c as HSlider).set_value_no_signal(float(v))
		if _scale_label != null:
			_scale_label.text = "%d %%" % roundi(float(v) * 100.0)
	elif c is SpinBox:
		(c as SpinBox).set_value_no_signal(float(v))

# --- Mesures -----------------------------------------------------------------

func _process(delta: float) -> void:
	_ms[_ms_i] = delta * 1000.0
	_ms_i = (_ms_i + 1) % HISTORY
	if not visible:
		return
	_stats_t += delta
	if _stats_t >= STATS_EVERY:
		_stats_t = 0.0
		_update_stats()
	_graph.queue_redraw()

func _update_stats() -> void:
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var avg := 0.0
	for x in _ms:
		avg += x
	avg /= HISTORY
	if not is_inside_tree() or _graph == null:
		return
	var rid := get_viewport().get_viewport_rid()
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	_set_stat("fps", str(roundi(fps)), UITheme.CORAL if fps < 30.0 else UITheme.TEXT)
	_set_stat("ms", UITheme.fr(avg))
	_set_stat("cpu", UITheme.fr(cpu, 1))
	_set_stat("gpu", UITheme.fr(gpu, 1))
	_set_stat("draws", _thousands(draws))
	_set_stat("prims", _short(prims))
	_set_stat("vram", "%d Mo" % roundi(vram / 1048576.0))
	_set_stat("objs", _thousands(objs))

func _set_stat(k: String, t: String, c: Color = UITheme.TEXT) -> void:
	var l: Label = _stat_labels.get(k)
	if l != null:
		l.text = t
		l.add_theme_color_override("font_color", c)

func _thousands(n: int) -> String:
	var t := str(n)
	var out := ""
	for i in t.length():
		out += t[i]
		var rest := t.length() - 1 - i
		if rest > 0 and rest % 3 == 0:
			out += " "
	return out

func _short(n: int) -> String:
	if n >= 1000000:
		return UITheme.fr(n / 1000000.0, 2) + " M"
	if n >= 1000:
		return UITheme.fr(n / 1000.0, 0) + " k"
	return str(n)

func _draw_graph() -> void:
	var r := Rect2(Vector2.ZERO, _graph.size)
	_graph.draw_rect(r, UITheme.NIGHT_SOFT)
	var top := 50.0
	for ref: float in [16.7, 33.3]:
		var y: float = r.size.y * (1.0 - ref / top)
		_graph.draw_line(Vector2(0, y), Vector2(r.size.x, y), UITheme.LINE, 1.0)
		UITheme.text(_graph, UITheme.font(), Vector2(r.size.x - _p(4), y - _p(3)), "%d ms" % roundi(ref), UITheme.px(10, _s), UITheme.TEXT_FAINT, 1)
	var pts := PackedVector2Array()
	pts.resize(HISTORY)
	for i in HISTORY:
		var v := _ms[(_ms_i + i) % HISTORY]
		pts[i] = Vector2(r.size.x * i / float(HISTORY - 1), r.size.y * (1.0 - clampf(v / top, 0.0, 1.0)))
	_graph.draw_polyline(pts, UITheme.TURQ, maxf(1.0, _p(1.5)), true)
	var last := _ms[(_ms_i + HISTORY - 1) % HISTORY]
	if last > 33.3:
		_graph.draw_circle(pts[HISTORY - 1], _p(3), UITheme.CORAL, true, -1.0, true)
