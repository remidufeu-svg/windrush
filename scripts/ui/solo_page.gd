extends Control
## Page SOLO du menu (remi 25 déc.) : le mode, la course et le sport se choisissent sur un seul écran, en vignettes.
## Un choix impossible n'est jamais proposé : la course et le sport s'accordent tout seuls.
## Sert aussi à l'écran partagé (SplitScreen.want), ouvert depuis la page MULTIJOUEUR.
## Construite par menu.gd : SoloPage.new(), build(menu, scale). Pas de class_name : preload.

const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const SplitScreen := preload("res://scripts/game/split_screen.gd")

const SIDE := BackArrow.MARGIN            # marges et rangées, en pixels à 1080p
const ROW1_Y := 212.0
const ROW1_H := 312.0
const ROW2_Y := 588.0
const ROW2_H := 284.0
const GROUP_GAP := 44.0        # entre les courses et les sports
const FOIL := ["windfoil", "wingfoil"]

## Gardé quand la scène est rechargée ; le sport et la course sont dans GameMenu.sport et GameMenu.race_fmt.
static var mode := "races"

var menu: Control
var _s := 1.0
var _title: Label
var _lbl: Array[Label] = []
var _modes := {}
var _races := {}
var _sports := {}


func build(p_menu: Control, s: float) -> void:
	menu = p_menu
	_s = s
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = menu.call("_label", "", "HeaderLabel")
	BackArrow.place_title(_title, _s)
	add_child(_title)
	for i in 3:
		var l: Label = menu.call("_label", "", "CapsLabel")
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.add_theme_font_size_override("font_size", UITheme.px(17, _s))
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
		add_child(l)
		_lbl.append(l)
	for m in GameMenu.SPORT_MODES["windsurf"]:
		# TIDE BULL : le logo remplace le titre (remi 26 déc.)
		var c := _card("" if str(m[0]) == "disc:tidebull" else str(m[1]), "", 58.0)
		c.detail = str(GameMenu.MODE_TEXT[m[0]])
		c.chosen.connect(_pick_mode.bind(str(m[0])))
		if str(m[0]) == "disc:tidebull":
			c.focus_y = 0.42
			c.logo = load("res://assets/ui/cards/tidebull_logo.png")
		_modes[str(m[0])] = c
	for r in GameMenu.RACES:
		var c := _card(str(r[1]), "res://assets/ui/cards/%s.jpg" % ("race_foil" if r[0] == "foil" else r[0]), 28.0)
		c.diagram = str(r[2])
		c.chosen.connect(_pick_race.bind(str(r[0])))
		_races[str(r[0])] = c
	for sp in GameMenu.SPORTS:
		var c := _card(str(sp[1]), str(sp[3]), 68.0)
		c.focus_x = {"windsurf": 0.8, "windfoil": 0.56, "wingfoil": 0.8}.get(str(sp[0]), 0.5)   # le planchiste reste sur la carte étroite
		c.chosen.connect(_pick_sport.bind(str(sp[0])))
		_sports[str(sp[0])] = c
	for row in [_races.values(), _sports.values()]:
		for c: ModeCard in row:
			c.row_mates = row
	menu.call("_next_button", self, _launch)
	BackArrow.attach(self, _s, back)
	resized.connect(_layout)
	refresh()


func cards() -> Array:
	return _modes.values()


## Remet la page d'accord avec le sport, la course et le nombre de joueurs en cours.
func refresh() -> void:
	if _sports.is_empty():
		return
	_title.text = "ÉCRAN PARTAGÉ" if SplitScreen.want else "SOLO"
	_match_sport()
	_lbl[0].text = "1   " + tr("MODE")
	_lbl[1].text = "3   " + tr("PARCOURS")
	_lbl[2].text = "2   " + tr("SPORT")
	for m in _modes:
		_modes[m].selected = m == mode
		_modes[m].preview = _mode_image(m)
	for r in _races:
		_races[r].selected = r == GameMenu.race_fmt
		_races[r].visible = mode == "races"
	for sp in _sports:
		_sports[sp].selected = sp == GameMenu.sport
		_sports[sp].set_locked(mode == "disc:tidebull" and sp != "windsurf")
	for c in _modes.values() + _races.values() + _sports.values():
		c.queue_redraw()
	_layout()


