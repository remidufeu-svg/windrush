class_name Hud
extends Control
## Affichage tête haute épuré : texte et traits blancs, sans fond, dans les quatre coins.
## Un seul nœud dessiné dans _draw. main.gd appelle update_data(d) à chaque image.

const NOTIF_LIFE := 2.8
const NOTIF_MAX := 3
const MARGIN := 24.0
const MAP_VIEW_M := 900.0
const MAP_SIDE := 190.0

const WHITE := Color(1.0, 0.99, 0.97)
const WHITE_DIM := Color(1.0, 0.99, 0.97, 0.86)
const WHITE_FAINT := Color(1.0, 0.99, 0.97, 0.55)
const SHADE := Color(0.0, 0.03, 0.08, 0.62)
const REEF_ROCK := Color(0.86, 0.80, 0.70)

var _d: Dictionary = {}
var _notifs: Array = []
var _map_tex: Texture2D = null
var _map_rect := Rect2()
var _s := 1.0
var _time := 0.0
var _planing_glow := 0.0
var _fps_smooth := 0.0
var _map_white: ImageTexture = null
var _lighthouse := Vector2.INF
var _reefs: Array = []          # Terrain.REEFS (Vector4 x, z, rayon, profondeur)
var _reef_heads: Array = []     # Terrain.REEF_HEADS
var _reef_buoys: Array = []     # Terrain.REEF_BUOYS (Vector2)
var _hints: Array = []          # [touches, texte]
var _hint_t := 0.0              # temps depuis l'affichage des aides
var _hint_on := true
const HINT_SHOW := 7.0
# Pops près du rider (boost, figures), risée annoncée, score et combo
const POP_LIFE := 1.1
const GUST_LIFE := 4.5
var _pops: Array = []           # {text, kind, t}
var _gust := {}                 # {text, t}
var _wind_bottom := 0.0         # bas du bloc vent, pour placer l'alerte de risée
var _score_shown := 0.0
var _gain := 0                  # points gagnés récemment, cumulés
var _gain_t := 9.0
var _main: Node = null

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)
	visibility_changed.connect(func() -> void:
		if visible:
			_hint_on = true
			_hint_t = 0.0
			_hints.clear())

# --- API (contrat) -------------------------------------------------------

func update_data(d: Dictionary) -> void:
	_d = d
	var pp := int(d.get("points_pop", 0))
	if pp > 0:
		_gain = (_gain if _gain_t < 1.2 else 0) + pp
		_gain_t = 0.0
	queue_redraw()

func notify(text: String, kind: String = "info") -> void:
	if kind == "boost" or kind == "trick":
		_pops.push_back({"text": text, "kind": kind, "t": 0.0})
		while _pops.size() > 3:
			_pops.pop_front()
		queue_redraw()
		return
	if kind == "gust":
		_gust = {"text": text, "t": 0.0}
		queue_redraw()
		return
	for n in _notifs:
		if n.text == text:
			n.t = minf(n.t, 0.25)
			n.kind = kind
			return
	_notifs.push_front({"text": text, "kind": kind, "t": 0.0})
	while _notifs.size() > NOTIF_MAX:
		_notifs.pop_back()
	queue_redraw()

func set_map(tex: Texture2D, rect: Rect2) -> void:
	_map_tex = tex
	_map_rect = rect
	_map_white = _whiten_map(tex)
	_lighthouse = _find_lighthouse()
	_reefs = _const_array("REEFS")
	_reef_heads = _const_array("REEF_HEADS")
	_reef_buoys = _const_array("REEF_BUOYS")
	queue_redraw()

## Carte en blanc : eau transparente, terre blanche à 35 %, trait de côte blanc opaque.
## Calculée une seule fois. L'eau se reconnaît à sa teinte bleue (b > r) dans la carte de main.
func _whiten_map(tex: Texture2D) -> ImageTexture:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	var src := img.get_data()
	var land := PackedByteArray()
	land.resize(w * h)
	for k in w * h:
		land[k] = 1 if src[k * 3 + 2] <= src[k * 3] else 0
	var out := PackedByteArray()
	out.resize(w * h * 4)
	for y in h:
		for x in w:
			var k := y * w + x
			var a := 0
			if land[k] == 1:
				a = 90
				for dy in [-1, 0, 1]:
					var yy: int = y + dy
					if yy < 0 or yy >= h:
						continue
					for dx in [-1, 0, 1]:
						var xx: int = x + dx
						if xx >= 0 and xx < w and land[yy * w + xx] == 0:
							a = 255
			out[k * 4] = 255
			out[k * 4 + 1] = 255
			out[k * 4 + 2] = 255
			out[k * 4 + 3] = a
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out))

## Position du phare lue dans la classe Terrain si elle l'expose (const LIGHTHOUSE).
func _find_lighthouse() -> Vector2:
	for c in ProjectSettings.get_global_class_list():
		if str(c.get("class", "")) == "Terrain":
			var sc = load(str(c.get("path", "")))
			if sc is Script:
				var v = (sc as Script).get_script_constant_map().get("LIGHTHOUSE")
				if v is Vector2:
					return v
	return Vector2.INF

## Tableau constant de la classe Terrain, lu sans dépendance dure (vide s'il n'existe pas).
func _const_array(name: String) -> Array:
	var v = UITheme.class_const("Terrain", name, [])
	return v if v is Array else []

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_H:
		_hint_on = not (_hint_on and _hint_t < HINT_SHOW)
		_hint_t = 0.0
		queue_redraw()

# --- Boucle ----------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if _hint_t < HINT_SHOW + 1.0:
		_hint_t += delta
		queue_redraw()
	_planing_glow = move_toward(_planing_glow, 1.0 if _f("planing") > 0.6 else 0.0, delta * 4.0)
	var i := _notifs.size() - 1
	while i >= 0:
		_notifs[i].t += delta
		if _notifs[i].t > NOTIF_LIFE:
			_notifs.remove_at(i)
		i -= 1
	if not _notifs.is_empty():
		queue_redraw()
	var j := _pops.size() - 1
	while j >= 0:
		_pops[j].t += delta
		if _pops[j].t > POP_LIFE:
			_pops.remove_at(j)
		j -= 1
	if not _gust.is_empty():
		_gust.t += delta
		if _gust.t > GUST_LIFE:
			_gust = {}
	# score qui monte en douceur
	var sc := _f("score")
	if _score_shown != sc:
		var rate := maxf(absf(sc - _score_shown) * 6.0, 40.0)
		_score_shown = move_toward(_score_shown, sc, rate * delta)
	_gain_t += delta
	if not _pops.is_empty() or not _gust.is_empty() or _gain_t < 1.6 or _f("combo", 1.0) > 1.0:
		queue_redraw()

