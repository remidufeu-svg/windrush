class_name Hud
extends Control
## Monnaie FINS : preload (pas de class_name global, non enregistré hors éditeur)
const Wallet = preload("res://scripts/core/wallet.gd")
## Affichage tête haute épuré : texte et traits blancs, sans fond, dans les quatre coins.
## Un seul nœud dessiné dans _draw. main.gd appelle update_data(d) à chaque image.

const NOTIF_LIFE := 2.8
const NOTIF_MAX := 3
const MARGIN := 24.0
const MAP_VIEW_M := 900.0
const MAP_SIDE := 330.0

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
var _plane_flash := -1.0   # temps depuis le passage au planing (-1 : rien)
var _was_plane := false
var _plane_armed := true       # bandeau PLANING : au départ, puis seulement après une chute ou un arrêt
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
const TUTO_SHOW := 12.0        # croix des 4 flèches au lancement d'une partie
var _tuto_used := -1.0         # temps (_hint_t) de la première utilisation des flèches
# Pops près du rider (boost, figures), risée annoncée, score et combo
const POP_LIFE := 1.1
const GUST_LIFE := 4.5
const GUST_LEAD := 3.0         # l'annonce n'apparaît qu'à 3 s de la risée
const GUST_HIT := 1.4          # "RISÉE !" reste affiché après l'arrivée de la risée
var _pops: Array = []           # {text, kind, t}
var _gust := {}                 # {text, t}
var _wind_bottom := 0.0         # bas du bloc vent, pour placer l'alerte de risée
var _score_shown := 0.0
var _gain := 0                  # points gagnés récemment, cumulés
var _gain_t := 9.0
var _main: Node = null
var _fall_msg: Dictionary = {}     # cause de la chute, en grand au centre {head, sub, t}
const FALL_MSG_LIFE := 3.4
var hold_override: Dictionary = {}   # bulle de maintien imposée (ex. R = recommencer)
var _prompt_id := ""            # cercle d'action : identifiant affiché
var _prompt_t := 0.0            # temps depuis son apparition
var _prompt_last: Dictionary = {}
var _prompt_out := 1.0          # fondu de sortie (0 visible .. 1 parti)
# Énergie : jauge discrète qui n'apparaît que quand elle bouge, touche de pompage qui pulse
var _en_prev := 1.0
var _en_still := 9.0            # temps depuis le dernier mouvement de la jauge
var _en_a := 0.0                # opacité de la jauge
var _en_flash := 0.0            # éclat bref quand on en gagne
# FINS (monnaie, scripts/core/wallet.gd) : solde en haut à droite, sous les FPS
var _fins_shown := -1.0
var _fins_gain := 0             # FINS gagnés récemment, cumulés
var _fins_gain_t := 9.0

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
			_tuto_used = -1.0
			_hints.clear())

# --- API (contrat) -------------------------------------------------------

func update_data(d: Dictionary) -> void:
	_d = d
	var pp := int(d.get("points_pop", 0))
	if pp > 0:
		_gain = (_gain if _gain_t < 1.2 else 0) + pp
		_gain_t = 0.0
	var fp := int(d.get("fins_pop", 0))
	if fp > 0:
		_fins_gain = (_fins_gain if _fins_gain_t < 1.4 else 0) + fp
		_fins_gain_t = 0.0
	queue_redraw()

func notify(text: String, kind: String = "info") -> void:
	if kind == "boost" or kind == "trick":
		_pops.push_back({"text": text, "kind": kind, "t": 0.0})
		while _pops.size() > 3:
			_pops.pop_front()
		queue_redraw()
		return
	if kind == "gust":
		# "Risée en approche · du SO · 7 s" : on garde le délai pour le compte à rebours
		var eta := 4.0
		var rm := RegEx.create_from_string("(\\d+)\\s*s\\s*$")
		var mt := rm.search(text)
		if mt != null:
			eta = float(mt.get_string(1))
		_gust = {"text": text, "t": 0.0, "eta": clampf(eta, 1.0, 40.0)}
		queue_redraw()
		return
	if kind == "bad" and not text.begins_with("DÉPART VOLÉ"):
		# chute : la cause en grand au centre (en haut, on ne la lit pas en jouant)
		var full := tr(text)
		var head := full
		var sub := ""
		for sep in ["! ", " : ", ": "]:
			var i := full.find(sep)
			if i > 0:
				head = full.substr(0, i + (1 if sep == "! " else 0)).strip_edges()
				sub = full.substr(i + sep.length()).strip_edges()
				break
		_fall_msg = {"head": head, "sub": sub, "t": 0.0}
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
	_lighthouse = Terrain.lighthouse()
	_reefs = Terrain.reefs()
	_reef_heads = Terrain.reef_heads()
	_reef_buoys = Terrain.reef_buoys()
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
func _const_array(nm: String) -> Array:
	var v = UITheme.class_const("Terrain", nm, [])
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
	if _hint_t < TUTO_SHOW + 1.0:
		_hint_t += delta
		queue_redraw()
		if _tuto_used < 0.0 and _hint_t > 0.5:
			for act in ["border", "deborder", "gauche", "droite", "abattre", "lofer"]:
				if InputMap.has_action(act) and Input.get_action_strength(act) > 0.3:
					_tuto_used = _hint_t
					break
	_planing_glow = move_toward(_planing_glow, 1.0 if _f("planing") > 0.6 else 0.0, delta * 4.0)
	var on_plane := _f("planing") > 0.6 and str(_d.get("state", "")) == "sailing"
	var st_p := str(_d.get("state", ""))
	if st_p in ["fall", "water", "waterstart"] or _f("speed_kts") < 4.0:
		_plane_armed = true
	if on_plane and not _was_plane and _plane_armed:
		_plane_flash = 0.0
		_plane_armed = false
	_was_plane = on_plane
	if _plane_flash >= 0.0:
		_plane_flash += delta
		if _plane_flash > 2.0:
			_plane_flash = -1.0
	if _plane_flash >= 0.0 or _planing_glow > 0.0:
		queue_redraw()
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
		if _gust.t > float(_gust.get("eta", 4.0)) + GUST_HIT:
			_gust = {}
	# score qui monte en douceur
	var sc := _f("score")
	if _score_shown != sc:
		var rate := maxf(absf(sc - _score_shown) * 6.0, 40.0)
		_score_shown = move_toward(_score_shown, sc, rate * delta)
	_gain_t += delta
	var fb := float(Wallet.get_balance())
	if _fins_shown < 0.0:
		_fins_shown = fb
	elif _fins_shown != fb:
		_fins_shown = move_toward(_fins_shown, fb, maxf(absf(fb - _fins_shown) * 5.0, 60.0) * delta)
		queue_redraw()
	if _fins_gain_t < 2.0:
		_fins_gain_t += delta
		queue_redraw()
	_energy_process(delta)
	if not _fall_msg.is_empty():
		_fall_msg.t += delta
		if _fall_msg.t > FALL_MSG_LIFE:
			_fall_msg = {}
		queue_redraw()
	_prompt_t += delta
	_prompt_out = minf(_prompt_out + delta * 4.0, 1.0)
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

## Barlow Condensed est étroite : on grossit un peu tous les corps de texte.
func _fs(v: float) -> int:
	return maxi(9, roundi(v * _s * 1.2))

## Texte blanc avec contour sombre léger. align -1 gauche, 0 centre, 1 droite. Renvoie la largeur.
func _t(pos: Vector2, text: String, sz: float, color: Color = WHITE, align: int = -1, kind: int = 0, ttl: bool = false) -> float:
	# tout le HUD en Barlow Condensed gras italique, en capitales ; titres (ttl) en ExtraBold Italic
	var sp := UITheme.px(2, _s) if kind == 2 else 0
	var f: Font = UITheme.font_title(sp) if ttl else UITheme.font_hud(sp)
	text = tr(text).to_upper()
	var fs := _fs(sz)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := pos.x
	if align == 0:
		x -= w * 0.5
	elif align > 0:
		x -= w
	var outline := maxi(2, roundi(_p(4) if sz >= 30.0 else _p(3)))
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
	if not _d.is_empty():
		_draw_bottom_left(vp)
		_draw_power(vp)
		_draw_energy(vp)
		_draw_wind(vp)
		_draw_edge_wind(vp)
		_draw_top_left(vp)
		if _mm != null:
			_mm.visible = false
		# remi 11 déc. : liste des commandes seulement dans le menu Échap (plus à droite en jeu)
		_draw_arrows_tuto(vp)
		_draw_gust(vp)
		_draw_mark_pointer()
		_draw_prompt(vp)
		_draw_pops(vp)
		_draw_planing(vp)
		_draw_fps(vp)
		_draw_fins(vp)
	_draw_notifs(vp)
	_draw_fall_msg(vp)

# --- Bas gauche : vitesse, jauge, pictos, alertes ------------------------------

