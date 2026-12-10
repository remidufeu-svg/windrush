class_name ForecastPanel
extends Control
## Carte plein écran façon carte météo : plan d'eau coloré par la force du vent, filets de vent
## animés, côte en relief, bouées et parcours, planchiste. Navigable (glisser, molette, clavier,
## manette). En haut à gauche le nom du plan d'eau et le mode ; en bas à gauche les prévisions
## WindProphet (tableau horaire façon Windguru) ; en bas à droite la frise des heures.
## Survoler ou cliquer une heure prévisualise son vent sur la carte ; double-clic ou Entrée
## applique ces conditions (signal apply_conditions, contrat inchangé).

signal apply_conditions(wind_kts: float, wind_from_deg: float, gust_pct: float, swell_m: float)
signal closed

const MAP_NAME := "Baie du Phare"
const MAP_REGION := "Bretagne nord"
const HOURS := [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]
const ROWS := ["wind", "gust", "dir", "swell", "temp"]
const ROW_LABELS := {
	"wind": ["vent", "nds"],
	"gust": ["rafales", "nds"],
	"dir": ["direction", ""],
	"swell": ["vagues", "m"],
	"temp": ["temp.", "°c"],
}
const GUST_MIN := 0.20        # écart rafale / vent moyen affiché : +20 à +35 %
const GUST_MAX := 0.35
const FIELD_W := 72           # champ de vent sur toute la carte (cases d'environ 47 x 47 m)
const FIELD_H := 55
const FIELD_UP := 4           # suréchantillonnage bicubique de la texture du champ
const RESAMPLE_S := 0.5
const N_PARTICLES := 380
const TRAIL := 9
const OPEN_S := ScreenTransition.OPEN_S
const CLOSE_S := ScreenTransition.CLOSE_S
const KTS := 0.514444
## Noms de lieux : [texte, position monde (x, z)].
const PLACES := [
	["plage", Vector2(0.0, 40.0)],
	["phare", Vector2(432.0, -790.0)],
	["falaises", Vector2(880.0, -250.0)],
	["pointe ouest", Vector2(-720.0, -200.0)],
	["récif", Vector2(-330.0, -330.0)],
	["récif", Vector2(190.0, -400.0)],
	["au large", Vector2(0.0, -1450.0)],
]

## Post-effets de la carte (aberration, flou et vignettage vers les bords, grain).
@export var fx_chroma := 0.001
@export var fx_blur := 1.6
@export var fx_inner := 0.45
@export var fx_vignette := 0.16
@export var fx_grain := 0.022

# --- Prévisions -----------------------------------------------------------------
var _rows: Array = []
var _signature := ""
var _applied_sig := ""
var _now_i := 0
var _hover := -1               # heure survolée (tableau ou frise)
var _pin := -1                 # heure épinglée par un clic
var _selected := -1            # heure appliquée
var _main: Node = null

# --- Carte et champ de vent ------------------------------------------------------
var _map_tex: Texture2D = null
var _map_rect := Rect2()
var _sampler: Callable
var _depth_tex: Texture2D = null
var _depth_img: Image = null
var _wind_obj: Object = null
var _fv: PackedVector2Array = PackedVector2Array()   # vent (m/s) par case
var _shelter: PackedFloat32Array = PackedFloat32Array()
var _shelter_key := ""
var _field_tex: ImageTexture = null
var _field_key := ""
var _resample_t := 0.0
var _parts: Array = []         # {p: Vector2 monde, age, life, trail: PackedVector2Array}
var _rng := RandomNumberGenerator.new()

# --- Caméra de la carte ----------------------------------------------------------
var _cam_c := Vector2.ZERO
var _cam_z := 0.5              # pixels par mètre
var _tc := Vector2.ZERO
var _tz := 0.5
var _dragging := false
var _last_click_ms := 0
var _last_click_i := -1

# --- Transition ------------------------------------------------------------------
var _t := 0.0                  # 0 fermé, 1 ouvert
var _closing := false
var _time := 0.0
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _s := 1.0

# --- Calques ---------------------------------------------------------------------
var _back: ColorRect
var _back_mat: ShaderMaterial
var _reveal_mat: ShaderMaterial
var _land_mat: ShaderMaterial
var _fx_mat: ShaderMaterial
var _l_field: _Layer
var _l_land: _Layer
var _l_top: _Layer
var _fx: ColorRect
var _ui: _Layer

# Zones des panneaux (repère écran), recalculées au dessin.
var _wp_r := Rect2()           # panneau WindProphet
var _tab_r := Rect2()          # tableau dans le panneau
var _label_w := 0.0
var _cell_w := 0.0
var _head_h := 0.0
var _row_h := 0.0
var _frise_r := Rect2()

const LOGO_PATH := "res://assets/ui/windprophet_logo.png"
var _logo_tex: Texture2D = null
var _logo_tried := false

## Logo WindProphet : ressource importée, sinon lecture directe du PNG ; null si absent.
func _logo() -> Texture2D:
	if _logo_tried:
		return _logo_tex
	_logo_tried = true
	if ResourceLoader.exists(LOGO_PATH):
		_logo_tex = load(LOGO_PATH) as Texture2D
	if _logo_tex == null and FileAccess.file_exists(LOGO_PATH):
		var img := Image.load_from_file(ProjectSettings.globalize_path(LOGO_PATH))
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			_logo_tex = ImageTexture.create_from_image(img)
	return _logo_tex

## Calque de dessin : délègue à une fonction du panneau.
class _Layer extends Control:
	var host: Object
	var fn := ""

	func _draw() -> void:
		if host != null:
			host.call(fn, self)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	focus_mode = Control.FOCUS_ALL
	visible = false
	set_process(false)
	_rng.seed = 1234
	_back_mat = _mat("res://shaders/map_backdrop.gdshader")
	_reveal_mat = _mat("res://shaders/map_reveal.gdshader")
	_land_mat = _mat("res://shaders/map_land.gdshader")
	_fx_mat = _mat("res://shaders/map_fx.gdshader")
	_back = ColorRect.new()
	_back.material = _back_mat
	_add_full(_back)
	_l_field = _layer("_paint_field", _reveal_mat)
	_l_land = _layer("_paint_land", _land_mat)
	_l_top = _layer("_paint_top", _reveal_mat)
	var bb := BackBufferCopy.new()
	bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(bb)
	_fx = ColorRect.new()
	_fx.material = _fx_mat
	_add_full(_fx)
	_ui = _layer("_paint_ui", null)

func _mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m

func _add_full(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)

func _layer(fn: String, m: ShaderMaterial) -> _Layer:
	var l := _Layer.new()
	l.host = self
	l.fn = fn
	l.material = m
	l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_add_full(l)
	return l

# --- API (contrat) -------------------------------------------------------

func open() -> void:
	var sig := _settings_sig()
	if _rows.is_empty() or (sig != _signature and sig != _applied_sig) or _now_index() != _now_i:
		_generate()
	_hover = -1
	_pin = -1
	_find_main()
	_grab_world()
	if not visible or _t <= 0.01:
		_t = 0.0
		_reset_view()
	_closing = false
	visible = true
	set_process(true)
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resample()
	_parts.clear()
	grab_focus()
	_redraw()