func _f(k: String, def: float = 0.0) -> float:
	var v = _d.get(k, def)
	if v == null:
		return def
	return float(v)

# --- Outils de dessin (blanc + ombre) -----------------------------------------

func _p(v: float) -> float:
	return v * _s

func _fs(v: float) -> int:
	return maxi(8, roundi(v * _s))

## Texte blanc avec contour sombre léger. align -1 gauche, 0 centre, 1 droite. Renvoie la largeur.
func _t(pos: Vector2, text: String, size: float, color: Color = WHITE, align: int = -1, kind: int = 0) -> float:
	var f: Font
	match kind:
		1:
			f = UITheme.font_bold()
		2:
			f = UITheme.font_caps(UITheme.px(2, _s))
			text = text.to_upper()
		_:
			f = UITheme.font()
	var fs := _fs(size)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := pos.x
	if align == 0:
		x -= w * 0.5
	elif align > 0:
		x -= w
	var outline := maxi(2, roundi(_p(4) if size >= 30.0 else _p(3)))
	draw_string_outline(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(SHADE, SHADE.a * color.a))
	draw_string(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	return w

func _ln(a: Vector2, b: Vector2, color: Color = WHITE, w: float = 1.5) -> void:
	var width := maxf(1.0, _p(w))
	draw_line(a, b, Color(SHADE, SHADE.a * color.a), width + maxf(1.5, _p(2)), true)
	draw_line(a, b, color, width, true)

func _arc(c: Vector2, r: float, a0: float, a1: float, color: Color = WHITE, w: float = 1.5) -> void:
	var width := maxf(1.0, _p(w))
	var n := maxi(6, int(absf(a1 - a0) * 12.0))
	draw_arc(c, r, a0, a1, n, Color(SHADE, SHADE.a * color.a), width + maxf(1.5, _p(2)), true)
	draw_arc(c, r, a0, a1, n, color, width, true)

func _arrow(c: Vector2, dir: Vector2, length: float, width: float, color: Color = WHITE) -> void:
	var off := Vector2(_p(1), _p(1.5))
	UITheme.arrow(self, c + off, dir, length, width, Color(SHADE, SHADE.a * color.a))
	UITheme.arrow(self, c, dir, length, width, color)

# --- Dessin ----------------------------------------------------------------

func _draw() -> void:
	_s = UITheme.ui_scale(self)
	var vp := size
	if _mm != null:
		_mm.visible = not _d.is_empty()
	if not _d.is_empty():
		_draw_bottom_left(vp)
		_draw_wind(vp)
		_draw_edge_wind(vp)
		_draw_top_left(vp)
		_draw_minimap(vp)
		_draw_hints(vp)
		_draw_gust(vp)
		_draw_pops(vp)
	_draw_notifs(vp)

# --- Bas gauche : vitesse, jauge, pictos, alertes ------------------------------

func _draw_bottom_left(vp: Vector2) -> void:
	var m := _p(MARGIN)
	var x := m
	var spd := maxf(0.0, _f("speed_kts"))
	var vmax := _f("max_speed_kts")
	var planing := clampf(_f("planing"), 0.0, 1.0)

	# Anneau de planing (fin), à gauche du chiffre
	var rr := _p(22)
	var rc := Vector2(x + rr, vp.y - m - _p(34))
	_arc(rc, rr, 0.0, TAU, WHITE_FAINT, 1.0)
	if planing > 0.01:
		_arc(rc, rr, -PI * 0.5, -PI * 0.5 + TAU * planing, WHITE.lerp(UITheme.TURQ, _planing_glow), 2.0)
	if _planing_glow > 0.01:
		draw_circle(rc, _p(4), Color(UITheme.TURQ, _planing_glow), true, -1.0, true)
	_t(Vector2(rc.x, rc.y + rr + _p(14)), "plane", 9, WHITE if _planing_glow > 0.5 else WHITE_FAINT, 0, 2)

	# Vitesse
	var sx := rc.x + rr + _p(14)
	var base_y := vp.y - m - _p(22)
	var w := _t(Vector2(sx, base_y), UITheme.fr(spd), 56, WHITE, -1, 1)
	_t(Vector2(sx + w + _p(6), base_y), "nds", 14, WHITE_DIM, -1, 2)
	_t(Vector2(sx, vp.y - m), "max " + UITheme.fr(vmax), 11, WHITE_DIM, -1, 2)

	# Pictos compacts à droite du chiffre
	var ix := sx + maxf(w + _p(52), _p(170))
	var iy := vp.y - m - _p(40)
	_icon_harness(Vector2(ix, iy), bool(_d.get("hooked", false)))
	_icon_straps(Vector2(ix + _p(54), iy), clampf(_f("in_straps"), 0.0, 1.0))
	_icon_stamina(Vector2(ix + _p(108), iy), clampf(_f("stamina", 1.0), 0.0, 1.0))

	# Jauge unique et fine : équilibre (marque), bordé (trait de remplissage), puissance (texte)
	var gw := _p(250)
	var gy := vp.y - m - _p(98)
	var st := str(_d.get("state", "sailing"))
	var on_board := st in ["sailing", "tack", "jibe", "air"]
	var y_top := gy
	if on_board:
		y_top = _draw_gauge(Vector2(x, gy), gw)

	# Messages courts quand il y a un risque
	var msgs: Array = []
	var bal := clampf((_f("force_ratio", 1.0) - 1.0) / 0.6, -1.0, 1.0)
	if bool(_d.get("spinout", false)):
		msgs.append(["Spin-out : soulagez le pied arrière", true])
	if on_board and st != "air" and bal > 0.62:
		msgs.append(["Catapulte : choquez ou abattez", true])
	elif on_board and st != "air" and bal < -0.62:
		msgs.append(["Dévent : bordez ou ramenez la voile", true])
	if _f("chatter") > 0.35:
		msgs.append(["Le nez broute", false])
	var y := y_top - _p(10)
	for mm in msgs:
		var col := WHITE if mm[1] else WHITE_DIM
		if mm[1]:
			col = WHITE.lerp(UITheme.CORAL, 0.35 + 0.35 * sin(_time * 12.0))
		_t(Vector2(x, y), str(mm[0]), 15, col, -1, 1)
		y -= _p(22)

	# Empannage : petite jauge d'arc
	var jibe = _d.get("jibe", {})
	if jibe is Dictionary and not jibe.is_empty():
		y = _draw_jibe(Vector2(x, y), jibe) - _p(8)

	# En l'air : trois lignes de texte
	if str(_d.get("state", "")) == "air":
		var rows := [
			"rotation %d°" % roundi(absf(_f("air_rot_deg"))),
			"vol " + UITheme.fr(_f("air_time")) + " s",
			"hauteur " + UITheme.fr(_f("height_m")) + " m",
		]
		for row in rows:
			_t(Vector2(x, y), row, 15, WHITE, -1, 1)
			y -= _p(20)

## Renvoie le haut de la zone occupée.
func _draw_gauge(pos: Vector2, gw: float) -> float:
	var bal := clampf((_f("force_ratio", 1.0) - 1.0) / 0.6, -1.0, 1.0)
	var sheet := clampf(_f("sheet"), 0.0, 1.0)
	var x0 := pos.x
	var y := pos.y
	# Libellés aux extrémités
	_t(Vector2(x0, y - _p(7)), "dévent", 9, WHITE_FAINT, -1, 2)
	_t(Vector2(x0 + gw, y - _p(7)), "catapulte", 9, WHITE_FAINT, 1, 2)
	if _d.has("power"):
		var pw := clampf(_f("power"), -1.0, 1.0)
		var pc := WHITE_DIM
		if pw > 0.33:
			pc = WHITE.lerp(UITheme.CORAL, 0.5)
		_t(Vector2(x0 + gw * 0.5, y - _p(7)), str(_d.get("power_label", "")), 10, pc, 0, 2)
	# Trait de base et zones de danger (traits plus épais aux bouts)
	_ln(Vector2(x0, y), Vector2(x0 + gw, y), WHITE_FAINT, 1.0)
	_ln(Vector2(x0, y), Vector2(x0 + gw * 0.18, y), Color(UITheme.CORAL, 0.7), 2.0)
	_ln(Vector2(x0 + gw * 0.82, y), Vector2(x0 + gw, y), Color(UITheme.CORAL, 0.7), 2.0)
	_ln(Vector2(x0 + gw * 0.5, y - _p(3)), Vector2(x0 + gw * 0.5, y + _p(3)), WHITE_DIM, 1.0)
	# Marque d'équilibre
	var bx := x0 + gw * (0.5 + 0.5 * bal)
	var mc := WHITE
	if absf(bal) > 0.62:
		mc = WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * sin(_time * 14.0))
	_ln(Vector2(bx, y - _p(6)), Vector2(bx, y + _p(6)), mc, 3.0)
	# Bordé : fin trait sous la jauge
	var sy := y + _p(9)
	draw_line(Vector2(x0, sy), Vector2(x0 + gw, sy), Color(SHADE, 0.3), maxf(1.0, _p(2)))
	draw_line(Vector2(x0, sy), Vector2(x0 + gw * sheet, sy), WHITE_DIM, maxf(1.0, _p(2)))
	return y - _p(20)

