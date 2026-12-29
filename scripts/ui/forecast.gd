class_name ForecastPanel
extends Control
## Carte plein écran façon carte marine de nuit : relief et profondeur, petits triangles de vent,
## parcours en mode course, planchiste. Navigable (glisser, molette, clavier, manette). En haut à
## gauche le nom du plan d'eau et le mode, en haut à droite la légende ; en bas à gauche les
## prévisions WindProphet (tableau horaire façon Windguru).
## Survoler ou cliquer une heure prévisualise son vent sur la carte ; double-clic ou Entrée
## applique ces conditions (signal apply_conditions, contrat inchangé).

signal apply_conditions(wind_kts: float, wind_from_deg: float, gust_pct: float, swell_m: float)
signal closed

const PadUi := preload("res://scripts/ui/pad_ui.gd")
const Pad := preload("res://scripts/core/pad.gd")
const Glyph := preload("res://scripts/ui/pad_glyph.gd")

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
const RESAMPLE_BUDGET_US := 3000   # calcul du champ étalé sur plusieurs images : temps maxi par image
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
var _hover := -1               # heure survolée dans le tableau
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
var _venturi: PackedFloat32Array = PackedFloat32Array()
var _zone: PackedByteArray = PackedByteArray()   # 0 vent établi, 1 risée, 2 molle, 3 dévent, 4 venturi
var _zone_tex: ImageTexture = null
var _field_tex: ImageTexture = null
var _field_key := ""
var _resample_t := 0.0
# calcul du champ en cours (étalé, voir _resample) : le champ affiché n'est remplacé qu'à la fin
var _rs_i := -1                # prochaine case à calculer, -1 = rien en cours
var _rs_dir := Vector2(0, -1)
var _rs_ms := 0.0
var _rs_gp := 0.0
var _rs_key := ""              # direction du calcul en cours (abri et venturi)
var _rs_geo := false           # abri et venturi à recalculer aussi
var _rs_sig: Array = []        # conditions du calcul en cours
var _rs_done_sig: Array = []   # conditions du champ affiché : rien à refaire tant qu'elles ne changent pas
var _rs_fv: PackedVector2Array = PackedVector2Array()
var _rs_zone: PackedByteArray = PackedByteArray()
var _parts: Array = []         # {p: Vector2 monde, age, life, trail: PackedVector2Array}
var _rng := RandomNumberGenerator.new()

# --- Caméra de la carte ----------------------------------------------------------
var _cam_c := Vector2.ZERO
var _cam_z := 0.5              # pixels par mètre
var _tc := Vector2.ZERO
var _tz := 0.5
var _dragging := false
var _cur := Vector2.INF         # manette : viseur, en pixels
var _cur_me := 0.0             # s pendant lesquelles le viseur reste sur le joueur (ouverture, « Revenir sur toi »)
var _press_pos := Vector2.INF   # appui souris sur la carte (clic sans glisser = téléportation)
var _tp_marks: Array = []       # {p: Vector2 monde, t: float, ok: bool} retours visuels de téléportation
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
	PadUi.scope(self, 30)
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
	_cur = size * 0.5
	_cur_me = 0.6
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
	_preload_chart()

## Fond de carte et pictos chargés pendant l'écran de chargement (le fond dans un fil), pas à la
## première ouverture de la carte (~0,1 s de freeze).
func _preload_chart() -> void:
	if not Terrain.is_porz():
		return
	if _porz_tex == null and _porz_req == "" and ResourceLoader.exists(PORZ_MAP):
		if ResourceLoader.load_threaded_request(PORZ_MAP) == OK:
			_porz_req = PORZ_MAP
	for b: Vector4 in Terrain.beacons():
		_porz_icon(int(b.z))
	_load_wide()
	_logo()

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
		if not _chart_on():
			return true
		# au large : que de l'eau au nord ; à l'ouest et à l'est, la côte prolonge le bord de la carte
		if uv.y < 0.0 or uv.y >= 1.0:
			return uv.y >= 1.0
		uv.x = clampf(uv.x, 0.0, 0.9999)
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
	_resample(true)

# --- Champ de vent ----------------------------------------------------------------

func _cell_world(i: int, j: int) -> Vector2:
	return _map_rect.position + Vector2((i + 0.5) / FIELD_W * _map_rect.size.x, (j + 0.5) / FIELD_H * _map_rect.size.y)

## Champ sur toute la carte : risées du jeu (Wind.gust01) et dévente sous les reliefs, abri
## mis en cache tant que la direction du vent ne change pas.
## 25 déc. (remi : petit freeze à chaque ouverture) : les 3960 cases d'un coup prenaient 25 à 60 ms,
## à l'ouverture puis toutes les 0,5 s. Le calcul est étalé (_resample_step, à chaque image) et ne
## repart que si le vent a bougé (en pause il est figé). now = true : tout de suite, d'un seul coup.
func _resample(now := false) -> void:
	if _map_rect.size.x <= 1.0:
		return
	var st := UITheme.settings()
	var to_dir := Vector2(0, -1)
	var ms := float(UITheme.sget("wind_kts", 18.0)) * KTS
	if st != null and st.has_method("wind_to_dir"):
		to_dir = st.call("wind_to_dir")
		ms = float(st.call("wind_ms"))
	var gp := float(UITheme.sget("gust_pct", 25.0)) / 100.0
	var sig := [to_dir, ms, gp, _wind_obj.get("t") if _wind_obj != null else _time]
	if _rs_i >= 0:
		# déjà en cours : on laisse finir, sauf si le vent réglé a changé entre-temps
		if not now and sig.slice(0, 3) == _rs_sig.slice(0, 3):
			return
	elif sig == _rs_done_sig:
		return
	var n := FIELD_W * FIELD_H
	_rs_sig = sig
	_rs_dir = to_dir
	_rs_ms = ms
	_rs_gp = gp
	_rs_i = 0
	_rs_fv.resize(n)
	_rs_zone.resize(n)
	_rs_key = "%.3f|%.3f" % [to_dir.x, to_dir.y]
	_rs_geo = _wind_obj != null and (_rs_key != _shelter_key or _shelter.size() != n or _venturi.size() != n)
	if _rs_geo:
		_shelter_key = ""
		_shelter.resize(n)
		_venturi.resize(n)
	if now:
		_resample_step(-1)

## Avance le calcul du champ pendant budget_us microsecondes au plus (-1 : jusqu'au bout).
func _resample_step(budget_us: int) -> void:
	if _rs_i < 0:
		return
	var t0 := Time.get_ticks_usec()
	var n := FIELD_W * FIELD_H
	var has_v := _wind_obj != null and _wind_obj.has_method("venturi")
	var has_g := _wind_obj != null and _wind_obj.has_method("gust_factor")
	var zones := not Terrain.is_porz()   # Port Gwen et Bretagne : zones non dessinées
	while _rs_i < n:
		var idx := _rs_i
		_rs_i += 1
		@warning_ignore("integer_division")
		var c := _cell_world(idx % FIELD_W, idx / FIELD_W)
		if _wind_obj == null:
			var v = _sampler.call(c.x, c.y) if _sampler.is_valid() else null
			_rs_fv[idx] = v if v is Vector2 else _rs_dir * _rs_ms
		else:
			if _rs_geo:
				_shelter[idx] = float(_wind_obj.call("shelter", c.x, c.y, _rs_dir))
				_venturi[idx] = float(_wind_obj.call("venturi", c.x, c.y, _rs_dir)) if has_v else 1.0
			var g := float(_wind_obj.call("gust01", c.x, c.y))
			var d := _rs_dir.rotated((g - 0.5) * 0.22)
			# même amplitude que le jeu (Wind.gust_factor : risées adoucies)
			var gk := float(_wind_obj.call("gust_factor", c.x, c.y)) if has_g else 1.0 + _rs_gp * (g * 2.0 - 1.0)
			_rs_fv[idx] = d * _rs_ms * gk * _shelter[idx] * _venturi[idx]
			if zones:
				var zn := 0
				if _shelter[idx] < 0.975:
					zn = 3
				elif _venturi[idx] > 1.015:
					zn = 4
				elif g > 0.66:
					zn = 1
				elif g < 0.3:
					zn = 2
				_rs_zone[idx] = 0 if _land_at(c) else zn
		if budget_us >= 0 and (idx & 15) == 15 and Time.get_ticks_usec() - t0 >= budget_us:
			return
	# terminé : le nouveau champ remplace l'ancien d'un coup
	_rs_i = -1
	_rs_done_sig = _rs_sig
	if _wind_obj != null:
		_shelter_key = _rs_key
	_fv = _rs_fv.duplicate()
	if _wind_obj != null and zones:
		_zone = _rs_zone.duplicate()
		_zone_tex = null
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

## Dézoom maximal (remi 25 déc.) : l'écran montre au plus cette part de la carte, jamais toute la
## baie d'un coup, pour garder la sensation de taille. En part de carte, pas en mètres : suit l'échelle du monde.
const VIEW_MAX := 0.3          # 0.5 le 25 déc., encore trop large pour remi le 26

