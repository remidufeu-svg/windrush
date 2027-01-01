extends Control
## Réglage d'une course ou d'un tournoi (remi 1er janv. 2027 : l'ancienne page, une vingtaine de tuiles grises,
## était « horrible »). À gauche une barre par réglage, à droite une grande photo du jeu qui prend le vent et
## l'heure choisis. Un réglage au hasard découpe la photo en bandes, une par tirage possible.
## Construite par menu.gd : RacePage.new(), build(menu, scale). Pas de class_name : preload.

const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const DarkCard := preload("res://scripts/ui/dark_card.gd")
const Progress := preload("res://scripts/game/progress.gd")

const TOP := 190.0              # haut et bas du contenu, px à 1080p
const BOTTOM := 884.0
const COL_GAP := 52.0
const COL_PART := 0.45          # largeur des réglages
const WINDS := [3, 4, 5, 6]     # Weather.LEVELS
const HOURS := [1, 2, 3, 0, 4, 5]   # SkyEnv.MOMENTS, dans l'ordre de la journée
const HOUR_TXT := {0: "16 h", 1: "6 h 30", 2: "9 h", 3: "13 h", 4: "20 h", 5: "21 h 30"}
const COUNTS := [5, 7, 9]
const LEVELS := [[1, "Facile"], [2, "Moyen"], [3, "Difficile"]]

static var _level := 2          # niveau remis quand on reprend des adversaires

var menu: Control
var _s := 1.0
var _title: Label
var _view: View
var _go: Button
var _bars := {}


func build(p_menu: Control, s: float) -> void:
	menu = p_menu
	_s = s
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = menu.call("_page_head", self, "")
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_view = View.new()
	_view.sc = _s
	add_child(_view)
	_bar("type", "TYPE DE COURSE", func(v) -> void: Progress.set_ghost_on(bool(v)))
	_bar("count", "ADVERSAIRES", _pick_count)
	_bar("level", "NIVEAU", func(v) -> void:
		_level = int(v)
		UITheme.sset("ai_race", _level))
	_bar("wind", "VENT", func(v) -> void:
		GameMenu.race_meteo = int(v)
		_show_sky())
	_bar("hour", "HEURE", func(v) -> void:
		GameMenu.race_moment = int(v)
		_show_sky())
	_go = menu.call("_next_button", self, _launch)
	BackArrow.attach(self, _s, func() -> void: menu.call("_show", GameMenu.Page.SPORT))
	resized.connect(_layout)


func _bar(id: String, title: String, pick: Callable) -> void:
	var b := Bar.new()
	b.sc = _s
	b.title = title
	b.picked.connect(pick)
	add_child(b)
	_bars[id] = b


func open() -> void:
	refresh()
	ScreenTransition.stagger(_shown() + [_view])
	_go.grab_focus.call_deferred()


## Remet la page d'accord avec la course choisie sur la page SOLO et les réglages en cours.
func refresh() -> void:
	var tour := GameMenu.tour_n > 0
	_title.text = tr("TOURNOI") + "  ·  " + tr("%d MANCHES") % GameMenu.tour_n if tour else ""
	for r in GameMenu.RACES:
		if not tour and str(r[0]) == GameMenu.race_fmt:
			_title.text = tr(str(r[1])).to_upper()
	Progress._ensure()
	_bars.type.set_opts([[false, "Normale"], [true, "Fantôme"]], bool(Progress.ghost_on))
	# un tournoi se court toujours contre des adversaires, et sans fantôme
	var lvl := int(UITheme.qget("ai_race", 2))
	if lvl > 0:
		_level = lvl
	var counts: Array = [] if tour else [[0, "Aucun"]]
	for n in COUNTS:
		counts.append([n, str(n)])
	_bars.count.set_opts(counts, 0 if lvl == 0 and not tour else int(UITheme.qget("ai_n", 5)))
	_bars.level.set_opts(LEVELS, _level)
	_bars.level.set_off(lvl == 0 and not tour)
	var winds: Array = [[-1, "?"]]
	for i in WINDS:
		winds.append([i, str(roundi(float(Weather.LEVELS[i].kts)))])
	_bars.wind.set_opts(winds, GameMenu.race_meteo)
	var hours: Array = [[-1, "?"]]
	for h in HOURS:
		hours.append([h, HOUR_TXT[h]])
	_bars.hour.set_opts(hours, GameMenu.race_moment)
	_bars.type.visible = not tour
	# SPEED et STORM DOWNWIND ont leur propre temps
	_bars.wind.visible = not _own_sky()
	_bars.hour.visible = not _own_sky()
	_show_sky()
	_layout()