func _icon_harness(c: Vector2, hooked: bool) -> void:
	var col := WHITE if hooked else WHITE_FAINT
	_ln(c + Vector2(-_p(9), -_p(10)), c + Vector2(0, -_p(2)), col, 1.6)
	_ln(c + Vector2(_p(9), -_p(10)), c + Vector2(0, -_p(2)), col, 1.6)
	_ln(c + Vector2(0, _p(9)), c + Vector2(0, _p(2)), col, 1.6)
	_arc(c + Vector2(_p(3), _p(2)), _p(3), PI, TAU, col, 1.6)
	_t(Vector2(c.x, c.y + _p(24)), "harnais", 8, col, 0, 2)

func _icon_straps(c: Vector2, v: float) -> void:
	_arc(c + Vector2(-_p(6), _p(3)), _p(5), PI, TAU, WHITE if v > 0.25 else WHITE_FAINT, 1.6)
	_arc(c + Vector2(_p(6), _p(3)), _p(5), PI, TAU, WHITE if v > 0.75 else WHITE_FAINT, 1.6)
	_ln(c + Vector2(-_p(13), _p(4)), c + Vector2(_p(13), _p(4)), WHITE_DIM, 1.2)
	_t(Vector2(c.x, c.y + _p(24)), "straps", 8, WHITE if v > 0.5 else WHITE_FAINT, 0, 2)

func _icon_stamina(c: Vector2, v: float) -> void:
	var col := WHITE
	if v < 0.25:
		col = WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * sin(_time * 10.0))
	_arc(c, _p(10), 0.0, TAU, WHITE_FAINT, 1.0)
	if v > 0.005:
		_arc(c, _p(10), -PI * 0.5, -PI * 0.5 + TAU * v, col, 2.0)
	_t(Vector2(c.x, c.y + _p(24)), "énergie", 8, col if v < 0.25 else WHITE_DIM, 0, 2)