func _zoom_min() -> float:
	if _mq_on():
		return maxf(size.x / (MQ_W * MQ_VIEW_MAX), size.y / (MQ_H * MQ_VIEW_MAX))
	if _map_rect.size.x <= 1.0:
		return 0.2
	return maxf(size.x / _map_rect.size.x, size.y / _map_rect.size.y) / VIEW_MAX

func _zoom_max() -> float:
	if _mq_on():
		return maxf(_zoom_min() * 1.05, 1.5 * maxf(_s, 0.75))
	return 3.2 * maxf(_s, 0.5)

## Vue par défaut : centrée sur le planchiste (la carte ne montre plus toute la baie).
func _reset_view() -> void:
	_s = UITheme.ui_scale(self)
	if _mq_on():
		_tz = _zoom_min()
		var pm := _player_pos()
		var c0 := Vector2(MQ_W, MQ_H) * 0.5
		if pm != Vector2.INF:
			c0 = c0.lerp(_mq_proj(pm), 0.35)
		# un peu vers le nord : le parc éolien du large doit tenir dans le cadre d'ouverture
		c0 += Vector2(0.0, -130.0)
		_tc = _clamp_center(c0, _tz)
		_cam_c = _tc
		_cam_z = _tz
		return
	_tz = _zoom_min()
	var c := Vector2(0.0, -1000.0 if _chart_on() else -560.0)
	var pp := _player_pos()
	if pp != Vector2.INF:
		c = pp
	_tc = _clamp_center(c, _tz)
	_cam_c = _tc
	_cam_z = _tz

func _recenter() -> void:
	var pp := _player_pos()
	if _mq_on():
		_tz = clampf(maxf(_tz, _zoom_min() * 1.4), _zoom_min(), _zoom_max())
		_tc = _clamp_center(_mq_proj(pp) if pp != Vector2.INF else Vector2(MQ_W, MQ_H) * 0.5, _tz)
		return
	if pp != Vector2.INF:
		_tz = clampf(maxf(_tz, size.x / 1100.0), _zoom_min(), _zoom_max())
		_tc = _clamp_center(pp, _tz)
	else:
		_tc = _clamp_center(Vector2(0.0, -560.0), _tz)

func _clamp_center(c: Vector2, z: float) -> Vector2:
	if _mq_on():
		var hf := size / (2.0 * z)
		return Vector2(clampf(c.x, hf.x, maxf(hf.x, MQ_W - hf.x)), clampf(c.y, hf.y, maxf(hf.y, MQ_H - hf.y)))
	if _map_rect.size.x <= 1.0:
		return c
	var half := size / (2.0 * z)
	var lo := _map_rect.position + half
	var hi := _map_rect.end - half
	if _chart_on():
		# le large au-delà de la carte, puis marge en bas : la mer intérieure et le port peuvent
		# remonter au-dessus des prévisions
		var wide := _chart_rect()
		lo = wide.position + half
		hi = wide.end - half
		hi.y += (_prophet_h() + 40.0 * _s) / z
	return Vector2(clampf(c.x, lo.x, maxf(lo.x, hi.x)), clampf(c.y, lo.y, maxf(lo.y, hi.y)))

func _zoom_at(p: Vector2, factor: float) -> void:
	var w := (p - size * 0.5) / _tz + _tc
	_tz = clampf(_tz * factor, _zoom_min(), _zoom_max())
	_tc = _clamp_center(w - (p - size * 0.5) / _tz, _tz)

## Zoom affiché : léger zoom arrière pendant l'ouverture (la carte « se pose »).
func _view_z() -> float:
	if _mq_on():
		return _zoom_img() * _mq_ppm
	return _cam_z * lerpf(1.16, 1.0, _ease(_t))

func _to_px(wp: Vector2) -> Vector2:
	if _mq_on():
		return (_mq_proj(wp) - _mq_cc()) * _zoom_img() + size * 0.5
	return (wp - _cam_c) * _view_z() + size * 0.5

## Comme _to_px, mais à la hauteur du relief (lieux, phares : le haut des îles est exagéré).
func _to_px_h(wp: Vector2) -> Vector2:
	if _mq_on():
		return (_mq_proj(wp, _mq_h(wp)) - _mq_cc()) * _zoom_img() + size * 0.5
	return _to_px(wp)

func _to_world(p: Vector2) -> Vector2:
	if _mq_on():
		return _mq_unproj((p - size * 0.5) / _zoom_img() + _mq_cc())
	return (p - size * 0.5) / _view_z() + _cam_c

static func _ease(x: float) -> float:
	return ScreenTransition.ease_out(x)