func _own_sky() -> bool:
	return GameMenu.tour_n == 0 and GameMenu.sport == "windsurf" and GameMenu.race_fmt in ["speed", "storm"]


func _shown() -> Array:
	return _bars.values().filter(func(b: Control) -> bool: return b.visible)


func _pick_count(v) -> void:
	UITheme.sset("ai_race", 0 if int(v) == 0 else _level)
	if int(v) > 0:
		UITheme.sset("ai_n", int(v))
	_bars.level.set_off(int(v) == 0)


func _launch() -> void:
	menu.call("_start_race_format", GameMenu.race_fmt if GameMenu.tour_n == 0 else ("downwind" if GameMenu.sport == "windsurf" else "foil"))


func _show_sky() -> void:
	if _own_sky():
		_view.show_photo("res://assets/ui/cards/%s.jpg" % GameMenu.race_fmt)
	else:
		_view.show_sky(GameMenu.sport, GameMenu.race_meteo, GameMenu.race_moment)


func _layout() -> void:
	if size.x <= 0.0 or _bars.is_empty():
		return
	var w := size.x / _s - 2.0 * BackArrow.MARGIN
	var cw := w * COL_PART
	var list := _shown()
	# les barres se partagent la hauteur de la photo, sans devenir énormes quand il y en a peu
	var n := float(list.size())
	var h := minf((BOTTOM - TOP - 40.0 * (n - 1.0)) / n, 136.0)
	var gap := (BOTTOM - TOP - h * n) / maxf(n - 1.0, 1.0)
	for i in list.size():
		_put(list[i], Rect2(BackArrow.MARGIN, TOP + float(i) * (h + gap), cw, h))
	_put(_view, Rect2(BackArrow.MARGIN + cw + COL_GAP, TOP, w - cw - COL_GAP, BOTTOM - TOP))


func _put(c: Control, r: Rect2) -> void:
	c.size = r.size * _s
	if c.has_meta("_st_to"):
		c.set_meta("_st_to", r.position * _s)
	c.position = r.position * _s


