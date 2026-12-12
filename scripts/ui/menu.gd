class_name GameMenu
extends Control
## Écran titre, menu pause et réglages. Les réglages passent par Settings.set_value.

@warning_ignore("unused_signal")
signal start_free
@warning_ignore("unused_signal")
signal start_race
@warning_ignore("unused_signal")
signal start_storm
@warning_ignore("unused_signal")
signal open_forecast
@warning_ignore("unused_signal")
signal resume
@warning_ignore("unused_signal")
signal restart
@warning_ignore("unused_signal")
signal quit_to_menu
@warning_ignore("unused_signal")
signal open_setup
@warning_ignore("unused_signal")
signal open_photo

## sons d'interface (préchargé : ne dépend pas du cache des classes globales de l'éditeur)
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
## Défis du jour, records et statistiques (fil défis, 11 déc.) : preload, pas de class_name
const RecordsPage := preload("res://scripts/ui/records_page.gd")

enum Page { NONE, MAIN, PAUSE, SETTINGS, MODES, RACES, FREE, RECORDS, TUTO, MAPS }
const TutorialScript := preload("res://scripts/game/tutorial.gd")

## Liste des commandes affichée à droite, selon le schéma choisi et la disposition du clavier.
func _controls_list() -> Array:
	var k := func(a: String, fallback: String) -> String:
		var l := UITheme.key_label(a)
		return l if l != "" else fallback
	var out: Array = []
	if UITheme.controls_scheme() == "classique":
		out.append([k.call("abattre", "Z") + " / ↑", "Abattre"])
		out.append([k.call("lofer", "S") + " / ↓", "Lofer"])
		out.append([k.call("border", "D") + " / →", "Border"])
		out.append([k.call("deborder", "Q") + " / ←", "Choquer"])
	else:
		out.append([k.call("border", "Z") + " / ↑", "Border"])
		out.append([k.call("deborder", "S") + " / ↓", "Choquer"])
		out.append([k.call("gauche", "Q") + " / ←", "Tourner à gauche"])
		out.append([k.call("droite", "D") + " / →", "Tourner à droite"])
	out.append([k.call("saut", "Espace"), "Saut (maintenir)"])
	out.append([k.call("manoeuvre", "E"), "Virement / jibe"])
	out.append([k.call("pomper", "A"), "Pomper"])
	out.append([k.call("harnais", "F"), "Harnais"])
	out.append([k.call("figure", "G"), "Figure freestyle"])
	out.append([k.call("vue", "C"), "Vue"])
	out.append([k.call("filmer", "B"), "Filmer (B lance, B arrête)"])
	out.append([k.call("derriere", "V"), "Regarder derrière"])
	out.append([k.call("carte", "M"), "Carte"])
	out.append([k.call("recommencer", "R"), "Recommencer"])
	out.append([k.call("debug", "F3"), "Menu debug"])
	out.append([k.call("pause", "Échap"), "Pause"])
	return out

const SCHEMES := [
	["fleches", "Flèches", "Haut et bas : border et choquer. Gauche et droite : tourner la planche."],
	["classique", "Classique", "Haut et bas : abattre et lofer. Gauche et droite : choquer et border."],
]

# [clé, libellé, min, max, pas]
const SLIDERS := [
	["wind_kts", "Vent moyen", 6.0, 40.0, 1.0],
	["wind_from_deg", "Direction du vent", 0.0, 359.0, 1.0],
	["gust_pct", "Rafales", 0.0, 60.0, 1.0],
	["swell_m", "Houle", 0.0, 3.0, 0.1],
	["mouse_sens", "Sensibilité de la souris", 0.05, 1.0, 0.01],
]

var _page: int = Page.NONE
var _back_page: int = Page.MAIN
var _s := 1.0
var _built_h := -1.0

var _main_box: Control
var _pause_box: Control
var _settings_box: Control
var _controls_box: Control
var _modes_box: Control
var _maps_box: Control
var _map_cards: Array = []
var _races_box: Control
var _free_box: Control
var _tuto_box: Control
var _records_box: Control      # page DÉFIS ET RECORDS (records_page.gd)
var _pause_daily: Control      # défis du jour en haut à droite de la pause
var race_format := "classic"
var _cards: Array = []
var _sliders: Dictionary = {}       # clé -> HSlider
var _values: Dictionary = {}        # clé -> Label
var _chip: ColorRect
var _dragging: Dictionary = {}
var _meteo_ob: OptionButton
var _meteo_auto: CheckButton
var _fps_cb: CheckButton
var _music_cb: CheckButton
var _sound_cb: CheckButton

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	resized.connect(_on_resized)
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)
	_build()

# --- API (contrat) -------------------------------------------------------

func show_main() -> void:
	_show(Page.MAIN)

func show_pause() -> void:
	UI_SFX.play("open")
	if _pause_tag != null:
		_pause_tag.text = _session_name()
	_refresh_pause_daily()
	_show(Page.PAUSE)

var _pause_tag: Label

## Nom de la session en cours, affiché au-dessus de PAUSE (format de course, discipline, défi).
func _session_name() -> String:
	var m := _main()
	if m == null:
		return Terrain.map_name().to_upper()
	if m.get("storm"):
		return "STORM CHALLENGE"
	var tu: Object = m.get("tuto")
	if tu != null and tu.get("active"):
		return "TUTORIEL"
	var d: Object = m.get("disc")
	if d != null and d.has_method("is_active") and d.call("is_active"):
		return str(Disciplines.TITLES.get(str(d.get("id")), "")).to_upper()
	if str(m.get("mode")) == "race":
		for r in RACES:
			if r[0] == race_format:
				return "RACE  ·  " + str(r[1])
		return "RACE"
	return "FREE  ·  " + Terrain.map_name().to_upper()