# --- Boucle ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta, 0.05)
	_time += dt
	for m in _tp_marks:
		m.t += dt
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
	_resample_step(RESAMPLE_BUDGET_US)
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
	# Port Gwen (remi 14 déc. : « met la en couleur normale ») : la vue du ciel garde ses vraies
	# couleurs (pas de recoloration bleu nuit de map_land), bords sans voile bleu
	var pz := Terrain.is_porz() and _porz_map() != null
	var lm: ShaderMaterial = _reveal_mat if pz else _land_mat
	if _mq_on():
		if _mq_mat == null:
			_mq_mat = _mat("res://shaders/map_maquette.gdshader")
		lm = _mq_mat
		var zi := _zoom_img()
		_mq_mat.set_shader_parameter("reveal", reveal)
		_mq_mat.set_shader_parameter("uv_per_px", Vector2(1.0 / (MQ_W * zi), 1.0 / (MQ_H * zi)))
		_mq_mat.set_shader_parameter("blur_px", 7.0 * maxf(_s, 0.8))
		_mq_mat.set_shader_parameter("time", _time)
	if _l_land.material != lm:
		_l_land.material = lm
	_fx_mat.set_shader_parameter("edge_tint", 0.0 if pz else 0.35)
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
	_fx_mat.set_shader_parameter("blur", 0.0 if (_mq_on() or _chart_on()) else fx_blur)
	_fx_mat.set_shader_parameter("inner", fx_inner)
	_fx_mat.set_shader_parameter("vignette", fx_vignette * (0.2 if _chart_on() else (0.5 if Terrain.is_porz() else 1.0)))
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
	var at := size * 0.5
	if Pad.on:
		_move_cursor(dt)
		at = _cur
		v += Pad.look(Pad.dev) * Vector2(1, -1)
		zin += Input.get_joy_axis(Pad.dev, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(Pad.dev, JOY_AXIS_TRIGGER_LEFT)
	if v.length_squared() > 0.0:
		_tc = _clamp_center(_tc + v.limit_length(1.0) * dt * 900.0 * _s / _tz, _tz)
	if absf(zin) > 0.15:
		_zoom_at(at, exp(zin * dt * 2.2))

# --- Manette ------------------------------------------------------------------------
# Un viseur mené au stick gauche, comme un curseur : la carte défile quand il approche des bords, et il va jusqu'au
# bord de l'écran quand elle est en butée (sinon les coins de la carte étaient inaccessibles). A téléporte au viseur.

const CUR_SPEED := 760.0     # px/s à 1080p, stick à fond
const CUR_EDGE := 0.24       # part de l'écran, sur chaque bord, où la carte défile

func pad_active() -> bool:
	return visible and not _closing

func pad_first() -> Control:
	return self

func _can_tp() -> bool:
	return _main != null and str(_main.get("mode")) in ["free", "race"] and _player() != null

func pad_hints() -> Array:
	var l: Array = [["b:0", "Se téléporter"]] if _can_tp() else []
	return l + [["b:2", "Appliquer cette météo"], ["b:9", ""], ["b:10", "Heure"], ["a:4:1", ""], ["a:5:1", "Zoom"], ["b:3", "Revenir sur toi"], ["b:1", "Fermer"]]

func _move_cursor(dt: float) -> void:
	if _cur == Vector2.INF:
		_cur = size * 0.5
	var st := Vector2(Pad.dead(Input.get_joy_axis(Pad.dev, JOY_AXIS_LEFT_X), 0.16), Pad.dead(Input.get_joy_axis(Pad.dev, JOY_AXIS_LEFT_Y), 0.16)).limit_length(1.0)
	st *= st.length()            # fin au centre, rapide en butée
	for d in [[JOY_BUTTON_DPAD_LEFT, Vector2.LEFT], [JOY_BUTTON_DPAD_RIGHT, Vector2.RIGHT], [JOY_BUTTON_DPAD_UP, Vector2.UP], [JOY_BUTTON_DPAD_DOWN, Vector2.DOWN]]:
		if Input.is_joy_button_pressed(Pad.dev, d[0]):
			st += (d[1] as Vector2) * 0.35
	_cur_me -= dt
	if st == Vector2.ZERO:
		if _cur_me > 0.0 and _player_pos() != Vector2.INF:
			_cur = _to_px(_player_pos()).clamp(Vector2.ZERO, size)
		return
	_cur_me = 0.0
	var step := st * CUR_SPEED * _s * dt
	var want := _cur + step
	var lim := step.abs()
	var over := (want - want.clamp(size * CUR_EDGE, size * (1.0 - CUR_EDGE))).clamp(-lim, lim)
	# seulement vers le bord : revenir au centre ne fait pas défiler
	over = Vector2(over.x if over.x * step.x > 0.0 else 0.0, over.y if over.y * step.y > 0.0 else 0.0)
	var was := _tc
	_tc = _clamp_center(_tc + over / _tz, _tz)
	want -= (_tc - was) * _tz
	_cur = want.clamp(Vector2.ONE * 16.0 * _s, size - Vector2.ONE * 16.0 * _s)

## Viseur : quatre traits blancs cernés de sombre et un point, le centre reste lisible.
func _paint_cursor(ci: CanvasItem) -> void:
	if not Pad.on or _cur == Vector2.INF or _t < 0.6:
		return
	var ok := not _can_tp() or not _land_at(_to_world(_cur))
	for pass_i in 2:
		var col := Color(0.02, 0.05, 0.1, 0.8) if pass_i == 0 else (Color.WHITE if ok else Color(1.0, 0.62, 0.55))
		var w := (6.5 if pass_i == 0 else 3.0) * _s
		for i in 4:
			var d := Vector2.from_angle(PI * 0.5 * i)
			ci.draw_line(_cur + d * (13.0 - (1.5 if pass_i == 0 else 0.0)) * _s, _cur + d * (28.0 + (1.5 if pass_i == 0 else 0.0)) * _s, col, w, true)
		ci.draw_circle(_cur, (4.0 if pass_i == 0 else 2.4) * _s, col, true, -1.0, true)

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
	if _mq_on():
		var z := _zoom_img()
		ci.draw_texture_rect(_mq_tex(), Rect2(size * 0.5 - _mq_cc() * z, Vector2(MQ_W, MQ_H) * z), false)
		return
	if Terrain.is_porz() and _porz_map() != null:
		# Port Gwen (remi 14 déc.) : vraie vue du ciel en fond de carte
		var a := _to_px(PORZ_RECT.position)
		if _chart_on():
			_paint_offshore(ci)
		ci.draw_texture_rect(_porz_tex, Rect2(a, PORZ_RECT.size * _view_z()), false)
		# sous le bord sud, la terre continue : dernière ligne de l'image étirée
		var by := a.y + PORZ_RECT.size.y * _view_z()
		if _chart_on() and by < size.y:
			var ts := _porz_tex.get_size()
			ci.draw_texture_rect_region(_porz_tex, Rect2(a.x, by - 1.0, PORZ_RECT.size.x * _view_z(), size.y - by + 2.0),
				Rect2(0.0, ts.y - 1.0, ts.x, 1.0))
		if _chart_on() and _cam_z > CHUNK_Z_MIN:
			_paint_chunks(ci)
		return
	if _depth_tex != null:
		ci.draw_texture_rect(_depth_tex, _map_px_rect(), false)
	elif _map_tex != null:
		ci.draw_texture_rect(_map_tex, _map_px_rect(), false, Color(1, 1, 1, 0.5))

func _paint_top(ci: CanvasItem) -> void:
	if Terrain.is_porz():
		# Port Gwen : pas de zones colorées, quelques flèches dont la taille suit la force du
		# vent, bouées en pictos de carte marine, sauts et lieux remarquables
		_paint_arrows_porz(ci)
		_paint_marks_porz(ci)
	else:
		_paint_zones(ci)
		_paint_arrows(ci)
		_paint_marks(ci)
	_paint_places(ci)
	_paint_course(ci)
	_paint_net_players(ci)
	_paint_player(ci)
	_paint_tp_marks(ci)

## Zones de vent (remi 13 déc.) : risée, molle, dévent (abri d'un relief au vent), venturi
## (goulet entre deux terres), voile de couleur douce sur l'eau seulement.
const ZONE_COLS := [Color(0, 0, 0, 0), Color(0.62, 0.84, 0.96, 0.30), Color(0.05, 0.09, 0.15, 0.42),
		Color(0.55, 0.58, 0.62, 0.40), Color(0.941, 0.533, 0.243, 0.38)]
const ZONE_NAMES := ["", "Risée", "Molle", "Dévent", "Venturi"]
# « Molle » veut déjà dire « Loose » (bordure de voile) dans lang_en.gd : ici c'est une zone de vent
const ZONE_NAMES_EN := ["", "Gust", "Lull", "Wind shadow", "Venturi"]
func _paint_zones(ci: CanvasItem) -> void:
	if _zone.size() != FIELD_W * FIELD_H:
		return
	if _zone_tex == null:
		var img := Image.create(FIELD_W, FIELD_H, false, Image.FORMAT_RGBA8)
		for j in FIELD_H:
			for i in FIELD_W:
				img.set_pixel(i, j, ZONE_COLS[_zone[j * FIELD_W + i]])
		img.resize(FIELD_W * FIELD_UP, FIELD_H * FIELD_UP, Image.INTERPOLATE_BILINEAR)
		_zone_tex = ImageTexture.create_from_image(img)
	ci.draw_texture_rect(_zone_tex, _map_px_rect(), false)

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
	s = TranslationServer.translate(s)
	var f := UITheme.font_caps(UITheme.px(2, _s))
	var fs := maxi(8, roundi(sz * _s))
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := p.x - (tw * 0.5 if align == 0 else (tw if align > 0 else 0.0))
	if _chart_on():
		# carte marine claire : encre bleu marine, léger halo clair ; noms de sauts en brun orangé
		var ink := Color(0.80, 0.90, 1.0, col.a)
		if col.r > 0.9:
			ink = Color(0.86, 0.78, 0.66, col.a)
		for o in [Vector2(-1.3, 0.0), Vector2(1.3, 0.0), Vector2(0.0, -1.3), Vector2(0.0, 1.3)]:
			ci.draw_string(f, Vector2(x, p.y) + o * _s, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.0, 0.03, 0.08, 0.6 * col.a))
		ci.draw_string(f, Vector2(x, p.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, minf(1.0, col.a * 1.25)))
		return
	if _mq_on():
		# sur l'image claire de la maquette : contour sombre pour rester lisible
		for o in [Vector2(-1.4, 0.0), Vector2(1.4, 0.0), Vector2(0.0, -1.4), Vector2(0.0, 1.4), Vector2(1.2, 1.2), Vector2(-1.2, 1.2)]:
			ci.draw_string(f, Vector2(x, p.y) + o * _s + Vector2(0.0, 1.0 * _s), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.01, 0.07, 0.16, 0.62 * col.a))
		col = Color(1.0, 1.0, 1.0, col.a)
	else:
		ci.draw_string(f, Vector2(x, p.y + 1.5 * _s), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.02, 0.06, 0.1, 0.5 * col.a))
	ci.draw_string(f, Vector2(x, p.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _paint_places(ci: CanvasItem) -> void:
	var a := clampf((_view_z() - 0.25) / 0.2, 0.0, 1.0)
	for pl in Terrain.places():
		_caps_text(ci, _to_px_h(pl[1]), str(pl[0]).to_upper(), 14.0, Color(ICE, 0.8 * a))

## Balises de récif et phare (sans cercle autour).
func _paint_marks(ci: CanvasItem) -> void:
	# les récifs se lisent par l'eau peu profonde et l'écume du fond de carte : rien autour
	for b in Terrain.reef_buoys():
		if b is Vector2:
			var bp := _to_px(b)
			var br := 3.6 * _s
			ci.draw_circle(bp, br + _s, Color(ICE, 0.8), true, -1.0, true)
			ci.draw_circle(bp, br, NIGHT, true, -1.0, true)
			ci.draw_line(bp - Vector2(br * 0.9, 0), bp + Vector2(br * 0.9, 0), Color(ICE, 0.7), maxf(1.0, br * 0.6), true)
	var lh := Terrain.lighthouse()
	if lh != Vector2.INF:
		ci.draw_circle(_to_px(lh), 3.2 * _s, Color.WHITE, true, -1.0, true)

## Le large autour de la carte marine (remi 26 déc. : survoler plus loin que la carte, là où il n'y a
## que de l'eau) : toute la zone navigable et un peu plus. À l'ouest et à l'est, deux images prolongent
## les fonds et la côte (tools/bretagne_carte_large.py) ; ailleurs, eau profonde et points de sonde.
const WIDE_SIDE := 510.0       # largeur des deux images, en mètres
const WIDE_NORTH := 160.0      # au nord de la zone navigable
const WIDE_ROW0 := 1000.0 / 2904.0   # les images commencent à cette part de la hauteur de la carte
const WIDE_SEA := Color(0.051, 0.094, 0.165)   # #0D182A : fond de plus de 20 m sur la carte
const SOUND_PATH := "res://assets/ui/bretagne_sondes.png"
const SOUND_N := 6
const SOUND_M := Vector2(36.27, 18.13)         # taille d'un point de sonde, en mètres
const SOUND_STEP := Vector2(125.0, 95.0)
var _wide_tex: Array = []      # [ouest, est, sondes]

func _chart_rect() -> Rect2:
	if not Terrain.is_bretagne():
		return _map_rect
	var top := Terrain.play_bounds().position.y - WIDE_NORTH
	return Rect2(_map_rect.position.x - WIDE_SIDE, top, _map_rect.size.x + WIDE_SIDE * 2.0, _map_rect.end.y - top)

func _load_wide() -> void:
	if _wide_tex.is_empty() and Terrain.is_bretagne():
		for path in ["res://assets/ui/bretagne_marine_ouest.jpg", "res://assets/ui/bretagne_marine_est.jpg", SOUND_PATH]:
			_wide_tex.append(load(path) if ResourceLoader.exists(path) else null)

func _paint_offshore(ci: CanvasItem) -> void:
	var vb := _view_bounds()
	if not Terrain.is_bretagne() or PORZ_RECT.encloses(vb):
		return
	_load_wide()
	ci.draw_rect(Rect2(Vector2.ZERO, size), WIDE_SEA)
	var z := _view_z()
	var r0 := PORZ_RECT.position.y + PORZ_RECT.size.y * WIDE_ROW0
	var sides := [Rect2(PORZ_RECT.position.x - WIDE_SIDE, r0, WIDE_SIDE, PORZ_RECT.end.y - r0),
			Rect2(PORZ_RECT.end.x, r0, WIDE_SIDE, PORZ_RECT.end.y - r0)]
	if _wide_tex[2] != null:
		var cell := Vector2(_wide_tex[2].get_size()) / Vector2(SOUND_N, 1.0)
		for j in range(floori(vb.position.y / SOUND_STEP.y) - 1, ceili(vb.end.y / SOUND_STEP.y) + 1):
			for i in range(floori(vb.position.x / SOUND_STEP.x) - 1, ceili(vb.end.x / SOUND_STEP.x) + 1):
				# place fixe au monde, tirée de la case : rien ne bouge quand on déplace la carte
				var h := hash(Vector2i(i, j))
				var at := Vector2(i + 0.65 * float(h & 255) / 255.0, j + 0.7 * float((h >> 8) & 255) / 255.0) * SOUND_STEP
				var r := Rect2(at, SOUND_M)
				if r.intersects(PORZ_RECT) or r.intersects(sides[0]) or r.intersects(sides[1]) or r.end.y > PORZ_RECT.end.y:
					continue
				ci.draw_texture_rect_region(_wide_tex[2], Rect2(_to_px(at), SOUND_M * z),
					Rect2(Vector2(((h >> 16) % SOUND_N) * cell.x, 0.0), cell))
	for k in 2:
		var tex: Texture2D = _wide_tex[k]
		if tex == null:
			continue
		var rp := Rect2(_to_px(sides[k].position), sides[k].size * z)
		ci.draw_texture_rect(tex, rp, false)
		if rp.end.y < size.y:
			# comme la carte : la terre continue sous le bord sud
			var ts := tex.get_size()
			ci.draw_texture_rect_region(tex, Rect2(rp.position.x, rp.end.y - 1.0, rp.size.x, size.y - rp.end.y + 2.0),
				Rect2(0.0, ts.y - 1.0, ts.x, 1.0))

## Carte marine x3 (3 px/m) découpée en carrés de 512 m : seuls ceux qui sont à l'écran sont chargés
## (threads), la vue d'ensemble (1 px/m) reste dessinée dessous pendant le chargement.
static var CHUNK_DIR: String:
	get: return "res://assets/ui/bretagne_marine_chunks/c_%d_%d.jpg" if Terrain.is_bretagne() else "res://assets/ui/porz_marine_chunks/c_%d_%d.jpg"
static var CHUNK_M: float:     # Bretagne : la carte dessinée à 4,6 km couvre 4 km depuis la réduction de 15 %
	get: return 435.2 if Terrain.is_bretagne() else 512.0
const CHUNK_Z_MIN := 1.1       # en dessous, la vue d'ensemble (1 px/m) est assez fine
const CHUNK_REQ_MAX := 2       # carrés demandés par image au plus : pas d'à-coup à l'ouverture
var _chunk_tex: Dictionary = {}
var _chunk_req: Dictionary = {}

func _paint_chunks(ci: CanvasItem) -> void:
	var vb := _view_bounds()
	var nx := ceili(PORZ_RECT.size.x / CHUNK_M)
	var ny := ceili(PORZ_RECT.size.y / CHUNK_M)
	var i0 := clampi(floori((vb.position.x - PORZ_RECT.position.x) / CHUNK_M), 0, nx - 1)
	var i1 := clampi(floori((vb.end.x - PORZ_RECT.position.x) / CHUNK_M), 0, nx - 1)
	var j0 := clampi(floori((vb.position.y - PORZ_RECT.position.y) / CHUNK_M), 0, ny - 1)
	var j1 := clampi(floori((vb.end.y - PORZ_RECT.position.y) / CHUNK_M), 0, ny - 1)
	var z := _view_z()
	var seen := {}
	var asked := 0
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var key := j * 100 + i
			seen[key] = true
			var tex = _chunk_tex.get(key)
			if tex == null:
				var path := CHUNK_DIR % [i, j]
				if not _chunk_req.has(key):
					if asked < CHUNK_REQ_MAX and ResourceLoader.exists(path):
						asked += 1
						ResourceLoader.load_threaded_request(path)
						_chunk_req[key] = path
				elif ResourceLoader.load_threaded_get_status(_chunk_req[key]) == ResourceLoader.THREAD_LOAD_LOADED:
					tex = ResourceLoader.load_threaded_get(_chunk_req[key])
					_chunk_tex[key] = tex
					_chunk_req.erase(key)
			if tex == null:
				continue
			var wp := PORZ_RECT.position + Vector2(i, j) * CHUNK_M
			var wsz := Vector2(minf(CHUNK_M, PORZ_RECT.end.x - wp.x), minf(CHUNK_M, PORZ_RECT.end.y - wp.y))
			ci.draw_texture_rect(tex, Rect2(_to_px(wp) - Vector2(0.5, 0.5), wsz * z + Vector2(1.0, 1.0)), false)
	if _chunk_tex.size() > 24:
		for k in _chunk_tex.keys():
			if not seen.has(k):
				_chunk_tex.erase(k)

## Parcours de régate (mode course seulement) : trajectoire lissée qui contourne chaque bouée
## en arc de cercle (rayon COURSE_R, du côté de passage : la bouée à l'intérieur du virage),
## courbes douces entre les bouées, bouées orange numérotées, distances le long des bords.
const COURSE_R := 16.0

func _acc(c: Color) -> Color:
	return c.lerp(Color(0.66, 0.60, 0.54), 0.55) if _chart_on() else c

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
		if _chart_on():
			ci.draw_polyline(px, Color(0.0, 0.02, 0.08, 0.7 * a), lw + 2.4 * _s, true)
			ci.draw_polyline(px, Color(0.80, 0.86, 0.94, 0.92 * a), lw, true)
		else:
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
		ci.draw_line(q0, q1, Color(_acc(ACCENT), a), maxf(1.5, 2.2 * _s), true)
		ci.draw_circle(q0, 3.0 * _s, Color(_acc(ACCENT), a), true, -1.0, true)
		ci.draw_circle(q1, 3.0 * _s, Color(_acc(ACCENT), a), true, -1.0, true)
		_caps_text(ci, _to_px(c) + Vector2(0, 22.0 * _s), str(ln[1]).to_upper(), 13.0, Color(1, 1, 1, 0.85 * a))
	# bouées numérotées
	var fb := UITheme.font_bold()
	var fs := maxi(8, roundi(13.0 * _s))
	for i in marks.size():
		var mp := _to_px(marks[i])
		var hot := active and leg == i + 1
		var rad := 11.0 * _s
		ci.draw_circle(mp + Vector2(0, 1.5) * _s, rad, Color(0, 0.02, 0.08, 0.4), true, -1.0, true)
		ci.draw_circle(mp, rad, _acc(ACCENT if not hot else ACCENT_HOT), true, -1.0, true)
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

## Le joueur : petite flèche orange orientée, fin contour sombre, et « TOI » à côté. Rien d'autre
## (remi 26 déc. : le disque, les ondes et le cône étaient trop visibles).
const PLAYER_ARROW := 17.0

func _player_arrow(ci: CanvasItem, c: Vector2, d: Vector2, a: float) -> void:
	var sz := PLAYER_ARROW * _s
	var n := d.orthogonal()
	var tri := PackedVector2Array([c + d * sz, c - d * sz * 0.75 + n * sz * 0.72, c - d * sz * 0.35, c - d * sz * 0.75 - n * sz * 0.72])
	ci.draw_colored_polygon(tri, Color(ACCENT, a))
	tri.append(tri[0])
	ci.draw_polyline(tri, Color(NIGHT, 0.9 * a), maxf(1.0, 1.5 * _s), true)

func _paint_player(ci: CanvasItem) -> void:
	var p := _player()
	if p == null or not p.visible:
		return
	var wp := _player_pos()
	var pp := _to_px(wp)
	var yaw := float(p.get("yaw")) if p.get("yaw") != null else p.rotation.y
	var fwd := _mq_dir(wp, Vector2(-sin(yaw), -cos(yaw)))
	_player_arrow(ci, pp, fwd, 1.0)
	# nom du côté opposé au cap, pour ne pas couvrir la route (et jamais sous les prévisions)
	var up := fwd.y > 0.0 or _wp_r.has_point(pp + Vector2(0.0, 40.0 * _s))
	_caps_text(ci, pp + Vector2(0.0, (-24.0 if up else 36.0) * _s), "TOI", 15.0, Color(ICE, 1.0), 0)

## Joueur hors de la vue ou caché par les prévisions : la même flèche au bord, tournée vers lui et distance.
func _paint_player_edge(ci: CanvasItem, a: float) -> void:
	var p := _player()
	if p == null or not p.visible:
		return
	var wp := _player_pos()
	var pp := _to_px(wp)
	var inner := Rect2(Vector2.ZERO, size).grow(-20.0 * _s)
	if inner.has_point(pp) and not _wp_r.has_point(pp):
		return
	# dernier point visible en allant du centre vers lui, à l'écart des bords et des panneaux
	var safe := Rect2(Vector2(60.0, 175.0) * _s, size - Vector2(120.0, 235.0) * _s)
	var panel := _wp_r.grow(45.0 * _s)
	var c := size * 0.5
	var q := c
	for i in range(1, 201):
		var t := c.lerp(pp, i / 200.0)
		if not safe.has_point(t) or panel.has_point(t):
			break
		q = t
	var d := (pp - q).normalized()
	_player_arrow(ci, q, d, a)
	var m := _to_world(q).distance_to(wp)
	var txt := "%s  %d m" % [TranslationServer.translate("TOI"), roundi(m / 10.0) * 10]
	UITheme.text_mid(ci, UITheme.font(), Vector2(q.x, q.y - 30.0 * _s), txt, _fs(16), Color(1, 1, 1, a), 0)

## Bas droite : rappel de la touche qui ramène la carte sur le joueur (voir _input).
func _paint_hint(ci: CanvasItem, a: float) -> void:
	if _player() == null or Pad.on:      # manette : rappel des touches en bas (pad_hints)
		return
	var key := "C"
	var txt := str(TranslationServer.translate("Revenir sur toi"))
	var y := size.y - 56.0 * _s
	var x := size.x - 40.0 * _s
	UITheme.text_mid(ci, UITheme.font(), Vector2(x, y), txt, _fs(18), Color(1, 1, 1, a), 1)
	x -= UITheme.font().get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(18)).x + 12.0 * _s
	var kw := UITheme.font_bold().get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(18)).x + 18.0 * _s
	ci.draw_rect(Rect2(x - kw, y - 15.0 * _s, kw, 30.0 * _s), Color(1, 1, 1, a), false, maxf(1.0, 1.5 * _s))
	UITheme.text_mid(ci, UITheme.font_bold(), Vector2(x - kw * 0.5, y), key, _fs(18), Color(1, 1, 1, a), 0)

