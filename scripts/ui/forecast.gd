class_name ForecastPanel
extends Control
## Prévisions façon Windguru pour la journée (9 h à 19 h) et carte du vent.
## Un clic sur une colonne émet apply_conditions avec les conditions de cette heure.

signal apply_conditions(wind_kts: float, wind_from_deg: float, gust_pct: float, swell_m: float)
signal closed

const HOURS := [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]
const ROWS := ["wind", "gust", "dir", "swell", "period", "temp", "cloud"]
const ROW_LABELS := {
	"wind": ["vent", "nds"],
	"gust": ["rafales", "nds"],
	"dir": ["direction", ""],
	"swell": ["houle", "m"],
	"period": ["période", "s"],
	"temp": ["température", "°c"],
	"cloud": ["nuages", "%"],
}
const GRID_N := 11            # flèches par côté de la carte
const FIELD_N := 22           # résolution du champ de couleur (vent lissé)
const GUST_MIN := 0.20        # écart rafale / vent moyen affiché : +20 à +35 %
const GUST_MAX := 0.35
const RESAMPLE_S := 0.4

var _rows: Array = []          # un Dictionary par heure
var _signature := ""           # réglages qui ont servi à générer
var _applied_sig := ""         # réglages tels qu'appliqués par un clic
var _hover := -1
var _selected := -1
var _s := 1.0
var _panel_r := Rect2()
var _table_r := Rect2()
var _map_r := Rect2()
var _label_w := 0.0
var _cell_w := 0.0
var _row_h := 0.0
var _head_h := 0.0

var _map_tex: Texture2D = null
var _map_rect := Rect2()
var _sampler: Callable
var _arrows: Array = []        # [Vector2 monde, Vector2 vent m/s] (sur l'eau seulement)
var _map_img: Image = null     # carte source, pour savoir où est la terre
var _map_style: ImageTexture = null
var _view := Rect2()           # zone du monde montrée (carré, remplit le cadre)
var _field: Array = []         # FIELD_N x FIELD_N vitesses lissées (m/s), -1 sur terre
var _field_dir: Array = []
var _field_tex: ImageTexture = null
var _field_ratio := -1.0
var _now_i := 0                # colonne de l'heure en cours
var _main: Node = null
var _resample_t := 0.0

var _close_btn: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_close_btn = Button.new()
	_close_btn.text = "Fermer"
	_close_btn.focus_mode = Control.FOCUS_ALL
	_close_btn.pressed.connect(_close)
	add_child(_close_btn)
	resized.connect(_layout)

# --- API (contrat) -------------------------------------------------------

func open() -> void:
	var sig := _settings_sig()
	if _rows.is_empty() or (sig != _signature and sig != _applied_sig) or _now_index() != _now_i:
		_generate()
	visible = true
	_hover = -1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layout()
	_resample()
	if _close_btn != null and _close_btn.is_inside_tree():
		_close_btn.grab_focus()
	queue_redraw()

func set_map(tex: Texture2D, rect: Rect2) -> void:
	_map_tex = tex
	_map_rect = rect
	_build_style()
	_resample()
	queue_redraw()

func set_wind_sampler(c: Callable) -> void:
	_sampler = c
	_resample()
	queue_redraw()

# --- Génération des prévisions ----------------------------------------------

func _settings_sig() -> String:
	return "%.1f|%.0f|%.0f|%.2f" % [
		float(UITheme.sget("wind_kts", 18.0)), float(UITheme.sget("wind_from_deg", 250.0)),
		float(UITheme.sget("gust_pct", 25.0)), float(UITheme.sget("swell_m", 1.0))]

## Heure de jeu si main l'expose (hour, time_h ou time_of_day), sinon l'horloge du système.
func _now_hour() -> float:
	_find_main()
	if _main != null:
		for k in ["hour", "time_h", "time_of_day"]:
			var v = _main.get(k)
			if v is float or v is int:
				return float(v)
	var t := Time.get_time_dict_from_system()
	return float(t.get("hour", 14)) + float(t.get("minute", 0)) / 60.0

