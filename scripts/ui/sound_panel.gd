extends CanvasLayer
## Panneau de réglage des sons (Ctrl+N, ou Réglages > Debug > Réglage des sons) : chaque son du jeu se déplie pour
## régler volume, graves, aigus et spatialisation. Le jeu continue de tourner derrière, un point bleu marque les sons
## joués en ce moment, ÉCOUTER fait entendre un son seul (un son 3D passe de gauche à droite devant la caméra).
## Valeurs et application : scripts/audio/sound_tune.gd. Script sans class_name : preload dans main.gd.

signal closed

const FerryFleet := preload("res://scripts/world/ferry_fleet.gd")
const EXPORT_PATH := "res://data/sound_tune_export.txt"
const PANEL_W := 480.0
const BLUE := Color(0.08, 0.47, 1.0)
const LISTEN_BUS := "Essai"
const LISTEN_S := 5.0
## clé, libellé, minimum, maximum, pas, genres de sons concernés
const ROWS := [
	["vol", "Volume", 0.0, 3.0, 0.05, ["3d", "dir", "2d"]],
	["low", "Graves", -24.0, 18.0, 1.0, ["3d", "dir", "2d"]],
	["high", "Aigus", -24.0, 18.0, 1.0, ["3d", "dir", "2d"]],
	["dir", "Gauche / droite", 0.0, 2.0, 0.05, ["3d", "dir"]],
	["reach", "Portée", 0.25, 4.0, 0.05, ["3d"]],
	["width", "Largeur stéréo", 0.0, 2.0, 0.05, ["2d"]],
]

var main                    # main.gd (accès dynamique)
var active := false
var _tab := "vent"
var _open := {}             # id -> déplié
var _names := {}            # id -> bouton du nom
var _dots := {}             # id -> point « joué en ce moment »
var _tabs := {}
var _root: Control
var _panel: PanelContainer
var _list: VBoxContainer
var _toast: Label
var _toast_t := 0.0
var _save_t := -1.0
var _p2d: AudioStreamPlayer
var _p3d: AudioStreamPlayer3D
var _listen_id := ""
var _listen_t := 0.0


func _init() -> void:
	layer = 21
	visible = false
	set_process(false)


func open() -> void:
	if active:
		return
	if _root == null:
		_build_ui()
	active = true
	visible = true
	_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_select_tab(_tab)
	set_process(true)


func close() -> void:
	if not active:
		return
	active = false
	visible = false
	set_process(false)
	_stop_listen()
	if _save_t >= 0.0:
		_flush()
	closed.emit()


func _exit_tree() -> void:
	if _save_t >= 0.0:
		_flush()


func _input(e: InputEvent) -> void:
	if not active or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var ke := e as InputEventKey
	if ke.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_TAB:
		_panel.visible = not _panel.visible
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	dt /= maxf(Engine.time_scale, 0.05)
	if _save_t >= 0.0:
		_save_t -= dt
		if _save_t < 0.0:
			_flush()
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0:
			_toast.text = ""
	for id: String in _dots:
		(_dots[id] as Control).modulate.a = 1.0 if SoundTune.is_heard(id) else 0.12
	if _listen_id != "":
		_listen_step(dt)


# --- Écoute d'un son seul ---------------------------------------------------------

## Bus à part, envoyé droit sur Master : on entend le son même en pause ou sous la musique des menus.
func _listen(id: String) -> void:
	var again := _listen_id == id
	_stop_listen()
	if again:
		return
	var st := _stream_of(id)
	if st == null:
		return
	if _p2d == null:
		_p2d = AudioStreamPlayer.new()
		_p3d = AudioStreamPlayer3D.new()
		for p: Node in [_p2d, _p3d]:
			p.set("bus", LISTEN_BUS)
			add_child(p)
	var i := AudioServer.get_bus_index(LISTEN_BUS)
	if i == -1:
		i = SoundTune.make_bus(LISTEN_BUS, "Master")
		# le vent n'est jamais entendu brut en jeu : même coupure moyenne que le bus « Vent »
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 1500.0
		AudioServer.add_bus_effect(i, lp)
	SoundTune.tune_bus(i, id)
	var d: Array = SoundTune.SOUNDS[id]
	AudioServer.set_bus_effect_enabled(i, 3, d[2] == "Vent")
	_listen_id = id
	_listen_t = 0.0
	if d[3] == "2d":
		_p2d.stream = st
		_p2d.volume_db = d[4]
		_p2d.play()
	else:
		_p3d.stream = st
		_p3d.volume_db = d[4]
		_listen_step(0.0)
		_p3d.play()