## Jeu en réseau : les autres planchistes sur la carte, avec leur pseudo (net_game.map_marks).
const NET_COLS := [Color(1.0, 0.78, 0.25), Color(0.4, 0.9, 0.55), Color(1.0, 0.5, 0.45), Color(0.65, 0.55, 1.0),
		Color(0.4, 0.85, 1.0), Color(1.0, 0.6, 0.9), Color(0.85, 0.9, 0.4), Color(0.9, 0.7, 0.5)]
func _paint_net_players(ci: CanvasItem) -> void:
	var ng = _main.get("netgame") if _main != null else null
	if ng == null or not ng.get("active"):
		return
	var font: Font = UITheme.font_title()
	for m in ng.call("map_marks"):
		var wp := Vector2(float(m.x), float(m.z))
		var pp := _to_px(wp)
		var yaw := float(m.yaw)
		var fwd := _mq_dir(wp, Vector2(-sin(yaw), -cos(yaw)))
		var nrm := Vector2(-fwd.y, fwd.x)
		var sz := 11.0 * _s
		var col: Color = NET_COLS[int(m.slot) % NET_COLS.size()]
		var tri := PackedVector2Array([pp + fwd * sz, pp - fwd * sz * 0.7 + nrm * sz * 0.68, pp - fwd * sz * 0.3, pp - fwd * sz * 0.7 - nrm * sz * 0.68])
		var sh := PackedVector2Array()
		for q in tri:
			sh.append(q + Vector2(1.0, 2.0) * _s)
		ci.draw_colored_polygon(sh, Color(0, 0.02, 0.08, 0.5))
		ci.draw_colored_polygon(tri, col)
		var fs := _fs(15.0)
		var tp := pp + Vector2(sz * 1.3, -sz * 0.9)
		ci.draw_string(font, tp + Vector2(1.0, 1.5) * _s, str(m.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0.02, 0.08, 0.8))
		ci.draw_string(font, tp, str(m.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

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
	_paint_player_edge(ci, _slide(0.35))
	_paint_hint(ci, _slide(0.35))
	_paint_cursor(ci)

## Dégradé noir sur toute la largeur du haut de l'écran (comme l'écran Matériel) : titre, mode et
## légende posés dessus, sans boîte.
func _paint_top_shade(ci: CanvasItem, e: float) -> void:
	var h := 200.0 * _s
	var top := Color(0, 0.03, 0.1, 0.6 * e)
	var bot := Color(0, 0, 0, 0.0)
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, h), Vector2(0.0, h)]),
		PackedColorArray([top, top, bot, bot]))