func _find_main() -> void:
	if _main != null and is_instance_valid(_main):
		return
	_main = null
	var n := get_parent()
	while n != null:
		if "player" in n:
			_main = n
			return
		n = n.get_parent()

static func _thermal(hf: float) -> float:
	return exp(-pow((hf - 15.5) / 3.2, 2.0))

func _now_index() -> int:
	return clampi(floori(_now_hour()) - int(HOURS[0]), 0, HOURS.size() - 1)

## Le tableau est calé sur le vent du jeu : la colonne de l'heure en cours donne exactement
## le vent, la direction et la rafale réglés ; les autres heures suivent la brise thermique.
func _generate() -> void:
	var base := float(UITheme.sget("wind_kts", 18.0))
	var dir0 := float(UITheme.sget("wind_from_deg", 250.0))
	var gp := clampf(float(UITheme.sget("gust_pct", 25.0)) / 100.0, GUST_MIN, GUST_MAX)
	var swell := float(UITheme.sget("swell_m", 1.0))
	_signature = _settings_sig()
	_now_i = _now_index()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_signature + str(Time.get_date_dict_from_system().get("day", 1)))
	_rows.clear()
	var phase := rng.randf() * TAU
	var th_now := _thermal(float(HOURS[_now_i]))
	# La brise thermique ajoute quelques nœuds l'après-midi, sans doubler le vent.
	var amp := clampf(base * 0.3, 3.0, 7.0)
	for idx in HOURS.size():
		var h: int = HOURS[idx]
		var hf := float(h)
		var now := idx == _now_i
		# Brise thermique : creux le matin, pic vers 15 h 30, retombée en fin de journée.
		var th := _thermal(hf)
		var wind := base if now else clampf(base + amp * (th - th_now) + rng.randf_range(-0.9, 0.9), 3.0, 45.0)
		# La brise thermique fait tourner le vent dans le sens des aiguilles.
		var dir := dir0 if now else fposmod(dir0 + 22.0 * (th - th_now) + rng.randf_range(-4.0, 4.0), 360.0)
		# Rafales réalistes : +20 à +35 % du vent moyen, un peu plus fortes avec la brise.
		var gr := gp if now else clampf(gp * (0.9 + 0.25 * th) + rng.randf_range(-0.02, 0.03), GUST_MIN, GUST_MAX)
		var gust := wind * (1.0 + gr)
		var sw := maxf(0.0, swell * (1.0 + 0.08 * sin(phase + hf * 0.35)) + 0.05 * th * base / 20.0)
		var per := 6.0 + swell * 2.4 + 0.6 * sin(phase * 0.7 + hf * 0.2) + rng.randf_range(-0.3, 0.3)
		var temp := 13.0 + 6.0 * exp(-pow((hf - 15.0) / 4.0, 2.0)) + rng.randf_range(-0.4, 0.4)
		var cloud := clampf(72.0 - 55.0 * th + rng.randf_range(-12.0, 12.0), 0.0, 100.0)
		_rows.append({
			"hour": h, "wind": wind, "gust": gust, "dir": dir, "swell": sw,
			"period": maxf(4.0, per), "temp": temp, "cloud": cloud,
		})

# --- Mise en page -----------------------------------------------------------

func _layout() -> void:
	if not is_inside_tree():
		return
	if _close_btn == null:
		return
	_s = UITheme.ui_scale(self)
	theme = UITheme.make(_s)
	var vp := size
	var w := minf(vp.x - 64.0 * _s, 1720.0 * _s)
	var h := minf(vp.y - 64.0 * _s, 760.0 * _s)
	_panel_r = Rect2((vp - Vector2(w, h)) * 0.5, Vector2(w, h))
	var pad := 32.0 * _s
	var top := 118.0 * _s
	var map_side := minf(h - top - pad, w * 0.36)
	_map_r = Rect2(Vector2(_panel_r.end.x - pad - map_side, _panel_r.position.y + top), Vector2(map_side, map_side))
	var tw := _map_r.position.x - pad - (_panel_r.position.x + pad)
	_table_r = Rect2(Vector2(_panel_r.position.x + pad, _panel_r.position.y + top), Vector2(tw, 0))
	_label_w = 150.0 * _s
	_cell_w = (tw - _label_w) / HOURS.size()
	_head_h = 40.0 * _s
	_row_h = 46.0 * _s
	_table_r.size.y = _head_h + _row_h * ROWS.size()
	_close_btn.reset_size()
	var bs := _close_btn.get_combined_minimum_size()
	_close_btn.position = Vector2(_panel_r.end.x - pad - bs.x, _panel_r.position.y + 30.0 * _s)
	_close_btn.size = bs
	queue_redraw()