func set_map(tex: Texture2D, rect: Rect2) -> void:
	_map_tex = tex
	_map_rect = rect
	_tc = rect.get_center()
	_cam_c = _tc

func set_wind_sampler(c: Callable) -> void:
	_sampler = c

## Fermeture animée ; le signal closed part à la fin de la transition.
func close() -> void:
	if not visible or _closing:
		return
	_closing = true
	_dragging = false

# --- Monde ------------------------------------------------------------------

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

## Relief et vent lus sur main (terrain.depth_tex, wind) sans dépendance dure.
func _grab_world() -> void:
	if _main == null:
		return
	if _depth_tex == null:
		var terr = _main.get("terrain")
		if terr is Object:
			var dt = terr.get("depth_tex")
			var di = terr.get("depth_img")
			if dt is Texture2D:
				_depth_tex = dt
			if di is Image:
				_depth_img = di
	if _wind_obj == null:
		var w = _main.get("wind")
		if w is Object and w.has_method("gust01"):
			_wind_obj = w

func _player() -> Node3D:
	if _main == null:
		return null
	var p = _main.get("player")
	if p is Node3D and (p as Node3D).is_inside_tree():
		return p
	return null

func _player_pos() -> Vector2:
	var p := _player()
	if p == null:
		return Vector2.INF
	var g := p.global_position
	return Vector2(g.x, g.z)

func _land_at(wp: Vector2) -> bool:
	if _depth_img == null or _map_rect.size.x <= 1.0:
		return false
	var uv := (wp - _map_rect.position) / _map_rect.size
	if uv.x < 0.0 or uv.y < 0.0 or uv.x >= 1.0 or uv.y >= 1.0:
		return true
	return _depth_img.get_pixel(int(uv.x * _depth_img.get_width()), int(uv.y * _depth_img.get_height())).r > 0.0

func _mode_label() -> String:
	if _main == null:
		return "Plan d'eau"
	if _main.get("nazare") == true and str(_main.get("mode")) == "free":
		return "Nazaré · Giga houle"
	match str(_main.get("mode")):
		"free":
			return "Mode libre"
		"race":
			return "Régate · Slalom"
		"setup":
			return "Réglage du matériel"
	return "Plan d'eau"

func _game_hour() -> float:
	if _main != null:
		var v = _main.get("hour")
		if v is float or v is int:
			return float(v)
	var t := Time.get_time_dict_from_system()
	return float(t.get("hour", 14)) + float(t.get("minute", 0)) / 60.0

# --- Prévisions ---------------------------------------------------------------

func _settings_sig() -> String:
	return "%.1f|%.0f|%.0f|%.2f" % [
		float(UITheme.sget("wind_kts", 18.0)), float(UITheme.sget("wind_from_deg", 250.0)),
		float(UITheme.sget("gust_pct", 25.0)), float(UITheme.sget("swell_m", 1.0))]

static func _thermal(hf: float) -> float:
	return exp(-pow((hf - 15.5) / 3.2, 2.0))

func _now_index() -> int:
	_find_main()
	return clampi(floori(_game_hour()) - int(HOURS[0]), 0, HOURS.size() - 1)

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
	var amp := clampf(base * 0.3, 3.0, 7.0)
	for idx in HOURS.size():
		var h: int = HOURS[idx]
		var hf := float(h)
		var now := idx == _now_i
		var th := _thermal(hf)
		var wind := base if now else clampf(base + amp * (th - th_now) + rng.randf_range(-0.9, 0.9), 3.0, 45.0)
		var dir := dir0 if now else fposmod(dir0 + 22.0 * (th - th_now) + rng.randf_range(-4.0, 4.0), 360.0)
		var gr := gp if now else clampf(gp * (0.9 + 0.25 * th) + rng.randf_range(-0.02, 0.03), GUST_MIN, GUST_MAX)
		var sw := maxf(0.0, swell * (1.0 + 0.08 * sin(phase + hf * 0.35)) + 0.05 * th * base / 20.0)
		var temp := 13.0 + 6.0 * exp(-pow((hf - 15.0) / 4.0, 2.0)) + rng.randf_range(-0.4, 0.4)
		_rows.append({"hour": h, "wind": wind, "gust": wind * (1.0 + gr), "dir": dir, "swell": sw, "temp": temp})

## Heure prévisualisée sur la carte (survol, sinon épinglée), -1 = vent en direct.
func _shown() -> int:
	var i := _hover if _hover >= 0 else _pin
	return i if i >= 0 and i < _rows.size() else -1

## Rotation et rapport de force de l'heure prévisualisée par rapport au vent actuel.
func _preview() -> Vector2:
	var i := _shown()
	if i < 0:
		return Vector2(0.0, 1.0)
	var cur_dir := float(UITheme.sget("wind_from_deg", 250.0))
	var cur_kts := maxf(1.0, float(UITheme.sget("wind_kts", 18.0)))
	return Vector2(deg_to_rad(float(_rows[i].dir) - cur_dir), float(_rows[i].wind) / cur_kts)

func _apply(i: int) -> void:
	if i < 0 or i >= _rows.size():
		return
	var d: Dictionary = _rows[i]
	_selected = i
	var w: float = d.wind
	var gust_pct := roundf(clampf((float(d.gust) / maxf(w, 0.1) - 1.0) * 100.0, 0.0, 60.0))
	var wind := clampf(roundf(w), 6.0, 40.0)
	var dir := fposmod(roundf(float(d.dir)), 360.0)
	var sw := clampf(snappedf(float(d.swell), 0.1), 0.0, 3.0)
	apply_conditions.emit(wind, dir, gust_pct, sw)
	_applied_sig = "%.1f|%.0f|%.0f|%.2f" % [wind, dir, gust_pct, sw]
	_pin = -1
	_field_key = ""
	_resample()

# --- Champ de vent ----------------------------------------------------------------

func _cell_world(i: int, j: int) -> Vector2:
	return _map_rect.position + Vector2((i + 0.5) / FIELD_W * _map_rect.size.x, (j + 0.5) / FIELD_H * _map_rect.size.y)

## Champ sur toute la carte : risées du jeu (Wind.gust01) et dévente sous les reliefs, abri
## mis en cache tant que la direction du vent ne change pas.
func _resample() -> void:
	if _map_rect.size.x <= 1.0:
		return
	var n := FIELD_W * FIELD_H
	_fv.resize(n)
	var st := UITheme.settings()
	var to_dir := Vector2(0, -1)
	var ms := float(UITheme.sget("wind_kts", 18.0)) * KTS
	if st != null and st.has_method("wind_to_dir"):
		to_dir = st.call("wind_to_dir")
		ms = float(st.call("wind_ms"))
	var gp := float(UITheme.sget("gust_pct", 25.0)) / 100.0
	if _wind_obj != null:
		var key := "%.3f|%.3f" % [to_dir.x, to_dir.y]
		if key != _shelter_key or _shelter.size() != n:
			_shelter.resize(n)
			for j in FIELD_H:
				for i in FIELD_W:
					var c := _cell_world(i, j)
					_shelter[j * FIELD_W + i] = float(_wind_obj.call("shelter", c.x, c.y, to_dir))
			_shelter_key = key
		for j in FIELD_H:
			for i in FIELD_W:
				var c := _cell_world(i, j)
				var g := float(_wind_obj.call("gust01", c.x, c.y))
				var d := to_dir.rotated((g - 0.5) * 0.22)
				_fv[j * FIELD_W + i] = d * ms * (1.0 + gp * (g * 2.0 - 1.0)) * _shelter[j * FIELD_W + i]
	else:
		for j in FIELD_H:
			for i in FIELD_W:
				var c := _cell_world(i, j)
				var v = _sampler.call(c.x, c.y) if _sampler.is_valid() else null
				_fv[j * FIELD_W + i] = v if v is Vector2 else to_dir * ms
	_field_key = ""