func _draw_bottom_left(vp: Vector2) -> void:
	var m := _p(MARGIN)
	var spd := maxf(0.0, _f("speed_kts"))
	var vmax := _f("max_speed_kts")
	var _planing := clampf(_f("planing"), 0.0, 1.0)
	var st := str(_d.get("state", "sailing"))
	var _on_board := st in ["sailing", "tack", "jibe", "air"]

	# Compteur : arc de 270° ouvert en bas, graduations tous les 5 nds, seuil de planing.
	var R := _p(96)
	var c := Vector2(m + R + _p(30), vp.y - m - R - _p(30))
	var a0 := PI * 0.75
	var sweep := PI * 1.5
	var top := 40.0
	var to_a := func(k: float) -> float: return a0 + sweep * clampf(k / top, 0.0, 1.0)
	draw_circle(c, R + _p(10), Color(SHADE, 0.22), true, -1.0, true)
	draw_arc(c, R, a0, a0 + sweep, 64, Color(1, 1, 1, 0.13), _p(7), true)
	if spd > 0.05:
		var col := WHITE.lerp(UITheme.TURQ, _planing_glow)
		draw_arc(c, R, a0, to_a.call(spd), 64, Color(SHADE, 0.5), _p(9), true)
		draw_arc(c, R, a0, to_a.call(spd), 64, col, _p(7), true)
	for k in range(0, 41, 5):
		var a: float = to_a.call(float(k))
		var d := Vector2(cos(a), sin(a))
		var major := k % 10 == 0
		var r0 := R - _p(12 if major else 9)
		_ln(c + d * r0, c + d * (R - _p(5)), WHITE if major else WHITE_FAINT, 1.6 if major else 1.0)
		if major and k > 0:
			_t(c + d * (R - _p(22)) + Vector2(0, _p(4)), str(k), 10, WHITE_FAINT, 0, 0)
	# seuil de planing (corail) et vitesse max (petit triangle)
	var pk := _f("planing_kts")
	if pk > 0.0:
		var ap: float = to_a.call(pk)
		var dp := Vector2(cos(ap), sin(ap))
		_ln(c + dp * (R - _p(5)), c + dp * (R + _p(8)), UITheme.CORAL, 2.2)
	if vmax > 0.5:
		var am: float = to_a.call(vmax)
		var dm := Vector2(cos(am), sin(am))
		var tip := c + dm * (R + _p(6))
		var nn := Vector2(-dm.y, dm.x)
		draw_colored_polygon(PackedVector2Array([tip, tip + dm * _p(8) + nn * _p(5), tip + dm * _p(8) - nn * _p(5)]), WHITE_DIM)
	# chiffre au centre
	_t(c + Vector2(0, _p(18)), str(roundi(spd)), 64, WHITE, 0, 3)
	_t(c + Vector2(0, _p(40)), "nds", 13, WHITE_DIM, 0, 2)
	var _plc := WHITE_FAINT
	if _planing_glow > 0.01:
		_plc = Color(UITheme.TURQ, 0.4 + 0.6 * _planing_glow)

	# Au-dessus des pictos : infos courtes (les risques passent par le cercle d'action)
	var y := c.y - R - _p(30)
	if _f("chatter") > 0.35:
		_t(Vector2(m, y), "Le nez broute", 16, WHITE_DIM, -1, 1)
		y -= _p(24)
	var jibe = _d.get("jibe", {})
	if jibe is Dictionary and not jibe.is_empty():
		y = _draw_jibe(Vector2(m, y), jibe) - _p(8)
	if st == "air":
		var rows := [
			"rotation %d°" % roundi(absf(_f("air_rot_deg"))),
			"vol " + UITheme.fr(_f("air_time")) + " s",
			"hauteur " + UITheme.fr(_f("height_m")) + " m",
		]
		for row in rows:
			_t(Vector2(m, y), row, 17, WHITE, -1, 1)
			y -= _p(22)

## Jauge de puissance de la voile : en bas au centre, large et épaisse, texte au-dessus.
func _draw_power(vp: Vector2) -> void:
	var st := str(_d.get("state", "sailing"))
	if not (st in ["sailing", "tack", "jibe", "air"]):
		return
	# remi 20h53 : le curseur suit l'indice de toilage (même calcul que le libellé et l'écran
	# Matériel). Avant il suivait la charge instantanée, qui baisse quand on est surtoilé et
	# choqué : 7,8 m² par 30 nds tombait dans « sous-toilé ».
	var bal := clampf(_f("power", 0.0), -1.0, 1.0)
	# remi 22h03 : tension de la voile décalée à gauche, énergie juste à sa droite
	var lay := _bottom_layout(vp)
	var gw: float = lay.gw
	var th := _p(9)
	var x0: float = lay.px
	var pcx := x0 + gw * 0.5
	var y: float = lay.y
	var warn := absf(bal) > 0.62
	_t(Vector2(pcx, y - th - _p(10)), str(_d.get("power_label", "")), 13, WHITE_DIM, 0, 2)
	# même style que la jauge d'énergie : segments en parallélogrammes, bords penchés ;
	# les segments des extrémités (sous-toilé / surtoilé) teintés corail
	var n := 24
	var gap := _p(3.5)
	var sk := _p(4)
	var sw := (gw - gap * float(n - 1)) / float(n)
	for i in n:
		var sx0 := x0 + (sw + gap) * i
		var k := (float(i) + 0.5) / float(n)
		var edge := k < 0.15 or k > 0.85
		var col := Color(UITheme.CORAL, 0.42) if edge else Color(1, 1, 1, 0.2)
		draw_colored_polygon(PackedVector2Array([Vector2(sx0 + sk, y - th), Vector2(sx0 + sw + sk, y - th),
				Vector2(sx0 + sw - sk, y), Vector2(sx0 - sk, y)]), col)
	# curseur : barre penchée plus haute que la piste, avec ombre
	var bx := x0 + gw * (0.5 + 0.5 * bal)
	var mc := WHITE if not warn else WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * sin(_time * 14.0))
	var mw := _p(3)
	var my0 := y - th - _p(6)
	var my1 := y + _p(6)
	var msk := _p(6)
	var mk := PackedVector2Array([Vector2(bx - mw + msk, my0), Vector2(bx + mw + msk, my0), Vector2(bx + mw - msk, my1), Vector2(bx - mw - msk, my1)])
	var mks := PackedVector2Array()
	for q in mk:
		mks.append(q + Vector2(_p(1.5), _p(2)))
	draw_colored_polygon(mks, Color(SHADE, 0.6))
	draw_colored_polygon(mk, mc)
	var smax := clampf(_f("sheet_max", 1.0), 0.0, 1.0)
	if smax < 0.97:
		_t(Vector2(pcx, y - th - _p(32)), "surtoilé : choquez", 14, Color(WHITE.lerp(UITheme.CORAL, 0.4), 0.95), 0, 2)

## Bas centre : jauge de tension de la voile puis, juste à sa droite, l'énergie ; le
## groupe est centré. Sans énergie (course, VITESSE, STORM), la tension reste seule au centre.
const EN_N := 10
func _bottom_layout(vp: Vector2) -> Dictionary:
	var gw := minf(_p(420), vp.x * 0.32)
	var e = _d.get("energy", {})
	var en_on: bool = e is Dictionary and bool(e.get("on", false))
	var ew := _p(14) * EN_N + _p(3.5) * (EN_N - 1)
	var gap := _p(34)
	var total := gw + (gap + ew if en_on else 0.0)
	var px := vp.x * 0.5 - total * 0.5
	return {"px": px, "gw": gw, "ex": px + gw + gap, "ew": ew, "y": vp.y - _p(MARGIN) - _p(18)}

func _energy_process(delta: float) -> void:
	var e = _d.get("energy", {})
	if not (e is Dictionary) or not bool(e.get("on", false)):
		_en_a = move_toward(_en_a, 0.0, delta * 3.0)
		_en_prev = 1.0
		_en_still = 9.0
	else:
		var v := float(e.get("v", 1.0))
		if absf(v - _en_prev) > 0.0005:
			if v - _en_prev > 0.02:
				_en_flash = 1.0
			_en_still = 0.0
		else:
			_en_still += delta
		_en_prev = v
		# toujours affichée quand elle est active ; plus discrète quand elle ne bouge pas
		var vis := _en_still < 2.2 or v < 0.3 or bool(e.get("out", false))
		_en_a = move_toward(_en_a, 1.0 if vis else 0.6, delta * (5.0 if vis else 1.5))
	_en_flash = maxf(_en_flash - delta * 2.5, 0.0)
	var pt := float(e.get("pump_t", 9.0)) if e is Dictionary else 9.0
	if _en_a > 0.0 or pt < 1.2:
		queue_redraw()

## Énergie à droite de la jauge de tension : 10 segments en parallélogrammes, blancs ;
## la touche de pompage pulse dans l'aide d'action (_draw_prompt), une seule fois à l'écran.
func _draw_energy(vp: Vector2) -> void:
	var e = _d.get("energy", {})
	if not (e is Dictionary):
		return
	# juste à droite de la jauge de tension, même ligne, même épaisseur
	var lay := _bottom_layout(vp)
	var y: float = lay.y
	var sk := _p(4)
	if _en_a <= 0.01 or not bool(e.get("on", false)):
		return
	var v := clampf(float(e.get("v", 1.0)), 0.0, 1.0)
	var out := bool(e.get("out", false))
	var a2 := _en_a
	var n := EN_N
	var gap := _p(3.5)
	var sw := _p(14)
	var sh := _p(9)
	var x: float = lay.ex
	var cx: float = x + float(lay.ew) * 0.5
	var blink := 0.5 + 0.5 * sin(_time * 9.0) if out else 1.0
	for i in n:
		var f := clampf(v * n - i, 0.0, 1.0)
		var sx0 := x + (sw + gap) * i
		var bg := PackedVector2Array([Vector2(sx0 + sk, y - sh), Vector2(sx0 + sw + sk, y - sh), Vector2(sx0 + sw - sk, y), Vector2(sx0 - sk, y)])
		draw_colored_polygon(bg, Color(1, 1, 1, (0.16 + 0.2 * (1.0 - blink) * float(out)) * a2))
		# segment presque vide : polygone trop fin, la triangulation de Godot échoue
		if sw * f >= 0.75:
			var fx := sx0 + sw * f
			var fg := PackedVector2Array([Vector2(sx0 + sk, y - sh), Vector2(fx + sk, y - sh), Vector2(fx - sk, y), Vector2(sx0 - sk, y)])
			draw_colored_polygon(fg, Color(1, 1, 1, (0.85 + 0.15 * _en_flash) * a2))
	var label := "à bout de souffle" if out else "énergie"
	_t(Vector2(cx, y - sh - _p(10)), label, 13, Color(WHITE, (0.75 if not out else 0.6 + 0.4 * blink) * a2), 0, 2)