func hide_all() -> void:
	_page = Page.NONE
	visible = false

func is_open() -> bool:
	return visible

# --- Construction -----------------------------------------------------------

func _on_resized() -> void:
	if absf(size.y - _built_h) > 1.0 and is_inside_tree():
		_build()
		_apply_page()

func _build() -> void:
	for c in get_children():
		c.queue_free()
	_sliders.clear()
	_values.clear()
	_s = UITheme.ui_scale(self)
	_built_h = size.y
	theme = UITheme.make(_s)
	# boutons sans bordure, dégradé léger, principal / focus en bleu électrique
	SetupPanel.style_buttons(theme, _s, ["BigButton", "AccentButton"])
	SetupPanel.style_sliders(theme, _s)

	_main_box = _make_main()
	_pause_box = _make_pause()
	_settings_box = _make_settings()
	_controls_box = _make_controls()
	_modes_box = _make_modes()
	_races_box = _make_races()
	_free_box = _make_free()
	_maps_box = _make_maps()
	_tuto_box = _make_tuto()
	_records_box = RecordsPage.new()
	_records_box.back.connect(func() -> void: _show(Page.MAIN))
	_pause_daily = _make_pause_daily()
	for b in [_main_box, _pause_box, _settings_box, _controls_box, _modes_box, _races_box, _free_box, _records_box, _pause_daily, _tuto_box, _maps_box]:
		add_child(b)
		b.visible = false
	_records_box.build(_s)
	# tous les boutons en MAJUSCULES, gras
	SetupPanel.upper_buttons(self)
	queue_redraw()

func _p(v: float) -> float:
	return v * _s

func _left_column(width: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.anchor_left = 0.0
	v.anchor_right = 0.0
	v.anchor_top = 0.5
	v.anchor_bottom = 0.5
	v.offset_left = _p(110)
	v.offset_right = _p(110) + width
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_top = -_p(300)
	v.offset_bottom = _p(300)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(12)))
	return v

func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _p(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _rule(w: float, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(_p(w), maxf(1.0, _p(2)))
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _button(text: String, cb: Callable, variation: String = "BigButton") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(_p(340), _p(54))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(cb)
	return b

func _make_main() -> Control:
	# Menu en trois temps : on navigue (l'action principale d'abord), on prépare sa session,
	# puis les réglages du jeu. Une seule action mise en avant : partir naviguer.
	var v := _left_column(_p(620))
	# logo du jeu (WIND / RUSH, texte seul), calé au ras de la colonne des boutons
	var logo := TextureRect.new()
	var ltex: Texture2D = load("res://assets/ui/logo_windrush.png")
	logo.texture = ltex
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	var lh := _p(230)
	logo.custom_minimum_size = Vector2(lh * float(ltex.get_width()) / float(ltex.get_height()), lh)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(logo)
	v.add_child(_spacer(26))
	# boutons de la largeur du logo : rien ne dépasse à droite
	var bw := logo.custom_minimum_size.x
	for b in [_button("Jouer", _open_maps, "AccentButton"), _spacer(10), _button("Tutoriel", _start_tuto), _button("Défis et records", func() -> void: _show(Page.RECORDS)), _button("Réglages", _open_settings), _button("Quitter", _quit)]:
		if b is Button:
			(b as Button).custom_minimum_size.x = minf(bw, _p(340))
		v.add_child(b)
	return v

## Les modes, sur la même map pour l'instant : [action, titre, logo, description, aperçu].
## action = signal du menu, page ("races", "free") ou "disc:<id>" pour une discipline.
## remi 11 déc. 9h18 : trois modes seulement, FREE, RACE et STORM (vitesse rangée dans RACE ;
## la manche vague et freestyle reste dans le code mais n'est plus proposée).
const MODE_ROWS := [
	["", [
		["free", "FREE", "", "Balade libre, sans chrono ni bouées. Choisissez la météo ou laissez le hasard.", "res://assets/ui/preview_free.jpg"],
		["races", "RACE", "", "Régate classique, Downwind Slalom, Figure 8 Slalom ou vitesse en ligne droite, contre les autres planchistes.", "res://assets/ui/preview_race.jpg"],
		["start_storm", "STORM CHALLENGE", "res://assets/ui/storm_challenge_logo.png", "Énorme tempête au ras des côtes : 3 minutes pour marquer un max de points en figures dans les vagues.", "res://assets/ui/preview_storm.jpg"],
	]],
]
const MAP_NAME := "Baie du Phare"
## Formats de course : [format, titre, schéma, description].
const RACES := [
	["classic", "CLASSIQUE", "classic", "Une bouée au vent, une porte sous le vent : on remonte en tirant des bords, on redescend au portant. Deux tours."],
	["downwind", "DOWNWIND SLALOM", "downwind", "Bouées en zigzag qui descendent sous le vent : un jibe à chaque bouée, au planing."],
	["fig8", "FIGURE 8 SLALOM", "fig8", "Deux bouées en travers du vent : deux tours en huit, un jibe autour de chacune."],
	["speed", "VITESSE", "", "Ligne droite de 500 m sur eau plate, au largue : vitesse moyenne, pointe et records."],
]

## Choix du format de course : mêmes vignettes, schéma du parcours dessiné sur l'aperçu.
func _make_races() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(10)))
	root.add_child(v)
	var rtag := _label("RACE  ·  " + Terrain.map_name().to_upper(), "AccentLabel")
	rtag.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(rtag)
	v.add_child(_label("CHOISIR UN FORMAT", "HeaderLabel"))
	v.add_child(_spacer(18))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(18)))
	v.add_child(row)
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(560), vp.y * 0.56)
	var cw := minf(ch * 0.82, (vp.x - _p(220) - _p(54)) / float(RACES.size()))
	_race_cards.clear()
	for r in RACES:
		var c := ModeCard.new()
		c.title = r[1]
		c.subtitle = "Race"
		c.detail = r[3]
		c.diagram = r[2]
		var pv := "res://assets/ui/preview_speed.jpg" if r[0] == "speed" else "res://assets/ui/preview_race.jpg"
		if ResourceLoader.exists(pv):
			c.preview = load(pv)
		c.custom_minimum_size = Vector2(cw, ch)
		if r[0] == "speed":
			c.chosen.connect(_emit.bind("disc:speed"))
		else:
			c.chosen.connect(_start_race_format.bind(str(r[0])))
		row.add_child(c)
		_race_cards.append(c)
	v.add_child(_spacer(18))
	_opponents_row(v, cw * float(RACES.size()) + _p(54))
	v.add_child(_spacer(18))
	v.add_child(_button("Retour", func() -> void: _show(Page.MODES)))
	return root