# --- Carte et flèches --------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	_resample_t += delta
	if _resample_t >= RESAMPLE_S:
		_resample_t = 0.0
		_resample()
		queue_redraw()

## Carte restylée une fois : eau lissée (sans les traînées claires des hauts-fonds), terre
## sobre et unie, trait de côte clair. Sert aussi à savoir où est la terre.
func _build_style() -> void:
	_map_img = null
	_map_style = null
	if _map_tex == null:
		return
	var img := _map_tex.get_image()
	if img == null:
		return
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	_map_img = img
	var w := img.get_width()
	var h := img.get_height()
	var soft: Image = img.duplicate()
	soft.resize(maxi(4, w / 6), maxi(4, h / 6), Image.INTERPOLATE_BILINEAR)
	soft.resize(w, h, Image.INTERPOLATE_BILINEAR)
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var deep := Color(0.05, 0.13, 0.21)
	var shallow := Color(0.10, 0.25, 0.33)
	var land := Color(0.15, 0.17, 0.18)
	var coast := Color(0.72, 0.78, 0.78)
	for y in h:
		for x in w:
			if _land_px(img, x, y):
				var edge := false
				for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var xx := x + o.x
					var yy := y + o.y
					if xx >= 0 and yy >= 0 and xx < w and yy < h and not _land_px(img, xx, yy):
						edge = true
						break
				out.set_pixel(x, y, coast if edge else land)
			else:
				var g := soft.get_pixel(x, y).g
				out.set_pixel(x, y, deep.lerp(shallow, clampf((g - 0.2) / 0.42, 0.0, 1.0)))
	_map_style = ImageTexture.create_from_image(out)

static func _land_px(img: Image, x: int, y: int) -> bool:
	var c := img.get_pixel(x, y)
	return c.b <= c.r

func _is_land(wp: Vector2) -> bool:
	if _map_img == null or _map_rect.size.x <= 1.0:
		return false
	var uv := (wp - _map_rect.position) / _map_rect.size
	if uv.x < 0.0 or uv.y < 0.0 or uv.x >= 1.0 or uv.y >= 1.0:
		return false
	return _land_px(_map_img, int(uv.x * _map_img.get_width()), int(uv.y * _map_img.get_height()))

func _player_pos() -> Vector2:
	_find_main()
	if _main != null:
		var p = _main.get("player")
		if p is Node3D and (p as Node3D).is_inside_tree():
			var g: Vector3 = (p as Node3D).global_position
			return Vector2(g.x, g.z)
	return Vector2.INF

## Zone montrée : un carré découpé dans la carte (le cadre est carré), centré sur le
## planchiste s'il est connu, sinon sur la carte. Plus de bandes vides.
func _update_view() -> void:
	var side := minf(_map_rect.size.x, _map_rect.size.y) * 0.6
	var c := _map_rect.get_center()
	var pp := _player_pos()
	if pp != Vector2.INF:
		c = pp
	# recentre vers le plan d'eau : la baie remplit le cadre plutôt que la terre
	var acc := Vector2.ZERO
	var n := 0
	for j in 12:
		for i in 12:
			var q := c + (Vector2(i, j) / 11.0 - Vector2(0.5, 0.5)) * side
			if not _is_land(q):
				acc += q
				n += 1
	if n > 0:
		c = c.lerp(acc / float(n), 0.6)
	c.x = clampf(c.x, _map_rect.position.x + side * 0.5, _map_rect.end.x - side * 0.5)
	c.y = clampf(c.y, _map_rect.position.y + side * 0.5, _map_rect.end.y - side * 0.5)
	_view = Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))