func _icon_harness(c: Vector2, hooked: bool) -> void:
	var col := WHITE if hooked else WHITE_FAINT
	_ln(c + Vector2(-_p(9), -_p(10)), c + Vector2(0, -_p(2)), col, 1.6)
	_ln(c + Vector2(_p(9), -_p(10)), c + Vector2(0, -_p(2)), col, 1.6)
	_ln(c + Vector2(0, _p(9)), c + Vector2(0, _p(2)), col, 1.6)
	_arc(c + Vector2(_p(3), _p(2)), _p(3), PI, TAU, col, 1.6)

func _icon_straps(c: Vector2, v: float) -> void:
	_arc(c + Vector2(-_p(6), _p(3)), _p(5), PI, TAU, WHITE if v > 0.25 else WHITE_FAINT, 1.6)
	_arc(c + Vector2(_p(6), _p(3)), _p(5), PI, TAU, WHITE if v > 0.75 else WHITE_FAINT, 1.6)
	_ln(c + Vector2(-_p(13), _p(4)), c + Vector2(_p(13), _p(4)), WHITE_DIM, 1.2)

func _icon_stamina(c: Vector2, v: float) -> void:
	var col := WHITE
	if v < 0.25:
		col = WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * sin(_time * 10.0))
	_arc(c, _p(10), 0.0, TAU, WHITE_FAINT, 1.0)
	if v > 0.005:
		_arc(c, _p(10), -PI * 0.5, -PI * 0.5 + TAU * v, col, 2.0)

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
	var msg := "jibe"
	var col := WHITE_DIM
	if flipped:
		msg = "voile changée"
		col = WHITE
	elif inside:
		msg = "la voile passe devant"
		col = WHITE
	_t(Vector2(c.x + rad + _p(12), c.y), msg, 14, col, -1, 1)
	return c.y - rad

# --- Haut droite : le vent -----------------------------------------------------

func _wind_from() -> float:
	return _f("wind_from_deg", float(UITheme.sget("wind_from_deg", 250.0)))

func _draw_wind(vp: Vector2) -> void:
	var m := _p(MARGIN)
	var R := _p(96)
	var c := Vector2(vp.x - m - R - _p(30), vp.y - m - R - _p(30))
	var heading := _f("heading_deg")
	var wfrom := _wind_from()
	var gust := _f("gust", 1.0)
	var spd := maxf(0.0, _f("speed_kts"))
	# repère planche : étrave en haut ; un cap absolu b est dessiné à l'angle (b - cap)
	var scr := func(bearing_deg: float) -> Vector2:
		var a := deg_to_rad(bearing_deg - heading)
		return Vector2(sin(a), -cos(a))
	# même cercle que le compteur : fond, piste épaisse, graduations intérieures
	draw_circle(c, R + _p(10), Color(SHADE, 0.22), true, -1.0, true)
	draw_arc(c, R, 0.0, TAU, 64, Color(1, 1, 1, 0.13), _p(7), true)
	_arc(c, R * 0.5, 0.0, TAU, Color(1, 1, 1, 0.16), 1.0)
	# arc bleu : vent apparent sur la piste, comme l'arc de vitesse du compteur
	var aw0 := deg_to_rad(_f("awa_deg")) - PI * 0.5
	draw_arc(c, R, aw0 - 0.22, aw0 + 0.22, 16, Color(SHADE, 0.5), _p(9), true)
	draw_arc(c, R, aw0 - 0.22, aw0 + 0.22, 16, UITheme.TURQ, _p(7), true)
	# Rose : graduations tous les 15°, cardinaux
	for k in 24:
		var d: Vector2 = scr.call(float(k) * 15.0)
		var major := k % 6 == 0
		_ln(c + d * (R - _p(12 if major else 9)), c + d * (R - _p(5)), WHITE if major else WHITE_FAINT, 1.6 if major else 1.0)
	var card := ["N", "E", "S", "O"]
	for k in 4:
		var d2: Vector2 = scr.call(float(k) * 90.0)
		_t(c + d2 * (R - _p(22)) + Vector2(0, _p(4)), card[k], 10, UITheme.CORAL if k == 0 else WHITE_FAINT, 0, 0)

	# Polaire : vitesse possible selon l'angle au vent, pour les réglages actuels
	var polar = _d.get("polar", PackedFloat32Array())
	var pmax := 0.0
	var _best_a := 0
	if polar is PackedFloat32Array and polar.size() == 19:
		for i in 19:
			if polar[i] > pmax:
				pmax = polar[i]
				_best_a = i * 10
	var scale_kts := maxf(ceilf(maxf(pmax, spd) / 5.0) * 5.0, 10.0)
	var rk := func(kts: float) -> float: return R * 0.86 * clampf(kts / scale_kts, 0.0, 1.05)
	if pmax > 0.5:
		# polygone : centre (zone interdite face au vent), un bord, l'autre bord
		var pts := PackedVector2Array([c])
		for j in range(3, 19):
			var dd: Vector2 = scr.call(wfrom + float(j) * 10.0)
			pts.append(c + dd * maxf(float(rk.call(polar[j])), _p(2)))
		for j in range(17, 2, -1):
			var dd2: Vector2 = scr.call(wfrom - float(j) * 10.0)
			pts.append(c + dd2 * maxf(float(rk.call(polar[j])), _p(2)))
		draw_colored_polygon(pts, Color(UITheme.TURQ, 0.13))
		pts.append(pts[0])
		draw_polyline(pts, Color(UITheme.TURQ, 0.85), maxf(1.0, _p(1.6)), true)
	# Planche au centre et vitesse actuelle sur l'axe de l'étrave
	var bw := _p(5)
	var bl := _p(15)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -bl), c + Vector2(bw, -bl * 0.2), c + Vector2(bw * 0.7, bl),
			c + Vector2(-bw * 0.7, bl), c + Vector2(-bw, -bl * 0.2)]), Color(WHITE, 0.9))
	var sp_pt := c + Vector2(0, -float(rk.call(spd)))
	draw_circle(sp_pt, _p(5), Color(SHADE, 0.6), true, -1.0, true)
	draw_circle(sp_pt, _p(3.6), UITheme.CORAL, true, -1.0, true)

	# Flèche du vent : large, effilée, hors de la rose, pointant vers le centre ; traits qui
	# défilent dans le sens du vent à travers la rose.
	var wd: Vector2 = scr.call(wfrom)
	var into := -wd
	var nrm := Vector2(-into.y, into.x)
	var acol := WHITE
	if gust > 1.12:
		acol = WHITE.lerp(UITheme.CORAL, 0.6)
	elif gust > 1.04:
		acol = WHITE.lerp(UITheme.CORAL, 0.3)
	# flèche épaisse et bien visible : large tige, grosse pointe qui mord sur la piste, contour sombre
	var tail := c + wd * (R + _p(54))
	var tip := c + wd * (R - _p(10))
	var hw := _p(15) * (0.9 + 0.25 * clampf(gust - 1.0, 0.0, 0.4) / 0.4)
	var neck := tip - into * _p(26)
	var shape := PackedVector2Array([tail + nrm * hw * 0.55, neck + nrm * hw * 0.62, neck + nrm * hw * 1.35, tip,
			neck - nrm * hw * 1.35, neck - nrm * hw * 0.62, tail - nrm * hw * 0.55, tail + into * _p(9)])
	var sh := PackedVector2Array()
	for q in shape:
		sh.append(q + Vector2(_p(2), _p(3)))
	draw_colored_polygon(sh, Color(SHADE, 0.7))
	draw_colored_polygon(shape, acol)
	var outl := shape.duplicate()
	outl.append(shape[0])
	draw_polyline(outl, Color(SHADE, 0.55), maxf(1.0, _p(1.4)), true)
	for k in 3:
		var ph := fposmod(_time * 0.55 + float(k) / 3.0, 1.0)
		var off := nrm * _p(18) * float(k - 1)
		var p0 := c + wd * R * 0.9 + off + into * R * 1.8 * ph
		var a := sin(ph * PI) * 0.4
		draw_line(p0, p0 + into * _p(16), Color(1, 1, 1, a), maxf(1.0, _p(1.4)), true)
	# vent apparent : fin trait discret

	# force du vent dans la rose, en bas (pas de colonne à côté : symétrie avec le compteur)
	var tw := _f("true_wind_kts", float(UITheme.sget("wind_kts", 18.0)))
	_t(c + Vector2(0, R * 0.62 + _p(6)), "%d nds" % roundi(tw), 13, WHITE_DIM, 0, 2)
	_wind_bottom = c.y - R - _p(56)

## Pavillon X (rappel individuel) : blanc à croix bleue, qui claque, avec « OCS ».
func _draw_flag_x(c: Vector2) -> void:
	var w := _p(62)
	var h := _p(42)
	var wav := sin(_time * 9.0) * _p(2.5)
	var r := Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	var a := 0.75 + 0.25 * sin(_time * 6.0)
	draw_rect(r.grow(_p(2)), Color(SHADE, 0.6))
	var pts := PackedVector2Array([r.position, r.position + Vector2(w, wav), r.end + Vector2(0, wav), r.position + Vector2(0, h)])
	draw_colored_polygon(pts, Color(1, 1, 1, a))
	var bw := h * 0.22
	draw_rect(Rect2(Vector2(c.x - bw * 0.5, r.position.y + wav * 0.5), Vector2(bw, h)), Color(0.08, 0.2, 0.62, a))
	draw_rect(Rect2(Vector2(r.position.x, c.y - bw * 0.5 + wav * 0.5), Vector2(w, bw)), Color(0.08, 0.2, 0.62, a))
	_ln(Vector2(r.position.x - _p(4), r.position.y - _p(6)), Vector2(r.position.x - _p(4), r.end.y + _p(16)), WHITE_DIM, 2.0)
	# départ volé : on doit repasser derrière la ligne avant de pouvoir partir
	_t(Vector2(c.x, r.end.y + _p(36)), "DÉPART VOLÉ", 30, WHITE, 0, 3, true)
	_t(Vector2(c.x, r.end.y + _p(60)), "REPASSEZ DERRIÈRE LA LIGNE, PUIS REPARTEZ", 16, Color(WHITE, 0.6 + 0.4 * absf(sin(_time * 4.0))), 0, 1)