func _paint_title(ci: CanvasItem, p: Vector2, e: float) -> void:
	var x := p.x - 40.0 * _s * (1.0 - e)
	var a := e
	var fb := UITheme.font_title()
	var y := p.y + 34.0 * _s
	_wtext(ci, fb, Vector2(x, y), Terrain.map_name().to_upper(), _fs(42), a)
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
	# zones de vent : petites cases parallélogrammes + nom, sous l'échelle de distance
	var zy := sy + 34.0 * _s
	if Terrain.is_porz():
		zy = -1000.0
	var zx := bar.position.x
	var zw := w / 4.0
	for zi in (range(1, 5) if zy > 0.0 else []):
		var zc: Color = ZONE_COLS[zi]
		var bx := zx + zw * float(zi - 1)
		var sk := 3.0 * _s
		var hh := 10.0 * _s
		var ww := 18.0 * _s
		var box := PackedVector2Array([Vector2(bx + sk, zy - hh), Vector2(bx + ww + sk, zy - hh), Vector2(bx + ww - sk, zy), Vector2(bx - sk, zy)])
		ci.draw_colored_polygon(box, Color(zc.r, zc.g, zc.b, minf(1.0, zc.a * 2.2) * a))
		_wtext(ci, UITheme.font(), Vector2(bx + ww + 6.0 * _s, zy), (ZONE_NAMES_EN[zi] if TranslationServer.get_locale().begins_with("en") else ZONE_NAMES[zi]), _fs(14), a)
	# nord
	var np := Vector2(bar.position.x + 12.0 * _s, sy - 4.0 * _s)
	UITheme.arrow(ci, np, Vector2(0, -1), 22.0 * _s, 6.0 * _s, col)
	_wtext(ci, UITheme.font_bold(), np + Vector2(14.0 * _s, 6.0 * _s), "N", _fs(16), a)

const PROPHET_TITLE_H := 46.0
const PROPHET_HEAD_H := 30.0
const PROPHET_ROW_H := 36.0
const PROPHET_PAD := 18.0
const PROPHET_FOOT_H := 4.0

func _prophet_h() -> float:
	return (PROPHET_TITLE_H + PROPHET_HEAD_H + PROPHET_ROW_H * ROWS.size() + PROPHET_FOOT_H + PROPHET_PAD) * _s

## Bas gauche : prévisions WindProphet.
func _paint_prophet(ci: CanvasItem, e: float) -> void:
	if _rows.is_empty():
		return
	var m := 40.0 * _s
	var pad := PROPHET_PAD * _s
	var w := minf(size.x * 0.5, 820.0 * _s)
	_label_w = 118.0 * _s
	_head_h = PROPHET_HEAD_H * _s
	_row_h = PROPHET_ROW_H * _s
	var title_h := PROPHET_TITLE_H * _s
	var h := _prophet_h()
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
		_wtext(ci, UITheme.font_title(), Vector2(x0, ly), "WindProphet", _fs(24), a)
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

# --- Entrées ------------------------------------------------------------------------

func _col_at(p: Vector2) -> int:
	var r := Rect2(_tab_r.position + Vector2(_label_w, 0), Vector2(_tab_r.size.x - _label_w, _tab_r.size.y))
	if _cell_w <= 0.0 or not r.has_point(p):
		return -1
	return clampi(int((p.x - r.position.x) / _cell_w), 0, _rows.size() - 1)

func _over_panel(p: Vector2) -> bool:
	return _wp_r.has_point(p)