var _race_cards: Array = []

const OPPONENTS := [[0, "Aucun"], [1, "Facile"], [2, "Moyen"], [3, "Difficile"]]

## Adversaires IA de la course : aucun, facile, moyen, difficile (clé Settings.q "ai_race").
func _opponents_row(v: VBoxContainer, width: float) -> void:
	v.add_child(_label("ADVERSAIRES", "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	sh.custom_minimum_size = Vector2(minf(width, _p(720)), 0)
	sh.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var grp := ButtonGroup.new()
	var cur := int(UITheme.qget("ai_race", 2))
	for o in OPPONENTS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = o[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.set_pressed_no_signal(cur == int(o[0]))
		b.pressed.connect(func() -> void: UITheme.sset("ai_race", int(o[0])))
		_white_toggle(b)
		sh.add_child(b)
	v.add_child(sh)

## LIBRE (remi 22h05) : choix de la météo avant de partir. « Aléatoire » = tirage 18-30 nds.
func _make_free() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(10)))
	root.add_child(v)
	var tag := _label("FREE  ·  " + Terrain.map_name().to_upper(), "AccentLabel")
	tag.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(tag)
	v.add_child(_label("CHOISIR LA MÉTÉO", "HeaderLabel"))
	v.add_child(_spacer(18))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", roundi(_p(8)))
	grid.add_theme_constant_override("v_separation", roundi(_p(8)))
	grid.custom_minimum_size = Vector2(_p(760), 0)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(grid)
	var grp := ButtonGroup.new()
	var custom := bool(UITheme.sget("meteo_custom", false))
	var cur := int(UITheme.sget("meteo", 4))
	var opts: Array = [[-1, "Aléatoire · 18 à 30 nds"]]
	var levels := UITheme.weather_levels()
	for i in levels.size():
		opts.append([i, UITheme.weather_line(levels[i])])
	for o in opts:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = str(o[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		var lv := int(o[0])
		b.set_pressed_no_signal((lv < 0 and not custom) or (custom and lv == cur))
		b.pressed.connect(func() -> void:
			if lv < 0:
				UITheme.sset("meteo_custom", false)
			else:
				UITheme.sset("meteo_custom", true)
				UITheme.sset("meteo", lv))
		_white_toggle(b)
		grid.add_child(b)
	v.add_child(_spacer(18))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", roundi(_p(10)))
	acts.add_child(_button("Retour", func() -> void: _show(Page.MODES)))
	acts.add_child(_button("Continuer", _emit.bind("start_free"), "AccentButton"))
	v.add_child(acts)
	return root

func _start_race_format(fmt: String) -> void:
	race_format = fmt
	_emit("start_race")

## Choix de la map : deux rangées de vignettes en parallélogrammes penchés, aperçu dedans.
func _make_modes() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	var mtag := _label(Terrain.map_name().to_upper(), "AccentLabel")
	mtag.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	v.add_child(mtag)
	v.add_child(_label("CHOISIR UN MODE", "HeaderLabel"))
	v.add_child(_spacer(8))
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(520), vp.y * 0.5)
	var cw := minf(ch * 0.82, (vp.x - _p(220) - _p(36)) / 3.0)
	_cards.clear()
	for r in MODE_ROWS:
		if str(r[0]) != "":
			var cap := _label(str(r[0]), "HeaderLabel")
			cap.modulate = Color(1, 1, 1, 0.7)
			v.add_child(cap)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(_p(18)))
		v.add_child(row)
		for m in r[1]:
			var c := ModeCard.new()
			c.title = m[1]
			c.subtitle = Terrain.map_name()
			c.detail = m[3]
			if str(m[2]) != "" and ResourceLoader.exists(m[2]):
				c.logo = load(m[2])
			if ResourceLoader.exists(m[4]):
				c.preview = load(m[4])
			c.custom_minimum_size = Vector2(cw, ch)
			if m[0] == "races":
				c.chosen.connect(func() -> void: _show(Page.RACES))
			elif m[0] == "free":
				c.chosen.connect(func() -> void: _show(Page.FREE))
			else:
				c.chosen.connect(_emit.bind(m[0]))
			row.add_child(c)
			_cards.append(c)
		v.add_child(_spacer(10))
	v.add_child(_spacer(8))
	v.add_child(_button("Retour", func() -> void: _show(Page.MAPS)))
	return root

func _open_modes() -> void:
	# premier lancement : on propose d'abord le tutoriel (une seule fois)
	if not TutorialScript.seen():
		_show(Page.TUTO)
		return
	_show(Page.MODES)

## Les maps : [id, titre, description, aperçu].
const MAPS := [
	["frenetrat", "FRÉNÉTRAT", "Côte normande : falaises de craie, récifs, phare et houle du large qui déferle au bord.", "res://assets/ui/preview_free.jpg"],
	["dakala", "DAKALA", "Désert et lagon turquoise : eau plate à clapot court dans la baie, mer formée au large, dune et mesas.", "res://assets/ui/preview_dakala.jpg"],
	["hookoka", "HOOKOKA", "Spot tropical, niveau difficile : grosse houle qui casse sur le récif, criques de lave noire, montagne au loin.", "res://assets/ui/preview_hookoka.jpg"],
]

func _open_maps() -> void:
	_show(Page.MAPS)

## Choix de la map : une grande vignette par map. Changer de map recharge la scène (relief, mer, carte).
func _make_maps() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	v.add_child(_label("CHOISIR UNE MAP", "HeaderLabel"))
	v.add_child(_spacer(8))
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(520), vp.y * 0.5)
	var cw := minf(ch * 1.15, (vp.x - _p(220) - _p(18) * (MAPS.size() - 1)) / float(MAPS.size()))
	_map_cards.clear()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(18)))
	v.add_child(row)
	for m in MAPS:
		var c := ModeCard.new()
		c.title = m[1]
		c.subtitle = "MAP ACTUELLE" if str(m[0]) == Terrain.map_id else ""
		c.detail = m[2]
		if ResourceLoader.exists(m[3]):
			c.preview = load(m[3])
		c.custom_minimum_size = Vector2(cw, ch)
		c.chosen.connect(_pick_map.bind(str(m[0])))
		row.add_child(c)
		_map_cards.append(c)
	v.add_child(_spacer(18))
	v.add_child(_button("Retour", func() -> void: _show(Page.MAIN)))
	return root

