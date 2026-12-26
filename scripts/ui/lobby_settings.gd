extends Control
## Réglages d'un lobby en tuiles : mode, parcours, météo, vent, places, public ou privé. Sert à la création et, dans la
## salle d'attente, au chef (modifiable) comme aux autres joueurs (lecture seule). Pas de class_name : preload.
##   build(scale, width, read_only) ; set_cfg(cfg) ; signal edited(clé, valeur)

signal edited(key: String, value: Variant)

const Proto := preload("res://scripts/net/net_proto.gd")
const Play := preload("res://scripts/ui/play_widgets.gd")

const MODES := {"free": ["FREE RIDE", "res://assets/ui/cards/free.jpg"], "race": ["RACE", "res://assets/ui/cards/race.jpg"]}
const FORMATS := {"classic": "RÉGATE CLASSIQUE", "downwind": "DOWNWIND SLALOM", "fig8": "FIGURE 8 SLALOM"}
## Weather.LEVELS jouables à plusieurs (Proto.sanitize_cfg) : de 13 à 30 nœuds.
const LEVELS := {3: ["13", "Temps moyen"], 4: ["18", "Brise"], 5: ["24", "Forte brise"], 6: ["30", "Grand frais"]}
const SEATS := [2, 4, 6, 8]
## Hauteur totale en pixels à 1080p (parcours compris).
const HEIGHT := 676.0

var _s := 1.0
var _w := 620.0
var _locked := false
var _tiles := {}               # clé -> {valeur: tuile}
var _dial: Play.WindDial
var _lbl := {}


func build(s: float, w: float, read_only: bool) -> void:
	_s = s
	_w = w
	_locked = read_only
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["MODE", "PARCOURS", "MÉTÉO", "VENT", "PLACES", "ACCÈS"]:
		var l := Label.new()
		l.text = k
		l.theme_type_variation = "CapsLabel"
		l.add_theme_font_size_override("font_size", UITheme.px(16, _s))
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
		add_child(l)
		_lbl[k] = l
	for m in MODES:
		_card("mode", m, MODES[m][0], MODES[m][1], "", 46.0)
	for f in FORMATS:
		_card("format", f, FORMATS[f], "res://assets/ui/cards/%s.jpg" % ("race" if f == "classic" else f), f, 24.0)
	for c: ModeCard in _tiles["format"].values():
		c.row_mates = _tiles["format"].values()
	for l in LEVELS:
		_choice("level", l, "%s nds" % LEVELS[l][0], LEVELS[l][1])
	for n in SEATS:
		_choice("max", n, str(n), "")
	_choice("private", false, "PUBLIC", "Dans la liste")
	_choice("private", true, "PRIVÉ", "Par adresse")
	_dial = Play.WindDial.new()
	_dial.sc = _s
	_dial.locked = read_only
	_dial.picked.connect(func(d: float) -> void: edited.emit("from_deg", d))
	add_child(_dial)


func set_cfg(c: Dictionary) -> void:
	for key in _tiles:
		for v in _tiles[key]:
			var t: Control = _tiles[key][v]
			t.set("selected", v == c.get(key))
			if key == "format":
				t.visible = str(c.mode) == "race"
			t.queue_redraw()
	_dial.deg = float(roundi(float(c.from_deg) / 45.0) % 8) * 45.0
	_layout(str(c.mode) == "race")


func _add(key: String, v: Variant, t: Control) -> void:
	add_child(t)
	if not _tiles.has(key):
		_tiles[key] = {}
	_tiles[key][v] = t


func _card(key: String, v: Variant, title: String, img: String, diagram: String, fs: float) -> void:
	var c := ModeCard.new()
	c.title = title
	c.title_size = fs
	c.diagram = diagram
	c.preview = load(img)
	c.show_image = true
	c.flat_select = true
	c.blue_select = true
	c.chosen.connect(func() -> void: edited.emit(key, v))
	_add(key, v, c)


func _choice(key: String, v: Variant, label: String, sub: String) -> void:
	var c := Play.Choice.new()
	c.sc = _s
	c.label = label
	c.sub = sub
	c.pressed.connect(func() -> void: edited.emit(key, v))
	_add(key, v, c)


## Lecture seule : ni clic ni focus (ModeCard règle les siens dans _ready, on repasse donc derrière).
func _ready() -> void:
	if _locked:
		for key in _tiles:
			for t in _tiles[key].values():
				t.focus_mode = Control.FOCUS_NONE
				t.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _put(l: String, x: float, y: float) -> void:
	(_lbl[l] as Label).position = Vector2(x + 14.0, y) * _s


func _row(key: String, x: float, y: float, w: float, h: float, gap := 4.0) -> void:
	var list: Array = _tiles[key].values()
	var cw := (w - gap * float(list.size() - 1)) / float(list.size())
	for i in list.size():
		(list[i] as Control).position = Vector2(x + float(i) * (cw + gap), y) * _s
		(list[i] as Control).size = Vector2(cw, h) * _s


## Sans parcours (FREE), les vignettes de mode prennent la place libre : le reste ne bouge pas.
func _layout(racing: bool) -> void:
	_put("MODE", 0.0, 0.0)
	_row("mode", 0.0, 28.0, _w, 122.0 if racing else 302.0)
	(_lbl["PARCOURS"] as Label).visible = racing
	_put("PARCOURS", 0.0, 164.0)
	_row("format", 0.0, 192.0, _w, 138.0)
	_put("MÉTÉO", 0.0, 346.0)
	_row("level", 0.0, 374.0, _w, 78.0, 0.0)
	var dial := 176.0
	_put("VENT", 0.0, 468.0)
	_dial.position = Vector2(4.0, 498.0) * _s
	_dial.size = Vector2(dial, dial) * _s
	var x := dial + 34.0
	_put("PLACES", x, 468.0)
	_row("max", x, 496.0, _w - x, 58.0, 0.0)
	_put("ACCÈS", x, 570.0)
	_row("private", x, 598.0, _w - x, 78.0, 0.0)