func _gui_input(e: InputEvent) -> void:
	if _closing or not visible:
		return
	if e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _dragging:
			_tc = _clamp_center(_tc - mm.relative / (_zoom_img() if _mq_on() else _view_z()), _tz)
			_cam_c = _tc
		var h := _col_at(mm.position)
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
			if c >= 0:
				var now := Time.get_ticks_msec()
				if (mb.double_click or (c == _last_click_i and now - _last_click_ms < 400)):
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
			# debug : clic gauche ou droit sans glisser (< 6 px) sur la carte = téléportation
			if mb.button_index != MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					_press_pos = mb.position if not _over_panel(mb.position) else Vector2.INF
				elif _press_pos != Vector2.INF:
					if _press_pos.distance_to(mb.position) < 6.0:
						_teleport_at(mb.position)
					_press_pos = Vector2.INF
		accept_event()

## Debug : téléporte le joueur au point cliqué (sur l'eau ; sur la terre, recalé au point d'eau
## le plus proche dans un rayon de 150 m, sinon refusé). Cap conservé ; la régate garde son état.
func _teleport_at(sp: Vector2) -> void:
	if _main == null or not (str(_main.get("mode")) in ["free", "race"]):
		return
	var p := _player()
	if p == null or not p.has_method("respawn"):
		return
	var wp := _to_world(sp)
	# au-delà de la zone navigable, le jeu fait revenir au bord : on n'y pose personne
	if _chart_on() and not Terrain.play_bounds().grow(-60.0).has_point(wp) and not _map_rect.has_point(wp):
		_tp_marks.append({"p": wp, "t": 0.0, "ok": false})
		return
	if _land_at(wp):
		var found := false
		var r := 4.0
		while r <= 150.0 and not found:
			var n := maxi(8, ceili(TAU * r / 4.0))
			for k in n:
				var q := wp + Vector2.from_angle(TAU * float(k) / float(n)) * r
				if not _land_at(q):
					wp = q
					found = true
					break
			r += 4.0
		if not found:
			_tp_marks.append({"p": wp, "t": 0.0, "ok": false})
			return
	var yaw := float(p.get("yaw")) if p.get("yaw") != null else p.rotation.y
	p.call("respawn", {"pos": Vector3(wp.x, 0.0, wp.y), "yaw": yaw})
	# la flèche bouge tout de suite, même jeu en pause (le tick du joueur recale ensuite)
	p.global_position = Vector3(wp.x, p.global_position.y, wp.y)
	var cam = _main.get("camera")
	if cam is Object and cam.has_method("reset"):
		cam.call("reset")
	_tp_marks.append({"p": wp, "t": 0.0, "ok": true})

## Retour visuel : carré orange qui pulse 0,4 s (rouge si refusé).
func _paint_tp_marks(ci: CanvasItem) -> void:
	var keep: Array = []
	for m in _tp_marks:
		var t: float = m.t
		if t >= 0.4:
			continue
		keep.append(m)
		var k := t / 0.4
		var half := (5.0 + 9.0 * k) * _s
		var c := _to_px(m.p)
		var col := ACCENT if m.ok else Color(0.9, 0.2, 0.2)
		ci.draw_rect(Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0), Color(col, 1.0 - k), false, maxf(1.5, 2.5 * _s))
		ci.draw_rect(Rect2(c - Vector2(3.0, 3.0) * _s, Vector2(6.0, 6.0) * _s), Color(col, 1.0 - k * 0.5))
	_tp_marks = keep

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
				_cur_me = 0.9
			JOY_BUTTON_RIGHT_SHOULDER:
				_step_hour(1)
			JOY_BUTTON_LEFT_SHOULDER:
				_step_hour(-1)
			JOY_BUTTON_A:
				_teleport_at(_cur)
				if not _tp_marks.is_empty() and float(_tp_marks[-1].t) == 0.0:
					Pad.rumble(Pad.dev, 0.12, 0.3 if bool(_tp_marks[-1].ok) else 0.0, 0.08)
			JOY_BUTTON_X:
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

# --- Port Gwen : carte maquette (remi 17 déc.) -----------------------------------------------
# Image rendue une fois (tools/maq_bake.gd : scène Port Gwen, relief x2,5, eau stylisée, caméra en
# plongée à focale serrée). Les repères sont projetés avec la MÊME caméra, donc ils restent collés
# au décor. En maquette, _cam_c / _tc sont en pixels de l'image et _cam_z / _tz en pixels écran par
# pixel d'image ; _view_z() renvoie des pixels écran par mètre (échelle au centre) pour les pictos.
const MQ_PATH := "res://assets/ui/porz_maquette.jpg"
const MQ_W := 5120.0
const MQ_H := 2880.0
## Dézoom maximal (remi 17 déc.) : l'écran montre au plus cette part de la largeur de l'image.
const MQ_VIEW_MAX := 0.41
const MQ_PITCH := 40.0
const MQ_FOV := 30.0
const MQ_DIST := 4800.0
const MQ_TGT := Vector2(0.0, -700.0)
const MQ_YS := 2.5
var _mq_tex_res: Texture2D = null
var _mq_tried := false
var _mq_ready := false
var _mq_pos := Vector3.ZERO
var _mq_basis := Basis.IDENTITY
var _mq_f := 1.0
var _mq_ppm := 0.3
var _mq_mat: ShaderMaterial = null

func _mq_tex() -> Texture2D:
	if not _mq_tried:
		_mq_tried = true
		if ResourceLoader.exists(MQ_PATH):
			_mq_tex_res = load(MQ_PATH) as Texture2D
		if _mq_tex_res != null:
			var pr := deg_to_rad(MQ_PITCH)
			var tg := Vector3(MQ_TGT.x, 0.0, MQ_TGT.y)
			_mq_pos = tg + Vector3(0.0, sin(pr), cos(pr)) * MQ_DIST
			_mq_basis = Basis.looking_at(tg - _mq_pos, Vector3.UP)
			_mq_f = (MQ_H * 0.5) / tan(deg_to_rad(MQ_FOV) * 0.5)
			_mq_ready = true
			_mq_ppm = absf(_mq_proj(MQ_TGT + Vector2(100.0, 0.0)).x - _mq_proj(MQ_TGT).x) / 100.0
	return _mq_tex_res

## Carte marine (remi 18 déc.) : fond de carte à plat style SHOM, la vue maquette 3D est coupée.
const CHART := true

func _mq_on() -> bool:
	return not CHART and Terrain.is_porz() and _mq_tex() != null

func _chart_on() -> bool:
	return CHART and Terrain.is_porz()

## Position monde (x, z, hauteur h) -> pixel de l'image maquette.
func _mq_proj(wp: Vector2, h: float = 0.0) -> Vector2:
	var d := _mq_basis.transposed() * (Vector3(wp.x, h, wp.y) - _mq_pos)
	var dz := maxf(-d.z, 1.0)
	return Vector2(MQ_W * 0.5 + d.x / dz * _mq_f, MQ_H * 0.5 - d.y / dz * _mq_f)

## Pixel de l'image -> point du plan de la mer (hauteur 0).
func _mq_unproj(ip: Vector2) -> Vector2:
	var r := Vector3((ip.x - MQ_W * 0.5) / _mq_f, -(ip.y - MQ_H * 0.5) / _mq_f, -1.0)
	var dw := _mq_basis * r
	if dw.y > -0.001:
		dw.y = -0.001
	var q := _mq_pos + dw * (-_mq_pos.y / dw.y)
	return Vector2(q.x, q.z)

## Hauteur du relief (exagérée comme dans le rendu) pour poser un picto sur une île.
func _mq_h(wp: Vector2) -> float:
	if _main == null:
		return 0.0
	var terr = _main.get("terrain")
	if terr is Object and (terr as Object).has_method("height_fast"):
		return maxf(0.0, float(terr.call("height_fast", wp.x, wp.y))) * MQ_YS
	return 0.0

## Centre affiché : une très lente dérive donne un peu de vie à la maquette.
func _mq_cc() -> Vector2:
	return _cam_c + Vector2(sin(_time * 0.31) * 2.5, cos(_time * 0.23) * 1.8) * clampf(_t, 0.0, 1.0)

## Zoom affiché (pixels écran par pixel d'image), avec le léger recul de l'ouverture.
func _zoom_img() -> float:
	return _cam_z * lerpf(1.10, 1.0, _ease(_t))

## Échelle locale d'un point par rapport au centre de la carte (perspective) : pictos et flèches.
func _mq_lk(wp: Vector2) -> float:
	if not _mq_on():
		return 1.0
	var a := _mq_proj(wp)
	var b := _mq_proj(wp + Vector2(40.0, 0.0))
	return clampf(absf(b.x - a.x) / 40.0 / _mq_ppm, 0.55, 1.6)

## Rectangle monde couvrant l'écran (maquette : enveloppe des 4 coins, limitée à la carte).
func _view_bounds() -> Rect2:
	if not _mq_on():
		var a := _to_world(Vector2.ZERO)
		return Rect2(a, _to_world(size) - a)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		var w := _to_world(q)
		lo = lo.min(w)
		hi = hi.max(w)
	var r := Rect2(lo, hi - lo)
	return r.intersection(PORZ_RECT) if _map_rect.size.x <= 1.0 else r.intersection(_map_rect)