func _pick_map(id: String) -> void:
	var m := _main()
	if id == Terrain.map_id or m == null or not m.has_method("switch_map"):
		_open_modes()
		return
	m.call("switch_map", id)

## Proposition du tutoriel au premier « Jouer » : même colonne sobre que l'accueil.
func _make_tuto() -> Control:
	var v := _left_column(_p(620))
	v.add_child(_label("PREMIÈRE SORTIE ?", "HeaderLabel"))
	v.add_child(_spacer(6))
	var l := _label("Un tutoriel de quelques minutes pour apprendre les bases : waterstart, planing, harnais, jibe, virement et saut. Vous pourrez le relancer depuis l'accueil.")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(_p(560), 0)
	l.modulate = Color(1, 1, 1, 0.85)
	v.add_child(l)
	v.add_child(_spacer(18))
	v.add_child(_button("Lancer le tutoriel", _start_tuto, "AccentButton"))
	v.add_child(_button("Plus tard", func() -> void:
		TutorialScript.mark("declined")
		_show(Page.MODES)))
	return v

func _start_tuto() -> void:
	var m := _main()
	if m == null or not m.has_method("start_tutorial"):
		return
	ScreenTransition.run(func() -> void:
		hide_all()
		m.call("start_tutorial"))


func _make_pause() -> Control:
	var v := _left_column(_p(520))
	_pause_tag = _label(_session_name(), "AccentLabel")
	_pause_tag.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	v.add_child(_pause_tag)
	v.add_child(_label("PAUSE", "TitleLabel"))
	v.add_child(_spacer(18))
	v.add_child(_button("Reprendre", _emit.bind("resume"), "AccentButton"))
	v.add_child(_button("Recommencer", _restart))
	v.add_child(_button("Mode photo", _emit.bind("open_photo")))
	v.add_child(_button("Matériel", _emit.bind("open_setup")))
	v.add_child(_button("Réglages", _open_settings))
	v.add_child(_button("Menu principal", _emit.bind("quit_to_menu")))
	return v

## Défis du jour en haut à droite de la pause (progression de la journée).
func _make_pause_daily() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root

func _refresh_pause_daily() -> void:
	if _pause_daily == null:
		return
	for c in _pause_daily.get_children():
		c.queue_free()
	var d := RecordsPage.make_daily(_s, true)
	d.anchor_left = 1.0
	d.anchor_right = 1.0
	d.offset_left = -_p(110) - _p(420)
	d.offset_right = -_p(110)
	d.offset_top = _p(90)
	_pause_daily.add_child(d)