## Un réglage : son nom, puis une barre penchée partagée entre les choix. Le choix en cours est une plaque blanche qui
## glisse. Souris : cliquer. Clavier et manette : gauche / droite.
class Bar extends Control:
	signal picked(v)
	const INK := Color(0.03, 0.11, 0.27)

	var sc := 1.0
	var head := 40.0             # place du nom au-dessus de la barre
	var fs_max := 34.0
	var title := ""
	var off := false             # sans effet en ce moment : pâle, pas cliquable
	var _opts: Array = []        # [[valeur, libellé], ...]
	var _cur := -1               # -1 : la valeur en cours n'est pas dans la liste
	var _pos := 0.0
	var _over := -1
	var _hot := 0.0

	func _ready() -> void:
		set_meta("pad_side", true)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_exited.connect(func() -> void:
			_over = -1
			queue_redraw())

	func set_opts(opts: Array, val) -> void:
		_opts = opts
		_cur = -1
		for i in opts.size():
			if opts[i][0] == val:
				_cur = i
		_pos = float(maxi(_cur, 0))
		queue_redraw()

	## Valeur changée ailleurs : la plaque y glisse.
	func set_val(val) -> void:
		for i in _opts.size():
			if _opts[i][0] == val:
				_cur = i

	func set_off(on: bool) -> void:
		off = on
		focus_mode = Control.FOCUS_NONE if on else Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_ARROW if on else Control.CURSOR_POINTING_HAND
		queue_redraw()

	func _take(i: int) -> void:
		i = clampi(i, 0, _opts.size() - 1)
		if off or i == _cur:
			return
		if _cur < 0:
			_pos = float(i)
		_cur = i
		UiSfx.play("tick", 0.85 + 0.07 * float(i))
		picked.emit(_opts[i][0])
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if off:
			return
		if e is InputEventMouseMotion:
			var o := _at(e.position)
			if o != _over:
				_over = o
				queue_redraw()
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			var i := _at(e.position)
			if i >= 0:
				_take(i)
			accept_event()
		elif e.is_action_pressed("ui_left", true):
			_take(_cur - 1)
			accept_event()
		elif e.is_action_pressed("ui_right", true):
			_take(_cur + 1)
			accept_event()

	func _process(dt: float) -> void:
		var hot := move_toward(_hot, 1.0 if has_focus() and not off else 0.0, dt * 6.0)
		var pos := lerpf(_pos, float(maxi(_cur, 0)), 1.0 - exp(-20.0 * dt))
		if absf(pos - float(maxi(_cur, 0))) < 0.002:
			pos = float(maxi(_cur, 0))
		if hot != _hot or pos != _pos:
			_hot = hot
			_pos = pos
			queue_redraw()

	func _lean() -> float:
		return (size.y - head * sc) * UITheme.BUTTON_SKEW * 0.5

	func _cell() -> float:
		return (size.x - _lean()) / float(maxi(_opts.size(), 1))

	## Choix sous la souris, -1 en dehors de la barre.
	func _at(p: Vector2) -> int:
		var y0 := head * sc
		if p.y < y0 or p.y > size.y or _opts.is_empty():
			return -1
		var i := floori((p.x - _lean() * (size.y - p.y) / (size.y - y0)) / _cell())
		return i if i >= 0 and i < _opts.size() else -1

	func _slab(a: float, b: float, inset: float) -> PackedVector2Array:
		var y0 := head * sc + inset
		var y1 := size.y - inset
		var k := _lean()
		var t := k * inset / (size.y - head * sc)
		return PackedVector2Array([Vector2(a + k - t + inset, y0), Vector2(b + k - t - inset, y0),
			Vector2(b + t - inset, y1), Vector2(a + t + inset, y1)])

	func _draw() -> void:
		if _opts.is_empty() or size.x <= 0.0:
			return
		var al := 0.32 if off else 1.0
		if head > 0.0:
			UITheme.text(self, UITheme.font_title(), Vector2(0, 24.0 * sc), title, UITheme.px(25, sc), Color(1, 1, 1, 0.92 * al))
		var cell := _cell()
		DarkCard.paint(self, _slab(0.0, size.x - _lean(), 0.0), 0.35 * _hot, 1.45 * al)
		if _over >= 0 and _over != _cur:
			draw_colored_polygon(_slab(cell * float(_over), cell * float(_over + 1), 0.0), Color(0.5, 0.72, 1.0, 0.2))
		if _cur >= 0:
			draw_colored_polygon(_slab(cell * _pos, cell * (_pos + 1.0), 0.0), Color(0.95, 0.97, 1.0, 0.96 * al))
		# même corps pour tous les choix : le plus long décide
		var f := UITheme.font_title()
		var fs := UITheme.px(fs_max, sc)
		for o in _opts:
			var tw := f.get_string_size(tr(str(o[1])).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			fs = mini(fs, int(float(fs) * (cell - 20.0 * sc) / maxf(tw, 1.0))) if tw > cell - 20.0 * sc else fs
		for i in _opts.size():
			var near := clampf(1.0 - absf(_pos - float(i)), 0.0, 1.0) if _cur >= 0 else 0.0
			var col := Color(1, 1, 1, 0.9 if i == _over else 0.74).lerp(INK, smoothstep(0.35, 0.65, near))
			col.a *= al
			UITheme.text_mid(self, f, Vector2(cell * (float(i) + 0.5) + _lean() * 0.5, (size.y + head * sc) * 0.5 - 1.0 * sc),
				tr(str(_opts[i][1])).to_upper(), fs, col, 0)


## La photo : le même passage de bouée à chaque vent et à chaque heure (tools/race_page_shots.gd), en fondu d'un choix
## à l'autre. Les images sont chargées à la demande et rendues quand la page se ferme (mémoire de la carte graphique).
class View extends Control:
	const DIR := "res://assets/ui/race_sky/%s_%d_%d.jpg"
	const FADE := 0.28
	const SHADE := Color(0.02, 0.07, 0.17)
	## Bandes du vent au hasard : les planchistes bougent d'un vent à l'autre, on coupe entre eux.
	const WIND_CUTS := [0.0, 0.13, 0.455, 0.84, 1.0]

	var sc := 1.0
	var _tex := {}               # chemin -> Texture2D, null tant qu'elle charge
	var _want: Array = []        # bandes demandées : chemins, de gauche à droite
	var _now: Array = []         # bandes à l'écran
	var _old: Array = []
	var _mix := 1.0
	var _wind := -2              # -2 : photo seule, sans texte
	var _hour := -2

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visibility_changed.connect(func() -> void:
			if not is_visible_in_tree():
				_now = []
				_old = []
				_tex.clear())

	func show_photo(path: String) -> void:
		_wind = -2
		_ask([path])

	func show_sky(sport: String, wind: int, hour: int) -> void:
		_wind = wind
		_hour = hour
		var l: Array = []
		if wind < 0 and hour < 0:
			for h in [1, 2, 3, 0, 4]:      # pas d'heure bleue au hasard (race_sky.gd)
				l.append(DIR % [sport, 4, h])
		elif wind < 0:
			for v in WINDS:
				l.append(DIR % [sport, v, hour])
		elif hour < 0:
			for h in [1, 2, 3, 0, 4]:
				l.append(DIR % [sport, wind, h])
		else:
			l = [DIR % [sport, wind, hour]]
		_ask(l)

	func _ask(l: Array) -> void:
		_want = l
		for p: String in l:
			if not _tex.has(p):
				_tex[p] = null
				ResourceLoader.load_threaded_request(p)
		queue_redraw()

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		if _mix < 1.0:
			_mix = minf(1.0, _mix + dt / FADE)
			if _mix >= 1.0:
				_old = []
				for p: String in _tex.keys():      # seules les images à l'écran restent en mémoire
					if _tex[p] != null and not p in _now and not p in _want:
						_tex.erase(p)
			queue_redraw()
		if _want == _now:
			return
		for p: String in _want:
			if not _tex.has(p):
				_ask(_want)
			if _tex[p] == null and ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_tex[p] = ResourceLoader.load_threaded_get(p)
		if _mix >= 1.0 and _want.all(func(p: String) -> bool: return _tex[p] != null):
			_old = _now
			_now = _want.duplicate()
			_mix = 0.0
			queue_redraw()

	func _lean() -> float:
		return size.y * UITheme.BUTTON_SKEW * 0.5

	## Bande de la part u0 à la part u1 de la largeur, du haut y0 au bas y1.
	func _band(u0: float, u1: float, y0: float, y1: float) -> PackedVector2Array:
		var k := _lean()
		var w := size.x - k
		var a := k * (1.0 - y0 / size.y)
		var b := k * (1.0 - y1 / size.y)
		return PackedVector2Array([Vector2(w * u0 + a, y0), Vector2(w * u1 + a, y0),
			Vector2(w * u1 + b, y1), Vector2(w * u0 + b, y1)])

	func _photos(l: Array, alpha: float) -> void:
		var n := l.size()
		for i in n:
			var t: Texture2D = _tex.get(l[i])
			if t == null:
				continue
			var ts := t.get_size()
			var r := (size.x / size.y) / (ts.x / ts.y)
			var span := Vector2(minf(r, 1.0), minf(1.0 / r, 1.0))
			var pts := _band(WIND_CUTS[i] if n == 4 else float(i) / float(n), WIND_CUTS[i + 1] if n == 4 else float(i + 1) / float(n), 0.0, size.y)
			var uv := PackedVector2Array()
			for p in pts:
				uv.append(Vector2(0.5, 0.5) + (p / size - Vector2(0.5, 0.5)) * span)
			draw_colored_polygon(pts, Color(1, 1, 1, alpha), uv, t)
			if i > 0:
				draw_line(pts[0], pts[3], Color(1, 1, 1, 0.55 * alpha), 2.0 * sc, true)

	func _draw() -> void:
		var h := size.y
		if size.x <= 0.0:
			return
		if _mix < 1.0 or _now.is_empty():
			DarkCard.paint(self, _band(0.0, 1.0, 0.0, h), 0.0, 1.2)
		if not _old.is_empty():
			_photos(_old, 1.0)
		if not _now.is_empty():
			_photos(_now, smoothstep(0.0, 1.0, _mix))
		if _wind == -2:
			return
		var y0 := h * 0.66
		draw_polygon(_band(0.0, 1.0, y0, h), PackedColorArray([Color(SHADE, 0.0), Color(SHADE, 0.0), Color(SHADE, 0.82), Color(SHADE, 0.82)]))
		# le vent en grand, puis le temps et l'heure, comme sur la page CONDITIONS
		var base := h - 34.0 * sc
		var x := 32.0 * sc + _lean() * (1.0 - base / h)
		var f := UITheme.font_title()
		var big := UITheme.px(128, sc)
		if _wind >= 0:
			x += UITheme.text(self, f, Vector2(x, base), str(roundi(float(Weather.LEVELS[_wind].kts))), big, Color.WHITE) + 10.0 * sc
			x += UITheme.text(self, UITheme.font_caps(2), Vector2(x, base), "NDS", UITheme.px(26, sc), Color(1, 1, 1, 0.8)) + 30.0 * sc
		else:
			x += UITheme.text(self, f, Vector2(x, base), "?", big, Color.WHITE) + 30.0 * sc
		var one := tr("Vent au hasard") if _wind < 0 else tr(str(Weather.LEVELS[_wind].name))
		var two := tr("Heure au hasard") if _hour < 0 else tr(str(SkyEnv.MOMENTS[_hour].name))
		UITheme.text(self, f, Vector2(x + 7.0 * sc, base - 47.0 * sc), one.to_upper(), UITheme.px(42, sc), Color.WHITE)
		UITheme.text(self, f, Vector2(x, base), two.to_upper(), UITheme.px(42, sc), Color.WHITE)
