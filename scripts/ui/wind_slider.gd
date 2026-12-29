class_name WindSlider
extends Control
## Curseur géant de la force du vent (page CONDITIONS, remi 26 déc.) : gros chiffre en nœuds, nom du
## temps, force et houle au-dessus d'une barre à crans. Premier cran « ? » = tirage de 18 à 30 nds.
## Souris : glisser ou cliquer. Clavier et manette : gauche / droite.

const HEIGHT := 326.0         # px à 1080p, comme toutes les mesures ci-dessous
const BAR_Y := 186.0
const BAR_H := 60.0
const KNOB_W := 34.0
const KNOB_OVER := 16.0       # dépassement de la poignée au-dessus et en dessous de la barre
const INSET := 44.0           # du bord de la barre au premier et au dernier cran
const RANDOM_KTS := Vector2(18.0, 30.0)

var sc := 1.0
var step := 0                 # 0 = au hasard, puis un cran par niveau de météo
var _levels: Array = []
var _pos := 0.0               # position affichée de la poignée, en crans
var _drag := false
var _hot := 0.0

func _ready() -> void:
	set_meta("pad_side", true)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_levels = UITheme.weather_levels()
	_sync()
	# la météo peut aussi changer dans les réglages
	visibility_changed.connect(_sync)

func _sync() -> void:
	step = 0
	if bool(UITheme.sget("meteo_custom", false)):
		step = clampi(int(UITheme.sget("meteo", 4)) + 1, 0, _levels.size())
	_pos = float(step)
	queue_redraw()

func _set_step(n: int) -> void:
	n = clampi(n, 0, _levels.size())
	if n == step:
		return
	step = n
	UiSfx.play("tick", 0.8 + 0.06 * float(n))   # plus aigu quand le vent monte
	UITheme.sset("meteo_custom", n > 0)
	if n > 0:
		UITheme.sset("meteo", n - 1)
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed and e.position.y >= (BAR_Y - KNOB_OVER) * sc:
			_drag = true
			_follow(e.position)
		elif not e.pressed:
			_drag = false
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_follow(e.position)
		accept_event()
	elif e.is_action_pressed("ui_left", true):
		_set_step(step - 1)
		accept_event()
	elif e.is_action_pressed("ui_right", true):
		_set_step(step + 1)
		accept_event()

func _follow(p: Vector2) -> void:
	var n := float(_levels.size())
	var x := p.x - _lean((BAR_Y + BAR_H * 0.5) * sc)
	_pos = clampf((x - INSET * sc) / maxf(_span(), 1.0) * n, 0.0, n)
	_set_step(roundi(_pos))
	queue_redraw()

func _process(dt: float) -> void:
	var hot := move_toward(_hot, 1.0 if (_drag or has_focus() or get_global_rect().has_point(get_global_mouse_position())) else 0.0, dt * 6.0)
	# la poignée suit la souris, puis se cale sur le cran
	var pos := _pos
	if not _drag:
		pos = lerpf(_pos, float(step), 1.0 - exp(-18.0 * dt))
		if absf(pos - float(step)) < 0.002:
			pos = float(step)
	if hot != _hot or pos != _pos:
		_hot = hot
		_pos = pos
		queue_redraw()

## Décalage horizontal de la pente à la hauteur y (0 en bas de la barre).
func _lean(y: float) -> float:
	return ((BAR_Y + BAR_H) * sc - y) * UITheme.BUTTON_SKEW * 0.5

## Distance entre le premier et le dernier cran.
func _span() -> float:
	return size.x - _lean(BAR_Y * sc) - 2.0 * INSET * sc

func _stop_x(i: float) -> float:
	return INSET * sc + _span() * i / maxf(float(_levels.size()), 1.0)

## Parallélogramme de x0 à x1 (mesurés en bas de la barre), de y0 à y1.
func _slab(x0: float, x1: float, y0: float, y1: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x0 + _lean(y0), y0), Vector2(x1 + _lean(y0), y0),
		Vector2(x1 + _lean(y1), y1), Vector2(x0 + _lean(y1), y1)]), col)

func _draw() -> void:
	if _levels.is_empty() or size.x <= 0.0:
		return
	var lv: Dictionary = {} if step == 0 else _levels[step - 1]
	var dim := Color(1, 1, 1, 0.75)
	# le chiffre, puis le nom du temps à une place fixe pour que rien ne saute en glissant
	var num := "?" if lv.is_empty() else str(roundi(float(lv.get("kts", 0.0))))
	var base := 136.0 * sc
	var nw := UITheme.text(self, UITheme.font_title(), Vector2(0, base), num, int(168 * sc), Color.WHITE)
	if not lv.is_empty():
		UITheme.text(self, UITheme.font_caps(2), Vector2(nw + 14.0 * sc, base), "NDS", int(28 * sc), dim)
	var tx := 270.0 * sc
	var title := "ALÉATOIRE"
	var info := "18 à 30 nds"
	if not lv.is_empty():
		title = str(lv.get("name", "")).to_upper()
		info = "Force %s · houle %s m" % [str(lv.get("bf", "")), UITheme.fr(float(lv.get("swell", 0.0)))]
	UITheme.text(self, UITheme.font_title(), Vector2(tx, 88.0 * sc), title, int(56 * sc), Color.WHITE)
	UITheme.text(self, UITheme.font(), Vector2(tx, base), info, int(26 * sc), dim)
	# barre
	var y0 := BAR_Y * sc
	var y1 := (BAR_Y + BAR_H) * sc
	_slab(0.0, size.x - _lean(y0), y0, y1, Color(1, 1, 1, 0.14 + 0.05 * _hot))
	var kx := _stop_x(_pos)
	if step == 0 and not _drag:
		# au hasard : la plage de vent possible
		var a := -1
		var b := -1
		for i in _levels.size():
			var kts := float(_levels[i].get("kts", 0.0))
			if kts >= RANDOM_KTS.x and kts <= RANDOM_KTS.y:
				a = i + 1 if a < 0 else a
				b = i + 1
		if a > 0:
			_slab(_stop_x(a), _stop_x(b), y0, y1, Color(1, 1, 1, 0.3))
	else:
		_slab(0.0, kx, y0, y1, Color(1, 1, 1, 0.5 + 0.1 * _hot))
	# crans et valeurs
	var tick := 2.0 * sc
	for i in _levels.size() + 1:
		var x := _stop_x(i)
		var on := i == step
		_slab(x - tick * 0.5, x + tick * 0.5, y0 + 18.0 * sc, y1 - 18.0 * sc, Color(1, 1, 1, 0.45))
		var ly := y1 + 58.0 * sc
		# + 6 : l'italique tire les chiffres vers la gauche, on les recentre sous le cran
		UITheme.text(self, UITheme.font_title(), Vector2(x + 6.0 * sc, ly), "?" if i == 0 else str(roundi(float(_levels[i - 1].get("kts", 0.0)))),
			int((38 if on else 30) * sc), Color(1, 1, 1, 1.0 if on else 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	# poignée
	var hw := (KNOB_W * 0.5 + 3.0 * _hot) * sc
	var over := (KNOB_OVER + 3.0 * _hot) * sc
	_slab(kx - hw - 5.0 * sc, kx + hw + 5.0 * sc, y0 - over - 5.0 * sc, y1 + over + 5.0 * sc, Color(0.02, 0.08, 0.2, 0.35))
	_slab(kx - hw, kx + hw, y0 - over, y1 + over, Color.WHITE)