func _make_settings() -> Control:
	# Même langage que l'écran Matériel : pas de panneau ni de contour, dégradé léger (dans _draw),
	# tout en blanc, police du titre, deux colonnes, pas de défilement ni de textes d'aide.
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := UITheme.make(_s)
	SetupPanel._whiten(th, _s)
	_whiten_menu(th, _s)
	root.theme = th
	var v := VBoxContainer.new()
	v.anchor_right = 0.0
	v.anchor_bottom = 1.0
	v.offset_left = _p(110)
	v.offset_right = _p(110) + minf(_p(1040), get_viewport_rect().size.x * 0.62 if is_inside_tree() else _p(1040))
	v.offset_top = _p(56)
	v.offset_bottom = -_p(48)
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	v.add_child(_label("RÉGLAGES", "HeaderLabel"))
	v.add_child(_spacer(14))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", roundi(_p(72)))
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", roundi(_p(7)))
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", roundi(_p(7)))
	cols.add_child(right)

	left.add_child(_label("CONDITIONS", "SubHeader"))
	left.add_child(_spacer(4))
	_make_weather(left)
	left.add_child(_spacer(6))
	right.add_child(_label("COMMANDES", "SubHeader"))
	right.add_child(_spacer(4))
	_chip = null
	for sd in SLIDERS:
		var key: String = sd[0]
		var col: VBoxContainer = right if key == "mouse_sens" else left
		var head := HBoxContainer.new()
		var lab := _label(str(sd[1]).to_upper(), "CapsLabel")
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(lab)
		var val := _label("", "ValueLabel")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.custom_minimum_size = Vector2(_p(110), 0)
		head.add_child(val)
		var sl := HSlider.new()
		sl.min_value = sd[2]
		sl.max_value = sd[3]
		sl.step = sd[4]
		sl.custom_minimum_size = Vector2(0, _p(24))
		sl.focus_mode = Control.FOCUS_ALL
		sl.value_changed.connect(_on_slider.bind(key))
		sl.drag_started.connect(func() -> void: _dragging[key] = true)
		sl.drag_ended.connect(_on_drag_end.bind(key))
		if key == "mouse_sens":
			_scheme_row(right)
			right.add_child(_spacer(8))
		col.add_child(head)
		col.add_child(sl)
		col.add_child(_spacer(4))
		_sliders[key] = sl
		_values[key] = val
	right.add_child(_spacer(8))
	right.add_child(_label("IMAGE", "CapsLabel"))
	_fps_cb = CheckButton.new()
	_fps_cb.text = "Afficher les FPS"
	_fps_cb.button_pressed = bool(UITheme.qget("show_fps", true))
	_fps_cb.toggled.connect(func(on: bool) -> void: UITheme.sset("show_fps", on))
	right.add_child(_fps_cb)
	right.add_child(_spacer(8))
	right.add_child(_label("SON", "CapsLabel"))
	_music_cb = CheckButton.new()
	_music_cb.text = "Musique"
	_music_cb.button_pressed = bool(UITheme.sget("music_on", true))
	_music_cb.toggled.connect(func(on: bool) -> void: UITheme.sset("music_on", on))
	right.add_child(_music_cb)
	_sound_cb = CheckButton.new()
	_sound_cb.text = "Sons du jeu"
	_sound_cb.button_pressed = bool(UITheme.sget("sound_on", true))
	_sound_cb.toggled.connect(func(on: bool) -> void: UITheme.sset("sound_on", on))
	right.add_child(_sound_cb)
	right.add_child(_spacer(8))
	right.add_child(_label("AUTRES PLANCHISTES", "CapsLabel"))
	var ai_cb := CheckButton.new()
	ai_cb.text = "Planchistes IA en balade libre"
	ai_cb.button_pressed = bool(UITheme.qget("ai_free", true))
	ai_cb.toggled.connect(func(on: bool) -> void: UITheme.sset("ai_free", on))
	right.add_child(ai_cb)
	_lang_row(right)
	var back := _button("Retour", _close_settings)
	v.add_child(back)
	return root