func _listen_step(dt: float) -> void:
	_listen_t += dt
	var is_2d: bool = SoundTune.SOUNDS[_listen_id][3] == "2d"
	if _listen_t > LISTEN_S or not (_p2d.playing if is_2d else _p3d.playing) and dt > 0.0:
		_stop_listen()
		return
	SoundTune.tune_bus(AudioServer.get_bus_index(LISTEN_BUS), _listen_id)
	if is_2d:
		return
	_p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED if SoundTune.SOUNDS[_listen_id][3] == "dir" \
		else AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	# passage devant l'auditeur, à la distance où le son garde son niveau d'origine
	_p3d.unit_size = 10.0 * SoundTune.value(_listen_id, "reach")
	_p3d.panning_strength = 0.9 * SoundTune.value(_listen_id, "dir")
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var ear: Transform3D = cam.heard_from() if cam is CameraRig else cam.global_transform
		var a := lerpf(-1.4, 1.4, clampf(_listen_t / minf(LISTEN_S, maxf(_p3d.stream.get_length(), 0.2)), 0.0, 1.0))
		_p3d.global_position = ear * Vector3(sin(a) * 10.0, 0.0, -cos(a) * 10.0)


func _stop_listen() -> void:
	_listen_id = ""
	if _p2d != null:
		_p2d.stop()
		_p3d.stop()


func _stream_of(id: String) -> AudioStream:
	if id == "music_radio":
		return MusicList.stream(MusicList.TITLES.keys().pick_random(), false)
	if id.begins_with("music_"):
		return MusicList.next(id.trim_prefix("music_"), false).get("stream")
	if id.begins_with("ui_"):
		return load(UiSfx.path_of(id.trim_prefix("ui_")))
	match id:
		"zodiac_engine": return ZodiacSound.engine()
		"zodiac_hull": return ZodiacSound.stream("coque", true)
		"zodiac_slap": return ZodiacSound.stream("claque_%d" % randi_range(1, 6))
		"ferry_engine": return FerryFleet.engine_stream()
		"ferry_horn": return load(FerryFleet.HORN)
	if id in ["fin", "foil"] or id.begins_with("shore_"):
		return load("res://assets/sounds/%s.ogg" % ({"fin": "fin_mode2", "foil": "fin_wake"}.get(id, id + "_loop")))
	var src: String = {"wind_lee": "wind_loop"}.get(id, id)
	return main.sfx._pick(src) if main.sfx != null else null


# --- Interface -------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font_size = 15
	_root.theme = th
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.anchor_bottom = 1.0
	_panel.offset_right = PANEL_W
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.08, 0.9)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var title := Label.new()
	title.text = "RÉGLAGE DES SONS"
	title.add_theme_font_size_override("font_size", 22)
	v.add_child(title)
	var hint := Label.new()
	hint.text = "Le jeu continue derrière.   Point bleu : son joué en ce moment\nTab : masquer le panneau     Échap ou Ctrl+N : fermer"
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.add_theme_font_size_override("font_size", 12)
	v.add_child(hint)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	tabs.add_theme_constant_override("v_separation", 4)
	v.add_child(tabs)
	var on := StyleBoxFlat.new()
	on.bg_color = BLUE
	on.set_content_margin_all(4)
	for g: Array in SoundTune.GROUPS:
		var b := _btn(g[1], _select_tab.bind(g[0]))
		b.toggle_mode = true
		b.custom_minimum_size.x = 108
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		tabs.add_child(b)
		_tabs[g[0]] = b
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	sc.add_child(_list)
	_toast = Label.new()
	_toast.modulate = Color(0.5, 0.8, 1.0)
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_toast)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	v.add_child(foot)
	foot.add_child(_btn("EXPORTER", _export))
	foot.add_child(_btn("TOUT REMETTRE D'ORIGINE", _reset_all))
	foot.add_child(_btn("FERMER", close))