# --- Cercle d'action : ce qu'il faut faire maintenant ---------------------------

## Libellé de touche pour une action, avec repli sur les flèches du schéma choisi.
func _action_key(action: String) -> String:
	if action == "":
		return ""
	var k := UITheme.key_label(action)
	if k != "":
		return k
	var fleches := UITheme.controls_scheme() != "classique"
	var arrows := {"border": "↑" if fleches else "→", "deborder": "↓" if fleches else "←",
			"abattre": "←→" if fleches else "↑", "lofer": "←→" if fleches else "↓",
			"gauche": "←", "droite": "→"}
	return str(arrows.get(action, "?"))

## Invite de course : à l'approche de la bouée, virer ou empanner.
func _race_prompt() -> Dictionary:
	var race = _d.get("race", {})
	if not (race is Dictionary) or not race.get("active", false) or not race.has("next_xz"):
		return {}
	var ph := str(race.get("phase", ""))
	var ls := float(race.get("line_side", -1.0))
	if ph == "ocs":
		return {"id": "ocs", "action": "", "text": "DÉPART VOLÉ : repassez derrière la ligne (%d m)" % ceili(maxf(ls, 0.0)),
				"fill": clampf(1.0 - ls / 40.0, 0.0, 1.0), "urgent": true}
	if ph == "prep" and ls > 0.0:
		var cd := float(race.get("countdown_s", 0.0))
		return {"id": "over", "action": "", "text": "Au-delà de la ligne ! Revenez (%d m)" % ceili(ls),
				"fill": clampf(1.0 - cd / 45.0, 0.0, 1.0), "urgent": cd < 15.0}
	if ph == "finished" or ph == "prep":
		return {}
	var pos3 = _d.get("pos", null)
	if not (pos3 is Vector3):
		return {}
	if str(_d.get("state", "")) != "sailing":
		return {}
	# bouée laissée du mauvais côté : seul message lié à la bouée
	if bool(race.get("round_wrong", false)):
		var sd := int(race.get("next_side", 0))
		return {"id": "mark_wrong", "action": "", "text": "Mauvais côté : laissez la bouée " + ("à droite" if sd > 0 else "à gauche"),
				"fill": 1.0, "urgent": true}
	# plus d'invite « maintenant » à la bouée (remi : trompeuse) ; simple rappel quand on est
	# vent arrière, dos au vent, sans lien avec la position de la bouée
	if absf(_f("twa_deg")) > 150.0:
		return {"id": "jibe_hint", "action": "manoeuvre", "text": "Jibez", "fill": 0.0, "urgent": false}
	return {}

func _draw_prompt(vp: Vector2) -> void:
	var pr = _d.get("prompt", {})
	var rp := _race_prompt()
	if not (pr is Dictionary) or pr.is_empty() or str(rp.get("id", "")) in ["ocs", "over", "mark_wrong"]:
		pr = rp
	if not hold_override.is_empty():
		pr = hold_override
	# coup de pompe sans autre aide affichée : la touche de pompage prend la place de l'aide
	var en = _d.get("energy", {})
	var pump_t := float(en.get("pump_t", 9.0)) if en is Dictionary else 9.0
	var st_now := str(_d.get("state", "sailing"))
	var low_pr: bool = not (pr is Dictionary) or pr.is_empty() or str(pr.get("id", "")).begins_with("man_")
	if low_pr and pump_t < 1.0 and st_now in ["sailing", "jibe"]:
		pr = {"id": "pumping", "action": "pomper", "text": "", "fill": 0.0, "urgent": false}
	var id := str(pr.get("id", "")) if pr is Dictionary else ""
	if id != _prompt_id:
		if _prompt_id != "" and id == "":
			_prompt_out = 0.0
		if id != "":
			_prompt_t = 0.0
		_prompt_id = id
	var cur: Dictionary = pr if id != "" else _prompt_last
	if id != "":
		_prompt_last = pr
	var a := 1.0 if id != "" else 1.0 - _prompt_out
	if cur.is_empty() or a <= 0.01:
		return
	queue_redraw()
	var _urgent := bool(cur.get("urgent", false))
	var fill := clampf(float(cur.get("fill", 0.0)), 0.0, 1.0)
	var c := Vector2(vp.x * 0.5, vp.y - _p(MARGIN) - _p(150))
	# entrée avec rebond, sortie en grossissant légèrement
	var k := clampf(_prompt_t / 0.22, 0.0, 1.0)
	var sc := (0.55 + 0.45 * k + 0.22 * sin(k * PI)) if id != "" else 1.0 + 0.15 * _prompt_out
	# pulse à chaque coup de pompe quand l'aide montre la touche de pompage
	var pulse := exp(-pump_t * 7.0) if str(cur.get("action", "")) == "pomper" and pump_t < 1.0 else 0.0
	sc *= 1.0 + 0.22 * pulse
	var _R := _p(24) * sc
	# parallélogramme penché, comme le reste de l'interface ; le maintien le remplit de gauche à droite
	var hw := _p(34) * sc
	var hh := _p(21) * sc
	var sk := _p(9) * sc
	var para := func(x0: float, x1: float, y0: float, y1: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1)])
	var box: PackedVector2Array = para.call(c.x - hw, c.x + hw, c.y - hh, c.y + hh)
	draw_colored_polygon(box, Color(0.0, 0.03, 0.08, 0.45 * a))
	if 2.0 * hw * fill >= 0.75:
		draw_colored_polygon(para.call(c.x - hw, c.x - hw + 2.0 * hw * fill, c.y - hh, c.y + hh), Color(1, 1, 1, 0.28 * a))
	if cur.has("sweet"):
		# zone parfaite de la jauge de saut, en bout de course
		var sw := float(cur["sweet"])
		draw_colored_polygon(para.call(c.x - hw + 2.0 * hw * sw, c.x + hw, c.y + hh + _p(4), c.y + hh + _p(7)), Color(1, 1, 1, 0.85 * a))
	var outl := box.duplicate()
	outl.append(box[0])
	draw_polyline(outl, Color(1, 1, 1, 0.55 * a), maxf(1.0, _p(1.6)), true)
	var key := _action_key(str(cur.get("action", "")))
	if key != "":
		draw_set_transform(c, 0.0, Vector2(sc, sc))
		_t(Vector2(0, _p(7) if key.length() <= 2 else _p(5)), key, 20.0 if key.length() <= 2 else 13.0, Color(WHITE, a), 0, 3)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		# attente : trois points qui s'allument tour à tour
		for i in 3:
			var on := 0.35 + 0.65 * clampf(sin(_time * 5.0 - float(i) * 0.9), 0.0, 1.0)
			draw_circle(c + Vector2(_p(11) * float(i - 1), 0), _p(3.5) * sc, Color(WHITE, on * a), true, -1.0, true)
	var tcol := Color(WHITE, a)
	_t(Vector2(c.x, c.y - hh - _p(12)), str(cur.get("text", "")), 20, tcol, 0, 1)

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
	# double chevron plein, gros et épais, avec ombre portée
	var sz := _p(28)
	var th := _p(9)
	p += inward * _p(10)
	var pulse := 0.75 + 0.2 * sin(_time * 3.0)
	for j in 2:
		var o := p + inward * sz * 0.95 * float(j)
		var tip := o + inward * sz
		var shape := PackedVector2Array([o + n * sz, tip, o - n * sz, o - n * sz - inward * th,
				tip - inward * th * 1.45, o + n * sz - inward * th])
		var sh := PackedVector2Array()
		for q in shape:
			sh.append(q + Vector2(_p(2), _p(3)))
		var a := pulse * (1.0 if j == 0 else 0.6)
		draw_colored_polygon(sh, Color(SHADE, 0.55 * a))
		draw_colored_polygon(shape, Color(WHITE, a))

# --- Haut gauche : score et régate ----------------------------------------------

func _draw_top_left(_vp: Vector2) -> void:
	var m := _p(MARGIN)
	var y := m
	# tout le bloc un peu plus gros, ancré dans le coin
	var zk := 1.25
	draw_set_transform(Vector2(m, m) * (1.0 - zk), 0.0, Vector2(zk, zk))
	var race = _d.get("race", {})
	var racing: bool = race is Dictionary and not race.is_empty() and bool(race.get("active", false))
	if racing:
		y = _draw_race(Vector2(m, y), race) + _p(14)
	var storm = _d.get("storm", {})
	var storming: bool = storm is Dictionary and not storm.is_empty()
	if storming:
		y = _draw_storm(Vector2(m, y), storm) + _p(14)
	# disciplines (vitesse, vague, freestyle) : bloc de manche, voir scripts/game/disciplines.gd
	var disc = _d.get("disc", {})
	var in_disc: bool = disc is Dictionary and not disc.is_empty()
	if in_disc:
		y = _draw_disc(Vector2(m, y), disc) + _p(14)
	var sc := _f("score")
	var combo := int(_f("combo", 1.0))
	if (in_disc and bool(disc.get("hide_score", false))) or racing:
		pass
	elif storming or in_disc or sc > 0.0 or combo > 1:
		_t(Vector2(m, y + _p(12)), "score", 11, WHITE_DIM, -1, 2)
		var w := _t(Vector2(m, y + _p(40)), _thousands(roundi(_score_shown)), 28, WHITE, -1, 3)
		var cx := m + w + _p(12)
		if combo > 1:
			var ct := clampf(_f("combo_t"), 0.0, 1.0)
			var ccol := WHITE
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
			_t(Vector2(cx, y + _p(38) - _p(10) * _gain_t), "+" + _thousands(_gain), 14, Color(WHITE, ga), -1, 1)
		y += _p(54)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## STORM CHALLENGE : temps restant de la manche et record, texte blanc simple.