## Choix de la langue (Français / English), sauvegardé dans les réglages (clé "lang").
func _lang_row(v: VBoxContainer) -> void:
	v.add_child(_spacer(8))
	v.add_child(_label("LANGUE", "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var cur := str(UITheme.sget("lang", "fr"))
	for lg in [["fr", "Français"], ["en", "English"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = lg[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.set_pressed_no_signal(cur == lg[0])
		b.pressed.connect(func() -> void:
			if str(UITheme.sget("lang", "fr")) != lg[0]:
				UITheme.sset("lang", lg[0]))
		_white_toggle(b)
		sh.add_child(b)
	v.add_child(sh)

## Choix du schéma de commandes (deux boutons, sans texte d'aide).
func _scheme_row(v: VBoxContainer) -> void:
	v.add_child(_label("SCHÉMA DE TOUCHES", "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var cur := UITheme.controls_scheme()
	for sc in SCHEMES:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = sc[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.set_pressed_no_signal(cur == sc[0])
		b.pressed.connect(func() -> void:
			if UITheme.controls_scheme() != sc[0]:
				UITheme.sset("controls", sc[0]))
		_white_toggle(b)
		sh.add_child(b)
	v.add_child(sh)

## Bouton à bascule (choix exclusif) : sélection en blanc, comme le reste de l'UI, sans rouge.
func _white_toggle(b: Button) -> void:
	var sc := _s
	var n := SetupPanel._GradBox.make(Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.02), sc, 16.0, 8.0)
	var h := SetupPanel._GradBox.make(Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.06), sc, 16.0, 8.0)
	var on := SetupPanel._GradBox.make(Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.14), sc, 16.0, 8.0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)

## Listes déroulantes et interrupteurs en blanc, angles vifs (en plus de SetupPanel._whiten).
static func _whiten_menu(t: Theme, s: float) -> void:
	var title := UITheme.font_num()
	# sans bordure : dégradé léger, un peu plus clair au survol et au focus
	var n := SetupPanel._GradBox.make(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.03), s, 16.0, 8.0)
	var h := SetupPanel._GradBox.make(Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.08), s, 16.0, 8.0)
	var f := SetupPanel._GradBox.make(Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), s, 16.0, 8.0)
	for typ in ["OptionButton", "CheckButton"]:
		t.set_stylebox("normal", typ, n)
		t.set_stylebox("disabled", typ, n)
		t.set_stylebox("hover", typ, h)
		t.set_stylebox("pressed", typ, h)
		t.set_stylebox("hover_pressed", typ, h)
		t.set_stylebox("focus", typ, f)
		t.set_font("font", typ, title)
		t.set_font_size("font_size", typ, UITheme.px(20, s))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, typ, Color.WHITE)
	var pm := StyleBoxFlat.new()
	pm.bg_color = Color(0.03, 0.04, 0.06, 0.96)
	pm.set_content_margin_all(6.0 * s)
	t.set_stylebox("panel", "PopupMenu", pm)
	var ph := StyleBoxFlat.new()
	ph.bg_color = Color(1, 1, 1, 0.16)
	t.set_stylebox("hover", "PopupMenu", ph)
	t.set_font("font", "PopupMenu", title)
	t.set_color("font_color", "PopupMenu", Color.WHITE)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	SetupPanel.style_sliders(t, s)

## Section météo : niveau de 0 à 8 et option « évolutive ».
func _make_weather(v: VBoxContainer) -> void:
	var levels := UITheme.weather_levels()
	if levels.is_empty():
		return
	v.add_child(_label("CIEL", "CapsLabel"))
	var ciel_ob := OptionButton.new()
	for i in 4:
		ciel_ob.add_item(["Selon le vent", "Beau temps", "Temps moyen", "Mauvais temps"][i], i)
	ciel_ob.custom_minimum_size = Vector2(0, _p(40))
	ciel_ob.select(clampi(int(UITheme.sget("ciel", 0)), 0, 3))
	ciel_ob.item_selected.connect(func(i: int) -> void: UITheme.sset("ciel", i))
	v.add_child(ciel_ob)
	v.add_child(_spacer(4))
	# moment de la journée (lever, coucher...) : soleil, couleurs du ciel et des nuages
	v.add_child(_label("MOMENT DE LA JOURNÉE", "CapsLabel"))
	var mom_ob := OptionButton.new()
	var moms := ["Après-midi", "Lever du soleil", "Matin", "Midi", "Coucher du soleil", "Heure bleue"]
	for i in moms.size():
		mom_ob.add_item(moms[i], i)
	mom_ob.custom_minimum_size = Vector2(0, _p(40))
	mom_ob.select(clampi(int(UITheme.sget("moment", 0)), 0, moms.size() - 1))
	mom_ob.item_selected.connect(func(i: int) -> void: UITheme.sset("moment", i))
	v.add_child(mom_ob)
	v.add_child(_spacer(4))
	v.add_child(_label("MÉTÉO", "CapsLabel"))
	_meteo_ob = OptionButton.new()
	for i in levels.size():
		_meteo_ob.add_item(UITheme.weather_line(levels[i]), i)
	_meteo_ob.custom_minimum_size = Vector2(0, _p(40))
	_meteo_ob.select(clampi(int(UITheme.sget("meteo", 4)), 0, levels.size() - 1))
	_meteo_ob.item_selected.connect(func(i: int) -> void:
		UITheme.sset("meteo_custom", true)
		UITheme.sset("meteo", i))
	v.add_child(_meteo_ob)
	_meteo_auto = CheckButton.new()
	_meteo_auto.text = "Évolutive"
	_meteo_auto.button_pressed = bool(UITheme.sget("meteo_auto", true))
	_meteo_auto.toggled.connect(func(on: bool) -> void: UITheme.sset("meteo_auto", on))
	v.add_child(_meteo_auto)

func _make_controls() -> Control:
	# Commandes de la pause (remi 17h27) : même dessin que l'aide des touches en jeu (hud.gd,
	# _draw_hints) : touche dans un parallélogramme blanc, libellé en capitales à gauche,
	# en bas à droite.
	var c := _KeyHints.new()
	c.rows = _controls_list()
	c.s = _s
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## Aide des touches dessinée comme dans le HUD (parallélogrammes, Barlow, capitales).
class _KeyHints extends Control:
	const SHADE := Color(0.0, 0.03, 0.08, 0.62)
	var rows: Array = []
	var s := 1.0

	func _p(v: float) -> float:
		return v * s

	func _fs(v: float) -> int:
		return maxi(9, roundi(v * s * 1.2))

	func _txt(pos: Vector2, text: String, sz: float, col: Color, align: int) -> void:
		var f: Font = UITheme.font_hud()
		text = tr(text).to_upper()
		var fs := _fs(sz)
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := pos.x - (w * 0.5 if align == 0 else (w if align > 0 else 0.0))
		draw_string_outline(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(_p(3))), Color(SHADE, SHADE.a * col.a))
		draw_string(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _draw() -> void:
		var a := 0.8
		var x := size.x - _p(64)
		var row := _p(24)
		var y := size.y - _p(56) - row * float(rows.size() - 1)
		var sk := _p(4)
		_txt(Vector2(x, y - row * 1.3), "Commandes", 11, Color(1, 1, 1, 0.6 * a), 1)
		for h in rows:
			var key := str(h[0])
			var kw := UITheme.font_hud().get_string_size(tr(key).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12)).x + _p(14)
			var x1 := x
			var x0 := x - kw
			var y0 := y - _p(14)
			var y1 := y + _p(5)
			var box := PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1), Vector2(x0 + sk, y0)])
			draw_polyline(box, Color(1, 1, 1, 0.5 * a), maxf(1.0, _p(1.0)), true)
			_txt(Vector2((x0 + x1) * 0.5, y), key, 12, Color(1, 1, 1, 0.9 * a), 0)
			_txt(Vector2(x0 - _p(10), y), str(h[1]), 13, Color(1, 1, 1, 0.75 * a), 1)
			y += row