## Direction à l'écran (unitaire) d'un vecteur monde posé en wp.
func _mq_dir(wp: Vector2, d: Vector2) -> Vector2:
	if not _mq_on():
		return d
	var v := _mq_proj(wp + d.normalized() * 30.0) - _mq_proj(wp)
	return v.normalized() if v.length_squared() > 1e-6 else d

# --- Port Gwen : carte vue du ciel, pictos, sauts ----------------------------------------

static var PORZ_RECT: Rect2:
	get: return Rect2(-1982.2, -1234.2, 3964.4, 2468.4) if Terrain.is_bretagne() else Rect2(-1736.0, -2296.0, 3472.0, 3632.0)
static var PORZ_MAP: String:
	get: return "res://assets/ui/bretagne_marine.jpg" if Terrain.is_bretagne() else "res://assets/ui/porz_marine.jpg"
const PORZ_ICONS := "res://assets/ui/porz_icons/b%d.png"
var _porz_tex: Texture2D = null
var _porz_req := ""            # chargement du fond en cours dans un fil (_preload_chart)
var _porz_icons: Dictionary = {}

func _porz_map() -> Texture2D:
	if _porz_tex == null and _porz_req != "":
		_porz_tex = ResourceLoader.load_threaded_get(_porz_req) as Texture2D
		_porz_req = ""
	if _porz_tex == null and ResourceLoader.exists(PORZ_MAP):
		_porz_tex = load(PORZ_MAP)
	return _porz_tex

func _porz_icon(kind: int) -> Texture2D:
	if not _porz_icons.has(kind):
		var path := PORZ_ICONS % kind
		_porz_icons[kind] = load(path) if ResourceLoader.exists(path) else null
	return _porz_icons[kind]

## Flèches de vent espacées : longueur et épaisseur croissent avec la force, couleur de
## l'échelle du vent, liseré sombre pour rester lisible sur la photo.
func _paint_arrows_porz(ci: CanvasItem) -> void:
	# triangles en quinconce comme sur les autres cartes (remi : « met en plus, avec les
	# triangles »), plus gros et plus chauds quand le vent forcit
	if _fv.is_empty():
		return
	var z := _view_z()
	var step_w := 72.0 * _s / z
	var vb := _view_bounds()
	var lo := vb.position
	var hi := vb.end
	if _mq_on():
		step_w = maxf(step_w * 1.7, 90.0)
	elif _chart_on():
		step_w *= 1.9
	for j in range(floori(lo.y / step_w), ceili(hi.y / step_w) + 1):
		for i in range(floori(lo.x / step_w), ceili(hi.x / step_w) + 1):
			var wp := Vector2((float(i) + 0.5 * float(j & 1)) * step_w, float(j) * step_w)
			if _land_at(wp):
				continue
			var v := _wind_at(wp)
			var kts := v.length() / KTS
			if kts < 1.0:
				continue
			var d := v / v.length()
			var c := _to_px(wp)
			var f := clampf(kts / 30.0, 0.0, 1.0)
			var k := (5.0 + 8.0 * f) * _s
			if _chart_on():
				k *= 0.9
			if _mq_on():
				if not Rect2(Vector2(-30, -30), size + Vector2(60, 60)).has_point(c):
					continue
				d = _mq_dir(wp, d)
				k *= _mq_lk(wp) * 0.78
			var n := d.orthogonal()
			var tri := PackedVector2Array([c + d * k, c - d * k * 0.6 + n * k * 0.55, c - d * k * 0.6 - n * k * 0.55])
			var sh := PackedVector2Array()
			for q in tri:
				sh.append(q + Vector2(0.0, 1.2 * _s))
			if not _chart_on():
				ci.draw_colored_polygon(sh, Color(0.0, 0.03, 0.08, 0.4))
			var wave := 0.5 + 0.5 * sin(_time * 2.2 - (wp.x * d.x + wp.y * d.y) * 0.012)
			var col := _windy(kts)
			if _chart_on():
				col = col.lerp(Color(0.72, 0.80, 0.90), 0.7)
			if _mq_on():
				col = col.lerp(Color(0.85, 0.93, 1.0), 0.45)
			col.a = (0.72 if _mq_on() else (0.55 if _chart_on() else 0.8)) + 0.12 * wave
			ci.draw_colored_polygon(tri, col)
			tri.append(tri[0])
			ci.draw_polyline(tri, Color(0.02, 0.05, 0.1, 0.6), maxf(1.0, 0.9 * _s), true)

## Parc éolien du large (4 machines en file N-S, voir offshore_wind.gd) : petit dessin d'éolienne,
## mât blanc cerclé de sombre, trois pales fixes (non animées).
static var WIND_FARM: Array:
	get: return OffshoreWindC.spots().map(func(s): return s[0])
const OffshoreWindC := preload("res://scripts/world/offshore_wind.gd")

func _paint_wind_farm(ci: CanvasItem, z: float) -> void:
	var ik := clampf(0.6 + z * 0.9, 0.55, 1.25) * 0.62
	var dark := Color(0.02, 0.06, 0.12, 0.85)
	for i in WIND_FARM.size():
		var wp: Vector2 = WIND_FARM[i]
		var c := _to_px(wp)
		if not Rect2(Vector2(-60, -80), size + Vector2(120, 140)).has_point(c):
			continue
		var k := ik * 1.05 * _s * _mq_lk(wp)   # petites (remi 25 déc.) : le nom du parc tient entre les deux rangs
		var hub := c + Vector2(0.0, -24.0) * k
		ci.draw_circle(c + Vector2(0.0, 1.0) * k, 5.0 * k, Color(1.0, 1.0, 1.0, 0.22), true, -1.0, true)
		ci.draw_circle(c, 3.2 * k, Color(0.0, 0.03, 0.08, 0.55), true, -1.0, true)
		ci.draw_line(c, hub, dark, 4.6 * k, true)
		ci.draw_line(c, hub, Color(0.97, 0.98, 1.0), 2.4 * k, true)
		var a0 := 0.52  # pictogramme fixe : les éoliennes ne tournent pas sur la carte
		for b in 3:
			var ang := a0 + float(b) * TAU / 3.0
			var d := Vector2.from_angle(ang)
			var nn := d.orthogonal()
			var tip := hub + d * 16.0 * k
			var blade := PackedVector2Array([hub + nn * 1.5 * k, hub + d * 5.0 * k + nn * 1.9 * k, tip, hub + d * 5.0 * k - nn * 1.0 * k, hub - nn * 1.5 * k])
			ci.draw_colored_polygon(blade, Color(0.97, 0.98, 1.0))
			blade.append(blade[0])
			ci.draw_polyline(blade, dark, maxf(1.0, 1.0 * k), true)
		ci.draw_circle(hub, 2.6 * k, dark, true, -1.0, true)
		ci.draw_circle(hub, 1.5 * k, Color(1.0, 1.0, 1.0), true, -1.0, true)

## La zone TIDE BULL n'est dessinée que pendant le TIDE BULL CHALLENGE (remi 25 déc.).
func _tide_on() -> bool:
	var d = _main.get("disc") if _main != null else null
	return d is Disciplines and d.is_active() and d.id == "tidebull"

## Zone TIDE BULL (23 déc.) : anneau de tirets jaune et rouge, bouées géantes en carrés blancs, nom au centre.
func _paint_tide_zone(ci: CanvasItem, z: float) -> void:
	var TB := preload("res://scripts/world/tide_buoy.gd")
	var cen: Vector2 = TB.ZONE_C
	var c := _to_px(cen)
	if not Rect2(Vector2(-400, -400), size + Vector2(800, 800)).has_point(c):
		return
	var yel := Color(1.0, 0.82, 0.12, 0.95).lerp(Color(0.80, 0.72, 0.50), 0.55 if _chart_on() else 0.0)
	var red := Color(0.95, 0.22, 0.18, 0.95).lerp(Color(0.62, 0.52, 0.42), 0.55 if _chart_on() else 0.0)
	var n := 48
	for i in n:
		var a0 := TAU * float(i) / n
		var a1 := TAU * (float(i) + 0.62) / n
		var q0 := _to_px(cen + Vector2.from_angle(a0) * TB.ZONE_R)
		var q1 := _to_px(cen + Vector2.from_angle(a1) * TB.ZONE_R)
		ci.draw_line(q0, q1, red if i % 2 == 0 else yel, maxf(1.5, 2.4 * _s), true)
	var k := clampf(0.7 + z * 1.0, 0.8, 1.6) * _s
	for sp in TB.zone_spots():
		var q := _to_px(Vector2(sp.x, sp.y))
		ci.draw_rect(Rect2(q - Vector2(4, 4) * k, Vector2(8, 8) * k), Color(0.05, 0.05, 0.06))
		ci.draw_rect(Rect2(q - Vector2(2.8, 2.8) * k, Vector2(5.6, 5.6) * k), Color(1, 1, 1))
	_caps_text(ci, c + Vector2(0.0, -4.0 * _s), "TIDE BULL", 15.0, yel, 0)
	_caps_text(ci, c + Vector2(0.0, 14.0 * _s), "CHALLENGE", 11.0, Color(1, 1, 1, 0.85), 0)