func _draw_jibe(pos: Vector2, j: Dictionary) -> float:
	var phi := float(j.get("phi", 0.0))
	var wmin := float(j.get("win_min", 1.2))
	var wmax := float(j.get("win_max", 1.9))
	var flipped := bool(j.get("flipped", false))
	var top := maxf(PI, wmax * 1.15)
	var rad := _p(34)
	var c := Vector2(pos.x + rad, pos.y - _p(6))
	var to_a := func(v: float) -> float: return PI + PI * clampf(v / top, 0.0, 1.0)
	_arc(c, rad, PI, TAU, WHITE_FAINT, 2.0)
	var inside := phi >= wmin and phi <= wmax
	var wc := WHITE if not flipped else WHITE_FAINT
	if inside and not flipped:
		wc = WHITE.lerp(UITheme.TURQ, 0.5 + 0.5 * sin(_time * 14.0))
	_arc(c, rad, to_a.call(wmin), to_a.call(wmax), wc, 4.0)
	var a: float = to_a.call(phi)
	_ln(c, c + Vector2(cos(a), sin(a)) * (rad + _p(5)), UITheme.CORAL, 2.0)
	var msg := "empannage"
	var col := WHITE_DIM
	if flipped:
		msg = "voile changée"
		col = WHITE
	elif inside:
		msg = "changez la voile : E"
		col = WHITE
	elif phi > wmax:
		msg = "trop tard"
		col = WHITE.lerp(UITheme.CORAL, 0.6)
	_t(Vector2(c.x + rad + _p(12), c.y), msg, 14, col, -1, 1)
	return c.y - rad

# --- Haut droite : le vent -----------------------------------------------------

func _wind_from() -> float:
	return _f("wind_from_deg", float(UITheme.sget("wind_from_deg", 250.0)))

func _draw_wind(vp: Vector2) -> void:
	var m := _p(MARGIN)
	var rad := _p(46)
	var c := Vector2(vp.x - m - rad, m + rad)
	var heading := _f("heading_deg")
	var wfrom := _wind_from()
	var gust := _f("gust", 1.0)
	# Cercle fin, repère de l'étrave en haut
	_arc(c, rad, 0.0, TAU, WHITE_FAINT, 1.0)
	_ln(c + Vector2(0, -rad - _p(5)), c + Vector2(0, -rad + _p(5)), WHITE, 2.0)
	# Petite planche au centre
	_ln(c + Vector2(0, -_p(10)), c + Vector2(0, _p(10)), WHITE_DIM, 3.0)
	# Grande flèche : vers où souffle le vent, dans le repère planche (étrave en haut)
	var rel := deg_to_rad(wfrom + 180.0 - heading)
	var dir := Vector2(sin(rel), -cos(rel))
	var acol := WHITE
	if gust > 1.12:
		acol = WHITE.lerp(UITheme.CORAL, 0.45)
	_arrow(c, dir, rad * 1.75, _p(11), acol)

	# Textes sous le cercle, alignés à droite
	var x := vp.x - m
	var y := c.y + rad + _p(30)
	var tw := _f("true_wind_kts", float(UITheme.sget("wind_kts", 18.0)))
	_t(Vector2(x, y), "Vent du %s  %d nds" % [UITheme.cardinal(wfrom), roundi(tw)], 20, WHITE, 1, 1)
	y += _p(20)
	var gtxt := "vent régulier"
	var gcol := WHITE_FAINT
	if gust > 1.05:
		gtxt = "rafale +%d %%" % roundi((gust - 1.0) * 100.0)
		gcol = WHITE if gust < 1.12 else WHITE.lerp(UITheme.CORAL, 0.5)
	elif gust < 0.95:
		gtxt = "molle %d %%" % roundi((gust - 1.0) * 100.0)
		gcol = WHITE_DIM
	_t(Vector2(x, y), gtxt, 11, gcol, 1, 2)
	y += _p(22)
	var twa := _f("twa_deg")
	_t(Vector2(x, y), "cap %03d°  ·  %d° au vent  ·  %s" % [posmod(roundi(heading), 360), roundi(absf(twa)), UITheme.point_of_sail(twa)], 10, WHITE_DIM, 1, 2)
	y += _p(16)
	var tack := "tribord amures" if twa >= 0.0 else "bâbord amures"
	_t(Vector2(x, y), "%s  ·  apparent %d nds" % [tack, roundi(_f("apparent_wind_kts"))], 10, WHITE_FAINT, 1, 2)
	# Météo du moment, discrète
	var meteo := str(_d.get("meteo", ""))
	var naz := _is_nazare()
	if meteo != "" or naz:
		y += _p(22)
		var mw := 0.0
		if meteo != "":
			mw = _t(Vector2(x, y), "météo  ·  " + meteo, 11, WHITE_DIM, 1, 2) + _p(14)
		if naz:
			_t(Vector2(x - mw, y), "nazaré", 11, Color(WHITE.lerp(UITheme.CORAL, 0.55), 0.95), 1, 2)
	_wind_bottom = y