func _on_setting_changed(key: String) -> void:
	# Le schéma de commandes change les touches affichées : on reconstruit.
	if key == "controls" and is_inside_tree():
		_build()
		_apply_page()
		return
	if not visible or _page != Page.SETTINGS:
		return
	# La météo change le vent, les rafales et la houle : on resynchronise l'affichage.
	if key in ["meteo", "meteo_auto", "show_fps"] or _sliders.has(key):
		_sync_sliders()

# --- Pages -------------------------------------------------------------------

func _show(p: int) -> void:
	# changement de page : transition commune (légère), puis les éléments glissent en décalé
	ScreenTransition.run(_show_now.bind(p), {"light": true})

func _show_now(p: int) -> void:
	_page = p
	if p != Page.SETTINGS:
		_back_page = p
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_page()
	if p == Page.RECORDS:
		_records_box.refresh()
	var box: Control = {Page.MAIN: _main_box, Page.PAUSE: _pause_box, Page.SETTINGS: _settings_box, Page.MODES: _modes_box, Page.TUTO: _tuto_box, Page.MAPS: _maps_box}.get(p, null)
	if box != null:
		ScreenTransition.stagger(box.get_children())

func _apply_page() -> void:
	if _main_box == null:
		return
	_main_box.visible = _page == Page.MAIN
	_pause_box.visible = _page == Page.PAUSE
	_settings_box.visible = _page == Page.SETTINGS
	_modes_box.visible = _page == Page.MODES
	_races_box.visible = _page == Page.RACES
	_free_box.visible = _page == Page.FREE
	_maps_box.visible = _page == Page.MAPS
	_tuto_box.visible = _page == Page.TUTO
	_controls_box.visible = _page == Page.PAUSE
	_records_box.visible = _page == Page.RECORDS
	_pause_daily.visible = _page == Page.PAUSE
	queue_redraw()
	var first: Control = null
	match _page:
		Page.MAIN:
			first = _first_button(_main_box)
		Page.TUTO:
			first = _first_button(_tuto_box)
		Page.PAUSE:
			first = _first_button(_pause_box)
		Page.FREE:
			pass
		Page.RECORDS:
			first = _records_box.first_button()
		Page.MODES, Page.RACES, Page.MAPS:
			# aucune vignette sélectionnée par défaut : le focus part seulement au clavier
			var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
			if fo != null:
				fo.release_focus()
		Page.SETTINGS:
			_sync_sliders()
			first = _sliders.get("wind_kts")
	if first != null:
		first.call_deferred("grab_focus")

func _first_button(box: Control) -> Control:
	for c in box.get_children():
		if c is Button:
			return c
	return null

func _open_settings() -> void:
	_show(Page.SETTINGS)

func _close_settings() -> void:
	_show(_back_page)

func _emit(sig: String) -> void:
	# lancer une map : on passe d'abord par l'écran Matériel (prévisions, poids, voile)
	if sig in ["start_free", "start_race", "start_storm"] or sig.begins_with("disc:"):
		var lm := _main()
		if lm != null and lm.has_method("open_launch"):
			ScreenTransition.run(_launch_now.bind(lm, sig))
			return
	# disciplines (vitesse, vague, freestyle) : lancées directement sur main
	if sig.begins_with("disc:"):
		var m := _main()
		if m != null and m.has_method("start_discipline"):
			ScreenTransition.run(_start_disc_now.bind(m, sig.substr(5)))
		return
	# Les prévisions et le lancement de session prennent la main : le menu s'efface.
	if sig == "resume":
		UI_SFX.play("close")
	if sig == "open_forecast":
		# la carte a sa propre ouverture (même balayage)
		_emit_now(sig)
		return
	ScreenTransition.run(_emit_now.bind(sig), {"light": sig == "resume"})

func _emit_now(sig: String) -> void:
	if sig in ["start_free", "start_race", "start_storm", "resume", "restart", "open_forecast", "open_setup"]:
		hide_all()
	emit_signal(sig)

func _launch_now(m: Node, sig: String) -> void:
	hide_all()
	m.call("open_launch", sig)

func _start_disc_now(m: Node, id: String) -> void:
	hide_all()
	if "paused" in m:
		m.set("paused", false)
	m.call("start_discipline", id)

## Nœud principal (main.gd), trouvé en remontant les parents : on n'en dépend pas en dur.
func _main() -> Node:
	var n := get_parent()
	while n != null:
		if n.has_method("start_nazare") or n.has_method("start_free"):
			return n
		n = n.get_parent()
	return null

func _main_has(method: String) -> bool:
	var m := _main()
	return m != null and m.has_method(method)

## Mode Nazaré : lancé directement sur main (pas de signal dans le contrat).
func _start_nazare() -> void:
	var m := _main()
	if m == null or not m.has_method("start_nazare"):
		return
	ScreenTransition.run(_start_nazare_now.bind(m))