## Bouées (pictos de carte marine penchés, ancrés sur leur position), bouée météo, bouées de
## baignade, phares et sémaphores, sauts numérotés avec leur nom.
## Bretagne : contour, bouées géantes et nom de la zone TIDE BULL.
func _paint_tide_bretagne(ci: CanvasItem, z: float) -> void:
	var TP := preload("res://scripts/world/bretagne/tide_bull_parcours.gd")
	var line := PackedVector2Array()
	for i in 5:
		line.append(_to_px(TP.ZONE[i % 4] + TP.origin))
	ci.draw_polyline(line, Color(0.62, 0.53, 0.35), maxf(1.0, 1.2 * _s), true)
	var k := clampf(0.7 + z, 0.8, 1.6) * _s
	for sp in preload("res://scripts/world/tide_buoy.gd").spots_override:
		ci.draw_rect(Rect2(_to_px(Vector2(sp.x, sp.y)) - Vector2(3, 3) * k, Vector2(6, 6) * k), Color(1, 1, 1))
	_caps_text(ci, _to_px(TP.zone_center()), "TIDE BULL", 15.0, Color(0.80, 0.72, 0.50), 0)

## Bretagne : balises, éoliennes, zone TIDE BULL (pendant son défi), spots, phares et sémaphore.
func _paint_marks_bretagne(ci: CanvasItem) -> void:
	var z := _view_z()
	var isz := clampf(0.6 + z * 0.9, 0.55, 1.25) * 64.0 * _s * 0.62
	for b: Vector4 in Terrain.beacons():
		# b8 est le point des bouées de baignade de Porz : la marque spéciale a son picto (b9)
		var tx := _porz_icon(9 if int(b.z) == 8 else int(b.z))
		if tx != null:
			ci.draw_texture_rect(tx, Rect2(_to_px(Vector2(b.x, b.y)) - Vector2(32.0, 54.0) / 64.0 * isz, Vector2(isz, isz)), false, Color(0.78, 0.82, 0.88))
	_paint_wind_farm(ci, z)
	if _tide_on():
		_paint_tide_bretagne(ci, z)
	for sp in preload("res://scripts/ai/ai_spots.gd").SPOTS:
		if sp.nom != "":
			_caps_text(ci, _to_px(sp.c), str(sp.nom).to_upper(), 15.0, Color(0.62, 0.80, 0.95), 0)
	var k := 1.4 * _s
	for r in Terrain.PG_BRETAGNE.REPERES:
		var c := _to_px_h(r[1])
		ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(10, -22) * k, c + Vector2(3, -26) * k, c + Vector2(-2, -20) * k]), Color(0.80, 0.55, 0.50))
		ci.draw_circle(c, 4.0 * k, Color(0.05, 0.05, 0.06), true, -1.0, true)
	_paint_ruines_bretagne(ci)
	var s := _to_px_h(Terrain.PG_BRETAGNE.SEMAPHORE)
	ci.draw_rect(Rect2(s - Vector2(4, 4) * k, Vector2(8, 8) * k), Color(0.05, 0.05, 0.06))
	ci.draw_rect(Rect2(s - Vector2(2.6, 2.6) * k, Vector2(5.2, 5.2) * k), Color(1, 1, 1))

## Base sous-marine (ses murs, à l'échelle) et coques du cimetière de bateaux.
func _paint_ruines_bretagne(ci: CanvasItem) -> void:
	var bs := Terrain.PG_BRETAGNE.BaseSousMarine
	var w := bs.demi_large()
	var coin := PackedVector2Array()
	for q: Vector2 in [Vector2(-w, -bs.DEMI_L), Vector2(w, -bs.DEMI_L), Vector2(w, bs.DEMI_L), Vector2(-w, bs.DEMI_L)]:
		coin.append(_to_px(bs.vers_monde(q)))
	ci.draw_colored_polygon(coin, Color(0.20, 0.21, 0.24))
	for o: Array in bs.obstacles():
		ci.draw_line(_to_px(o[0]), _to_px(o[1]), Color(0.84, 0.89, 0.91), maxf(1.2, 1.4 * _s), true)
	for e: Array in Terrain.PG_BRETAGNE.EpavesBois.EPAVES:
		var c: Vector2 = Terrain.PG_BRETAGNE.EpavesBois.CENTRE + (e[1] as Vector2)
		var d := Vector2(0.0, -9.0).rotated(deg_to_rad(e[2]))
		ci.draw_line(_to_px(c - d), _to_px(c + d), Color(0.80, 0.72, 0.60), maxf(1.5, 2.2 * _s), true)

func _paint_marks_porz(ci: CanvasItem) -> void:
	if Terrain.is_bretagne():
		_paint_marks_bretagne(ci)
		return
	var obj: Dictionary = Terrain.PG.obj if Terrain.PG.data() != null else {}
	if obj.is_empty():
		return
	var z := _view_z()
	var isz0 := clampf(0.6 + z * 0.9, 0.55, 1.25) * 64.0 * _s * 0.62
	var put := func(p: Vector2, kind: int) -> void:
		var tx := _porz_icon(kind)
		if tx == null:
			return
		# ancre du picto (petit rond de position) : (32, 54) sur 64
		var c := _to_px(p)
		var isz := isz0 * _mq_lk(p)
		ci.draw_texture_rect(tx, Rect2(c - Vector2(32.0, 54.0) / 64.0 * isz, Vector2(isz, isz)), false, Color(0.78, 0.82, 0.88) if _chart_on() else Color.WHITE)
	for b in obj.get("beacons", []):
		put.call(Vector2(b[0], b[1]), int(b[2]))
	if obj.has("meteo"):
		put.call(Vector2(obj["meteo"][0], obj["meteo"][1]), 7)
	if z > 0.35:
		for sw in obj.get("swim", []):
			put.call(Vector2(sw[0], sw[1]), 8)
	_paint_wind_farm(ci, z)
	if _tide_on():
		_paint_tide_zone(ci, z)
	# feux : phares (goutte magenta), sémaphores (carré blanc à mât)
	var lights: Array = [Vector2(obj["lighthouse"][0], obj["lighthouse"][1]), Vector2(516.0, 400.0)]
	for lp in lights:
		var c := _to_px_h(lp)
		var k := 1.4 * _s * _mq_lk(lp)
		ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(10, -22) * k, c + Vector2(3, -26) * k, c + Vector2(-2, -20) * k]), Color(0.78, 0.16, 0.63, 0.92).lerp(Color(0.80, 0.72, 0.50), 0.8 if _chart_on() else 0.0))
		ci.draw_circle(c, 4.0 * k, Color(0.05, 0.05, 0.06), true, -1.0, true)
	for sp in [Vector2(obj["semaphore"][0], obj["semaphore"][1]), Vector2(-1932.0, 324.0)]:
		var c := _to_px_h(sp)
		var k := 1.4 * _s * _mq_lk(sp)
		ci.draw_rect(Rect2(c - Vector2(4, 4) * k, Vector2(8, 8) * k), Color(0.05, 0.05, 0.06))
		ci.draw_rect(Rect2(c - Vector2(2.6, 2.6) * k, Vector2(5.2, 5.2) * k), Color(1, 1, 1))
		ci.draw_line(c - Vector2(0, 4) * k, c - Vector2(0, 16) * k, Color(0.05, 0.05, 0.06), maxf(1.0, 1.6 * k), true)
		ci.draw_line(c - Vector2(5, 12) * k, c - Vector2(-5, 12) * k, Color(0.05, 0.05, 0.06), maxf(1.0, 1.4 * k), true)
	# sauts : pastille orange numérotée, nom à côté quand on zoome
	var ja := clampf((z - 0.22) / 0.15, 0.0, 1.0)
	for jp in obj.get("jumps", []):
		var c := _to_px(Vector2(jp[2][0], jp[2][1]))
		var r := 9.0 * _s
		ci.draw_circle(c + Vector2(0, 1.5) * _s, r + 1.5 * _s, Color(0, 0.02, 0.06, 0.45), true, -1.0, true)
		ci.draw_circle(c, r + 1.5 * _s, Color(1, 1, 1, 0.95), true, -1.0, true)
		ci.draw_circle(c, r, Color(0.96, 0.45, 0.12).lerp(Color(0.62, 0.52, 0.42), 0.65 if _chart_on() else 0.0), true, -1.0, true)
		var f := UITheme.font_bold()
		var fs := maxi(8, roundi(12.0 * _s))
		var t := str(jp[0])
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(f, c + Vector2(-tw * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if ja > 0.01:
			_caps_text(ci, c + Vector2(r + 6.0 * _s, 4.0 * _s), str(jp[1]).to_upper(), 12.0, Color(1.0, 0.86, 0.7, 0.95 * ja), -1)