func _wind_at(wp: Vector2) -> Vector2:
	if _fv.size() != FIELD_W * FIELD_H:
		return Vector2.ZERO
	var f := (wp - _map_rect.position) / _map_rect.size * Vector2(FIELD_W, FIELD_H) - Vector2(0.5, 0.5)
	var i0 := clampi(floori(f.x), 0, FIELD_W - 1)
	var j0 := clampi(floori(f.y), 0, FIELD_H - 1)
	var i1 := mini(i0 + 1, FIELD_W - 1)
	var j1 := mini(j0 + 1, FIELD_H - 1)
	var fx := clampf(f.x - i0, 0.0, 1.0)
	var fy := clampf(f.y - j0, 0.0, 1.0)
	var a := _fv[j0 * FIELD_W + i0].lerp(_fv[j0 * FIELD_W + i1], fx)
	var b := _fv[j1 * FIELD_W + i0].lerp(_fv[j1 * FIELD_W + i1], fx)
	var pv := _preview()
	return a.lerp(b, fy).rotated(pv.x) * pv.y

## Texture du champ, couleur de l'échelle de vent, lissée en bicubique.
func _field_texture() -> ImageTexture:
	if _fv.size() != FIELD_W * FIELD_H:
		return null
	var pv := _preview()
	var key := "%.3f|%.3f" % [pv.x, pv.y]
	if _field_tex != null and key == _field_key:
		return _field_tex
	var img := Image.create(FIELD_W, FIELD_H, false, Image.FORMAT_RGBA8)
	for j in FIELD_H:
		for i in FIELD_W:
			var kts := _fv[j * FIELD_W + i].length() * pv.y / KTS
			img.set_pixel(i, j, _windy(kts))
	img.resize(FIELD_W * FIELD_UP, FIELD_H * FIELD_UP, Image.INTERPOLATE_CUBIC)
	if _field_tex == null or _field_tex.get_size() != Vector2(img.get_size()):
		_field_tex = ImageTexture.create_from_image(img)
	else:
		_field_tex.update(img)
	_field_key = key
	return _field_tex

## Échelle de vent douce (tons pastel désaturés) : même ordre que l'échelle Windguru du jeu
## (faible bleu, vert, jaune, orange, rouge, violet fort), lisible sans être criarde.
## Échelle de vent sobre aux couleurs naturelles (ciel clair, lagon, prairie, sable, ocre, brique,
## lie-de-vin), sans rose ni violet ; même ordre que l'échelle Windguru du jeu.
## Échelle du vent en bleus (sombre = faible, bleu glacier = fort), l'accent chaud seulement
## pour le très fort.
const _SOFT_STOPS := [
	[0.0, Color(0.086, 0.149, 0.227)],    # #16263A
	[8.0, Color(0.118, 0.227, 0.341)],    # #1E3A57
	[12.0, Color(0.161, 0.318, 0.455)],   # #295174
	[16.0, Color(0.227, 0.424, 0.576)],   # #3A6C93
	[20.0, Color(0.322, 0.533, 0.690)],   # #5288B0
	[25.0, Color(0.475, 0.667, 0.796)],   # #79AACB
	[30.0, Color(0.663, 0.804, 0.886)],   # #A9CDE2
	[38.0, Color(0.831, 0.918, 0.953)],   # #D4EAF3
	[45.0, Color(0.941, 0.533, 0.243)],   # #F0883E accent
]

## Palette carte marine de nuit.
const ACCENT := Color(0.941, 0.533, 0.243)       # #F0883E : seul accent chaud (bouées, joueur, heure)
const ACCENT_HOT := Color(1.0, 0.663, 0.400)     # #FFA966 : bouée visée
const ICE := Color(0.851, 0.918, 1.0)            # #D9EAFF : labels, flèches de vent
const NIGHT := Color(0.027, 0.063, 0.110)        # #07101C : fonds des panneaux
const SEA_OUT := Color(0.039, 0.086, 0.149)      # #0A1626 : mer hors carte

static func _windy(kts: float) -> Color:
	if kts <= 0.0:
		return _SOFT_STOPS[0][1]
	for i in range(1, _SOFT_STOPS.size()):
		var k1: float = _SOFT_STOPS[i][0]
		if kts <= k1:
			var k0: float = _SOFT_STOPS[i - 1][0]
			return (_SOFT_STOPS[i - 1][1] as Color).lerp(_SOFT_STOPS[i][1], (kts - k0) / (k1 - k0))
	return _SOFT_STOPS[_SOFT_STOPS.size() - 1][1]

const INK := Color(0.13, 0.17, 0.22)        # texte sombre sur la carte claire

## Texte blanc simple avec une ombre douce, lisible sur la carte claire.
func _wtext(ci: CanvasItem, f: Font, p: Vector2, s: String, fsize: int, a: float, align: int = -1, col: Color = Color.WHITE) -> float:
	UITheme.text(ci, f, p + Vector2(0, 1.5) * _s, s, fsize, Color(0.05, 0.08, 0.12, 0.45 * a), align)
	return UITheme.text(ci, f, p, s, fsize, Color(col, col.a * a), align)

## Fond doux sans contour derrière un panneau.
func _soft_box(ci: CanvasItem, r: Rect2, a: float) -> void:
	ci.draw_rect(r, Color(NIGHT, 0.62 * a))

# --- Caméra -------------------------------------------------------------------

func _zoom_min() -> float:
	if _map_rect.size.x <= 1.0:
		return 0.2
	return maxf(size.x / _map_rect.size.x, size.y / _map_rect.size.y)

func _zoom_max() -> float:
	return 3.2 * maxf(_s, 0.5)

## Vue par défaut : la baie entière, centrée entre la zone de navigation et le planchiste.
func _reset_view() -> void:
	_s = UITheme.ui_scale(self)
	_tz = clampf(size.x / 2700.0, _zoom_min(), _zoom_max())
	var c := Vector2(0.0, -560.0)
	var pp := _player_pos()
	if pp != Vector2.INF:
		c = c.lerp(pp, 0.5)
	_tc = _clamp_center(c, _tz)
	_cam_c = _tc
	_cam_z = _tz

func _recenter() -> void:
	var pp := _player_pos()
	if pp != Vector2.INF:
		_tz = clampf(maxf(_tz, size.x / 1100.0), _zoom_min(), _zoom_max())
		_tc = _clamp_center(pp, _tz)
	else:
		_tc = _clamp_center(Vector2(0.0, -560.0), _tz)