func _draw_storm(pos: Vector2, st: Dictionary) -> float:
	var x := pos.x
	var y := pos.y + _p(12)
	var done := bool(st.get("done", false))
	_t(Vector2(x, y), "storm challenge  ·  fin de manche" if done else "storm challenge", 10, WHITE_DIM, -1, 2)
	var left := float(st.get("left_s", 0.0))
	var col := WHITE
	if not done and left < 10.0:
		col = WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * absf(sin(_time * 6.0)))
	@warning_ignore("integer_division")
	var txt := "%d:%02d" % [int(left) / 60, int(left) % 60]
	if done:
		txt = _thousands(int(st.get("last", 0))) + " pts"
	_t(Vector2(x, y + _p(30)), txt, 30, col, -1, 1)
	_t(Vector2(x, y + _p(50)), "record  " + _thousands(int(st.get("best", 0))) + ("   ·   R pour rejouer" if done else ""), 11, WHITE_DIM, -1, 2)
	return y + _p(50)

## Disciplines : titre, grand chiffre (chrono, note, vitesse), barre d'avancement, lignes d'infos.
func _draw_disc(pos: Vector2, st: Dictionary) -> float:
	var x := pos.x
	var y := pos.y + _p(12)
	var col := WHITE
	if bool(st.get("warn", false)):
		col = WHITE.lerp(UITheme.CORAL, 0.5 + 0.5 * absf(sin(_time * 6.0)))
	_t(Vector2(x, y + _p(30)), str(st.get("big", "")), 30, col, -1, 1)
	y += _p(30)
	if st.has("bar"):
		var bw := _p(220)
		var by := y + _p(8)
		_ln(Vector2(x, by), Vector2(x + bw, by), WHITE_FAINT, 1.0)
		draw_line(Vector2(x, by), Vector2(x + bw * clampf(float(st.bar), 0.0, 1.0), by), WHITE, maxf(1.0, _p(3)), true)
		y += _p(8)
	return y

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
	# Bloc épuré : chrono en gros, classement à côté, une seule ligne d'état courte.
	# La prochaine bouée (côté, distance) est déjà affichée sur la bouée elle-même.
	var x := pos.x
	var y := pos.y + _p(40)
	var phase := str(race.get("phase", ""))
	var big: String
	var bc := WHITE
	if phase == "prep":
		var cd := maxf(0.0, float(race.get("countdown_s", 0.0)))
		big = UITheme.fmt_time(cd, 1 if cd < 10.0 else 0)
	else:
		big = UITheme.fmt_time(float(race.get("elapsed_s", 0.0)))
	var bw := _t(Vector2(x, y), big, 38, bc, -1, 1)
	var field := int(race.get("field", 0))
	if field > 1 and phase != "prep":
		var rk := int(race.get("rank", 0))
		_t(Vector2(x + bw + _p(18), y), ("1er" if rk == 1 else "%de" % rk) + " / %d" % field, 22, WHITE_DIM, -1, 1)
	if phase == "ocs":
		_draw_flag_x(Vector2(get_viewport_rect().size.x * 0.5, _p(MARGIN) + _p(96)))
	var st := ""
	var scol := WHITE_DIM
	var legs := int(race.get("legs", 0))
	var leg := int(race.get("leg", 0))
	match phase:
		"prep":
			st = "départ"
			if float(race.get("line_side", -1.0)) > 0.0:
				st = "au-delà de la ligne : revenez"
				scol = Color(WHITE, 0.55 + 0.45 * absf(sin(_time * 6.0)))
		"ocs":
			st = "repassez la ligne"
			scol = Color(WHITE, 0.55 + 0.45 * absf(sin(_time * 6.0)))
		"racing":
			if legs > 0 and leg >= 1:
				st = "bord %d / %d" % [mini(leg, legs), legs]
	if st != "":
		y += _p(22)
		_t(Vector2(x, y), st, 12, scol, -1, 2)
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
	var r := Rect2(Vector2(vp.x - m - side, m - _p(30)), Vector2(side, side))
	_mm.modulate = Color(1, 1, 1, 0.82)
	# petite flèche du vent dans le coin bas gauche de la carte (hors masque)
	var wf := deg_to_rad(_wind_from())
	var wto := -Vector2(sin(wf), -cos(wf))
	var wc := r.position + Vector2(_p(44), r.size.y - _p(52))
	_arc(wc, _p(20), 0.0, TAU, WHITE_FAINT, 1.0)
	_arrow(wc - wto * _p(13), wto, _p(26), _p(9), Color(WHITE, 0.9))
	_t(wc + Vector2(0, _p(38)), "vent", 10, WHITE_DIM, 0, 2)
	if _mm.position != r.position or _mm.size != r.size:
		_mm.position = r.position
		_mm.size = r.size
		(_mm.material as ShaderMaterial).set_shader_parameter("rect_size", r.size)
	_mm.queue_redraw()

func _paint_minimap(ci: CanvasItem) -> void:
	var _side: float = (ci as Control).size.x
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
	ci.draw_rect(r, Color(1, 1, 1, 0.08))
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
				var fk := 1.0 - float(k) * 0.22
				ci.draw_circle(c, rr * fk, Color(REEF_ROCK, 0.10 + 0.06 * float(k)), true, -1.0, true)
			ci.draw_circle(c, rr, Color(REEF_ROCK, 0.35), false, maxf(1.0, _p(0.8)), true)
	for hd in _reef_heads:
		if hd is Vector4 and grown.has_point(Vector2(hd.x, hd.y)):
			var hc: Vector2 = to_screen.call(Vector2(hd.x, hd.y))
			ci.draw_circle(hc, maxf(_p(1.6), hd.z * m2px), Color(REEF_ROCK, 0.6), true, -1.0, true)

	if _lighthouse != Vector2.INF and view.has_point(_lighthouse):
		var lp: Vector2 = to_screen.call(_lighthouse)
		ci.draw_circle(lp, _p(2.5), WHITE, true, -1.0, true)
		ci.draw_circle(lp, _p(6), WHITE, false, maxf(1.0, _p(1.2)), true)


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
	var f := UITheme.font_hud()
	var fs := _fs(13)
	var nw := f.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var np := Vector2(r.size.x * 0.5 - nw * 0.5, r.size.y * 0.16 + _p(5))
	ci.draw_string_outline(f, np, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(_p(3))), SHADE)
	ci.draw_string(f, np, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, WHITE)
	ci.draw_line(Vector2(r.size.x * 0.5, r.size.y * 0.16 + _p(9)), Vector2(r.size.x * 0.5, r.size.y * 0.16 + _p(15)), WHITE, maxf(1.0, _p(1.5)), true)

# --- Bas centre : rappel des commandes (discret, s'efface) ------------------------

## [actions, flèches, texte] selon le schéma de commandes.
const _HINTS_FLECHES := [
	[["border", "deborder"], "↑/↓", "Border / choquer"],
	[["gauche", "droite"], "←/→", "Tourner"],
]
const _HINTS_CLASSIQUE := [
	[["abattre", "lofer"], "↑/↓", "Abattre / lofer"],
	[["deborder", "border"], "←/→", "Choquer / border"],
]
const _HINTS_COMMON := [
	[["saut"], "", "Saut"],
	[["manoeuvre"], "", "Manœuvre"],
	[["harnais"], "", "Harnais"],
	[["vue"], "", "Vue"],
	[["derriere"], "", "Regarder derrière"],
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
	# commandes : discrètes, au-dessus de la rose ; touches dans de petits parallélogrammes
	# blancs semi-transparents, libellés courts, le tout peu opaque
	a *= 0.55
	var x := vp.x - _p(MARGIN) - _p(10)
	var row := _p(21)
	var y := (_wind_bottom if _wind_bottom > 0.0 else vp.y * 0.6) - _p(14) - row * float(_hints.size() - 1)
	var sk := _p(4)
	for h in _hints:
		var key := str(h[0])
		var kw := UITheme.font_hud().get_string_size(tr(key).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(11)).x + _p(12)
		var x1 := x
		var x0 := x - kw
		var y0 := y - _p(13)
		var y1 := y + _p(4)
		var box := PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1), Vector2(x0 + sk, y0)])
		draw_polyline(box, Color(1, 1, 1, 0.5 * a), maxf(1.0, _p(1.0)), true)
		_t(Vector2((x0 + x1) * 0.5, y), key, 11, Color(WHITE, 0.9 * a), 0, 0)
		_t(Vector2(x0 - _p(10), y), str(h[1]), 12, Color(WHITE, 0.75 * a), 1, 0)
		y += row