func _wind_at(wp: Vector2, uniform: Vector2) -> Vector2:
	if _sampler.is_valid():
		var r = _sampler.call(wp.x, wp.y)
		if r is Vector2:
			return r
	return uniform

## Champ de vent lissé : chaque case moyenne 4 points, pour que les risées forment des
## plaques cohérentes qui avancent, au lieu d'un bruit flèche par flèche.
func _resample() -> void:
	_arrows.clear()
	_field.clear()
	_field_dir.clear()
	if _map_rect.size.x <= 1.0 or _map_rect.size.y <= 1.0:
		return
	_update_view()
	var fr := deg_to_rad(float(UITheme.sget("wind_from_deg", 250.0)) + 180.0)
	var uniform := Vector2(sin(fr), -cos(fr)) * float(UITheme.sget("wind_kts", 18.0)) * 0.514444
	var cs := _view.size.x / FIELD_N
	for j in FIELD_N:
		for i in FIELD_N:
			var wc := _view.position + Vector2(i + 0.5, j + 0.5) * cs
			if _is_land(wc):
				_field.append(-1.0)
				_field_dir.append(Vector2.ZERO)
				continue
			var acc := Vector2.ZERO
			for o: Vector2 in [Vector2(-0.25, -0.25), Vector2(0.25, -0.25), Vector2(-0.25, 0.25), Vector2(0.25, 0.25)]:
				acc += _wind_at(wc + o * cs, uniform)
			acc /= 4.0
			_field.append(acc.length())
			_field_dir.append(acc)
	# flèches : grille plus lâche, lues dans le champ lissé (moyenne des cases voisines)
	var step := float(FIELD_N) / GRID_N
	for j in GRID_N:
		for i in GRID_N:
			var fx := (i + 0.5) * step
			var fy := (j + 0.5) * step
			var acc := Vector2.ZERO
			var n := 0
			for dy in [-1, 0]:
				for dx in [-1, 0]:
					var xi := clampi(int(fx) + dx, 0, FIELD_N - 1)
					var yi := clampi(int(fy) + dy, 0, FIELD_N - 1)
					var k := yi * FIELD_N + xi
					if float(_field[k]) >= 0.0:
						acc += _field_dir[k]
						n += 1
			var wp := _view.position + Vector2(fx, fy) * cs
			if n == 0 or _is_land(wp):
				continue
			_arrows.append([wp, acc / float(n)])
	_field_ratio = -1.0

## Texture du champ (couleur Windguru), refaite seulement si l'aperçu d'heure change.
func _field_texture(ratio: float) -> ImageTexture:
	if _field.size() != FIELD_N * FIELD_N:
		return null
	if _field_tex != null and absf(_field_ratio - ratio) < 0.001:
		return _field_tex
	var img := Image.create(FIELD_N, FIELD_N, false, Image.FORMAT_RGBA8)
	for j in FIELD_N:
		for i in FIELD_N:
			var v: float = _field[j * FIELD_N + i]
			if v < 0.0:
				img.set_pixel(i, j, Color(0, 0, 0, 0))
			else:
				img.set_pixel(i, j, Color(UITheme.wind_color(v * ratio / 0.514444), 0.55))
	if _field_tex == null:
		_field_tex = ImageTexture.create_from_image(img)
	else:
		_field_tex.update(img)
	_field_ratio = ratio
	return _field_tex

# --- Dessin -----------------------------------------------------------------

func _draw() -> void:
	if _panel_r.size.x <= 0.0:
		_layout()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.025, 0.05, 0.62))
	draw_style_box(UITheme.panel_box(_s, UITheme.NIGHT_DEEP, UITheme.LINE, 12.0), _panel_r)
	var x0 := _panel_r.position.x + 32.0 * _s
	var y0 := _panel_r.position.y
	UITheme.text(self, UITheme.font_caps(UITheme.px(3, _s)), Vector2(x0, y0 + 32.0 * _s), "PRÉVISIONS · BAIE", _fs(13), UITheme.CORAL)
	UITheme.text(self, UITheme.font_bold(), Vector2(x0, y0 + 70.0 * _s), "Aujourd'hui", _fs(32), UITheme.TEXT)
	UITheme.text(self, UITheme.font(), Vector2(x0, y0 + 98.0 * _s), "Cliquez sur une heure pour naviguer dans ces conditions.", _fs(16), UITheme.TEXT_DIM)
	_draw_table()
	_draw_legend()
	_draw_map()