func _clamp_center(c: Vector2, z: float) -> Vector2:
	if _map_rect.size.x <= 1.0:
		return c
	var half := size / (2.0 * z)
	var lo := _map_rect.position + half
	var hi := _map_rect.end - half
	return Vector2(clampf(c.x, lo.x, maxf(lo.x, hi.x)), clampf(c.y, lo.y, maxf(lo.y, hi.y)))

func _zoom_at(p: Vector2, factor: float) -> void:
	var w := (p - size * 0.5) / _tz + _tc
	_tz = clampf(_tz * factor, _zoom_min(), _zoom_max())
	_tc = _clamp_center(w - (p - size * 0.5) / _tz, _tz)

## Zoom affiché : léger zoom arrière pendant l'ouverture (la carte « se pose »).
func _view_z() -> float:
	return _cam_z * lerpf(1.16, 1.0, _ease(_t))

func _to_px(wp: Vector2) -> Vector2:
	return (wp - _cam_c) * _view_z() + size * 0.5

func _to_world(p: Vector2) -> Vector2:
	return (p - size * 0.5) / _view_z() + _cam_c

static func _ease(x: float) -> float:
	return ScreenTransition.ease_out(x)

# --- Boucle ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta, 0.05)
	_time += dt
	_s = UITheme.ui_scale(self)
	# transition
	if _closing:
		_t = maxf(0.0, _t - dt / CLOSE_S)
		if _t <= 0.0:
			_closing = false
			visible = false
			set_process(false)
			Input.mouse_mode = _prev_mouse
			closed.emit()
			return
	else:
		_t = minf(1.0, _t + dt / OPEN_S)
	_pan_inputs(dt)
	var k := 1.0 - exp(-12.0 * dt)
	_cam_z = lerpf(_cam_z, _tz, k)
	if not _dragging:
		_cam_c = _cam_c.lerp(_tc, k)
	_cam_c = _clamp_center(_cam_c, _cam_z)
	_resample_t += dt
	if _resample_t >= RESAMPLE_S:
		_resample_t = 0.0
		_grab_world()
		if _now_index() != _now_i or (_settings_sig() != _signature and _settings_sig() != _applied_sig):
			_generate()
		_resample()
	_update_shaders()
	_redraw()

func _redraw() -> void:
	for l in [_l_field, _l_land, _l_top, _ui]:
		if l != null:
			(l as CanvasItem).queue_redraw()

func _update_shaders() -> void:
	var e := _ease(_t)
	var reveal := smoothstep(0.08, 1.0, _t) if not _closing else e
	_back_mat.set_shader_parameter("amount", smoothstep(0.0, 0.45, _t))
	_reveal_mat.set_shader_parameter("reveal", reveal)
	_land_mat.set_shader_parameter("reveal", reveal)
	if _depth_img != null:
		_land_mat.set_shader_parameter("texel", Vector2(1.0 / _depth_img.get_width(), 1.0 / _depth_img.get_height()))
		_land_mat.set_shader_parameter("m_per_texel", _map_rect.size.x / float(_depth_img.get_width()))
	_land_mat.set_shader_parameter("map_size", _map_rect.size)
	_land_mat.set_shader_parameter("time", _time)
	var st := UITheme.settings()
	if st != null and st.has_method("wind_to_dir"):
		var wd: Vector2 = st.call("wind_to_dir")
		var pv := _preview()
		_land_mat.set_shader_parameter("wind_dir", wd.rotated(pv.x))
	_fx_mat.set_shader_parameter("amount", smoothstep(0.0, 0.3, _t))
	_fx_mat.set_shader_parameter("pulse", sin(clampf(_t, 0.0, 1.0) * PI) * 0.45)
	_fx_mat.set_shader_parameter("chroma", fx_chroma)
	_fx_mat.set_shader_parameter("blur", fx_blur)
	_fx_mat.set_shader_parameter("inner", fx_inner)
	_fx_mat.set_shader_parameter("vignette", fx_vignette)
	_fx_mat.set_shader_parameter("grain", fx_grain)
	_fx_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_fx_mat.set_shader_parameter("time", _time)

## Déplacement au clavier (flèches, ZQSD/WASD en touches physiques), zoom +/-, manette.
func _pan_inputs(dt: float) -> void:
	if _closing:
		return
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
		v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W):
		v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S):
		v.y += 1.0
	var zin := 0.0
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		zin += 1.0
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		zin -= 1.0
	for dev in Input.get_connected_joypads():
		var st := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if st.length() > 0.2:
			v += st
		var rs := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		if rs.length() > 0.2:
			v += rs
		zin += Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	if v.length_squared() > 0.0:
		_tc = _clamp_center(_tc + v.limit_length(1.0) * dt * 900.0 * _s / _tz, _tz)
	if absf(zin) > 0.15:
		_zoom_at(size * 0.5, exp(zin * dt * 2.2))

# --- Filets de vent ----------------------------------------------------------------

func _spawn(pt: Dictionary, anywhere: bool) -> void:
	var lo := _to_world(Vector2.ZERO)
	var hi := _to_world(size)
	for _k in 6:
		var p := Vector2(_rng.randf_range(lo.x, hi.x), _rng.randf_range(lo.y, hi.y))
		if not _land_at(p):
			pt.p = p
			break
	pt.trail = PackedVector2Array()
	pt.life = _rng.randf_range(1.6, 3.4)
	pt.age = _rng.randf_range(0.0, pt.life) if anywhere else 0.0

func _step_particles(dt: float) -> void:
	if _fv.is_empty():
		return
	while _parts.size() < N_PARTICLES:
		var pt := {"p": Vector2.ZERO, "age": 0.0, "life": 1.0, "trail": PackedVector2Array()}
		_spawn(pt, true)
		_parts.append(pt)
	var z := _view_z()
	var view := Rect2(_to_world(Vector2.ZERO), size / z).grow(40.0 / z)
	# vitesse à l'écran proportionnelle au vent, quel que soit le zoom
	var k := 5.5 * _s / z
	for pt in _parts:
		pt.age += dt
		var p: Vector2 = pt.p
		if pt.age > pt.life or not view.has_point(p) or _land_at(p):
			_spawn(pt, false)
			continue
		var trail: PackedVector2Array = pt.trail
		trail.append(p)
		if trail.size() > TRAIL:
			trail.remove_at(0)
		pt.trail = trail
		pt.p = p + _wind_at(p) / KTS * k * dt

# --- Dessin : carte -------------------------------------------------------------------

func _map_px_rect() -> Rect2:
	var a := _to_px(_map_rect.position)
	return Rect2(a, _map_rect.size * _view_z())

func _paint_field(ci: CanvasItem) -> void:
	# mer profonde hors de la carte ; le rendu naturel est fait par le calque du relief
	ci.draw_rect(Rect2(Vector2.ZERO, size), SEA_OUT)