## Tuto du lancement : les 4 flèches en croix à droite du planchiste, avec leur action.
## Disparaît après quelques secondes, ou peu après la première utilisation des flèches.
func _draw_arrows_tuto(vp: Vector2) -> void:
	var a := clampf((TUTO_SHOW - _hint_t) / 0.8, 0.0, 1.0)
	if _tuto_used >= 0.0:
		a = minf(a, clampf((_tuto_used + 3.0 - _hint_t) / 0.8, 0.0, 1.0))
	a = minf(a, clampf(_hint_t / 0.4, 0.0, 1.0))
	if a <= 0.01 or str(_d.get("state", "")) in ["fall", "water", "waterstart"]:
		return
	var rp = _rider_screen()
	var c := Vector2(vp.x * 0.62, vp.y * 0.52)
	if rp is Vector2:
		c = (rp as Vector2) + Vector2(vp.x * 0.27, -vp.y * 0.12)
	c.x = clampf(c.x, _p(150), vp.x - _p(200))
	c.y = clampf(c.y, _p(120), vp.y - _p(200))
	var classic := UITheme.controls_scheme() == "classique"
	# [direction, libellé]
	var defs := [
		[Vector2.UP, "Abattre" if classic else "Border"],
		[Vector2.DOWN, "Lofer" if classic else "Choquer"],
		[Vector2.LEFT, "Choquer" if classic else "Gauche"],
		[Vector2.RIGHT, "Border" if classic else "Droite"],
	]
	# 4 cases de touches en parallélogramme (même style que la case « E »), disposées
	# comme les flèches du clavier : haut au-dessus, gauche / bas / droite en ligne
	var col := Color(WHITE, 0.92 * a)
	var hw := _p(26)
	var hh := _p(19)
	var sk := _p(7)
	var gap := _p(7)
	var dx := 2.0 * hw + gap
	var dy := hh + gap * 0.5
	var centers := {
		Vector2.UP: c + Vector2(0, -dy),
		Vector2.LEFT: c + Vector2(-dx, dy),
		Vector2.DOWN: c + Vector2(0, dy),
		Vector2.RIGHT: c + Vector2(dx, dy),
	}
	for e in defs:
		var dir: Vector2 = e[0]
		var kc: Vector2 = centers[dir]
		var box := PackedVector2Array([Vector2(kc.x - hw + sk, kc.y - hh), Vector2(kc.x + hw + sk, kc.y - hh),
			Vector2(kc.x + hw - sk, kc.y + hh), Vector2(kc.x - hw - sk, kc.y + hh)])
		draw_colored_polygon(box, Color(0.0, 0.03, 0.08, 0.45 * a))
		var outl := box.duplicate()
		outl.append(box[0])
		draw_polyline(outl, Color(1, 1, 1, 0.85 * a), maxf(2.0, _p(3.0)), true)
		_arrow(kc, dir, _p(24), _p(11), col)
		var lab: String = e[1]
		if dir == Vector2.UP:
			_t(kc + Vector2(0, -hh - _p(8)), lab, 17, col, 0, 1)
		elif dir == Vector2.DOWN:
			_t(kc + Vector2(0, hh + _p(22)), lab, 17, col, 0, 1)
		elif dir == Vector2.LEFT:
			_t(kc + Vector2(-hw - sk - _p(8), _p(6)), lab, 17, col, 1, 1)
		else:
			_t(kc + Vector2(hw + sk + _p(8), _p(6)), lab, 17, col, -1, 1)

## Compteur d'images par seconde en haut à droite, seulement si l'option « Afficher les FPS » est active.
func _draw_fps(vp: Vector2) -> void:
	if not bool(UITheme.qget("show_fps", true)):
		_fps_smooth = 0.0
		return
	var fps := _f("fps", Engine.get_frames_per_second())
	_fps_smooth = fps if _fps_smooth <= 0.0 else lerpf(_fps_smooth, fps, 0.1)
	var col := WHITE
	if _fps_smooth < 30.0:
		col = WHITE.lerp(UITheme.CORAL, 0.75)
	elif _fps_smooth < 50.0:
		col = WHITE.lerp(UITheme.CORAL, 0.3)
	var x := vp.x - _p(MARGIN)
	var y := _p(MARGIN) + _p(24)
	var lw := _t(Vector2(x, y), "fps", 11, WHITE_DIM, 1, 2)
	_t(Vector2(x - lw - _p(6), y), str(roundi(_fps_smooth)), 24, col, 1, 1)

# --- FINS : solde de la monnaie, en haut à droite -------------------------------
# Pièce maison : jeton hexagonal (angles vifs, pas de rond) frappé d'un aileron de planche.

func _draw_fins(vp: Vector2) -> void:
	var x := vp.x - _p(MARGIN)
	var y := _p(MARGIN) + _p(24)
	if bool(UITheme.qget("show_fps", true)):
		y += _p(34)
	var g := clampf(1.0 - _fins_gain_t / 0.5, 0.0, 1.0)   # éclat à chaque gain
	var lw := _t(Vector2(x, y), "fins", 11, WHITE_DIM, 1, 2)
	var nw := _t(Vector2(x - lw - _p(6), y), _thousands(roundi(maxf(_fins_shown, 0.0))), 24, WHITE, 1, 1)
	var r := _p(13.0) * (1.0 + 0.18 * g)
	var c := Vector2(x - lw - nw - _p(12) - r, y - _p(8))
	fin_coin(self, c, r, g)
	if _fins_gain > 0 and _fins_gain_t < 1.4:
		var a := clampf((1.4 - _fins_gain_t) / 0.4, 0.0, 1.0)
		_t(Vector2(x, y + _p(22) + _p(8) * _fins_gain_t), "+" + _thousands(_fins_gain), 15, Color(WHITE, a), 1, 1)

## Dessine la pièce FINS (réutilisable ailleurs : menu, futur magasin). flash 0..1 = remplissage.
static func fin_coin(ci: CanvasItem, c: Vector2, r: float, flash: float = 0.0) -> void:
	var hexa := PackedVector2Array()
	for i in 6:
		var ang := PI / 6.0 + TAU * float(i) / 6.0
		hexa.append(c + Vector2(cos(ang), sin(ang)) * r)
	var shade := Color(0.0, 0.03, 0.08, 0.55)
	var ring := hexa.duplicate()
	ring.append(hexa[0])
	var w := maxf(1.5, r * 0.13)
	ci.draw_polyline(ring, shade, w + maxf(1.5, r * 0.12), true)
	ci.draw_colored_polygon(hexa, Color(1.0, 0.99, 0.97, 0.1 + 0.55 * flash))
	ci.draw_polyline(ring, Color(1.0, 0.99, 0.97), w, true)
	# aileron : base plate en bas, bord d'attaque courbe qui file vers la pointe en arrière
	var fin := PackedVector2Array()
	var b0 := Vector2(-0.42, 0.42)
	var b1 := Vector2(0.18, 0.42)
	var tip := Vector2(0.40, -0.52)
	var n := 7
	for i in n + 1:   # bord d'attaque bombé (Bézier quadratique)
		var k := float(i) / n
		var q := b0.lerp(Vector2(-0.30, -0.36), k).lerp(Vector2(-0.30, -0.36).lerp(tip, k), k)
		fin.append(c + q * r)
	for i in range(1, n):   # bord de fuite légèrement creusé
		var k := float(i) / n
		var q := tip.lerp(Vector2(0.10, -0.05), k).lerp(Vector2(0.10, -0.05).lerp(b1, k), k)
		fin.append(c + q * r)
	fin.append(c + b1 * r)
	var col := Color(1.0, 0.99, 0.97).lerp(Color(0.0, 0.03, 0.08), 0.85 * flash)
	ci.draw_colored_polygon(fin, col)

# --- Notifications (haut, texte seul) -------------------------------------------