func _fs(v: float) -> int:
	return maxi(8, roundi(v * _s))

func _col_rect(i: int) -> Rect2:
	return Rect2(Vector2(_table_r.position.x + _label_w + _cell_w * i, _table_r.position.y), Vector2(_cell_w, _table_r.size.y))

func _cell(i: int, row: int) -> Rect2:
	var c := _col_rect(i)
	return Rect2(Vector2(c.position.x, _table_r.position.y + _head_h + _row_h * row), Vector2(_cell_w, _row_h))

func _draw_table() -> void:
	var caps := UITheme.font_caps(UITheme.px(2, _s))
	var fb := UITheme.font_bold()
	var gap := maxf(1.0, 2.0 * _s)
	# Colonne de l'heure en cours, surlignée en turquoise
	if _now_i >= 0 and _now_i < _rows.size():
		var nr := _col_rect(_now_i).grow(gap)
		draw_style_box(UITheme.panel_box(_s, Color(UITheme.TURQ, 0.10), Color(UITheme.TURQ, 0.8), 6.0), nr)
	# En-têtes d'heures
	for i in _rows.size():
		var cr := _col_rect(i)
		var hc := UITheme.TEXT_DIM
		if i == _now_i:
			hc = UITheme.TURQ
		if i == _selected:
			hc = UITheme.CORAL
		elif i == _hover:
			hc = UITheme.TEXT
		UITheme.text_mid(self, fb, Vector2(cr.get_center().x, cr.position.y + _head_h * 0.5), "%d h" % _rows[i].hour, _fs(17), hc, 0)
	# Lignes
	for r in ROWS.size():
		var key: String = ROWS[r]
		var ly := _table_r.position.y + _head_h + _row_h * r + _row_h * 0.5
		var lab: Array = ROW_LABELS[key]
		UITheme.text_mid(self, caps, Vector2(_table_r.position.x, ly - 7.0 * _s), str(lab[0]).to_upper(), _fs(12), UITheme.TEXT_DIM)
		if lab[1] != "":
			UITheme.text_mid(self, UITheme.font(), Vector2(_table_r.position.x, ly + 11.0 * _s), str(lab[1]), _fs(12), UITheme.TEXT_FAINT)
		for i in _rows.size():
			var cell := _cell(i, r).grow(-gap * 0.5)
			_draw_cell(cell, key, _rows[i])
	# Survol et sélection
	if _hover >= 0:
		var hr := _col_rect(_hover).grow(gap)
		draw_style_box(UITheme.panel_box(_s, Color(1, 1, 1, 0.04), UITheme.TEXT_DIM, 6.0), hr)
	if _selected >= 0:
		var sr := _col_rect(_selected).grow(gap)
		draw_style_box(UITheme.panel_box(_s, Color(0, 0, 0, 0), UITheme.CORAL, 6.0), sr)
		UITheme.text(self, caps, Vector2(sr.get_center().x, sr.end.y + (38.0 if _selected == _now_i else 22.0) * _s), "APPLIQUÉ", _fs(11), UITheme.CORAL, 0)
	if _now_i >= 0 and _now_i < _rows.size():
		var nc := _col_rect(_now_i)
		UITheme.text(self, caps, Vector2(nc.get_center().x, nc.end.y + 22.0 * _s), "MAINTENANT", _fs(11), UITheme.TURQ, 0)