func _paint_land(ci: CanvasItem) -> void:
	if _depth_tex != null:
		ci.draw_texture_rect(_depth_tex, _map_px_rect(), false)
	elif _map_tex != null:
		ci.draw_texture_rect(_map_tex, _map_px_rect(), false, Color(1, 1, 1, 0.5))

func _paint_top(ci: CanvasItem) -> void:
	_paint_arrows(ci)
	_paint_marks(ci)
	_paint_places(ci)
	_paint_course(ci)
	_paint_player(ci)

## Indicateurs de vent façon Windy : petits triangles pleins (6 px à 1080p), pointe vers où va
## le vent, sur une grille espacée fixée au monde (ils ne glissent pas quand on déplace la carte).
## Taille quasi constante, opacité légèrement liée à la force ; un léger souffle de luminosité
## parcourt la grille dans le sens du vent.
func _paint_arrows(ci: CanvasItem) -> void:
	if _fv.is_empty():
		return
	var z := _view_z()
	var step_w := 64.0 * _s / z
	var lo := _to_world(Vector2.ZERO)
	var hi := _to_world(size)
	var i0 := floori(lo.x / step_w)
	var i1 := ceili(hi.x / step_w)
	var j0 := floori(lo.y / step_w)
	var j1 := ceili(hi.y / step_w)
	var sz := 6.0 * _s
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			# quinconce : une ligne sur deux décalée d'une demi-maille
			var wp := Vector2((float(i) + 0.5 * float(j & 1)) * step_w, float(j) * step_w)
			if _land_at(wp):
				continue
			var v := _wind_at(wp)
			var kts := v.length() / KTS
			if kts < 0.5:
				continue
			var d := v / v.length()
			var n := d.orthogonal()
			var c := _to_px(wp)
			var k := sz * (0.9 + clampf(kts, 0.0, 35.0) / 35.0 * 0.2)
			var tri := PackedVector2Array([c + d * k, c - d * k * 0.6 + n * k * 0.55, c - d * k * 0.6 - n * k * 0.55])
			var wave := 0.5 + 0.5 * sin(_time * 2.2 - (wp.x * d.x + wp.y * d.y) * 0.012)
			var a := clampf(0.28 + kts / 60.0, 0.28, 0.6) * (0.8 + 0.2 * wave)
			ci.draw_colored_polygon(tri, Color(ICE, a))