func _draw_fall_msg(vp: Vector2) -> void:
	if _fall_msg.is_empty():
		return
	var t: float = _fall_msg.t
	var appear := clampf(t / 0.18, 0.0, 1.0)
	var a := appear * clampf((FALL_MSG_LIFE - t) / 0.5, 0.0, 1.0)
	var sc := 1.0 + 0.25 * (1.0 - appear)
	var c := Vector2(vp.x * 0.5, vp.y * 0.36)
	draw_set_transform(c, 0.0, Vector2(sc, sc))
	_t(Vector2.ZERO, str(_fall_msg.head), 52, Color(WHITE, a), 0, 2, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var sub := str(_fall_msg.sub)
	if sub != "":
		_t(c + Vector2(0, _p(46)), sub, 26, Color(WHITE, 0.9 * a), 0, 1)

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
		var sz := 15.0
		var style := 1
		match kind:
			"good":
				col = Color(WHITE, a)
			"warn", "bad":
				col = Color(WHITE.lerp(UITheme.CORAL, 0.45), a)
			"trick":
				sz = 18.0
				style = 2
		_t(Vector2(vp.x * 0.5, y - dy), str(n.text), sz, col, 0, style)
		y += _p(sz + 8.0)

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
	var f := UITheme.font_hud()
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
	# sous la planche : les textes de boost et de points ne cachent ni le rider ni la voile
	var wp := pl.global_position + Vector3(0, -0.3, 0)
	if cam.is_position_behind(wp):
		return null
	return cam.unproject_position(wp)

func _hud_camera() -> Camera3D:
	_find_main()
	if _main != null and _main.get("camera") is Camera3D:
		return _main.get("camera")
	return get_viewport().get_camera_3d()

## Course : marqueur de la prochaine marque (chevron + étiquette + côté où la laisser),
## flèche au bord de l'écran quand elle est hors champ, grande bannière ARRIVÉE dans le ciel
## au dernier bord, écran de fin après la ligne.
## Texte de la prochaine marque : affiché MARK_TEXT_S secondes à chaque changement de marque,
## puis seul un petit triangle reste au-dessus de la bouée.
const MARK_TEXT_S := 4.0
var _mark_key := ""
var _mark_t0 := -100.0
var _tag_a := 1.0
var _mark_dist := 0.0
# flèche de contournement : visible en approche, masquée au passage de la bouée
const ROUND_ARROW_FAR := 120.0
const ROUND_ARROW_NEAR := 22.0

func _draw_mark_pointer() -> void:
	var race = _d.get("race", {})
	if not (race is Dictionary) or not race.get("active", false) or not race.has("next_xz"):
		return
	var key := "%s|%s|%d" % [str(race.get("phase", "")), str(race.get("next_kind", "")), int(race.get("leg", 0))]
	if key != _mark_key:
		_mark_key = key
		_mark_t0 = _time
	var age := _time - _mark_t0
	_mark_dist = float(race.get("next_dist", 0.0))
	_tag_a = 1.0 - clampf((age - MARK_TEXT_S) / 0.6, 0.0, 1.0)
	if str(race.get("phase", "")) == "ocs":
		_tag_a = 1.0   # départ anticipé : le message reste tant qu'il n'est pas réglé
	var vp := size
	if str(race.get("phase", "")) == "finished":
		_draw_race_end(vp, race)
		return
	var cam := _hud_camera()
	if cam == null:
		return
	var nk := str(race.get("next_kind", ""))
	var dist := float(race.get("next_dist", 0.0))
	var dtxt := "%d M" % int(round(dist))
	match nk:
		"finish":
			var fx: Vector2 = race.get("finish_xz", race.next_xz)
			_draw_finish_banner(cam, vp, fx, dtxt)
		"gate":
			var ga: Vector2 = race.gate_a
			var gb: Vector2 = race.gate_b
			_draw_mark_tag(cam, vp, ga, "", 0, false)
			_draw_mark_tag(cam, vp, gb, "", 0, false)
			_draw_mark_tag(cam, vp, (ga + gb) * 0.5, "PORTE · PASSEZ ENTRE · " + dtxt, 0, true, false)
		"gybe":
			var sd := int(race.get("next_side", 0))
			var lbl := "BOUÉE %d · À %s · %s" % [int(race.get("leg", 0)), "DROITE" if sd > 0 else "GAUCHE", dtxt]
			_draw_mark_tag(cam, vp, race.next_xz, lbl, sd, true)
		"round":
			var sr := int(race.get("next_side", 0))
			_draw_mark_tag(cam, vp, race.next_xz, "BOUÉE AU VENT · À %s · %s" % ["DROITE" if sr > 0 else "GAUCHE", dtxt], sr, true)
		_:
			var ph := str(race.get("phase", ""))
			var l2 := "DÉPART · " + dtxt
			if ph == "ocs":
				l2 = "REPASSEZ DERRIÈRE LA LIGNE"
			_draw_mark_tag(cam, vp, race.next_xz, l2, 0, true, false)

## Point écran d'un point du monde ; hors champ ou derrière : null.
func _onscreen(cam: Camera3D, vp: Vector2, wp: Vector3, pad: float) -> Variant:
	if cam.is_position_behind(wp):
		return null
	var sp := cam.unproject_position(wp)
	if sp.x < pad or sp.y < pad or sp.x > vp.x - pad or sp.y > vp.y - pad:
		return null
	return sp

## Flèche au bord de l'écran vers un point hors champ, avec son étiquette.
func _draw_edge_arrow(cam: Camera3D, vp: Vector2, wp: Vector3, label: String) -> void:
	var loc: Vector3 = cam.global_transform.affine_inverse() * wp
	var dir := Vector2(loc.x, -loc.y)
	if loc.z > 0.0:
		dir = Vector2(loc.x, 0.0) if absf(loc.x) > 0.01 else Vector2(1.0, 0.0)   # derrière : sur le côté
	if dir.length() < 1e-4:
		return
	dir = dir.normalized()
	var c := vp * 0.5
	var pad := _p(70)
	var hx := c.x - pad
	var hy := c.y - pad
	var k := minf(hx / maxf(absf(dir.x), 1e-4), hy / maxf(absf(dir.y), 1e-4))
	var at := c + dir * k
	var pulse := 0.85 + 0.15 * sin(_time * 4.0)
	var r := _p(16) * pulse
	var nrm := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([at + dir * r, at - dir * r * 0.6 + nrm * r * 0.8, at - dir * r * 0.6 - nrm * r * 0.8])
	draw_colored_polygon(tri, Color(SHADE, 0.7))
	var tri2 := PackedVector2Array([at + dir * r * 0.8, at - dir * r * 0.45 + nrm * r * 0.62, at - dir * r * 0.45 - nrm * r * 0.62])
	draw_colored_polygon(tri2, WHITE)
	if label != "":
		# étiquette sous la flèche (au-dessus si la flèche est en bas), gardée dans l'écran
		var f: Font = UITheme.font_hud(0)
		var lw := f.get_string_size(tr(label).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(20)).x
		var ly := at.y + r + _p(24) if at.y < vp.y * 0.7 else at.y - r - _p(12)
		var lx := clampf(at.x, _p(MARGIN) + lw * 0.5, vp.x - _p(MARGIN) - lw * 0.5)
		if _tag_a > 0.01:
			_t(Vector2(lx, ly), label, 20, Color(WHITE, _tag_a), 0, 0)

## Chevron au-dessus de la bouée, étiquette, flèche courbe du côté où la laisser.
func _draw_mark_tag(cam: Camera3D, vp: Vector2, xz: Vector2, label: String, side: int, chevron: bool, buoy := true) -> void:
	var wp := Vector3(xz.x, 3.0, xz.y)
	var sp = _onscreen(cam, vp, wp, _p(40))
	if sp == null:
		if label != "":
			_draw_edge_arrow(cam, vp, wp, label)
		return
	var p: Vector2 = sp
	var dist := cam.global_position.distance_to(wp)
	var s := _p(lerpf(17.0, 10.0, clampf(dist / 350.0, 0.0, 1.0)))
	p.y -= _p(5) * (0.5 + 0.5 * sin(_time * 3.0))
	if (chevron or buoy) and _tag_a > 0.01:
		var pts := PackedVector2Array([p + Vector2(-s, -s * 1.15), p + Vector2(0, -s * 0.55), p + Vector2(s, -s * 1.15), p])
		draw_colored_polygon(PackedVector2Array([pts[0] + Vector2(-2, -2), pts[1] + Vector2(0, -3), pts[2] + Vector2(2, -2), pts[3] + Vector2(0, 3)]), Color(SHADE, 0.7 * _tag_a))
		draw_colored_polygon(pts, Color(WHITE, _tag_a))
	if (chevron or buoy) and _tag_a < 0.99:
		# après le texte : petit triangle discret pointé vers la bouée
		var ts := s * 0.55
		var tri := PackedVector2Array([p + Vector2(-ts, -ts * 1.3), p + Vector2(ts, -ts * 1.3), p])
		draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(-1.5, -1.5), tri[1] + Vector2(1.5, -1.5), tri[2] + Vector2(0, 2)]), Color(SHADE, 0.5 * (1.0 - _tag_a)))
		draw_colored_polygon(tri, Color(WHITE, 0.85 * (1.0 - _tag_a)))
	if side != 0:
		_draw_round_arrow(p + Vector2(0, -s * 1.4), s, side)
	if label != "" and _tag_a > 0.01:
		_t(p + Vector2(0, -s * 1.6 - (s * 2.4 + _p(14.0) if side != 0 else _p(6.0))), label, 22, Color(WHITE, _tag_a), 0, 0)

## Flèche arrondie au-dessus de la bouée, dans le sens du tour : de droite à gauche quand
## la bouée se laisse à gauche (side -1), de gauche à droite quand elle se laisse à droite.
## Affichée en approche (ROUND_ARROW_FAR -> NEAR), masquée pendant le passage de la bouée.
func _draw_round_arrow(c: Vector2, s: float, side: int) -> void:
	var d := _mark_dist
	var a := clampf((ROUND_ARROW_FAR - d) / 25.0, 0.0, 1.0) * clampf((d - ROUND_ARROW_NEAR) / 8.0, 0.0, 1.0)
	if a <= 0.01:
		return
	var rx := s * 4.0
	var ry := s * 2.0
	var n := 22
	var pts := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / float(n)
		# side -1 : de droite (angle 0) à gauche (PI) en passant par le haut ; side 1 : l'inverse
		var ang := PI * u if side < 0 else PI * (1.0 - u)
		pts.append(c + Vector2(cos(ang) * rx, -sin(ang) * ry))
	var w := maxf(3.0, s * 0.38)
	draw_polyline(pts, Color(SHADE, 0.55 * a), w + 3.0, true)
	draw_polyline(pts, Color(WHITE, a), w, true)
	# pointe au bout, dans le sens du tour
	var e: Vector2 = pts[n]
	var tg: Vector2 = (pts[n] - pts[n - 2]).normalized()
	var nr := Vector2(-tg.y, tg.x)
	var hl := s * 1.05
	var head := PackedVector2Array([e + tg * hl * 0.6, e - tg * hl * 0.5 + nr * hl * 0.6, e - tg * hl * 0.5 - nr * hl * 0.6])
	draw_colored_polygon(PackedVector2Array([head[0] + tg * 2.0, head[1] + (nr - tg) * 2.0, head[2] - (nr + tg) * 2.0]), Color(SHADE, 0.55 * a))
	draw_colored_polygon(head, Color(WHITE, a))