func _start_nazare_now(m: Node) -> void:
	hide_all()
	if "paused" in m:
		m.set("paused", false)
	m.call("start_nazare")

## Recommencer : relance la houle géante si la session en cours est en mode Nazaré.
func _restart() -> void:
	var m := _main()
	if m != null and m.get("nazare") == true and m.has_method("start_nazare"):
		_start_nazare()
	else:
		_emit("restart")

func _quit() -> void:
	get_tree().quit()

func _input(e: InputEvent) -> void:
	if not visible:
		return
	# pages de vignettes sans sélection par défaut : la première flèche sélectionne la première
	if (_page == Page.MODES or _page == Page.RACES or _page == Page.MAPS) and get_viewport().gui_get_focus_owner() == null:
		for a in ["ui_left", "ui_right", "ui_up", "ui_down", "ui_accept"]:
			if e.is_action_pressed(a):
				var list: Array = _cards if _page == Page.MODES else (_map_cards if _page == Page.MAPS else _race_cards)
				if not list.is_empty():
					(list[0] as Control).grab_focus()
					get_viewport().set_input_as_handled()
				return
	var esc := e.is_action_pressed("ui_cancel") or (InputMap.has_action("pause") and e.is_action_pressed("pause"))
	if not esc or e.is_echo():
		return
	if _page in [Page.SETTINGS, Page.MODES, Page.RACES, Page.FREE, Page.RECORDS, Page.TUTO, Page.MAPS]:
		UI_SFX.play("back")
	if _page == Page.SETTINGS:
		_close_settings()
		get_viewport().set_input_as_handled()
	elif _page == Page.MAPS or _page == Page.RECORDS or _page == Page.TUTO:
		_show(Page.MAIN)
		get_viewport().set_input_as_handled()
	elif _page == Page.MODES:
		_show(Page.MAPS)
		get_viewport().set_input_as_handled()
	elif _page == Page.RACES or _page == Page.FREE:
		_show(Page.MODES)
		get_viewport().set_input_as_handled()
	elif _page == Page.PAUSE:
		_emit("resume")
		get_viewport().set_input_as_handled()

# --- Curseurs ----------------------------------------------------------------

func _sync_sliders() -> void:
	if _meteo_ob != null and is_instance_valid(_meteo_ob):
		_meteo_ob.select(clampi(int(UITheme.sget("meteo", 4)), 0, _meteo_ob.item_count - 1))
	if _meteo_auto != null and is_instance_valid(_meteo_auto):
		_meteo_auto.set_pressed_no_signal(bool(UITheme.sget("meteo_auto", true)))
	if _fps_cb != null and is_instance_valid(_fps_cb):
		_fps_cb.set_pressed_no_signal(bool(UITheme.qget("show_fps", true)))
	if _music_cb != null and is_instance_valid(_music_cb):
		_music_cb.set_pressed_no_signal(bool(UITheme.sget("music_on", true)))
	if _sound_cb != null and is_instance_valid(_sound_cb):
		_sound_cb.set_pressed_no_signal(bool(UITheme.sget("sound_on", true)))
	for key in _sliders:
		var sl: HSlider = _sliders[key]
		sl.set_value_no_signal(float(UITheme.sget(key, sl.min_value)))
		_update_value_label(key, sl.value)

func _on_slider(v: float, key: String) -> void:
	_update_value_label(key, v)
	if not _dragging.get(key, false):
		UITheme.sset(key, v)

func _on_drag_end(changed: bool, key: String) -> void:
	_dragging[key] = false
	if changed:
		UITheme.sset(key, (_sliders[key] as HSlider).value)

func _update_value_label(key: String, v: float) -> void:
	var l: Label = _values.get(key)
	if l == null:
		return
	match key:
		"wind_kts":
			l.text = "%d nds" % roundi(v)
			if _chip != null:
				_chip.color = UITheme.wind_color(v)
		"wind_from_deg":
			l.text = "%d° %s" % [roundi(v), UITheme.cardinal(v)]
		"gust_pct":
			l.text = "%d %%" % roundi(v)
		"swell_m":
			l.text = UITheme.fr(v) + " m"
		"mouse_sens":
			l.text = UITheme.fr(v, 2)

# --- Fond --------------------------------------------------------------------

func _draw() -> void:
	var vp := size
	if _page == Page.SETTINGS:
		# dégradé sombre léger depuis la gauche, comme l'écran Matériel (vers la droite)
		var c0 := Color(0.0, 0.02, 0.05, 0.86)
		var c1 := Color(0.0, 0.02, 0.05, 0.1)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
			PackedColorArray([c0, c1, c1, c0]))
	elif _page == Page.MAIN:
		# Dégradé bleu nuit depuis la gauche : le monde reste visible à droite.
		var deep := Color(0.02, 0.045, 0.085, 0.94)
		var clear := Color(0.02, 0.045, 0.085, 0.25)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
			PackedColorArray([deep, clear, clear, deep]))
		# Houle stylisée : filets fins en bas d'écran
		for k in 5:
			var y := vp.y - _p(40) - k * _p(16)
			var pts := PackedVector2Array()
			var n := 48
			for i in n + 1:
				var x := vp.x * i / n
				pts.append(Vector2(x, y + sin(x / _p(90) + k * 1.3) * _p(4)))
			draw_polyline(pts, Color(UITheme.TURQ, 0.05 + 0.025 * k), maxf(1.0, _p(1.2)), true)
	elif _page != Page.NONE:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.025, 0.05, 0.6))