## Chevron au bord de l'écran, du côté d'où vient le vent par rapport à la caméra.
func _draw_edge_wind(vp: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var fwd := -cam.global_transform.basis.z
	var flat := Vector2(fwd.x, fwd.z)
	if flat.length_squared() < 1e-6:
		return
	var cam_b := rad_to_deg(atan2(flat.x, -flat.y))
	var rel := deg_to_rad(_wind_from() - cam_b)
	var d := Vector2(sin(rel), -cos(rel))   # écran : haut = devant la caméra
	var ctr := vp * 0.5
	var half := vp * 0.5 - Vector2(_p(14), _p(14))
	var k := minf(half.x / maxf(absf(d.x), 1e-4), half.y / maxf(absf(d.y), 1e-4))
	var p := ctr + d * k
	# Reste hors des coins occupés par l'affichage
	if absf(absf(p.y - ctr.y) - half.y) < 1.0:
		p.x = clampf(p.x, vp.x * 0.22, vp.x * 0.78)
	else:
		p.y = clampf(p.y, vp.y * 0.3, vp.y * 0.7)
	# Le chevron pointe vers l'intérieur : le vent entre par ce bord.
	var inward := -d
	var n := Vector2(-inward.y, inward.x)
	var sz := _p(17)
	var tip := p + inward * sz
	var pulse := 0.65 + 0.2 * sin(_time * 3.0)
	_ln(p + n * sz, tip, Color(WHITE, pulse), 3.0)
	_ln(p - n * sz, tip, Color(WHITE, pulse), 3.0)
	_ln(p + n * sz + inward * sz * 0.9, tip + inward * sz * 0.9, Color(WHITE, pulse * 0.6), 2.0)
	_ln(p - n * sz + inward * sz * 0.9, tip + inward * sz * 0.9, Color(WHITE, pulse * 0.6), 2.0)

# --- Haut gauche : score et régate ----------------------------------------------

func _draw_top_left(_vp: Vector2) -> void:
	var m := _p(MARGIN)
	var y := m
	var race = _d.get("race", {})
	var racing: bool = race is Dictionary and not race.is_empty() and bool(race.get("active", false))
	if racing:
		y = _draw_race(Vector2(m, y), race) + _p(14)
	var sc := _f("score")
	var combo := int(_f("combo", 1.0))
	if racing or sc > 0.0 or combo > 1:
		_t(Vector2(m, y + _p(12)), "score", 10, WHITE_DIM, -1, 2)
		var w := _t(Vector2(m, y + _p(38)), _thousands(roundi(_score_shown)), 22, WHITE, -1, 1)
		var cx := m + w + _p(12)
		if combo > 1:
			var ct := clampf(_f("combo_t"), 0.0, 1.0)
			var ccol := WHITE.lerp(UITheme.CORAL, 0.35 + 0.13 * float(combo - 1))
			if ct < 0.25:
				ccol.a = 0.6 + 0.4 * absf(sin(_time * 10.0))
			var cw := _t(Vector2(cx, y + _p(38)), "×%d" % combo, 22, ccol, -1, 1)
			var by := y + _p(45)
			_ln(Vector2(cx, by), Vector2(cx + cw, by), WHITE_FAINT, 1.0)
			if ct > 0.0:
				draw_line(Vector2(cx, by), Vector2(cx + cw * ct, by), ccol, maxf(1.0, _p(2)), true)
			cx += cw + _p(10)
		if _gain_t < 1.6 and _gain > 0:
			var ga := clampf((1.6 - _gain_t) / 0.5, 0.0, 1.0)
			_t(Vector2(cx, y + _p(38) - _p(10) * _gain_t), "+" + _thousands(_gain), 14, Color(WHITE.lerp(UITheme.TURQ, 0.4), ga), -1, 1)
		y += _p(54)
	if UITheme.qget("show_fps", false):
		_draw_fps(Vector2(m, y))

func _thousands(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	for i in t.length():
		out += t[i]
		var rest := t.length() - 1 - i
		if rest > 0 and rest % 3 == 0:
			out += " "
	return ("-" if n < 0 else "") + out

func _draw_race(pos: Vector2, race: Dictionary) -> float:
	var x := pos.x
	var y := pos.y + _p(12)
	var phase := str(race.get("phase", ""))
	var titles := {"prep": "départ dans", "racing": "en course", "ocs": "départ anticipé : repassez la ligne", "finished": "arrivée"}
	var tcol := WHITE_DIM
	if phase == "ocs":
		tcol = WHITE.lerp(UITheme.CORAL, 0.6)
	var legs := int(race.get("legs", 0))
	var leg := int(race.get("leg", 0))
	var head := "régate  ·  " + str(titles.get(phase, phase))
	if legs > 0 and phase == "racing" and leg >= 1:
		head += "  ·  bord %d/%d" % [mini(leg, legs), legs]
	_t(Vector2(x, y), head, 10, tcol, -1, 2)
	var big: String
	var bc := WHITE
	if phase == "prep":
		var cd := maxf(0.0, float(race.get("countdown_s", 0.0)))
		big = UITheme.fmt_time(cd, 1 if cd < 10.0 else 0)
		if cd < 10.0:
			bc = WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * cos(_time * 8.0))
	else:
		big = UITheme.fmt_time(float(race.get("elapsed_s", 0.0)))
	y += _p(40)
	_t(Vector2(x, y), big, 38, bc, -1, 1)
	var nm := str(race.get("next_mark", ""))
	if nm != "" and phase != "finished":
		y += _p(30)
		var rel := deg_to_rad(float(race.get("next_bearing_deg", 0.0)) - _f("heading_deg"))
		_arrow(Vector2(x + _p(10), y - _p(6)), Vector2(sin(rel), -cos(rel)), _p(20), _p(6), WHITE)
		var dist := float(race.get("next_dist", 0.0))
		var dtxt := ("%d m" % roundi(dist)) if dist < 1000.0 else (UITheme.fr(dist / 1000.0, 2) + " km")
		var w := _t(Vector2(x + _p(28), y), dtxt, 18, WHITE, -1, 1)
		_t(Vector2(x + _p(36) + w, y), nm, 14, WHITE_DIM)
	# temps de chaque bord terminé, record perso signalé
	var lt = race.get("leg_times", [])
	var lb = race.get("leg_best", [])
	if lt is Array and not lt.is_empty():
		y += _p(8)
		var first := maxi(0, lt.size() - 4)
		for i in range(first, lt.size()):
			y += _p(17)
			var tv := float(lt[i])
			var rec: bool = lb is Array and i < lb.size() and float(lb[i]) > 0.0 and tv <= float(lb[i]) + 0.05
			var lw := _t(Vector2(x, y), "bord %d" % (i + 1), 10, WHITE_DIM, -1, 2)
			var vw := _t(Vector2(x + maxf(lw, _p(52)) + _p(8), y), UITheme.fmt_time(tv, 1), 14, WHITE if not rec else WHITE.lerp(UITheme.TURQ, 0.5), -1, 1)
			if rec:
				_t(Vector2(x + maxf(lw, _p(52)) + vw + _p(16), y), "record", 9, Color(WHITE.lerp(UITheme.TURQ, 0.5), 0.9), -1, 2)
	var rpts := int(race.get("points", 0))
	if rpts > 0:
		y += _p(20)
		_t(Vector2(x, y), "empannages  +" + _thousands(rpts), 10, WHITE_DIM, -1, 2)
	var best = race.get("best_s", -1.0)
	if best != null and float(best) > 0.0:
		y += _p(22)
		_t(Vector2(x, y), "meilleur " + UITheme.fmt_time(float(best)), 10, WHITE_DIM, -1, 2)
	return y

# --- Bas droite : mini-carte ----------------------------------------------------

## Masque à bords fondus : la carte se dissout dans la scène (carré arrondi doux).
const _MAP_SHADER := """
shader_type canvas_item;
uniform vec2 rect_size = vec2(190.0);
varying vec2 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	vec2 q = lp / rect_size * 2.0 - 1.0;
	float d = pow(pow(abs(q.x), 4.0) + pow(abs(q.y), 4.0), 0.25);
	COLOR.a *= 1.0 - smoothstep(0.58, 1.0, d);
}
"""

## Nœud enfant qui porte le masque ; le dessin est fait par Hud._paint_minimap.
class _MiniMap extends Control:
	var hud: Node

	func _draw() -> void:
		if hud != null:
			hud.call("_paint_minimap", self)

var _mm: _MiniMap = null

func _ensure_minimap() -> void:
	if _mm != null:
		return
	_mm = _MiniMap.new()
	_mm.hud = self
	_mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = _MAP_SHADER
	mat.shader = sh
	_mm.material = mat
	add_child(_mm)

func _draw_minimap(vp: Vector2) -> void:
	_ensure_minimap()
	var m := _p(MARGIN)
	var side := _p(MAP_SIDE)
	var r := Rect2(Vector2(vp.x - m - side, vp.y - m - side), Vector2(side, side))
	if _mm.position != r.position or _mm.size != r.size:
		_mm.position = r.position
		_mm.size = r.size
		(_mm.material as ShaderMaterial).set_shader_parameter("rect_size", r.size)
	_mm.queue_redraw()

func _paint_minimap(ci: CanvasItem) -> void:
	var side: float = (ci as Control).size.x
	var r := Rect2(Vector2.ZERO, (ci as Control).size)
	var pos3 = _d.get("pos", Vector3.ZERO)
	var pos := Vector2(pos3.x, pos3.z) if pos3 is Vector3 else Vector2.ZERO
	var view := Rect2(pos - Vector2(MAP_VIEW_M, MAP_VIEW_M) * 0.5, Vector2(MAP_VIEW_M, MAP_VIEW_M))
	if _map_rect.size.x > 1.0 and _map_rect.size.y > 1.0:
		var vs := Vector2(minf(MAP_VIEW_M, _map_rect.size.x), minf(MAP_VIEW_M, _map_rect.size.y))
		view.size = vs
		view.position.x = clampf(pos.x - vs.x * 0.5, _map_rect.position.x, _map_rect.end.x - vs.x)
		view.position.y = clampf(pos.y - vs.y * 0.5, _map_rect.position.y, _map_rect.end.y - vs.y)

	# Voile blanc léger sous la carte (fondu par le masque)
	ci.draw_rect(r, Color(1, 1, 1, 0.16))
	if _map_white != null and _map_rect.size.x > 1.0:
		var ts := _map_white.get_size()
		var src := Rect2((view.position - _map_rect.position) / _map_rect.size * ts, view.size / _map_rect.size * ts)
		ci.draw_texture_rect_region(_map_white, r, src)

	var to_screen := func(w: Vector2) -> Vector2:
		return (w - view.position) / view.size * r.size

	# Récifs : tache rocheuse discrète, têtes de roche plus marquées
	var m2px := r.size.x / view.size.x
	var grown := view.grow(80.0)
	for rf in _reefs:
		if rf is Vector4 and grown.has_point(Vector2(rf.x, rf.y)):
			var c: Vector2 = to_screen.call(Vector2(rf.x, rf.y))
			var rr: float = maxf(_p(8), rf.z * m2px)
			for k in 4:
				var f := 1.0 - float(k) * 0.22
				ci.draw_circle(c, rr * f, Color(REEF_ROCK, 0.10 + 0.06 * float(k)), true, -1.0, true)
			ci.draw_circle(c, rr, Color(REEF_ROCK, 0.35), false, maxf(1.0, _p(0.8)), true)
	for hd in _reef_heads:
		if hd is Vector4 and grown.has_point(Vector2(hd.x, hd.y)):
			var hc: Vector2 = to_screen.call(Vector2(hd.x, hd.y))
			ci.draw_circle(hc, maxf(_p(1.6), hd.z * m2px), Color(REEF_ROCK, 0.6), true, -1.0, true)

	if _lighthouse != Vector2.INF and view.has_point(_lighthouse):
		var lp: Vector2 = to_screen.call(_lighthouse)
		ci.draw_circle(lp, _p(2.5), WHITE, true, -1.0, true)
		ci.draw_circle(lp, _p(6), WHITE, false, maxf(1.0, _p(1.2)), true)

	# Flèche du vent, large et blanche
	var wf := deg_to_rad(_wind_from())
	var wto := -Vector2(sin(wf), -cos(wf))
	UITheme.arrow(ci, r.get_center(), wto, side * 0.55, _p(16), Color(WHITE, 0.55))

	# Bouées de danger isolé : point noir à bande rouge, liseré blanc pour la lisibilité
	for b in _reef_buoys:
		if b is Vector2 and view.has_point(b):
			var bp: Vector2 = to_screen.call(b)
			var br := _p(3.6)
			ci.draw_circle(bp, br + _p(1), Color(1, 1, 1, 0.85), true, -1.0, true)
			ci.draw_circle(bp, br, Color(0.05, 0.05, 0.06), true, -1.0, true)
			ci.draw_line(bp - Vector2(br * 0.92, 0), bp + Vector2(br * 0.92, 0), Color(0.86, 0.12, 0.1), maxf(1.0, br * 0.62), true)

	_paint_marks(ci, r, to_screen)

	# Planchiste : flèche blanche avec ombre
	var yaw := _f("yaw")
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var nrm := Vector2(-fwd.y, fwd.x)
	var pp: Vector2 = to_screen.call(pos)
	var sz := _p(11)
	var tri := PackedVector2Array([pp + fwd * sz, pp - fwd * sz * 0.7 + nrm * sz * 0.65, pp - fwd * sz * 0.3, pp - fwd * sz * 0.7 - nrm * sz * 0.65])
	var tri_sh := PackedVector2Array()
	for q in tri:
		tri_sh.append(q + Vector2(_p(1), _p(1.5)))
	ci.draw_colored_polygon(tri_sh, SHADE)
	ci.draw_colored_polygon(tri, WHITE)

	# Nord en haut, dans la zone lisible du masque
	var f := UITheme.font_bold()
	var fs := _fs(13)
	var nw := f.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var np := Vector2(r.size.x * 0.5 - nw * 0.5, r.size.y * 0.16 + _p(5))
	ci.draw_string_outline(f, np, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(_p(3))), SHADE)
	ci.draw_string(f, np, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, WHITE)
	ci.draw_line(Vector2(r.size.x * 0.5, r.size.y * 0.16 + _p(9)), Vector2(r.size.x * 0.5, r.size.y * 0.16 + _p(15)), WHITE, maxf(1.0, _p(1.5)), true)