## Dernier bord : grande bannière ARRIVÉE dans le ciel au-dessus de la ligne, reliée à l'eau
## par un fil pointillé ; à défaut, flèche au bord de l'écran.
func _draw_finish_banner(cam: Camera3D, vp: Vector2, xz: Vector2, dtxt: String) -> void:
	var sky := Vector3(xz.x, 22.0, xz.y)
	var sp = _onscreen(cam, vp, sky, _p(60))
	if sp == null:
		_draw_edge_arrow(cam, vp, sky, "ARRIVÉE · " + dtxt)
		return
	var p: Vector2 = sp
	var dist := cam.global_position.distance_to(sky)
	var k := clampf(lerpf(1.25, 0.8, dist / 500.0), 0.8, 1.25)
	# fil vers la ligne d'arrivée
	if not cam.is_position_behind(Vector3(xz.x, 0.0, xz.y)):
		var w0 := cam.unproject_position(Vector3(xz.x, 0.0, xz.y))
		var y := p.y + _p(30) * k
		while y < w0.y - _p(4):
			_ln(Vector2(lerpf(p.x, w0.x, (y - p.y) / maxf(w0.y - p.y, 1.0)), y), Vector2(lerpf(p.x, w0.x, (y + _p(6) - p.y) / maxf(w0.y - p.y, 1.0)), minf(y + _p(6), w0.y)), WHITE_DIM, 1.4)
			y += _p(12)
	# bannière : parallélogramme en dégradé, damier à gauche, texte gras italique
	var bw := _p(250) * k
	var bh := _p(56) * k
	var sk := bh * 0.35
	var tl := p + Vector2(-bw * 0.5 + sk, -bh * 0.5)
	var poly := PackedVector2Array([tl, tl + Vector2(bw, 0), tl + Vector2(bw - sk, bh), tl + Vector2(-sk, bh)])
	var cl := Color(0.02, 0.05, 0.1, 0.78)
	var cr := Color(0.02, 0.05, 0.1, 0.35)
	draw_polygon(poly, PackedColorArray([cl, cr, cr, cl]))
	var cs := bh / 4.0
	for i in 2:
		for j in 4:
			if (i + j) % 2 == 0:
				var o := tl + Vector2(_p(10) * k - sk * (float(j) + 0.5) / 4.0 + float(i) * cs, float(j) * cs)
				draw_colored_polygon(PackedVector2Array([o, o + Vector2(cs, 0), o + Vector2(cs - sk / 4.0, cs), o + Vector2(-sk / 4.0, cs)]), WHITE)
	draw_set_transform(p + Vector2(_p(22) * k, bh * 0.22), 0.0, Vector2(k, k))
	_t(Vector2.ZERO, "ARRIVÉE", 34, WHITE, 0, 0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_t(p + Vector2(0, bh * 0.5 + _p(22)), dtxt, 18, WHITE_DIM, 0, 0)

## Écran de fin : ARRIVÉE, temps, remerciement ; s'efface après quelques secondes.
func _draw_race_end(vp: Vector2, race: Dictionary) -> void:
	var t := float(race.get("fin_t", 99.0))
	if t > 9.0:
		return
	var a := clampf(t / 0.5, 0.0, 1.0) * clampf((9.0 - t) / 1.0, 0.0, 1.0)
	var cy := vp.y * 0.36
	var bh := _p(230)
	var cl := Color(0.02, 0.05, 0.1, 0.0)
	var cm := Color(0.02, 0.05, 0.1, 0.62 * a)
	var y0 := cy - bh * 0.5
	draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(vp.x * 0.5, y0), Vector2(vp.x * 0.5, y0 + bh), Vector2(0, y0 + bh)]), PackedColorArray([cl, cm, cm, cl]))
	draw_polygon(PackedVector2Array([Vector2(vp.x * 0.5, y0), Vector2(vp.x, y0), Vector2(vp.x, y0 + bh), Vector2(vp.x * 0.5, y0 + bh)]), PackedColorArray([cm, cl, cl, cm]))
	var col := Color(WHITE, a)
	var sc := 1.0 + 0.15 * clampf(1.0 - t / 0.35, 0.0, 1.0)
	draw_set_transform(Vector2(vp.x * 0.5, cy - _p(28)), 0.0, Vector2(sc, sc))
	_t(Vector2.ZERO, "ARRIVÉE", 72, col, 0, 0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var el := float(race.get("elapsed_s", 0.0))
	var m := int(el / 60.0)
	var tt := ("%d:%04.1f" % [m, el - m * 60.0]).replace(".", ",")
	var best := float(race.get("best_s", 0.0))
	var rec := "  ·  NOUVEAU RECORD" if best > 0.0 and absf(best - el) < 0.05 else ""
	_t(Vector2(vp.x * 0.5, cy + _p(30)), "TEMPS " + tt + rec, 30, col, 0, 0)
	var fmt := str(race.get("format_name", "Régate"))
	_t(Vector2(vp.x * 0.5, cy + _p(74)), "Merci d'avoir couru · " + fmt + " · " + Terrain.map_name(), 20, Color(WHITE_DIM, WHITE_DIM.a * a), 0, 0)

func _draw_pops(vp: Vector2) -> void:
	if _pops.is_empty():
		return
	var at = _rider_screen()
	var base: Vector2 = at if at is Vector2 else Vector2(vp.x * 0.5, vp.y * 0.42)
	base.x = clampf(base.x, _p(160), vp.x - _p(160))
	base.y = clampf(base.y, _p(120), vp.y - _p(260))
	var n := _pops.size()
	for i in n:
		var pop: Dictionary = _pops[i]
		var t: float = pop.t
		var k := clampf(t / 0.18, 0.0, 1.0)
		# entrée avec léger rebond, puis montée et fondu
		var sc := 0.4 + 0.6 * k + 0.35 * sin(k * PI) if t < 0.18 else 1.0
		var a := clampf(t / 0.08, 0.0, 1.0) * clampf((POP_LIFE - t) / 0.35, 0.0, 1.0)
		# sous la planche, empilés vers le bas, avec une légère descente en s'effaçant
		var drop := _p(18) * ease(clampf(t / POP_LIFE, 0.0, 1.0), 0.6)
		var stack := _p(28) * float(n - 1 - i)
		var pos := base + Vector2(0, _p(55) + drop + stack)
		var col := UITheme.CORAL if pop.kind == "boost" else WHITE.lerp(UITheme.CORAL, 0.55)
		col.a = a
		var sz := 27.0 if pop.kind == "boost" else 21.0
		draw_set_transform(pos, 0.0, Vector2(sc, sc))
		_t(Vector2.ZERO, str(pop.text), sz, col, 0, 1, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# --- Risée annoncée : gros texte gras italique, côté d'où vient le vent -------------------
# Placé entre la rose des vents (bas droite) et le centre de l'écran, dans la direction du
# vent : "RISÉE DANS 3, 2, 1" puis "RISÉE !".

func _draw_gust(vp: Vector2) -> void:
	if _gust.is_empty():
		return
	var t: float = _gust.t
	var eta: float = _gust.get("eta", 4.0)
	var left := eta - t
	# annonce au plus 3 s avant l'arrivée de la risée
	if left > GUST_LEAD:
		return
	var a := clampf((GUST_LEAD - left) / 0.25, 0.0, 1.0) * clampf((eta + GUST_HIT - t) / 0.5, 0.0, 1.0)
	# côté de l'écran d'où arrive le vent, vu de la caméra : à gauche, à droite, en haut
	# (devant) ou en bas (derrière) ; le texte se place sur ce bord de l'écran
	var bw := deg_to_rad(_wind_from())
	var from_w := Vector2(sin(bw), -cos(bw))        # (x, z) : nord = -Z
	var d := Vector2(0.0, -1.0)
	var cam := _hud_camera()
	if cam != null:
		var bx := cam.global_transform.basis.x
		var bz := cam.global_transform.basis.z
		var rgt := Vector2(bx.x, bx.z).normalized()
		var fwd := -Vector2(bz.x, bz.z).normalized()
		d = Vector2(from_w.dot(rgt), -from_w.dot(fwd))
	else:
		var ang := deg_to_rad(_wind_from() - _f("heading_deg"))
		d = Vector2(sin(ang), -cos(ang))
	d = d.normalized() if d.length() > 1e-4 else Vector2(0.0, -1.0)
	# projection carrée : on va jusqu'au bord (gauche/droite/haut/bas), coins compris
	var k := 1.0 / maxf(absf(d.x), absf(d.y))
	var q := d * k
	var hx := vp.x * 0.5 - _p(230)
	var hy_top := vp.y * 0.5 - _p(120)
	var hy_bot := vp.y * 0.5 - _p(230)   # en bas : au-dessus des cadrans
	var at := vp * 0.5 + Vector2(q.x * hx, q.y * (hy_top if q.y < 0.0 else hy_bot))
	var txt := "RISÉE DANS %d" % int(ceil(left)) if left > 0.0 else "RISÉE !"
	# petit rebond à chaque seconde
	var fr := fposmod(left, 1.0) if left > 0.0 else 0.0
	var sc := 1.0 + 0.12 * smoothstep(0.75, 1.0, fr)
	if left <= 0.0:
		sc = 1.0 + 0.18 * clampf(1.0 - (t - eta) / 0.3, 0.0, 1.0)
	var col := Color(WHITE, a)
	draw_set_transform(at, 0.0, Vector2(sc, sc))
	_t(Vector2.ZERO, txt, 26, col, 0, 0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# flèche du vent sous le texte : elle part du côté d'où vient le vent
	var u := -d
	var p0 := at + Vector2(0, _p(13)) - u * _p(18)
	var p1 := at + Vector2(0, _p(13)) + u * _p(18)
	_ln(p0, p1, col, 1.8)
	var nrm := Vector2(-u.y, u.x)
	var tip := p1 + u * _p(6)
	draw_colored_polygon(PackedVector2Array([tip, p1 + nrm * _p(5), p1 - nrm * _p(5)]), col)


# --- Planing : bandeau au déjaugeage, puis pastille tant qu'on plane ---------------------

func _draw_planing(vp: Vector2) -> void:
	var cx := vp.x * 0.5
	# éclat au passage au planing : le mot arrive en glissant, traits de vitesse de part et d'autre
	if _plane_flash >= 0.0:
		var k := _plane_flash
		var a := clampf(k / 0.12, 0.0, 1.0) * clampf((1.6 - k) / 0.5, 0.0, 1.0)
		# en haut, sous les notifications, en plus petit
		var y := vp.y * 0.16
		var slide := (1.0 - ease(clampf(k / 0.35, 0.0, 1.0), 0.25)) * _p(55)
		var col := Color(WHITE, a)
		var w := _t(Vector2(cx - slide, y), "PLANING", 28.0, col, 0, 3, true)
		for i in 5:
			var ly := y - _p(18) + _p(5.5) * i
			var ln := _p(24 + 16 * ((i * 37) % 5))
			var run := ease(clampf(k / 0.5, 0.0, 1.0), 0.3) * _p(36)
			var x0 := cx - w * 0.5 - _p(11) - run
			draw_line(Vector2(x0 - ln, ly), Vector2(x0, ly), Color(WHITE, 0.45 * a), maxf(1.5, _p(2)), true)
			var x1 := cx + w * 0.5 + _p(11) + run
			draw_line(Vector2(x1, ly), Vector2(x1 + ln * 0.6, ly), Color(WHITE, 0.25 * a), maxf(1.0, _p(1.5)), true)