func _caps_text(ci: CanvasItem, p: Vector2, s: String, sz: float, col: Color, align: int = 0) -> void:
	var f := UITheme.font_caps(UITheme.px(2, _s))
	var fs := maxi(8, roundi(sz * _s))
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := p.x - (tw * 0.5 if align == 0 else (tw if align > 0 else 0.0))
	ci.draw_string(f, Vector2(x, p.y + 1.5 * _s), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.02, 0.06, 0.1, 0.5 * col.a))
	ci.draw_string(f, Vector2(x, p.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _paint_places(ci: CanvasItem) -> void:
	var a := clampf((_view_z() - 0.25) / 0.2, 0.0, 1.0)
	for pl in PLACES:
		_caps_text(ci, _to_px(pl[1]), str(pl[0]).to_upper(), 14.0, Color(ICE, 0.8 * a))

## Balises de récif et phare (sans cercle autour).
func _paint_marks(ci: CanvasItem) -> void:
	# les récifs se lisent par l'eau peu profonde et l'écume du fond de carte : rien autour
	for b in UITheme.class_const("Terrain", "REEF_BUOYS", []):
		if b is Vector2:
			var bp := _to_px(b)
			var br := 3.6 * _s
			ci.draw_circle(bp, br + _s, Color(ICE, 0.8), true, -1.0, true)
			ci.draw_circle(bp, br, NIGHT, true, -1.0, true)
			ci.draw_line(bp - Vector2(br * 0.9, 0), bp + Vector2(br * 0.9, 0), Color(ICE, 0.7), maxf(1.0, br * 0.6), true)
	var lh = UITheme.class_const("Terrain", "LIGHTHOUSE", null)
	if lh is Vector2:
		ci.draw_circle(_to_px(lh), 3.2 * _s, Color.WHITE, true, -1.0, true)

## Parcours de régate (mode course seulement) : trajectoire lissée qui contourne chaque bouée
## en arc de cercle (rayon COURSE_R, du côté de passage : la bouée à l'intérieur du virage),
## courbes douces entre les bouées, bouées orange numérotées, distances le long des bords.
const COURSE_R := 16.0

func _paint_course(ci: CanvasItem) -> void:
	if _main == null or _main.get("mode") != "race":
		return
	var race = _main.get("race")
	if not (race is Object) or race.get("_placed") != true:
		return
	var marks: Array = race.get("gybe_marks")
	var sc: Vector2 = race.get("start_c")
	var fc: Vector2 = race.get("finish_c")
	var active: bool = race.get("active") == true
	var leg := int(race.get("leg"))
	var a := 1.0 if active else 0.55
	var path: Array = [sc]
	for m in marks:
		path.append(m)
	path.append(fc)
	var pts := _course_line(path)
	var lw := maxf(2.0, 3.2 * _s)
	var px := PackedVector2Array()
	var sh := PackedVector2Array()
	for q in pts:
		var pq := _to_px(q)
		px.append(pq)
		sh.append(pq + Vector2(0, 1.5) * _s)
	if px.size() >= 2:
		ci.draw_polyline(sh, Color(0, 0.02, 0.08, 0.35 * a), lw + 2.0 * _s, true)
		ci.draw_polyline(px, Color(1, 1, 1, 0.92 * a), lw, true)
	# distance de chaque bord, au milieu de la corde entre les bouées
	for i in range(path.size() - 1):
		var p0 := _to_px(path[i])
		var p1 := _to_px(path[i + 1])
		var dist := (path[i + 1] as Vector2).distance_to(path[i])
		var mid := (p0 + p1) * 0.5
		var ang := (p1 - p0).angle()
		if ang > PI * 0.5:
			ang -= PI
		elif ang < -PI * 0.5:
			ang += PI
		if p0.distance_to(p1) > 70.0 * _s:
			ci.draw_set_transform(mid, ang, Vector2.ONE)
			_caps_text(ci, Vector2(0, -10.0 * _s), "%d m" % roundi(dist), 14.0, Color(1, 1, 1, 0.9 * a))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# lignes de départ et d'arrivée
	var td := Vector2(1, 0)
	var st := UITheme.settings()
	if st != null and st.has_method("wind_to_dir"):
		td = st.call("wind_to_dir")
	var lat := Vector2(-td.y, td.x) * 45.0
	for ln in [[sc, "départ"], [fc, "arrivée"]]:
		var c: Vector2 = ln[0]
		var q0 := _to_px(c - lat)
		var q1 := _to_px(c + lat)
		ci.draw_line(q0, q1, Color(ACCENT, a), maxf(1.5, 2.2 * _s), true)
		ci.draw_circle(q0, 3.0 * _s, Color(ACCENT, a), true, -1.0, true)
		ci.draw_circle(q1, 3.0 * _s, Color(ACCENT, a), true, -1.0, true)
		_caps_text(ci, _to_px(c) + Vector2(0, 22.0 * _s), str(ln[1]).to_upper(), 13.0, Color(1, 1, 1, 0.85 * a))
	# bouées numérotées
	var fb := UITheme.font_bold()
	var fs := maxi(8, roundi(13.0 * _s))
	for i in marks.size():
		var mp := _to_px(marks[i])
		var hot := active and leg == i + 1
		var rad := 11.0 * _s
		ci.draw_circle(mp + Vector2(0, 1.5) * _s, rad, Color(0, 0.02, 0.08, 0.4), true, -1.0, true)
		ci.draw_circle(mp, rad, ACCENT if not hot else ACCENT_HOT, true, -1.0, true)
		var lbl := str(i + 1)
		var tw := fb.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(fb, mp + Vector2(-tw * 0.5, fs * 0.36), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

## Trajectoire lissée en coordonnées monde : arcs de rayon COURSE_R autour de chaque bouée
## intermédiaire (côté extérieur du virage), raccordés par des courbes de Hermite tangentes.
func _course_line(path: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := path.size()
	if n < 2:
		return out
	var arcs: Array[PackedVector2Array] = []
	var din: Array[Vector2] = []
	var dout: Array[Vector2] = []
	for i in n:
		var p: Vector2 = path[i]
		var prev: Vector2 = path[maxi(i - 1, 0)]
		var nxt: Vector2 = path[mini(i + 1, n - 1)]
		var di: Vector2 = (p - prev).normalized() if i > 0 else (nxt - p).normalized()
		var dn: Vector2 = (nxt - p).normalized() if i < n - 1 else di
		din.append(di)
		dout.append(dn)
		var arc := PackedVector2Array()
		if i == 0 or i == n - 1:
			arc.append(p)
		else:
			# bouée à l'intérieur du virage : on passe de l'autre côté, à COURSE_R
			var turn := signf(di.cross(dn))
			if turn == 0.0:
				turn = 1.0
			var e := p - Vector2(-di.y, di.x) * turn * COURSE_R
			var a0 := (e - p).angle()
			var sweep := di.angle_to(dn)
			var steps := maxi(4, ceili(absf(sweep) / 0.15))
			for k in steps + 1:
				arc.append(p + Vector2.from_angle(a0 + sweep * float(k) / float(steps)) * COURSE_R)
		arcs.append(arc)
	out.append_array(arcs[0])
	# courbe de Hermite de la sortie d'un point à l'entrée du suivant, tangente aux deux
	for i in n - 1:
		var p0: Vector2 = arcs[i][arcs[i].size() - 1]
		var p1: Vector2 = arcs[i + 1][0]
		var l := p0.distance_to(p1)
		var m0 := dout[i] * l * 0.5
		var m1 := din[i + 1] * l * 0.5
		var segs := clampi(ceili(l / 12.0), 2, 40)
		for k in range(1, segs):
			var t := float(k) / float(segs)
			var t2 := t * t
			var t3 := t2 * t
			out.append(p0 * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + p1 * (3.0 * t2 - 2.0 * t3) + m1 * (t3 - t2))
		out.append_array(arcs[i + 1])
	return out

func _paint_player(ci: CanvasItem) -> void:
	var p := _player()
	if p == null or not p.visible:
		return
	var pp := _to_px(Vector2(p.global_position.x, p.global_position.z))
	var yaw := float(p.get("yaw")) if p.get("yaw") != null else p.rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var nrm := Vector2(-fwd.y, fwd.x)
	var sz := 13.0 * _s
	var tri := PackedVector2Array([pp + fwd * sz, pp - fwd * sz * 0.7 + nrm * sz * 0.68, pp - fwd * sz * 0.3, pp - fwd * sz * 0.7 - nrm * sz * 0.68])
	var sh := PackedVector2Array()
	for q in tri:
		sh.append(q + Vector2(1.0, 2.0) * _s)
	ci.draw_colored_polygon(sh, Color(0, 0.02, 0.08, 0.5))
	ci.draw_colored_polygon(tri, Color.WHITE)
	var inner := PackedVector2Array()
	for q in tri:
		inner.append(pp + (q - pp) * 0.55)
	ci.draw_colored_polygon(inner, ACCENT)

# --- Dessin : panneaux ----------------------------------------------------------------

func _fs(v: float) -> int:
	return maxi(8, roundi(v * _s))

## Avancée d'un élément de l'interface pendant la transition, avec un léger décalage.
func _slide(delay: float) -> float:
	return _ease(clampf((_t - delay) / maxf(0.01, 1.0 - delay), 0.0, 1.0))

func _paint_ui(ci: CanvasItem) -> void:
	_s = UITheme.ui_scale(self)
	var m := 40.0 * _s
	_paint_top_shade(ci, _slide(0.1))
	_paint_title(ci, Vector2(m, m), _slide(0.25))
	_paint_legend(ci, _slide(0.35))
	_paint_prophet(ci, _slide(0.3))
	_paint_frise(ci, _slide(0.45))

## Dégradé noir sur toute la largeur du haut de l'écran (comme l'écran Matériel) : titre, mode et
## légende posés dessus, sans boîte.
func _paint_top_shade(ci: CanvasItem, e: float) -> void:
	var h := 200.0 * _s
	var top := Color(0, 0, 0, 0.6 * e)
	var bot := Color(0, 0, 0, 0.0)
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, h), Vector2(0.0, h)]),
		PackedColorArray([top, top, bot, bot]))

func _paint_title(ci: CanvasItem, p: Vector2, e: float) -> void:
	var x := p.x - 40.0 * _s * (1.0 - e)
	var a := e
	var fb := UITheme.font_num()
	var y := p.y + 34.0 * _s
	_wtext(ci, fb, Vector2(x, y), MAP_NAME.to_upper(), _fs(42), a)
	var x2 := p.x - 24.0 * _s * (1.0 - _slide(0.4))
	_wtext(ci, UITheme.font(), Vector2(x2, y + 34.0 * _s), _mode_label(), _fs(24), a)
	var kts := float(UITheme.sget("wind_kts", 18.0))
	var fr := float(UITheme.sget("wind_from_deg", 250.0))
	var h := _game_hour()
	var info := "%d nds du %s · %d h %02d" % [roundi(kts), UITheme.cardinal(fr), int(h), int(fposmod(h, 1.0) * 60.0)]
	_wtext(ci, UITheme.font(), Vector2(x2, y + 62.0 * _s), info, _fs(18), a, -1, Color(1, 1, 1, 0.8))