# --- Bas centre : rappel des commandes (discret, s'efface) ------------------------

## [actions, flèches, texte] selon le schéma de commandes.
const _HINTS_FLECHES := [
	[["border", "deborder"], "↑/↓", "Border · Choquer"],
	[["gauche", "droite"], "←/→", "Tourner"],
]
const _HINTS_CLASSIQUE := [
	[["abattre", "lofer"], "↑/↓", "Abattre · Lofer"],
	[["deborder", "border"], "←/→", "Choquer · Border"],
]
const _HINTS_COMMON := [
	[["saut"], "", "Saut"],
	[["manoeuvre"], "", "Manœuvre"],
	[["harnais"], "", "Harnais"],
	[["vue"], "", "Vue"],
	[["carte"], "", "Carte"],
	[["pause"], "", "Pause"],
]

func _build_hints() -> void:
	_hints.clear()
	var defs: Array = (_HINTS_CLASSIQUE if UITheme.controls_scheme() == "classique" else _HINTS_FLECHES) + _HINTS_COMMON
	for h in defs:
		var keys := UITheme.keys_label(h[0])
		var arrows: String = h[1]
		var label := keys
		if arrows != "":
			label = arrows if keys == "" else (arrows + "  " + keys)
		if label != "":
			_hints.append([label, h[2]])
	_hints.append(["H", "Aide"])