func _draw_cell(r: Rect2, key: String, d: Dictionary) -> void:
	var fb := UITheme.font_bold()
	var c := r.get_center()
	match key:
		"wind", "gust":
			var v: float = d[key]
			var bg := UITheme.wind_color(v)
			draw_rect(r, bg)
			UITheme.text_mid(self, fb, c, str(roundi(v)), _fs(19), UITheme.ink_on(bg), 0)
		"dir":
			draw_rect(r, Color(1, 1, 1, 0.03))
			var b := deg_to_rad(float(d.dir) + 180.0)
			var dv := Vector2(sin(b), -cos(b))
			UITheme.arrow(self, c + Vector2(0, -4.0 * _s), dv, 24.0 * _s, 6.0 * _s, UITheme.TEXT)
			UITheme.text(self, UITheme.font(), Vector2(c.x, r.end.y - 4.0 * _s), UITheme.cardinal(d.dir), _fs(10), UITheme.TEXT_FAINT, 0)
		"swell":
			var sw: float = d.swell
			draw_rect(r, Color(UITheme.TURQ, 0.05 + 0.12 * clampf(sw / 3.0, 0.0, 1.0)))
			UITheme.text_mid(self, fb, c, UITheme.fr(sw), _fs(17), UITheme.TEXT, 0)
		"period":
			draw_rect(r, Color(1, 1, 1, 0.03))
			UITheme.text_mid(self, fb, c, str(roundi(d.period)), _fs(17), UITheme.TEXT, 0)
		"temp":
			var t: float = d.temp
			var tc := Color(0.35, 0.55, 0.85).lerp(UITheme.CORAL, clampf((t - 10.0) / 14.0, 0.0, 1.0))
			draw_rect(r, Color(tc, 0.28))
			UITheme.text_mid(self, fb, c, str(roundi(t)), _fs(17), UITheme.TEXT, 0)
		"cloud":
			var cl: float = d.cloud
			var g := lerpf(0.05, 0.55, cl / 100.0)
			draw_rect(r, Color(0.85, 0.88, 0.92, g * 0.6))
			UITheme.text_mid(self, fb, c, str(roundi(cl)), _fs(16), UITheme.TEXT if cl < 60.0 else UITheme.TEXT, 0)

func _draw_legend() -> void:
	var y := _table_r.end.y + 54.0 * _s
	var x := _table_r.position.x + _label_w
	var w := _table_r.size.x - _label_w
	UITheme.text_mid(self, UITheme.font_caps(UITheme.px(2, _s)), Vector2(_table_r.position.x, y + 5.0 * _s), "ÉCHELLE", _fs(11), UITheme.TEXT_FAINT)
	var n := 40
	for k in n:
		var kts := 40.0 * k / n
		draw_rect(Rect2(Vector2(x + w * k / n, y), Vector2(w / n + 1.0, 10.0 * _s)), UITheme.wind_color(kts))
	for kts in range(0, 41, 5):
		var tx := x + w * kts / 40.0
		UITheme.text(self, UITheme.font(), Vector2(tx, y + 30.0 * _s), str(kts), _fs(12), UITheme.TEXT_DIM, 0)
	UITheme.text(self, UITheme.font(), Vector2(x + w, y + 48.0 * _s), "nœuds", _fs(12), UITheme.TEXT_FAINT, 1)