## Jamais de focus clavier : les flèches et la barre d'espace continuent de piloter la planche.
func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _select_tab(t: String) -> void:
	_tab = t
	for k: String in _tabs:
		(_tabs[k] as Button).set_pressed_no_signal(k == t)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	_names.clear()
	_dots.clear()
	for id: String in SoundTune.SOUNDS:
		if SoundTune.SOUNDS[id][1] == _tab:
			_sound_ui(id)


func _sound_ui(id: String) -> void:
	var d: Array = SoundTune.SOUNDS[id]
	var opened := bool(_open.get(id, false))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_list.add_child(h)
	var dot := Panel.new()
	var ds := StyleBoxFlat.new()
	ds.bg_color = BLUE.lightened(0.25)
	ds.set_corner_radius_all(5)
	dot.add_theme_stylebox_override("panel", ds)
	dot.custom_minimum_size = Vector2(10, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dot)
	_dots[id] = dot
	var b := _btn(d[0], func() -> void:
		_open[id] = not opened
		_rebuild())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(b)
	_names[id] = b
	_mark(id)
	h.add_child(_btn("Écouter", _listen.bind(id)))
	if not opened:
		return
	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 18)
	mg.add_theme_constant_override("margin_bottom", 8)
	_list.add_child(mg)
	var box := VBoxContainer.new()
	mg.add_child(box)
	for r: Array in ROWS:
		if d[3] in r[5]:
			_slider(box, id, r)
	var rb := _btn("Remettre ce son d'origine", func() -> void:
		SoundTune.reset(id)
		_save_t = 0.6
		_rebuild())
	rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(rb)


## Un son modifié a son nom en bleu.
func _mark(id: String) -> void:
	var b: Button = _names[id]
	if SoundTune.is_tuned(id):
		b.add_theme_color_override("font_color", BLUE.lightened(0.5))
	else:
		b.remove_theme_color_override("font_color")


func _slider(parent: Control, id: String, r: Array) -> void:
	var key: String = r[0]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	var l := Label.new()
	l.text = r[1]
	l.custom_minimum_size.x = 125
	h.add_child(l)
	var sl := HSlider.new()
	sl.min_value = r[2]
	sl.max_value = r[3]
	sl.step = r[4]
	sl.value = SoundTune.value(id, key)
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(sl)
	var val := Label.new()
	val.text = _fmt(key, sl.value)
	val.custom_minimum_size.x = 62
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(val)
	sl.value_changed.connect(func(x: float) -> void:
		val.text = _fmt(key, x)
		SoundTune.set_value(id, key, x)
		_mark(id)
		_save_t = 0.6)


static func _fmt(key: String, x: float) -> String:
	if key in ["low", "high"]:
		return "0 dB" if roundi(x) == 0 else "%+d dB" % roundi(x)
	return "%d %%" % roundi(x * 100.0)


func _reset_all() -> void:
	SoundTune.reset()
	_save_t = 0.2
	_rebuild()
	_say("Tous les sons sont revenus d'origine.")


func _flush() -> void:
	_save_t = -1.0
	SoundTune.save()


func _say(t: String) -> void:
	_toast.text = t
	_toast_t = 5.0


func _export() -> void:
	var txt := SoundTune.export_text()
	DisplayServer.clipboard_set(txt)
	var f := FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		_say("Exporté dans data/sound_tune_export.txt et copié dans le presse-papiers.")
	else:
		_say("Copié dans le presse-papiers (écriture du fichier impossible).")