func _on_setting_changed(key: String) -> void:
	if key == "controls":
		_hints.clear()
		_hint_on = true
		_hint_t = 0.0
		queue_redraw()

func _draw_hints(vp: Vector2) -> void:
	var a := 0.0
	if _hint_on:
		a = clampf((HINT_SHOW - _hint_t) / 0.8, 0.0, 1.0)
	if a <= 0.01:
		return
	if _hints.is_empty():
		_build_hints()
	var fk := UITheme.font_bold()
	var fd := UITheme.font()
	var ks := _fs(12)
	var ds := _fs(13)
	var pad := _p(7)
	var gap := _p(18)
	var kh := _p(22)
	var total := 0.0
	var widths: Array = []
	for h in _hints:
		var kw := fk.get_string_size(h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, ks).x + pad * 2.0
		var dw := fd.get_string_size(h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, ds).x
		widths.append([kw, dw])
		total += kw + _p(6) + dw + gap
	total -= gap
	var x := vp.x * 0.5 - total * 0.5
	var cy := vp.y - _p(MARGIN) - kh * 0.5
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.18 * a)
	box.border_color = Color(1, 1, 1, 0.7 * a)
	box.set_border_width_all(maxi(1, roundi(_s)))
	box.set_corner_radius_all(roundi(_p(5)))
	box.anti_aliasing = true
	for i in _hints.size():
		var kw: float = widths[i][0]
		var dw: float = widths[i][1]
		var kr := Rect2(Vector2(x, cy - kh * 0.5), Vector2(kw, kh))
		draw_style_box(box, kr)
		_t(Vector2(kr.get_center().x, cy + _p(4.5)), _hints[i][0], 12, Color(WHITE, a), 0, 1)
		_t(Vector2(kr.end.x + _p(6), cy + _p(4.5)), _hints[i][1], 13, Color(WHITE, 0.92 * a))
		x += kw + _p(6) + dw + gap

## Compteur d'images par seconde, lisible, en haut à gauche (sous le score s'il est affiché).
func _draw_fps(pos: Vector2) -> void:
	var fps := _f("fps", Engine.get_frames_per_second())
	_fps_smooth = fps if _fps_smooth <= 0.0 else lerpf(_fps_smooth, fps, 0.1)
	var col := WHITE
	if _fps_smooth < 30.0:
		col = WHITE.lerp(UITheme.CORAL, 0.75)
	elif _fps_smooth < 50.0:
		col = WHITE.lerp(UITheme.CORAL, 0.3)
	var w := _t(Vector2(pos.x, pos.y + _p(24)), str(roundi(_fps_smooth)), 24, col, -1, 1)
	_t(Vector2(pos.x + w + _p(6), pos.y + _p(24)), "fps", 11, WHITE_DIM, -1, 2)

# --- Notifications (haut, texte seul) -------------------------------------------

func _draw_notifs(vp: Vector2) -> void:
	var y := _p(MARGIN) + _p(20)
	for n in _notifs:
		var t: float = n.t
		var kind: String = n.kind
		var appear := clampf(t / 0.2, 0.0, 1.0)
		var fade := clampf((NOTIF_LIFE - t) / 0.45, 0.0, 1.0)
		var a := appear * fade
		var dy := _p(8) * (1.0 - appear)
		var col := Color(WHITE, a)
		var size := 18.0
		var style := 1
		match kind:
			"good":
				col = Color(WHITE.lerp(UITheme.TURQ, 0.35), a)
			"warn", "bad":
				col = Color(WHITE.lerp(UITheme.CORAL, 0.45), a)
			"trick":
				size = 24.0
				style = 2
		_t(Vector2(vp.x * 0.5, y - dy), str(n.text), size, col, 0, style)
		y += _p(size + 10.0)