func open() -> void:
	refresh()
	ScreenTransition.stagger(_modes.values() + _sports.values() + _races.values())


func back() -> void:
	menu.call("_show", GameMenu.Page.NET if SplitScreen.want else GameMenu.Page.MAIN)


# --- choix --------------------------------------------------------------------------------------
func _pick_mode(id: String) -> void:
	mode = id
	refresh()


func _pick_race(id: String) -> void:
	GameMenu.race_fmt = id
	if id == "foil" and not GameMenu.sport in FOIL:
		GameMenu.sport = "windfoil"
	elif id != "foil":
		GameMenu.sport = "windsurf"
	refresh()


## Le Foil Race se court en windfoil ou en wingfoil, les autres courses en planche à voile : le sport choisi l'emporte.
func _pick_sport(id: String) -> void:
	GameMenu.sport = id
	refresh()


func _match_sport() -> void:
	if mode == "disc:tidebull":
		GameMenu.sport = "windsurf"
	elif mode == "races":
		if GameMenu.sport in FOIL:
			GameMenu.race_fmt = "foil"
		elif GameMenu.race_fmt == "foil" or not _races.has(GameMenu.race_fmt):
			GameMenu.race_fmt = "downwind"


func _launch() -> void:
	match mode:
		"races":
			menu.call("_show", GameMenu.Page.RACES)
		"free":
			menu.call("_pick_map", Terrain.DEFAULT_MAP)
		_:
			menu.call("_launch_on", mode, GameMenu.FIXED_MAP)


# --- vignettes et mise en page --------------------------------------------------------------------
func _card(title: String, img: String, fs: float) -> ModeCard:
	var c := ModeCard.new()
	c.title = title
	c.title_size = fs
	c.flat_select = true
	c.blue_select = true
	c.show_image = true
	if img != "":
		c.preview = load(img)
	add_child(c)
	return c


## Photo du mode dans le sport choisi.
func _mode_image(id: String) -> Texture2D:
	for m in GameMenu.SPORT_MODES[GameMenu.sport]:
		if str(m[0]) == id:
			return load(str(m[3]))
	return load("res://assets/ui/cards/tidebull.jpg")


func _row(list: Array, x: float, y: float, w: float, h: float) -> void:
	var gap := GameMenu.CARD_GAP
	var cw := (w - gap * float(list.size() - 1)) / float(list.size())
	for i in list.size():
		var c: Control = list[i]
		var pos := Vector2(x + float(i) * (cw + gap), y) * _s
		c.size = Vector2(cw, h) * _s
		if c.has_meta("_st_to"):
			c.set_meta("_st_to", pos)
		c.position = pos


func _layout() -> void:
	if size.x <= 0.0 or _sports.is_empty():
		return
	var w := size.x / _s - 2.0 * SIDE
	_row(_modes.values(), SIDE, ROW1_Y, w, ROW1_H)
	# le sport à gauche, puis la course à droite (remi 26 déc.)
	var sw := w
	if mode == "races":
		var part := (w - GROUP_GAP) / float(_races.size() + _sports.size())
		sw = part * _sports.size()
		_row(_races.values(), SIDE + sw + GROUP_GAP, ROW2_Y, part * _races.size(), ROW2_H)
	_row(_sports.values(), SIDE, ROW2_Y, sw, ROW2_H)
	_lbl[0].position = Vector2(SIDE + 38.0, ROW1_Y - 34.0) * _s
	_lbl[1].position = Vector2(SIDE + sw + GROUP_GAP + 34.0, ROW2_Y - 34.0) * _s
	_lbl[1].visible = mode == "races"
	_lbl[2].position = Vector2(SIDE + 34.0, ROW2_Y - 34.0) * _s
