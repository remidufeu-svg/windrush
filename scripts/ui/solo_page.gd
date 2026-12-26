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
## Les modes, chacun avec un but évident (remi 26 déc.).
const KINDS := {"races": "RACE", "tournament": "TOURNOI", "freestyle": "FREESTYLE", "free": "FREE RIDE"}
## Épreuves de FREESTYLE : [action, titre, photo].
const EVENTS := [
	["disc:wave", "WAVES", "res://assets/ui/cards/waves.jpg"],
	["disc:tidebull", "", "res://assets/ui/cards/tidebull.jpg"],   # le logo remplace le titre
]

const HEATS: Array = preload("res://scripts/game/tournament.gd").LENGTHS     # manches d'un tournoi

## Gardé quand la scène est rechargée ; le sport et la course sont dans GameMenu.sport et GameMenu.race_fmt.
static var mode := "races"        # action lancée : "races", "tournament", "free", "disc:wave" ou "disc:tidebull"
static var event := "disc:wave"   # dernière épreuve de FREESTYLE choisie

var menu: Control
var _s := 1.0
var _title: Label
var _lbl: Array[Label] = []
var _modes := {}
var _races := {}
var _events := {}
var _heats := {}
static var heats := 3            # manches choisies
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
	for id in KINDS:
		var c := _card(KINDS[id], "", 58.0)
		c.detail = str(GameMenu.MODE_TEXT[id])
		c.chosen.connect(_pick_mode.bind(id))
		_modes[id] = c
	for e in EVENTS:
		var c := _card(str(e[1]), str(e[2]), 68.0)
		c.chosen.connect(_pick_mode.bind(str(e[0])))
		if e[0] == "disc:tidebull":
			c.focus_y = 0.42
			c.logo = load("res://assets/ui/cards/tidebull_logo.png")
		_events[str(e[0])] = c
	for n: int in HEATS:
		var c := _card("%d MANCHES" % n, "res://assets/ui/cards/tournament_%d.jpg" % n, 68.0)
		c.chosen.connect(_pick_heats.bind(n))
		_heats[n] = c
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
	for row in [_races.values(), _events.values(), _heats.values(), _sports.values()]:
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
	if mode == "tournament" and SplitScreen.want:
		mode = "races"             # le classement général est à un seul joueur
	_modes["tournament"].set_locked(SplitScreen.want)
	_match_sport()
	_lbl[0].text = "1   " + tr("MODE")
	_lbl[1].text = "3   " + tr({"races": "PARCOURS", "tournament": "MANCHES"}.get(mode, "ÉPREUVE"))
	_lbl[2].text = "2   " + tr("SPORT")
	for m in _modes:
		_modes[m].selected = m == _kind()
		_modes[m].preview = _mode_image(m)
		_modes[m].focus_y = {"free/windfoil": 0.68, "freestyle/wingfoil": 0.33}.get("%s/%s" % [m, GameMenu.sport], 0.5)   # le rider reste sur la carte large
	for r in _races:
		_races[r].selected = r == GameMenu.race_fmt
		_races[r].visible = mode == "races"
	for e in _events:
		_events[e].selected = e == mode
		_events[e].visible = _kind() == "freestyle"
	for n in _heats:
		_heats[n].selected = n == heats
		_heats[n].visible = mode == "tournament"
	for sp in _sports:
		_sports[sp].selected = sp == GameMenu.sport
		_sports[sp].set_locked(mode == "disc:tidebull" and sp != "windsurf")
	for c in _modes.values() + _sports.values() + _races.values() + _events.values() + _heats.values():
		c.queue_redraw()
	_layout()


func open() -> void:
	refresh()
	ScreenTransition.stagger(_modes.values() + _sports.values() + _races.values() + _events.values() + _heats.values())


func back() -> void:
	menu.call("_show", GameMenu.Page.NET if SplitScreen.want else GameMenu.Page.MAIN)


# --- choix --------------------------------------------------------------------------------------
## Carte du haut allumée pour l'action en cours.
func _kind() -> String:
	return "freestyle" if mode.begins_with("disc:") else mode


func _pick_mode(id: String) -> void:
	if id.begins_with("disc:"):
		event = id
	mode = event if id == "freestyle" else id
	refresh()


func _pick_heats(n: int) -> void:
	heats = n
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
	GameMenu.tour_n = heats if mode == "tournament" else 0
	match mode:
		"races", "tournament":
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
	if id == "tournament":
		return load("res://assets/ui/cards/tournament.jpg")
	if id == "freestyle":
		return load("res://assets/ui/cards/%s.jpg" % {"windfoil": "waves_foil", "wingfoil": "waves_wing"}.get(GameMenu.sport, "freestyle"))
	for m in GameMenu.SPORT_MODES[GameMenu.sport]:
		if str(m[0]) == id:
			return load(str(m[3]))
	return null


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
	# le sport à gauche, puis la course ou l'épreuve à droite (remi 26 déc.)
	var third: Array = {"races": _races.values(), "tournament": _heats.values(), "freestyle": _events.values()}.get(_kind(), [])
	var sw := w
	if not third.is_empty():
		var part := (w - GROUP_GAP) / float(third.size() + _sports.size())
		sw = part * _sports.size()
		_row(third, SIDE + sw + GROUP_GAP, ROW2_Y, part * third.size(), ROW2_H)
	_row(_sports.values(), SIDE, ROW2_Y, sw, ROW2_H)
	_lbl[0].position = Vector2(SIDE + 38.0, ROW1_Y - 34.0) * _s
	_lbl[1].position = Vector2(SIDE + sw + GROUP_GAP + 34.0, ROW2_Y - 34.0) * _s
	_lbl[1].visible = not third.is_empty()
	_lbl[2].position = Vector2(SIDE + 34.0, ROW2_Y - 34.0) * _s