## Parcours de slalom sur la mini-carte : bouées d'empannage 1..N-1, puis ligne de départ
## (2 cônes) et ligne d'arrivée (2 cônes). La cible du moment est mise en avant.
func _paint_marks(ci: CanvasItem, r: Rect2, to_screen: Callable) -> void:
	var marks = _d.get("marks", [])
	if not (marks is Array) or marks.is_empty():
		return
	var race = _d.get("race", {})
	var legs := 0
	var leg := 0
	if race is Dictionary:
		legs = int(race.get("legs", 0))
		leg = int(race.get("leg", 0))
	var lo := r.position + r.size * 0.2
	var hi := r.end - r.size * 0.2
	var pts: Array = []
	for mk in marks:
		if mk is Vector3:
			pts.append((to_screen.call(Vector2(mk.x, mk.z)) as Vector2).clamp(lo, hi))
	var n_buoys := pts.size() - 4 if pts.size() >= 4 and legs > 0 else pts.size()
	var pulse := 0.6 + 0.4 * sin(_time * 5.0)
	# lignes de départ et d'arrivée : deux cônes reliés
	if n_buoys < pts.size():
		var lines := [[pts[n_buoys], pts[n_buoys + 1], leg == 0], [pts[n_buoys + 2], pts[n_buoys + 3], legs > 0 and leg >= legs]]
		for ln in lines:
			var a: Vector2 = ln[0]
			var b: Vector2 = ln[1]
			var hot: bool = ln[2]
			var col := Color(UITheme.CORAL, pulse) if hot else Color(WHITE, 0.8)
			ci.draw_line(a, b, col, maxf(1.0, _p(1.5)), true)
			ci.draw_circle(a, _p(2.5), col, true, -1.0, true)
			ci.draw_circle(b, _p(2.5), col, true, -1.0, true)
	# bouées d'empannage, numérotées
	var f := UITheme.font_bold()
	var fs := _fs(9)
	for i in n_buoys:
		var mp: Vector2 = pts[i]
		var hot := legs > 0 and leg == i + 1
		var rad := _p(7.5) if hot else (_p(6) if legs > 0 else _p(4.5))
		ci.draw_circle(mp, rad, UITheme.CORAL if hot or legs == 0 else Color(UITheme.CORAL, 0.55), true, -1.0, true)
		ci.draw_circle(mp, rad, WHITE, false, maxf(1.0, _p(1)), true)
		if hot:
			ci.draw_circle(mp, rad + _p(4) * pulse, Color(WHITE, 0.5 * (1.0 - pulse) + 0.2), false, maxf(1.0, _p(1)), true)
		if legs > 0:
			var lbl := str(i + 1)
			var tw := f.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ci.draw_string(f, mp + Vector2(-tw * 0.5, fs * 0.36), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UITheme.NIGHT, 1.0) if hot else Color(WHITE, 0.95))

# --- Pops près du rider : boost et figures ------------------------------------

## Mode Nazaré actif sur main (houle géante), lu sans dépendance dure.
func _is_nazare() -> bool:
	_find_main()
	return _main != null and _main.get("nazare") == true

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

func _rider_screen() -> Variant:
	_find_main()
	var cam: Camera3D = null
	var pl: Node3D = null
	if _main != null:
		var c = _main.get("camera")
		if c is Camera3D:
			cam = c
		var p = _main.get("player")
		if p is Node3D:
			pl = p
	if cam == null:
		cam = get_viewport().get_camera_3d()
	if cam == null or pl == null:
		return null
	var wp := pl.global_position + Vector3(0, 2.2, 0)
	if cam.is_position_behind(wp):
		return null
	return cam.unproject_position(wp)

func _draw_pops(vp: Vector2) -> void:
	if _pops.is_empty():
		return
	var at = _rider_screen()
	var base: Vector2 = at if at is Vector2 else Vector2(vp.x * 0.5, vp.y * 0.42)
	base.x = clampf(base.x, _p(160), vp.x - _p(160))
	base.y = clampf(base.y, _p(120), vp.y - _p(160))
	var n := _pops.size()
	for i in n:
		var pop: Dictionary = _pops[i]
		var t: float = pop.t
		var k := clampf(t / 0.18, 0.0, 1.0)
		# entrée avec léger rebond, puis montée et fondu
		var sc := 0.4 + 0.6 * k + 0.35 * sin(k * PI) if t < 0.18 else 1.0
		var a := clampf(t / 0.08, 0.0, 1.0) * clampf((POP_LIFE - t) / 0.35, 0.0, 1.0)
		var rise := _p(70) * ease(clampf(t / POP_LIFE, 0.0, 1.0), 0.6)
		var stack := _p(40) * float(n - 1 - i)
		var pos := base + Vector2(0, -rise - stack)
		var col := UITheme.CORAL if pop.kind == "boost" else WHITE.lerp(UITheme.CORAL, 0.55)
		col.a = a
		var size := 40.0 if pop.kind == "boost" else 32.0
		draw_set_transform(pos, 0.0, Vector2(sc, sc))
		_t(Vector2.ZERO, str(pop.text), size, col, 0, 1)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# --- Risée annoncée : discrète, sous le bloc vent --------------------------------

func _draw_gust(vp: Vector2) -> void:
	if _gust.is_empty():
		return
	var t: float = _gust.t
	var a := clampf(t / 0.3, 0.0, 1.0) * clampf((GUST_LIFE - t) / 0.6, 0.0, 1.0)
	var x := vp.x - _p(MARGIN)
	var y := _wind_bottom + _p(30)
	var col := Color(WHITE.lerp(UITheme.TURQ, 0.45), a)
	var w := _t(Vector2(x, y), str(_gust.text), 13, col, 1, 0)
	# petit picto de vent : trois traits ondulés, le plus court en bas
	var ix := x - w - _p(30)
	var iy := y - _p(13)
	var drift := _p(2) * sin(_time * 4.0)
	for i in 3:
		var ln := _p([20.0, 15.0, 10.0][i])
		var yy := iy + _p(5) * float(i)
		var pts := PackedVector2Array()
		for j in 7:
			var u := float(j) / 6.0
			pts.append(Vector2(ix + drift + u * ln, yy + sin(u * TAU) * _p(1.3)))
		draw_polyline(pts, Color(SHADE, SHADE.a * a), maxf(1.0, _p(1.5)) + maxf(1.5, _p(2)), true)
		draw_polyline(pts, col, maxf(1.0, _p(1.5)), true)