## Haut droite : échelle de couleurs, nord et échelle de distance.
func _paint_legend(ci: CanvasItem, e: float) -> void:
	var m := 40.0 * _s
	var w := 300.0 * _s
	var x := size.x - m - w + 60.0 * _s * (1.0 - e)
	var y := m + 10.0 * _s
	var a := e
	_wtext(ci, UITheme.font(), Vector2(x, y), "Vent (nœuds)", _fs(16), a)
	var bar := Rect2(Vector2(x, y + 10.0 * _s), Vector2(w, 9.0 * _s))
	var n := 60
	for k in n:
		var kts := 40.0 * k / n
		var c := _windy(kts)
		c.a = a
		ci.draw_rect(Rect2(Vector2(bar.position.x + w * k / n, bar.position.y), Vector2(w / n + 1.0, bar.size.y)), c)
	for kts in range(0, 41, 10):
		_wtext(ci, UITheme.font(), Vector2(bar.position.x + w * kts / 40.0, bar.end.y + 19.0 * _s), str(kts), _fs(15), a, 0)
	# échelle de distance
	var z := _view_z()
	var len_m := 100.0
	for cand in [50.0, 100.0, 200.0, 250.0, 500.0, 1000.0]:
		if cand * z <= 140.0 * _s:
			len_m = cand
	var sy := bar.end.y + 52.0 * _s
	var sx := bar.end.x - len_m * z
	var col := Color(1, 1, 1, a)
	ci.draw_line(Vector2(sx, sy), Vector2(bar.end.x, sy), col, maxf(1.0, 2.0 * _s))
	ci.draw_line(Vector2(sx, sy - 5.0 * _s), Vector2(sx, sy + 1.0), col, maxf(1.0, 2.0 * _s))
	ci.draw_line(Vector2(bar.end.x, sy - 5.0 * _s), Vector2(bar.end.x, sy + 1.0), col, maxf(1.0, 2.0 * _s))
	_wtext(ci, UITheme.font(), Vector2(sx - 8.0 * _s, sy + 5.0 * _s), "%d m" % int(len_m), _fs(15), a, 1)
	# nord
	var np := Vector2(bar.position.x + 12.0 * _s, sy - 4.0 * _s)
	UITheme.arrow(ci, np, Vector2(0, -1), 22.0 * _s, 6.0 * _s, col)
	_wtext(ci, UITheme.font_bold(), np + Vector2(14.0 * _s, 6.0 * _s), "N", _fs(16), a)

## Bas gauche : prévisions WindProphet.
func _paint_prophet(ci: CanvasItem, e: float) -> void:
	if _rows.is_empty():
		return
	var m := 40.0 * _s
	var pad := 18.0 * _s
	var w := minf(size.x * 0.5, 820.0 * _s)
	_label_w = 118.0 * _s
	_head_h = 30.0 * _s
	_row_h = 36.0 * _s
	var title_h := 46.0 * _s
	var foot_h := 4.0 * _s
	var h := title_h + _head_h + _row_h * ROWS.size() + foot_h + pad
	_wp_r = Rect2(Vector2(m, size.y - m - h + 80.0 * _s * (1.0 - e)), Vector2(w, h))
	var a := e
	_soft_box(ci, _wp_r, a)
	var x0 := _wp_r.position.x + pad
	var y0 := _wp_r.position.y
	# logo texte
	var ly := y0 + 32.0 * _s
	var logo := _logo()
	if logo != null:
		var lh := 26.0 * _s
		var lw := lh * float(logo.get_width()) / maxf(1.0, float(logo.get_height()))
		ci.draw_texture_rect(logo, Rect2(Vector2(x0, ly - 22.0 * _s), Vector2(lw, lh)), false, Color(1, 1, 1, a))
	else:
		_wtext(ci, UITheme.font_bold(), Vector2(x0, ly), "WindProphet", _fs(24), a)
	_wtext(ci, UITheme.font(), Vector2(_wp_r.end.x - pad, ly - 2.0 * _s), "Prévisions du jour", _fs(16), a, 1, Color(1, 1, 1, 0.8))
	var caps := UITheme.font()
	_tab_r = Rect2(Vector2(x0, y0 + title_h), Vector2(w - pad * 2.0, _head_h + _row_h * ROWS.size()))
	_cell_w = (_tab_r.size.x - _label_w) / HOURS.size()
	var gap := maxf(1.0, 1.5 * _s)
	var fb := UITheme.font_bold()
	# colonne de l'heure en cours
	var nr := _col_rect(_now_i).grow(gap)
	ci.draw_rect(nr, Color(1, 1, 1, 0.14 * a))
	for i in _rows.size():
		var cr := _col_rect(i)
		var hc := Color(1, 1, 1, 0.75)
		if i == _now_i or i == _shown():
			hc = Color.WHITE
		UITheme.text_mid(ci, fb, Vector2(cr.get_center().x, cr.position.y + _head_h * 0.5), "%dh" % _rows[i].hour, _fs(16), Color(hc, hc.a * a), 0)
	for r in ROWS.size():
		var key: String = ROWS[r]
		var lyr := _tab_r.position.y + _head_h + _row_h * r + _row_h * 0.5
		var lab: Array = ROW_LABELS[key]
		var lt := str(lab[0]).capitalize() + ((" (" + str(lab[1]) + ")") if lab[1] != "" else "")
		UITheme.text_mid(ci, caps, Vector2(_tab_r.position.x, lyr), lt, _fs(15), Color(1, 1, 1, 0.9 * a))
		for i in _rows.size():
			_draw_cell(ci, _cell(i, r).grow(-gap * 0.5), key, _rows[i], a)
	var sh := _shown()
	if sh >= 0:
		ci.draw_rect(_col_rect(sh).grow(gap), Color(1, 1, 1, 0.9 * a), false, maxf(1.0, 2.0 * _s))
	if _selected >= 0 and _selected < _rows.size() and _selected != sh:
		ci.draw_rect(_col_rect(_selected).grow(gap), Color(1, 1, 1, 0.45 * a), false, maxf(1.0, _s))

func _col_rect(i: int) -> Rect2:
	return Rect2(Vector2(_tab_r.position.x + _label_w + _cell_w * i, _tab_r.position.y), Vector2(_cell_w, _tab_r.size.y))

func _cell(i: int, row: int) -> Rect2:
	var c := _col_rect(i)
	return Rect2(Vector2(c.position.x, _tab_r.position.y + _head_h + _row_h * row), Vector2(_cell_w, _row_h))

func _draw_cell(ci: CanvasItem, r: Rect2, key: String, d: Dictionary, a: float) -> void:
	var fb := UITheme.font_bold()
	var c := r.get_center()
	match key:
		"wind", "gust":
			var v: float = d[key]
			var bg := _windy(v)
			ci.draw_rect(r, Color(bg, a))
			var ink := UITheme.ink_on(bg)
			UITheme.text_mid(ci, fb, c, str(roundi(v)), _fs(19 if key == "wind" else 16), Color(ink, a), 0)
		"dir":
			var b := deg_to_rad(float(d.dir) + 180.0)
			UITheme.arrow(ci, c + Vector2(0, -3.0 * _s), Vector2(sin(b), -cos(b)), 20.0 * _s, 5.5 * _s, Color(UITheme.TEXT, a))
			UITheme.text(ci, UITheme.font(), Vector2(c.x, r.end.y - 1.0 * _s), UITheme.cardinal(d.dir), _fs(11), Color(1, 1, 1, 0.7 * a), 0)
		"swell":
			var sw: float = d.swell
			UITheme.text_mid(ci, fb, c, UITheme.fr(sw), _fs(16), Color(1, 1, 1, a), 0)
		"temp":
			var t: float = d.temp
			UITheme.text_mid(ci, fb, c, str(roundi(t)) + "°", _fs(16), Color(1, 1, 1, a), 0)