func _draw_map() -> void:
	var r := _map_r
	draw_rect(r, Color(0.05, 0.13, 0.21))
	var to_px := func(wp: Vector2) -> Vector2:
		return r.position + (wp - _view.position) / _view.size * r.size
	var src := Rect2()
	if _map_style != null and _view.size.x > 1.0:
		var ts := _map_style.get_size()
		src = Rect2((_view.position - _map_rect.position) / _map_rect.size * ts, _view.size / _map_rect.size * ts)
		draw_texture_rect_region(_map_style, r, src)
	# Aperçu de l'heure survolée : rotation et force relative.
	var rot := 0.0
	var ratio := 1.0
	var shown := _hover if _hover >= 0 else _selected
	if shown >= 0 and shown < _rows.size():
		var cur_dir := float(UITheme.sget("wind_from_deg", 250.0))
		var cur_kts := maxf(1.0, float(UITheme.sget("wind_kts", 18.0)))
		rot = deg_to_rad(float(_rows[shown].dir) - cur_dir)
		ratio = float(_rows[shown].wind) / cur_kts
	var ft := _field_texture(ratio)
	if ft != null:
		draw_texture_rect(ft, r, false)
	var cell := r.size.x / GRID_N
	for a in _arrows:
		var wv: Vector2 = (a[1] as Vector2).rotated(rot) * ratio
		var p: Vector2 = to_px.call(a[0])
		var kts := wv.length() / 0.514444
		var l := cell * clampf(0.4 + kts / 45.0, 0.4, 0.95)
		UITheme.arrow(self, p + Vector2(1, 1.5) * _s, wv, l, maxf(2.0, 4.0 * _s), Color(0, 0.02, 0.06, 0.45))
		UITheme.arrow(self, p, wv, l, maxf(2.0, 4.0 * _s), Color(1, 1, 1, 0.92))
	# planchiste
	var pp := _player_pos()
	if pp != Vector2.INF and _view.has_point(pp):
		var q: Vector2 = to_px.call(pp)
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) / 1000.0 * 3.0)
		draw_circle(q, (9.0 + 4.0 * pulse) * _s, Color(UITheme.CORAL, 0.25 * (1.0 - pulse) + 0.1), true, -1.0, true)
		draw_circle(q, 5.5 * _s, Color.WHITE, true, -1.0, true)
		draw_circle(q, 4.0 * _s, UITheme.CORAL, true, -1.0, true)
		UITheme.text(self, UITheme.font_caps(UITheme.px(1, _s)), q + Vector2(10.0 * _s, -8.0 * _s), "VOUS", _fs(10), UITheme.TEXT, -1)
	draw_style_box(UITheme.panel_box(_s, Color(0, 0, 0, 0), UITheme.LINE_STRONG, 6.0), r)
	UITheme.text_mid(self, UITheme.font_bold(), Vector2(r.end.x - 16.0 * _s, r.position.y + 18.0 * _s), "N", _fs(14), UITheme.TEXT, 0)
	var cap := "VENT EN DIRECT"
	if shown >= 0 and shown < _rows.size():
		cap = "VENT À %d H" % _rows[shown].hour
	UITheme.text(self, UITheme.font_caps(UITheme.px(2, _s)), Vector2(r.position.x, r.position.y - 12.0 * _s), cap, _fs(12), UITheme.TEXT_DIM)

# --- Entrées ----------------------------------------------------------------

func _col_at(p: Vector2) -> int:
	var head := Rect2(_table_r.position + Vector2(_label_w, 0), Vector2(_table_r.size.x - _label_w, _table_r.size.y))
	if not head.has_point(p) or _cell_w <= 0.0:
		return -1
	return clampi(int((p.x - head.position.x) / _cell_w), 0, _rows.size() - 1)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _col_at(e.position)
		if h != _hover:
			_hover = h
			queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var c := _col_at(e.position)
		if c >= 0:
			_apply(c)
			accept_event()

func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause"):
		_close()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("ui_left") and not _rows.is_empty():
		_hover = posmod((_hover if _hover >= 0 else maxi(_selected, 0)) - 1, _rows.size())
		queue_redraw()
	elif e.is_action_pressed("ui_right") and not _rows.is_empty():
		_hover = posmod((_hover if _hover >= 0 else maxi(_selected, -1)) + 1, _rows.size())
		queue_redraw()
	elif e.is_action_pressed("ui_accept") and _hover >= 0 and not _close_btn.has_focus():
		_apply(_hover)
		get_viewport().set_input_as_handled()

func _apply(i: int) -> void:
	var d: Dictionary = _rows[i]
	_selected = i
	var w: float = d.wind
	var gust_pct := clampf((float(d.gust) / maxf(w, 0.1) - 1.0) * 100.0, 0.0, 60.0)
	var wind := clampf(roundf(w), 6.0, 40.0)
	var dir := fposmod(roundf(float(d.dir)), 360.0)
	var sw := clampf(snappedf(float(d.swell), 0.1), 0.0, 3.0)
	gust_pct = roundf(gust_pct)
	apply_conditions.emit(wind, dir, gust_pct, sw)
	# Si main applique ces valeurs dans Settings, on garde le même tableau à la réouverture.
	_applied_sig = "%.1f|%.0f|%.0f|%.2f" % [wind, dir, gust_pct, sw]
	queue_redraw()

func _close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()