## Bas droite : frise des heures à traits épais, repère orange carré sur l'heure actuelle.
func _paint_frise(ci: CanvasItem, e: float) -> void:
	var m := 40.0 * _s
	var x0 := _wp_r.end.x + 44.0 * _s
	var x1 := size.x - m
	if x1 - x0 < 200.0 * _s:
		x0 = x1 - 200.0 * _s
	var y := size.y - m - 26.0 * _s + 60.0 * _s * (1.0 - e)
	_frise_r = Rect2(Vector2(x0, y - 30.0 * _s), Vector2(x1 - x0, 60.0 * _s))
	var a := e
	_soft_box(ci, Rect2(Vector2(x0 - 16.0 * _s, y - 84.0 * _s), Vector2(x1 - x0 + 32.0 * _s, 130.0 * _s)), a)
	var caps := UITheme.font()
	# rappel des commandes au-dessus de la frise
	var hints := ["Glisser : déplacer", "Molette : zoom", "Espace : recentrer", "Pg↑/Pg↓ : heure", UITheme.keys_label(["carte"]) + " : fermer"]
	var hy := y - 54.0 * _s
	var hx := x1
	for i in range(hints.size() - 1, -1, -1):
		var tw := UITheme.text(ci, caps, Vector2(hx, hy), hints[i], _fs(16), Color(1, 1, 1, 0.85 * a), 1)
		hx -= tw + 22.0 * _s
	var h0 := float(HOURS[0])
	var h1 := float(HOURS[HOURS.size() - 1])
	var to_x := func(h: float) -> float:
		return lerpf(x0 + 12.0 * _s, x1 - 12.0 * _s, (h - h0) / (h1 - h0))
	ci.draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.75 * a), maxf(2.0, 4.0 * _s))
	for i in HOURS.size():
		var hx2: float = to_x.call(float(HOURS[i]))
		var hot := i == _shown()
		ci.draw_line(Vector2(hx2, y - 9.0 * _s), Vector2(hx2, y + 9.0 * _s), Color(1, 1, 1, (1.0 if hot else 0.85) * a), maxf(2.0, (4.0 if hot else 3.0) * _s))
		if i < _rows.size():
			# pastille de couleur du vent prévu
			var wc := _windy(float(_rows[i].wind))
			ci.draw_rect(Rect2(Vector2(hx2 - 11.0 * _s, y + 12.0 * _s), Vector2(22.0 * _s, 6.0 * _s)), Color(wc, a))
		UITheme.text(ci, UITheme.font_bold(), Vector2(hx2, y + 38.0 * _s), "%dh" % HOURS[i], _fs(17), Color(1, 1, 1, (1.0 if hot else 0.85) * a), 0)
	# curseur de l'heure actuelle
	var gh := clampf(_game_hour(), h0, h1)
	var cx: float = to_x.call(gh)
	var lbl := "%d:%02d" % [int(gh), int(fposmod(gh, 1.0) * 60.0)]
	var bf := UITheme.font_bold()
	var bfs := _fs(14)
	var bw := bf.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x + 18.0 * _s
	var bh := 22.0 * _s
	var pill := Rect2(Vector2(cx - bw * 0.5, y - bh * 0.5 - 26.0 * _s), Vector2(bw, bh))
	var orange := Color(ACCENT, a)
	ci.draw_rect(pill, orange)
	UITheme.text_mid(ci, bf, pill.get_center(), lbl, bfs, Color(0.08, 0.05, 0.02, a), 0)
	ci.draw_line(Vector2(cx, pill.end.y), Vector2(cx, y + 9.0 * _s), orange, maxf(2.0, 4.0 * _s))
	ci.draw_rect(Rect2(Vector2(cx - 5.0 * _s, y - 5.0 * _s), Vector2(10.0 * _s, 10.0 * _s)), orange)

# --- Entrées ------------------------------------------------------------------------

func _col_at(p: Vector2) -> int:
	var r := Rect2(_tab_r.position + Vector2(_label_w, 0), Vector2(_tab_r.size.x - _label_w, _tab_r.size.y))
	if _cell_w <= 0.0 or not r.has_point(p):
		return -1
	return clampi(int((p.x - r.position.x) / _cell_w), 0, _rows.size() - 1)

func _frise_at(p: Vector2) -> int:
	if not _frise_r.has_point(p):
		return -1
	var u := (p.x - _frise_r.position.x - 12.0 * _s) / maxf(1.0, _frise_r.size.x - 24.0 * _s)
	return clampi(roundi(u * (HOURS.size() - 1)), 0, _rows.size() - 1)

func _over_panel(p: Vector2) -> bool:
	return _wp_r.has_point(p) or _frise_r.has_point(p)

func _gui_input(e: InputEvent) -> void:
	if _closing or not visible:
		return
	if e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _dragging:
			_tc = _clamp_center(_tc - mm.relative / _view_z(), _tz)
			_cam_c = _tc
		var h := _col_at(mm.position)
		if h < 0:
			h = _frise_at(mm.position)
		if h != _hover:
			_hover = h
		accept_event()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.18)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.18)
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _over_panel(mb.position):
			var c := _col_at(mb.position)
			var from_frise := c < 0
			if from_frise:
				c = _frise_at(mb.position)
			if c >= 0:
				var now := Time.get_ticks_msec()
				if not from_frise and (mb.double_click or (c == _last_click_i and now - _last_click_ms < 400)):
					_apply(c)
				else:
					_pin = -1 if _pin == c else c
				_last_click_ms = now
				_last_click_i = c
		elif (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT):
			_dragging = mb.pressed
			if mb.pressed:
				_tc = _cam_c
				_tz = _cam_z
		accept_event()

func _input(e: InputEvent) -> void:
	if not visible or _closing:
		return
	if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause") or e.is_action_pressed("carte"):
		close()
		get_viewport().set_input_as_handled()
		return
	var handled := false
	if e is InputEventKey and e.pressed:
		var k := (e as InputEventKey).physical_keycode
		match k:
			KEY_SPACE, KEY_HOME, KEY_C:
				_recenter()
				handled = true
			KEY_PAGEUP:
				_step_hour(1)
				handled = true
			KEY_PAGEDOWN:
				_step_hour(-1)
				handled = true
			KEY_ENTER, KEY_KP_ENTER:
				_apply(_shown())
				handled = true
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_W, KEY_A, KEY_S, KEY_D, KEY_EQUAL, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT:
				handled = true
	elif e is InputEventJoypadButton and e.pressed:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_Y:
				_recenter()
			JOY_BUTTON_RIGHT_SHOULDER:
				_step_hour(1)
			JOY_BUTTON_LEFT_SHOULDER:
				_step_hour(-1)
			JOY_BUTTON_A:
				_apply(_shown())
		handled = true
	elif e is InputEventJoypadMotion:
		handled = true
	if handled:
		get_viewport().set_input_as_handled()

func _step_hour(d: int) -> void:
	if _rows.is_empty():
		return
	var cur := _pin if _pin >= 0 else _now_i
	_pin = clampi(cur + d, 0, _rows.size() - 1)
	if _pin == _now_i:
		_pin = -1
