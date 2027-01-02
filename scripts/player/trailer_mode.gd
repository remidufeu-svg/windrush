extends Control
## Mode trailer (F8 en jeu ou en pause) : plans de bande-annonce réglés d'avance, joués toujours pareil.
##  - ACTION : chaque rider suit un tracé calculé (place, cap, vitesse) et des sauts calculés (parabole du
##    décollage à la réception, figure bouclée avant l'eau). La physique du jeu garde la voile, le corps, l'eau ;
##  - CAMÉRA : mouvements par clés, posés sur les temps forts du saut, sans aucun lissage en direct ;
##  - RYTHME : vitesse du temps posée sur les mêmes temps forts (ralentis, rampes, temps figé) ;
##  - EXPORT : image par image jusqu'en 4K à 60 images/s. Le PC prend le temps qu'il faut par image, la vidéo
##    reste fluide : ralentis compris, chaque image est une vraie image calculée.
## Catalogue : trailer_shots.gd. Inactif, il ne coûte rien. Script sans class_name : préchargé par main.gd.

signal closed

const Shots := preload("res://scripts/player/trailer_shots.gd")
const RecMp4 := preload("res://scripts/player/rec_mp4.gd")
const Boats := preload("res://scripts/world/boat_fleet.gd")
const SAVE_PATH := "user://trailer.json"
const PANEL_W := 500.0
const S_HZ := 240.0        # pas du tableau temps vidéo -> temps de jeu
const G_AIR := 8.6         # un peu plus planant que 9,81
const PRE := 2.6           # s de jeu avant le plan : sillages, voile et corps en place
const PRE_SEEN := 0.9      # dont s dessinées (embruns), sous un écran noir
const MAX_AUTRES := 5
const MAX_RIDERS := 9        # construits à la demande (plans à dix)
static var SIZES := {"2160": Vector2i(3840, 2160), "1440": Vector2i(2560, 1440), "1080": Vector2i(1920, 1080)}
const DIR_N := Vector2(0.5, -0.866)      # les deux bords au travers du vent de 300 degrés
const DIR_S := Vector2(-0.5, 0.866)

## Commandes d'un planchiste mené par le mode : seule l'écoute de voile est réglée.
class Pad extends AiPilot:
	var pad := -1
	var axis := {}
	func strength(a: String) -> float:
		return axis.get(a, 0.0)
	func held(a: String) -> bool:
		return axis.get(a, 0.0) > 0.5
	func tapped(_a: String) -> bool:
		return false

## Tracé d'un rider : place, cap et vitesse tous les 1/60 s.
class Track:
	const HZ := 60.0
	var c := PackedFloat32Array()     # cap suivi par la caméra : celui du rider, sans les tours complets
	var t0 := 0.0
	var p := PackedVector2Array()
	var a := PackedFloat32Array()     # angle du cap (dans le plan x, z), continu
	var v := PackedFloat32Array()
	func _k(t: float) -> float:
		return clampf((t - t0) * HZ, 0.0, p.size() - 1.001)
	func pos(t: float) -> Vector2:
		var k := _k(t)
		return p[int(k)].lerp(p[int(k) + 1], k - floorf(k))
	func ang(t: float) -> float:
		var k := _k(t)
		return lerpf(a[int(k)], a[int(k) + 1], k - floorf(k))
	func cam(t: float) -> float:
		var k := _k(t)
		return lerpf(c[int(k)], c[int(k) + 1], k - floorf(k))
	func dir(t: float) -> Vector2:
		return Vector2.from_angle(ang(t))
	func speed(t: float) -> float:
		return v[int(_k(t))]
	func rate(t: float) -> float:
		var k := int(_k(t))
		return (a[k + 1] - a[k]) * HZ

const Smooth := preload("res://scripts/player/film_smooth.gd")
const Style := preload("res://scripts/player/trailer_style.gd")
const Film := preload("res://scripts/player/trailer_film.gd")
const Title := preload("res://scripts/player/trailer_title.gd")
const WingMode := preload("res://scripts/player/wing_mode.gd")
const Surf := preload("res://scripts/player/trailer_surf.gd")
const Special := preload("res://scripts/player/trailer_special.gd")

var main: Node
var camera: CameraRig
var active := false

## Réglages fins d'un plan et leur valeur neutre (tout plan qui ne les donne pas les remet à zéro).
##   k* : distance, hauteur, zoom, sauts, ralenti, vitesse (facteurs) ; kaz, kup, kox, koy, krl, klh : angle, hauteur (m), place
##   dans l'image, roulis et point visé ajoutés aux clés de la caméra ; sec : secousse ; vt : s, avance de la houle.
##   coupe {r, s, d, bout} : partie jouée, de ev[r] + s (s de vidéo) pendant d ; bout : r, s donnent la fin.
##   pos {x, z, cap} place imposée, ou {f, w, cap} écart à la place trouvée ; eux {numéro : {f, w, dt, off}} ; plus [autres riders].
##   mer {kts, swell, chop, surf}, ciel {h, el, sol, cover, dark, rain, nuit} : par-dessus le lieu et la lumière.
##   img {lum, con, sat, tmp, vig} : étalonnage ; titre : trailer_title.gd ; masque, foudre : trailer_special.gd.
const NEUTRE := {"kd": 1.0, "ky": 1.0, "kf": 1.0, "kh": 1.0, "ks": 1.0, "kv": 1.0, "kaz": 0.0, "kup": 0.0, "kox": 0.0, "koy": 0.0,
		"krl": 0.0, "klh": 0.0, "sec": 1.0, "vt": 0.0, "flou": 1.0, "cote": false, "raccord": false, "recul": 0.0, "hud": false,
		"coupe": {}, "pos": {}, "eux": {}, "plus": [], "mer": {}, "ciel": {}, "img": {}, "titre": {}, "masque": ""}
var C := {"act": "grand_saut", "cam": "tour360", "ryt": "rampe", "lieu": "phare_rouge", "lum": "soleil", "sport": "windsurf",
		"kd": 1.0, "ky": 1.0, "kf": 1.0, "kh": 1.0, "ks": 1.0, "cote": false, "raccord": false, "recul": 0.0, "tremble": true, "fond": true,
		"looks": {}, "autres": 0}      # looks : sport -> style porté (trailer_style.gd), absent = matériel du joueur
var X := {"res": "2160", "fps": 60, "fmt": "16:9", "fin": true, "qmax": true, "son": false, "lisse": 8, "net": false}      # lisse : passes par image (film_smooth.gd)
var liste: Array = []          # plans choisis par le joueur, dans l'ordre

var _sm := Smooth.new()
var montage: Control           # page Trailer : la timeline du film (trailer_film.gd)
var ouvre_film := true         # F8 ouvre la page Trailer (faux dans les bancs qui jouent des plans seuls)
var _titre := Title.new()
var _s0 := 0.0                 # début de la partie jouée, en s de vidéo du plan entier
var _dur := 0.0
var _tgo := 0.0                # temps de jeu où la simulation commence, avant l'image
var _pause := false
var _place := [Vector2.ZERO, Vector2.RIGHT]      # place et cap du héros au temps 0
var _cadre_on := false         # la caméra filme dans un cadre de la fenêtre (trailer_film.gd)

# --- plan en cours
var phase := ""                # "", "charge", "pre", "vue", "film", "fin", "son"
var t := 0.0                   # temps de jeu du plan
var _net_on := false
var _film_ms := 0              # début de la prise en cours (temps restant)
var _ts_k := 60.0              # 1 / durée réelle d'une image
var ev := {}
var actors: Array = []
var _by := {}
var _base := 0.0               # main.time_s au temps 0 du plan
var _T := PackedFloat32Array() # temps de jeu tous les 1/S_HZ s de vidéo
var _scr := 0.0                # temps de vidéo
var _dt := 0.0
var _last_us := 0
var _cam := {}
var _keys := {}                # canal -> [x, y, pente]
var _ry := PackedFloat32Array()   # hauteur de référence du héros, lissée
var _rw := PackedFloat32Array()   # hauteur d'eau lissée sous lui
var _r0 := 0.0
var _sky := [0.2, 0.0, 0.0]
var _lum: Dictionary = {}         # lumière du plan
var _sun_from := Vector2.RIGHT    # direction opposée à la caméra, d'où se compte le soleil
var _sun_sg := 1.0
var _noise := FastNoiseLite.new()
var _attr: CameraAttributesPractical
var _boat: Node3D
var special := Special.new(self)  # zodiac, dauphins, chute, foudre, eau, voile (trailer_special.gd)
var rythme: Dictionary = {}
var surf := Surf.new(self)        # vague de surf des plans « surf » (trailer_surf.gd)
var _boat_nm := ""
var _equipped := ""
var _saved := {}
var _loading := false
# préparation étalée : une scène demande 1 à 8 s de calcul, faites par tranches pour que la page réponde toujours
const VIS_FIN := 0.5          # s
const TRANCHE := 20000       # µs par image
var _etapes: Array[Callable] = []
var _va := -1.0              # instant où s'arrêter (s), -1 = jouer
var _fin_warm := 0.0
var _man := {}                 # figure sur l'eau du plan : durée, virage, perte de vitesse (voir _plan_fig)
var _fs: FreestyleContest      # pose des figures freestyle
var _suite: Array = []         # « toutes les figures » en lecture : plans, l'un après l'autre
var _si := 0
var styles := {}               # styles gardés par le joueur : nom -> style
var _prets := {}               # styles tout faits
var _look_h := ""              # style posé sur le rider
var _groupe := "rider"
# --- prise
var _queue: Array = []
var _qi := 0
var _fi := 0
var _n := 0
var _late := 0
var _conv: Array = []          # copies MP4 à lancer l'une après l'autre
var _conv_txt := ""
var _wav: AudioEffectRecord
var _made: Array = []
# --- page
var _s := 1.0
var tab := "plans"
var _root: Panel
var _body: VBoxContainer
var _tabs: GridContainer
var _info: Label
var _black: ColorRect
var _panel_on := true

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	set_process_input(false)
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = 4242
	_noise.frequency = 1.0

# --- Ouvrir, fermer --------------------------------------------------------------------------------

func open() -> void:
	if active:
		return
	_load()
	_saved = {"sport": GameMenu.sport, "mode": camera.mode, "fov": camera.fov, "far": camera.far, "near": camera.near,
			"att": camera.attributes, "mouse": Input.mouse_mode, "chop": main.waves.chop, "surf": main.waves.surf, "shore": main.waves.shore_on,
			"nuages": main.sky.nuages_fixes, "tod": main.sky.get_time_of_day(), "hour": main.hour, "level": main.weather.level,
			"auto": Settings.meteo_auto, "vent": Settings.wind_from_deg}
	active = true
	_equipped = ""
	_look_h = ""
	_prets = Style.ready_made()
	Style.begin()
	_s = UITheme.ui_scale(self)
	visible = true
	set_process(true)
	set_process_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sail_depth(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	montage = Film.new()
	montage.tr_ = self
	montage.main = main
	montage.charge()
	_build()
	if ouvre_film:
		montage.ouvre()
	else:
		play()

func close() -> void:
	if not active:
		return
	if phase in ["film", "fin", "son"]:
		stop_film()
	montage.ferme()
	_save()
	_pause = false
	_end_shot()
	_titre.fin()
	_cadre_off()
	_grade({})
	_apercu(false)
	surf.off()
	special.ferme()
	_filets(true)
	Settings.set_value("wind_from_deg", _saved.vent)
	active = false
	randomize()
	phase = ""
	Engine.time_scale = 1.0
	set_process_input(false)
	visible = false
	for c in get_children():
		c.queue_free()
	_root = null
	_body = null
	montage = null
	if _boat != null:
		_boat.queue_free()
		_boat = null
		_boat_nm = ""
	_sail_depth(false)
	_lens_off()
	camera.attributes = _saved.att
	camera.fov = _saved.fov
	camera.near = _saved.near
	camera.far = _saved.far
	camera.mode = _saved.mode
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	# mer, ciel et météo d'avant, puis une session libre neuve
	main.waves.chop = _saved.chop
	main.waves.surf = _saved.surf
	main.waves.shore_on = _saved.shore
	main.sky.nuages_fixes = _saved.nuages
	_phares(-1.0)
	main.sky.set_time_of_day(_saved.tod)
	main.hour = _saved.hour
	Settings.meteo_auto = _saved.auto
	main.zodiacs._enabled = true
	main.crowd.stop()
	for i in main.crowd.riders.size():
		main.crowd._tier[i] = -1      # portées de dessin et matériel refaits par la session
	Style.end(main.player)
	GameMenu.sport = _saved.sport
	main._shot_mode = true
	main.start_free(_saved.level)
	main._shot_mode = false
	if not main.player.is_wing():
		main.player.apply_gear()      # la session neuve garde la planche et la voile du dernier style
	main.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	main.ocean.update_waves()
	Input.mouse_mode = _saved.mouse
	closed.emit()

## Toile translucide : elle écrit sa profondeur pendant le mode, sinon la mise au point la prend pour le fond et la floute.
func _sail_depth(on: bool) -> void:
	for p in ["res://shaders/sail.gdshader", "res://shaders/wing_window.gdshader"]:
		var sh := load(p) as Shader
		if on:
			sh.code = sh.code.replace("depth_draw_opaque", "depth_draw_always")
		else:
			sh.code = sh.code.replace("depth_draw_always", "depth_draw_opaque")

func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"plan": montage.libre() if montage != null else C, "export": X, "liste": liste, "styles": styles}, "\t"))

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not d is Dictionary:
		return
	for pair in [[C, d.get("plan", {})], [X, d.get("export", {})]]:
		if pair[1] is Dictionary:
			for k in pair[1]:
				if pair[0].has(k):
					pair[0][k] = pair[1][k]
	X.fps = int(X.fps)
	X.lisse = int(X.lisse)
	if d.get("liste") is Array:
		liste = d.liste.filter(func(e): return e is Dictionary)
	if d.get("styles") is Dictionary:
		styles = d.styles
	if not C.looks is Dictionary:
		C.looks = {}
	for o: Dictionary in [C.looks, styles]:
		for k in o.keys():
			o[k] = Style.tidy(o[k])

# --- Préparer un plan ------------------------------------------------------------------------------

## Joue le plan réglé, en boucle.
func play(suite := false) -> void:
	if not active or _loading or phase in ["film", "fin", "son"]:
		return
	if not suite:
		_suite = []
	if not Shots.pour(Shots.by(Shots.ACTIONS, C.act), C.sport):
		C.act = "grand_saut"          # cette figure n'existe pas dans ce sport
		C.erase("nom")
		_fill.call_deferred()
	if montage != null and montage.on:
		montage.note(C)
	lance(C)

## Toutes les figures du sport choisi, l'une après l'autre.
func play_suite() -> void:
	_suite = Shots.suite(C.sport)
	_si = -1
	_suite_next()

func _suite_next() -> void:
	if _suite.is_empty() or not active:
		return
	_si = (_si + 1) % _suite.size()
	_plan(_suite[_si])
	play(true)

## Charge un plan tout fait, réglages de la caméra remis à leur valeur.
func _plan(p: Dictionary) -> void:
	var coupe: Dictionary = C.get("coupe", {})
	C.merge(NEUTRE.duplicate(true), true)
	C.sport = "windsurf"
	C.merge(p.duplicate(true), true)
	if montage != null and montage.on and not p.has("coupe"):
		C.coupe = {"r": "ap", "s": -0.5 * float(coupe.get("d", 2.0)), "d": float(coupe.get("d", 2.0))}      # la scène garde sa durée

func _start(ph: String) -> void:
	_warm(montage.reste() if montage != null else PRE_SEEN)
	phase = ph
	_scr = 0.0
	_last_us = 0

## va : s'arrête à cet instant (s) au lieu de jouer. Prépare une scène puis la joue, sans bloquer le jeu : une étape ou quelques pas par image (voir _charge).
func lance(c: Dictionary, va := -1.0) -> void:
	_end_shot()
	phase = "charge"
	_va = va
	_etapes = [_sport.bind(c), _habille.bind(c)]
	_etapes.append(func() -> void:
		var act := _act_regle(special.avant(Shots.by(Shots.ACTIONS, c.act), Shots.by(Shots.CAMERAS, c.cam), c), c)
		var l := _materiel(act, c)
		l.append(_prepare.bind(c))
		l.append(_warm_debut.bind(-1.0 if va < 0.0 else 0.0))
		_etapes.append_array(l))

## Rejoue la scène en place, sans bloquer.
func relance() -> void:
	phase = "charge"
	_va = -1.0
	_etapes = [_warm_debut]

func _charge() -> void:
	var z := Time.get_ticks_usec()
	while not _etapes.is_empty() and Time.get_ticks_usec() - z < TRANCHE:
		(_etapes.pop_front() as Callable).call()
	if not _etapes.is_empty():
		return
	while _warm_pas():
		if Time.get_ticks_usec() - z >= TRANCHE:
			return
	_last_us = 0
	if _va < 0.0:
		phase = "pre"
		_scr = 0.0
	else:
		_scr = _va
		_pause = true
		phase = "vue"
	montage.chargee(_va >= 0.0)

func _sport(c: Dictionary) -> void:
	var sp := str(c.get("sport", "windsurf"))
	if _equipped.get_slice("|", 0) == sp and main.mode == "free":
		return
	GameMenu.sport = sp
	main._shot_mode = true        # pas de caméra d'intro
	main.start_free(4)
	main._shot_mode = false
	main._hold_ms = -1
	main._beach_walk = false
	main.hud.visible = false
	main.zodiacs.clear_all()
	main.zodiacs._enabled = false
	main.crowd.stop()
	main.crowd.build(MAX_AUTRES)
	Settings.meteo_auto = false
	_equipped = sp + "|"
	_look_h = "?"

func _prepare(c: Dictionary) -> void:
	_loading = true
	_end_shot()
	_sport(c)
	_habille(c)
	_cam = Shots.by(Shots.CAMERAS, c.cam)
	var act := _act_regle(special.avant(Shots.by(Shots.ACTIONS, c.act), _cam, c), c)
	special.act = act
	var ryt: Dictionary = Shots.by(Shots.RYTHMES, c.ryt)
	rythme = ryt
	var lieu: Dictionary = Shots.by(Shots.LIEUX, c.lieu)
	var lum := _lum_regle(Shots.by(Shots.LUMIERES, c.lum), c)
	_events(act, c)
	_time_table(ryt, c)
	_coupe(act, ryt, c)
	if act.has("surf"):
		_base = 60.0
		surf.on(act, lieu, c, float(_cam.cadre) * (-1.0 if bool(c.get("cote", false)) else 1.0), _base)
	else:
		surf.off()
	# raccord : la même mer et le même vent pour toutes les lumières, donc exactement le même rider et la même caméra
	_sea(lieu, Shots.by(Shots.LUMIERES, Shots.RACCORD) if bool(c.get("raccord", false)) else lum, lum, c.get("mer", {}))
	var p := Vector2.ZERO
	var d := surf.cap() if surf.w != null else Vector2.ZERO
	if surf.w == null:
		var site := _site(act, lieu, c)
		p = site[0]
		d = site[1]
		var ps: Dictionary = c.get("pos", {})
		if ps.has("x"):
			p = Vector2(float(ps.x), float(ps.z))
			d = Vector2.from_angle(deg_to_rad(float(ps.get("cap", 0.0))))
		elif not ps.is_empty():
			p += d * float(ps.get("f", 0.0)) + _windward(d) * float(ps.get("w", 0.0))
			d = d.rotated(deg_to_rad(float(ps.get("cap", 0.0))))
		_place = [p, d]
		_base = _wave_time(p, d, act) + float(c.get("vt", 0.0))
	_cast(act, p, d, c)
	_light(lum, d, c)
	_ref_table()
	_cam_keys(c)
	_place_boat(act)
	special.debut()
	_titre.prepare(self, c.get("titre", {}))
	main.hud.visible = bool(c.get("hud", false))
	_grade(c.get("img", {}))
	montage.scene_prete(c)
	_loading = false

## Action du plan avec ses réglages : vitesse, place des autres riders, riders ajoutés ou enlevés.
func _act_regle(a: Dictionary, c: Dictionary) -> Dictionary:
	var kv := float(c.get("kv", 1.0))
	var eux: Dictionary = c.get("eux", {})
	var plus: Array = c.get("plus", [])
	if is_equal_approx(kv, 1.0) and eux.is_empty() and plus.is_empty():
		return a
	var act := a.duplicate(true)
	act.v = float(act.v) * kv
	var l: Array = act.get("autres", []) + plus.duplicate(true)
	var out := []
	for i in l.size():
		var o: Dictionary = l[i]
		var e: Dictionary = eux.get(str(i), {})
		if bool(e.get("off", false)):
			continue
		for k in ["f", "w", "dt"]:
			o[k] = float(o.get(k, 0.0)) + float(e.get(k, 0.0))
		if o.has("v"):
			o.v = float(o.v) * kv
		o["i"] = i
		out.append(o)
	if not out.is_empty() or act.has("autres"):
		act["autres"] = out
	return act

func _lum_regle(l: Dictionary, c: Dictionary) -> Dictionary:
	var o: Dictionary = c.get("ciel", {})
	if o.is_empty():
		return l
	var lum := l.duplicate(true)
	lum.merge(o, true)
	for k in lum.get("cles", []):
		k[1].merge(o, true)
	return lum

## Partie du plan qui est jouée. Un plan trop court pour la scène est rallongé avant et après l'action.
func _coupe(act: Dictionary, ryt: Dictionary, c: Dictionary) -> void:
	var full := (_T.size() - 1) / S_HZ
	_s0 = 0.0
	_dur = full
	_tgo = float(ev.deb) - PRE
	var k: Dictionary = c.get("coupe", {})
	if not k.has("d"):
		return
	_dur = maxf(float(k.d), 1.0 / 60.0)
	_s0 = _coupe_s0(k)
	if (_s0 < 0.0 or _s0 + _dur > full) and not act.has("surf"):
		ev.deb = float(ev.deb) - maxf(-_s0, 0.0) * 1.7
		ev.fin = float(ev.fin) + maxf(_s0 + _dur - full, 0.0) * 1.7
		_time_table(ryt, c)
		_s0 = _coupe_s0(k)
		full = (_T.size() - 1) / S_HZ
	_s0 = clampf(_s0, 0.0, maxf(full - _dur, 0.0))
	_dur = minf(_dur, full)
	_tgo = float(ev.deb) - PRE
	# une glisse sans figure n'a pas besoin d'être simulée depuis son début
	if float(act.get("h", 0.0)) <= 0.0 and _man.is_empty() and not act.has("jibe") and not act.has("surf") and not act.has("special"):
		if (act.get("autres", []) as Array).all(func(o): return float(o.get("h", 0.0)) <= 0.0):
			_tgo = maxf(_tgo, _time_at(0.0) - PRE)

func _coupe_s0(k: Dictionary) -> float:
	var s := float(_T.bsearch(float(ev.get(str(k.get("r", "ap")), ev.ap)))) / S_HZ + float(k.get("s", 0.0))
	return s - _dur if bool(k.get("bout", false)) else s

## Étalonnage du plan, par-dessus le style d'image choisi dans les réglages du jeu.
func _grade(g: Dictionary) -> void:
	var lk: Dictionary = Looks.cur()
	var f: Dictionary = montage.film.get("image", {}) if montage != null and montage.on else {}
	var v := func(k: String) -> float: return float(g.get(k, 1.0)) * float(f.get(k, 1.0))
	var tmp := float(g.get("tmp", 0.0)) + float(f.get("tmp", 0.0))      # + chaud, - froid
	var w := Vector3(1.0 + 0.12 * tmp, 1.0, 1.0 - 0.12 * tmp)
	main.post_mat.set_shader_parameter("brightness", float(lk.brightness) * v.call("lum"))
	main.post_mat.set_shader_parameter("contrast", float(lk.contrast) * v.call("con"))
	main.post_mat.set_shader_parameter("saturation", float(lk.saturation) * v.call("sat"))
	main.post_mat.set_shader_parameter("shadow_tint", (lk.shadow_tint as Vector3) * w)
	main.post_mat.set_shader_parameter("high_tint", (lk.high_tint as Vector3) * w)
	main.post_mat.set_shader_parameter("vig_k", float(lk.vig) * v.call("vig"))

## Style du plan sur le rider, seulement s'il a changé (refaire la voile et la planche prend une fraction de seconde).
func _habille(c: Dictionary) -> void:
	var look: Dictionary = c.get("looks", {}).get(str(c.get("sport", "windsurf")), {})
	if c.get("sport", "windsurf") == "windsurf" and Shots.by(Shots.ACTIONS, c.act).has("surf") and not look.has("board"):
		look = look.duplicate()
		look.merge({"board": "wave", "sail": "wave", "m2": 4.7})       # planche et voile de vagues, sauf style complet
	var h := JSON.stringify(look)
	if h == _look_h:
		return
	_look_h = h
	Style.wear(main.player, look)

func _end_shot() -> void:
	special.fin()
	for a: Dictionary in actors:
		var w: Windsurfer = a.w
		w.scripted = null
		w.vague_k = 0.0
		w.jump_charge = 0.0
		if a.n < 0:
			w.inp = null
		else:
			w.ai = main.crowd.pilots[a.n]
			w.visible = false
	actors.clear()
	_by.clear()

func _sea(lieu: Dictionary, lum: Dictionary, ciel: Dictionary, regle := {}) -> void:
	var mer: Dictionary = lieu.get("mer", {})
	if not regle.is_empty():
		mer = mer.duplicate()
		mer.merge(regle, true)
	var sf := surf.w != null
	if sf:
		# clapot et houle réduits : on ne doit voir que la vague
		mer = {"chop": 0.45 * float(lum.get("chop", 1.0)), "surf": 0.0}
	Settings.set_value("wind_from_deg", surf.vent_de() if sf else special.vent())
	main.waves.shore_on = bool(mer.get("shore", false))
	main.waves.chop = float(mer.get("chop", lum.get("chop", 1.0)))
	main.waves.surf = float(mer.get("surf", 1.0))
	_filets(not sf)
	main.weather.storm = 0.0
	special.mer(lum)
	main.weather._custom = {"kts": float(mer.get("kts", lum.kts)), "gust": 6.0,
			"swell": 0.25 + 0.1 * float(lum.swell) if sf else (float(regle.swell) if regle.has("swell") else maxf(float(mer.get("swell", 0.0)), float(lum.swell)))}
	var tg: Dictionary = main.weather._target()
	for k in main.weather.cur:
		main.weather.cur[k] = tg[k]
	main.weather.cur["rain"] = float(ciel.get("rain", 0.0))
	main.weather._push(true)
	main.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	main.ocean.update_waves()

## Temps forts, en secondes de jeu : 0 = décollage du héros.
func _events(act: Dictionary, c: Dictionary) -> void:
	var h := float(act.get("h", 0.0)) * float(c.get("kh", 1.0))
	var ta := sqrt(8.0 * h / G_AIR) if h > 0.0 else 2.4
	_man = _plan_fig(act)
	if not _man.is_empty():
		ta = _man.dur
	ev = {"tk": 0.0, "ap": ta * 0.5, "ld": ta, "deb": -float(act.pre), "fin": ta + float(act.post)}

## Figure sur l'eau : durée, virage (rad, + = abattre), angle au vent d'entrée et vitesse gardée, avec les nombres du jeu.
func _plan_fig(act: Dictionary) -> Dictionary:
	if act.has("vire"):
		# la courbe de _tack_update : de 50 degrés du vent sur un bord à 52 sur l'autre
		return {"dur": Windsurfer.TACK_DUR, "turn": -deg_to_rad(102.0), "twa": 50.0, "k": "vire"}
	if act.has("wing"):
		var m: Dictionary = WingMode.FIGS[act.wing]
		var o := {"dur": float(m.dur), "turn": 0.0, "twa": 90.0, "k": "wing", "loss": float(m.loss)}
		match str(m.turn):
			"360": o.turn = TAU
			"jibe":
				o.turn = deg_to_rad(110.0)
				o.twa = 125.0
			"tack":
				o.turn = -deg_to_rad(110.0)
				o.twa = 55.0
		return o
	if not act.has("eau"):
		return {}
	# même calcul que FreestyleContest._run_move, direction de la figure tenue et voile bordée
	var m: Dictionary = FreestyleContest.MOVES[act.eau]
	var o := {"turn": 0.0, "twa": 90.0, "k": "eau", "th": PackedFloat32Array(), "h": PackedFloat32Array(), "v": PackedFloat32Array()}
	var dt := 1.0 / FS_HZ
	var om := float(m.om0) * clampf(float(act.v) * FreestyleContest.KTS / 14.0, 0.6, 1.3)
	var th := 0.0
	var hv := float(m.hv0)
	var hh := 0.0
	var vk := 1.0
	while o.th.size() < int(FS_HZ * 5.0):
		if hh > 0.0 or hv > 0.0:
			hh += hv * dt
			hv -= FreestyleContest.G * dt
			if hh <= 0.0:
				hh = 0.0
				hv = 0.0
		var sur := hh <= 0.0 and hv <= 0.0
		var sd := absf(sin(th))
		om = maxf(om + (float(m.tq) * 0.8 * (1.0 if sur else 0.3) - (float(m.cd) * (1.0 + sd) if sur else 0.02) * om) * dt, 0.0)
		th += om * dt
		if sur:
			vk *= exp(-dt * (0.2 + float(m.brk) * sd))
		o.th.append(th / float(m.rot))
		o.h.append(hh)
		o.v.append(vk)
		if sur and th >= float(m.rot):
			break
	o["dur"] = o.th.size() * dt
	return o

const FS_HZ := 240.0
const APPROCHE := 2.4      # s avant la figure : il loffe ou il abat pour se placer

static func _smooth5(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

func _windward(d: Vector2) -> Vector2:
	var r := Vector2(-d.y, d.x)
	return r * signf(r.dot(-Settings.wind_to_dir()))

## Place et bord du héros au décollage : le décor visé derrière lui dans l'image, et assez d'eau sur tout le tracé.
func _site(act: Dictionary, lieu: Dictionary, c: Dictionary) -> Array:
	if special.impose():
		return special.site()
	var ang := float(_cam.cadre) * (-1.0 if bool(c.get("cote", false)) else 1.0)
	var tries: Array = []
	for m in [1.0, 1.35, 0.8, 1.8]:
		for da in [0.0, 14.0, -14.0, 28.0, -28.0, 45.0, -45.0, 70.0, -70.0, 100.0, -100.0, 140.0, -140.0, 180.0]:
			for d: Vector2 in [DIR_N, DIR_S]:
				d = d.normalized()
				var r := deg_to_rad(ang + da)
				var u := d * cos(r) + _windward(d) * sin(r)
				# le décor est derrière le sommet du saut, pas derrière le décollage
				var fore := d * float(act.v) * (float(ev.ap) + float(act.get("decor", 0.0)))
				if lieu.has("l"):
					tries.append([(lieu.l as Vector2) + u * float(lieu.dist) * float(m) - fore, d])
				else:
					tries.append([(lieu.p as Vector2) + u * 110.0 * (float(m) - 1.0) - fore, d])
	var best: Array = tries[0]
	var best_k := -INF
	for s in tries:
		var k := _room(act, s[0], s[1])
		if k >= 1.0:
			return s
		if k > best_k:
			best_k = k
			best = s
	return best

## Part du tracé (héros et autres) en eau libre : 1 = tout passe.
func _room(act: Dictionary, p: Vector2, d: Vector2) -> float:
	var ok := 0
	var n := 0
	var r := _windward(d)
	var offs: Array = [Vector2.ZERO]
	for o in act.get("autres", []):
		offs.append(Vector2(float(o.f), float(o.w)))
	var v := float(act.v)
	var tt := float(ev.deb) - PRE
	while tt < float(ev.fin) + 0.5:
		for o: Vector2 in offs:
			var q := p + d * (v * tt + o.x) + r * o.y
			n += 1
			if main.terrain.height_fast(q.x, q.y) < -2.6 and main.props.obstacles_near(q.x, q.y).is_empty():
				ok += 1
		tt += 0.4
	return float(ok) / float(n)

## Instant de la mer où une crête passe sous le décollage ; la réception tombe de préférence dans un creux qui descend.
func _wave_time(p: Vector2, d: Vector2, act: Dictionary) -> float:
	var q := p + d * float(act.v) * float(ev.ld)
	var best := 60.0
	var bk := -INF
	var s := 60.0
	while s < 100.0:
		var w0: Vector4 = main.waves.sample(p.x, p.y, s)
		var k := w0.x + 2.0 * (w0.y * d.x + w0.z * d.y)
		if float(act.get("h", 0.0)) > 0.0:
			var w1: Vector4 = main.waves.sample(q.x, q.y, s + float(ev.ld))
			k -= 0.5 * absf(w1.y * d.x + w1.z * d.y)
		if _cam.has("degage"):
			k += 4.0 * special.cache(p, d, s)
		if k > bk:
			bk = k
			best = s
		s += 0.5 if _cam.has("degage") else 0.2
	return best

## Tracé qui passe par p avec le cap d au temps tr.
func _track(p: Vector2, d: Vector2, tr: float, v: float, o: Dictionary) -> Track:
	var tk := Track.new()
	tk.t0 = minf(float(ev.deb) - PRE, _tgo) - 0.2
	var n := int((float(ev.fin) + 1.5 - tk.t0) * Track.HZ) + 2
	tk.p.resize(n)
	tk.a.resize(n)
	tk.v.resize(n)
	tk.c.resize(n)
	if o.has("surf"):
		surf.tracer(tk, o, _base)
		return tk
	var man: Dictionary = _man if (o.has("eau") or o.has("wing") or o.has("vire")) else {}
	var tw0 := acos(clampf(d.normalized().dot(-Settings.wind_to_dir().normalized()), -1.0, 1.0))
	# sens de rotation qui abat
	var away := -1.0 if d.rotated(0.1).dot(_windward(d)) > d.dot(_windward(d)) else 1.0
	for i in n:
		var tt := tk.t0 + i / Track.HZ
		var a := d.angle()
		var vv := v
		if o.has("ondule"):
			a += deg_to_rad(float(o.ondule[0])) * sin(TAU * tt / float(o.ondule[1]))
		if o.has("jibe"):
			# du travers au largue de l'autre bord, autour du milieu de l'action
			var u := clampf((tt - float(ev.ap) - float(o.get("jt", 0.0))) / 4.8 + 0.5, 0.0, 1.0)
			a += away * deg_to_rad(148.0) * (u * u * (3.0 - 2.0 * u))
			vv *= 1.0 - 0.18 * sin(PI * u)
		var tour := 0.0
		if not man.is_empty():
			a += away * (deg_to_rad(float(man.twa)) - tw0) * _smooth5((tt + APPROCHE) / (APPROCHE - 0.3))
			var u := clampf(tt / float(man.dur), 0.0, 1.0)
			match str(man.k):
				"vire":
					a += away * float(man.turn) * Windsurfer._smoother(u)
					vv *= lerpf(lerpf(1.0, Windsurfer.TACK_V_MID, smoothstep(0.0, 0.55, u)), Windsurfer.TACK_V_OUT, smoothstep(0.55, 1.0, u))
				"wing":
					var g := away * float(man.turn) * (0.5 - 0.5 * cos(PI * u))
					a += g
					if absf(float(man.turn)) > 6.0:
						tour = g
					vv *= 1.0 - float(man.loss) * u
				"eau":
					vv *= (man.v as PackedFloat32Array)[clampi(int(tt * FS_HZ), 0, man.v.size() - 1)] if tt > 0.0 else 1.0
			if tt > float(man.dur):
				vv = lerpf(vv, v, smoothstep(0.0, 2.5, tt - float(man.dur)))      # il relance
		tk.c[i] = a - tour
		vv += float(o.get("dv", 0.0)) * (tt - float(ev.ap))
		tk.a[i] = a
		tk.v[i] = vv
	var i0 := clampi(int((tr - tk.t0) * Track.HZ), 0, n - 1)
	tk.p[i0] = p
	for i in range(i0 + 1, n):
		tk.p[i] = tk.p[i - 1] + Vector2.from_angle(tk.a[i - 1]) * tk.v[i - 1] / Track.HZ
	for i in range(i0 - 1, -1, -1):
		tk.p[i] = tk.p[i + 1] - Vector2.from_angle(tk.a[i]) * tk.v[i] / Track.HZ
	return tk

func _cast(act: Dictionary, p: Vector2, d: Vector2, c: Dictionary) -> void:
	var r := _windward(d)
	var kh := float(c.get("kh", 1.0))
	var tr := _track(p, d, 0.0, float(act.v), act)
	_actor(-1, tr, float(act.get("h", 0.0)) * kh, 0.0, str(act.get("fig", "")), act.has("jibe"))
	var a0: Dictionary = actors[0]
	a0["act"] = act
	a0["lent"] = act.has("lent")
	a0["coque"] = act.has("coque")
	a0["man"] = _man
	a0["fait"] = false
	if a0.wing and act.has("toe"):
		main.player.wing_ctl.toe = true
	var top := tr.pos(ev.ap)
	var autres: Array = act.get("autres", [])
	for e in _materiel(act, c):
		e.call()
	for i in mini(autres.size(), MAX_RIDERS):
		var o: Dictionary = autres[i]
		var dd := -d if bool(o.get("rev", false)) else d
		var v := float(o.get("v", act.v))
		var h := float(o.get("h", 0.0)) * kh
		var ta := sqrt(8.0 * h / G_AIR)
		var at_top := bool(o.get("sommet", false))
		var q := (top if at_top else p) + d * float(o.f) + r * float(o.w)
		var oo := o.duplicate()
		if act.has("ondule"):
			oo["ondule"] = act.ondule
		var t_ref := float(ev.ap) if at_top else 0.0
		var k0 := (float(ev.ap) - ta * 0.5) if at_top else 0.0
		_actor(i, _track(q, dd, t_ref, v, oo), h, k0 + float(o.get("dt", 0.0)), str(o.get("fig", "droit")), o.has("jibe"))
		actors[-1]["jt"] = float(o.get("jt", 0.0))

## Ce qu'il reste à construire et à équiper pour les autres riders de ce plan, un rider par étape. Vide si tout est en place.
func _materiel(act: Dictionary, c: Dictionary) -> Array[Callable]:
	var out: Array[Callable] = []
	var autres: Array = act.get("autres", [])
	var n := mini(autres.size(), MAX_RIDERS)
	for i in range(main.crowd.riders.size() + 1, maxi(MAX_AUTRES, n) + 1):
		out.append(main.crowd.build.bind(i))
	var st := "race" if float(act.get("h", 0.0)) <= 0.0 else "jump"
	var key := "%s|%s|%d" % [c.get("sport", "windsurf"), st, autres.size() * 1000 + int(c.get("autres", 0))]
	key += str(autres.map(func(o: Dictionary) -> String: return str(o.get("sport", ""))))
	if key != _equipped:
		_equipped = str(c.get("sport", "windsurf")) + "|"      # pas fini : à refaire si une autre scène est choisie entre-temps
		for i in n:
			out.append(_gear.bind(i, str(autres[i].get("sport", c.get("sport", "windsurf"))), st, int(c.get("autres", 0))))
		out.append(func() -> void: _equipped = key)
	return out

func _gear(n: int, sport: String, style: String, tirage := 0) -> void:
	var w: Windsurfer = main.crowd.riders[n]
	var rng := RandomNumberGenerator.new()
	rng.seed = 31 + n * 7 + tirage * 101
	if tirage > 0:
		w.rider.set_look(Style.RiderLook.ai_look(rng.seed))
	if sport == "wingfoil":
		w.set_wing(true)
		w.wing_ctl.call("ai_palette", rng)
	else:
		var used := {}
		main.crowd._equip(n, AiGear.choose(rng, 20.0, "foil" if sport == "windfoil" else style, 0.95, used))
	main.crowd._set_tier(n, 0)
	_far_ranges(w)

## Pas de disparition au loin : un plan large montre les riders à 150 m et plus.
func _far_ranges(w: Node) -> void:
	for g in w.find_children("*", "GeometryInstance3D", true, false):
		if g is GeometryInstance3D and (g as GeometryInstance3D).visibility_range_end > 0.0 and (g as GeometryInstance3D).visibility_range_begin <= 0.0:
			(g as GeometryInstance3D).visibility_range_end = 2500.0

func _actor(n: int, tr: Track, h: float, tk: float, fig: String, jibe: bool) -> void:
	var w: Windsurfer = main.player if n < 0 else main.crowd.riders[n]
	var pad := Pad.new()
	pad.setup(w, main, 7 + n)
	pad.axis = {}
	if n < 0:
		w.inp = pad
	else:
		w.ai = pad
	var t0 := _tgo
	var q := tr.pos(t0)
	main.time_s = _base + t0
	w.respawn({"pos": Vector3(q.x, 0.0, q.y), "yaw": _yaw(tr.dir(t0))})
	w._fall_reset()
	w.dbg_plane()
	w._hitch_reset()          # posé ailleurs d'un coup : sans ça, l'écart de hauteur d'eau le lance en l'air
	w.visible = true
	w.lod = 0
	w.vis_every = 1
	w.scripted = self
	w.vague_k = 1.0 if surf.w != null else 0.0
	var a := {"w": w, "n": n, "tr": tr, "pad": pad, "tk": INF, "ld": INF, "h": h, "fig": fig, "jibe": jibe, "jd": false,
			"down": false, "foil": w.foil or w.is_wing(), "wing": w.is_wing(), "side": w.side, "p0": 0.0, "ys": w.pos.y}
	if h > 0.0:
		var ta := sqrt(8.0 * h / G_AIR)
		a.tk = tk
		a.ld = tk + ta
		var fl := 0.62 if a.foil else 0.0
		var p0 := tr.pos(tk)
		var p1 := tr.pos(tk + ta)
		a["y0"] = main.waves.sample(p0.x, p0.y, _base + tk).x + fl
		a["y1"] = main.waves.sample(p1.x, p1.y, _base + tk + ta).x + fl
	actors.append(a)
	_by[w] = a
	if n >= 0:
		main.crowd.trails.reset(n)

static func _yaw(d: Vector2) -> float:
	return atan2(-d.x, -d.y)

## Soleil placé par rapport à l'image (voir LUMIERES). Une lumière qui a des « cles » évolue pendant le plan.
func _light(lum: Dictionary, d: Vector2, c: Dictionary) -> void:
	var r := deg_to_rad(float(_cam.cadre) * (-1.0 if bool(c.get("cote", false)) else 1.0))
	_sun_from = -(d * cos(r) + _windward(d) * sin(r))
	_sun_sg = -1.0 if bool(c.get("cote", false)) else 1.0
	_lum = lum
	main.sky.nuages_fixes = true
	_sky_set(_lum_at(0.0))
	special.ciel_pose()
	main.sky.boost_radiance(2.0)

const NUIT := {"sun": Color(0.62, 0.74, 1.0), "e": 0.34, "zen": Color(0.025, 0.045, 0.11), "hor": Color(0.1, 0.15, 0.26), "glow": Color(0, 0, 0),
	"cl": Color(0.24, 0.3, 0.42), "cs": Color(0.05, 0.07, 0.12), "amb": 0.42, "exp": 1.3}
const LUM_KEYS := ["h", "el", "sol", "cover", "dark", "rain", "nuit"]

func _lum_at(u: float) -> Dictionary:
	var l: Array = _lum.get("cles", [])
	if l.is_empty():
		var one := {}
		for k in LUM_KEYS:
			one[k] = float(_lum.get(k, 0.0))
		return one
	var i := 0
	while i < l.size() - 2 and u > float(l[i + 1][0]):
		i += 1
	var k01 := smoothstep(float(l[i][0]), float(l[i + 1][0]), u)
	var out := {}
	for k in LUM_KEYS:
		out[k] = lerpf(float(l[i][1].get(k, 0.0)), float(l[i + 1][1].get(k, 0.0)), k01)
	return out

func _sky_set(e: Dictionary) -> void:
	var sky: Node = main.sky
	_sky = [e.cover, e.dark, e.rain]
	sky._tod = e.h
	main.hour = e.h
	var m: Dictionary = sky.mo_at(e.h).duplicate()
	var q := _sun_from.rotated(deg_to_rad(float(e.sol) * _sun_sg))
	m["az"] = fposmod(180.0 - rad_to_deg(atan2(q.x, -q.y)), 360.0)
	m["el"] = e.el
	var n := float(e.nuit)
	if n > 0.0:
		# la nuit, que le jeu n'a pas : ciel bleu sombre, clair de lune froid, phares allumés
		for k in NUIT:
			m[k] = (m[k] as Color).lerp(NUIT[k], n) if m[k] is Color else lerpf(float(m[k]), float(NUIT[k]), n)
	_phares(n if n > 0.0 else -1.0)
	sky._last_w = Vector3(_sky[0], _sky[1], _sky[2])
	sky._apply_mo(m)
	main.weather.cur["rain"] = e.rain

func _phares(n: float) -> void:
	for o in main.get_children():
		if "force_nuit" in o:
			o.force_nuit = n

## Appelé par main après la météo : le ciel du plan ne dérive pas, ou suit son film (temps qui évolue).
func sky_tick() -> void:
	if phase == "":
		return
	if _lum.has("cles"):
		_sky_set(_lum_at(clampf(_scr / maxf(duration(), 0.1), 0.0, 1.0)))
	else:
		main.sky.apply_weather(_sky[0], _sky[1], _sky[2])
	special.ciel()

func _place_boat(act: Dictionary) -> void:
	var nm := str(act.get("bateau", ""))
	if nm != _boat_nm:
		if _boat != null:
			_boat.queue_free()
			_boat = null
		_boat_nm = nm
		if nm != "":
			_boat = Boats.instance(nm, 1400.0, 0)
			main.add_child(_boat)
	if _boat != null:
		var tr: Track = actors[0].tr
		var q := tr.pos(ev.ap)
		_boat.position = Vector3(q.x, 0.0, q.y)
		_boat.rotation = Vector3(0.0, _yaw(tr.dir(ev.ap)) + 1.35, 0.0)
	_boat_tick()

func _boat_tick() -> void:
	if _boat == null:
		return
	var b := Basis(Vector3.UP, _boat.rotation.y)
	var f := b * Vector3(0, 0, -4.0)
	var s := b * Vector3(1.3, 0, 0)
	var p := _boat.position
	var ha := _sea_y(p.x + f.x, p.z + f.z)
	var hb := _sea_y(p.x - f.x, p.z - f.z)
	var hc := _sea_y(p.x + s.x, p.z + s.z)
	var hd := _sea_y(p.x - s.x, p.z - s.z)
	_boat.position.y = (ha + hb + hc + hd) * 0.25
	_boat.rotation.x = clampf(atan((ha - hb) / 8.0), -0.25, 0.25)
	_boat.rotation.z = clampf(atan((hc - hd) / 2.6) * 0.6, -0.2, 0.2)

func _sea_y(x: float, z: float) -> float:
	return main.waves.sample(x, z, main.time_s).x

# --- Tableaux --------------------------------------------------------------------------------------

## Hauteur visée par la caméra : l'eau lissée sous le rider, la parabole en vol, le tout adouci.
func _ref_table() -> void:
	var l := _tables_de(actors[0])
	_rw = l[0]
	_ry = l[1]

func _tables_de(a: Dictionary) -> Array:
	_r0 = float(ev.deb) - 1.5
	var n := int((float(ev.fin) + 1.5 - _r0) * 30.0)
	var w := PackedFloat32Array()
	for i in n:
		var tt := _r0 + i / 30.0
		var q := (a.tr as Track).pos(tt)
		w.append(main.waves.sample(q.x, q.y, _base + tt).x)
	var rw := _blur(w, 16)
	if surf.w != null and a.n < 0:
		surf.reperes(a.tr, _r0, n)
		surf.gerbes(a.tr, a.tk, a.ld)
		rw.fill(0.3)             # la caméra garde sa hauteur : c'est le rider qui monte et descend
	var y := PackedFloat32Array()
	for i in n:
		var tt := _r0 + i / 30.0
		y.append(_air_y(a, tt) if tt > a.tk and tt < a.ld else (w[i] if surf.w != null else rw[i]) + (0.62 if a.foil and not a.get("coque", false) else 0.0))
	return [rw, _blur(y, 8)]

static func _blur(v: PackedFloat32Array, k: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for i in v.size():
		var s := 0.0
		var ws := 0.0
		for j in range(-k, k + 1):
			var g := exp(-3.0 * float(j * j) / float(k * k))
			s += v[clampi(i + j, 0, v.size() - 1)] * g
			ws += g
		o.append(s / ws)
	return o

func _tab(v: PackedFloat32Array, tt: float) -> float:
	var k := clampf((tt - _r0) * 30.0, 1.0, v.size() - 2.01)
	var i := int(k)
	return cubic_interpolate(v[i], v[i + 1], v[i - 1], v[mini(i + 2, v.size() - 1)], k - i)

func _air_y(a: Dictionary, tt: float) -> float:
	var u := (tt - float(a.tk)) / (float(a.ld) - float(a.tk))
	return lerpf(a.y0, a.y1, u) + 4.0 * float(a.h) * u * (1.0 - u)

func _air_vy(a: Dictionary, tt: float) -> float:
	var ta := float(a.ld) - float(a.tk)
	var u := (tt - float(a.tk)) / ta
	return (float(a.y1) - float(a.y0) + 4.0 * float(a.h) * (1.0 - 2.0 * u)) / ta

func _speed_at(ks: Array, tt: float) -> float:
	if tt <= float(ks[0][0]):
		return ks[0][1]
	for i in range(1, ks.size()):
		if tt < float(ks[i][0]):
			var u := smoothstep(float(ks[i - 1][0]), float(ks[i][0]), tt)
			return exp(lerpf(log(float(ks[i - 1][1])), log(float(ks[i][1])), u))
	return ks[-1][1]

func _time_table(ryt: Dictionary, c: Dictionary) -> void:
	var ks: Array = []
	for k in ryt.cles:
		var v := float(k[2])
		if v < 0.999:
			v = clampf(v / float(c.get("ks", 1.0)), 0.01, 1.0)      # ks > 1 : ralenti plus fort
		ks.append([float(ev[k[0]]) + float(k[1]), v])
	ks.sort_custom(func(a, b): return a[0] < b[0])
	_T = PackedFloat32Array([float(ev.deb)])
	var tt := float(ev.deb)
	while tt < float(ev.fin) and _T.size() < int(S_HZ * 60.0):
		var v1 := _speed_at(ks, tt)
		tt += _speed_at(ks, tt + 0.5 * v1 / S_HZ) / S_HZ
		_T.append(tt)

func duration() -> float:
	return _dur

## s : secondes de vidéo depuis le début de la partie jouée.
func _time_at(s: float) -> float:
	var k := clampf((s + _s0) * S_HZ, 0.0, _T.size() - 1.001)
	return lerpf(_T[int(k)], _T[int(k) + 1], k - floorf(k))

func _screen_at(tt: float) -> float:
	return float(clampi(_T.bsearch(tt), 0, _T.size() - 1)) / S_HZ - _s0

const CHAN := {"az": -60.0, "d": 9.0, "f": 0.0, "w": 0.0, "y": 1.0, "m": 0.5, "k": 1.0, "fov": 45.0, "roll": 0.0, "ox": 0.0, "oy": 0.0,
		"lh": 1.7, "vise": 1.0, "qui": 0.0, "tete": 0.0, "yeux": 0.0, "avant": 0.0, "ras": 0.0}

## Une courbe monotone par valeur de caméra, en temps de vidéo : le mouvement reste régulier pendant les ralentis.
func _cam_keys(c: Dictionary) -> void:
	_keys.clear()
	if _cam.has("jeu"):
		camera.mode = int(_cam.jeu)
		camera.reset()
		return
	var cur: Dictionary = CHAN.duplicate()
	var xs := PackedFloat32Array()
	var rows: Array = []
	for k in _cam.cles:
		for v in k[2]:
			cur[v] = k[2][v]
		var x := _screen_at(float(ev[k[0]]) + float(k[1]))
		if not xs.is_empty() and x <= xs[-1] + 0.02:
			x = xs[-1] + 0.02
		xs.append(x)
		rows.append(cur.duplicate())
	if rows.size() == 1:
		xs.append(xs[0] + 1.0)
		rows.append(rows[0])
	for ch in CHAN:
		var ys := PackedFloat32Array()
		for r in rows:
			var v := float(r[ch])
			match ch:
				"d":
					v *= float(c.get("kd", 1.0))
					if _cam.has("dlog"):
						v = log(maxf(v, 0.001))
				"f", "w": v *= float(c.get("kd", 1.0)) if not _cam.has("planche") else 1.0
				"y": v = v * float(c.get("ky", 1.0)) + float(c.get("kup", 0.0))
				"az": v += float(c.get("kaz", 0.0))
				"ox": v += float(c.get("kox", 0.0))
				"oy": v += float(c.get("koy", 0.0))
				"roll": v += float(c.get("krl", 0.0))
				"lh": v += float(c.get("klh", 0.0))
				"fov": v = clampf(v / float(c.get("kf", 1.0)), 3.0, 110.0)
			ys.append(v)
		_keys[ch] = [xs, ys, _slopes(xs, ys)]
	_keys["xy"] = bool(rows[0].get("xy", false))
	_keys["b"] = str(rows[0].get("b", "ap"))
	_keys["rot"] = deg_to_rad(float(c.get("kaz", 0.0)))
	_keys["sg"] = -1.0 if bool(c.get("cote", false)) else 1.0

static func _slopes(x: PackedFloat32Array, y: PackedFloat32Array) -> PackedFloat32Array:
	var n := x.size()
	var d := PackedFloat32Array()
	for i in n - 1:
		d.append((y[i + 1] - y[i]) / (x[i + 1] - x[i]))
	var m := PackedFloat32Array([d[0]])
	for i in range(1, n - 1):
		if d[i - 1] * d[i] <= 0.0:
			m.append(0.0)
		else:
			var h0 := x[i] - x[i - 1]
			var h1 := x[i + 1] - x[i]
			var w1 := 2.0 * h1 + h0
			var w2 := h1 + 2.0 * h0
			m.append((w1 + w2) / (w1 / d[i - 1] + w2 / d[i]))
	m.append(d[n - 2])
	return m

func _ch(ch: String, s: float) -> float:
	var x: PackedFloat32Array = _keys[ch][0]
	var y: PackedFloat32Array = _keys[ch][1]
	var m: PackedFloat32Array = _keys[ch][2]
	if s <= x[0]:
		return y[0]
	var n := x.size()
	if s >= x[n - 1]:
		return y[n - 1]
	var i := 0
	while s >= x[i + 1]:
		i += 1
	var h := x[i + 1] - x[i]
	var u := (s - x[i]) / h
	var u2 := u * u
	var u3 := u2 * u
	return y[i] * (2.0 * u3 - 3.0 * u2 + 1.0) + m[i] * h * (u3 - 2.0 * u2 + u) + y[i + 1] * (3.0 * u2 - 2.0 * u3) + m[i + 1] * h * (u3 - u2)

# --- Déroulé (appelé par main._process) --------------------------------------------------------------

## Avant le plan : la simulation tourne sans rien dessiner.
func _warm(reste := PRE_SEEN) -> void:
	_va = -1.0
	_warm_debut(reste)
	while _warm_pas():
		pass

func _warm_debut(reste := -1.0) -> void:
	if reste < 0.0:
		reste = montage.reste() if montage != null else PRE_SEEN
	t = _tgo
	_fin_warm = _time_at(maxf(_va, 0.0)) - reste

## Un pas de 1/30 s ; faux quand la scène est prête. Les corps et les voiles ne sont recalculés qu'un pas sur six,
## sauf la dernière demi-seconde : ils retrouvent leur pose exacte avant d'être vus.
func _warm_pas() -> bool:
	if t >= _fin_warm:
		return false
	# après le début de la scène, un pas suit le ralenti du plan
	var dt := 1.0 / 30.0
	if _va > 0.0:
		dt = minf(dt, _fin_warm - t)
		if dt < 0.0005:
			return false
	t += dt
	_dt = dt
	main.time_s = _base + t
	main.wind.t = main.time_s
	var ve := 6 if t < _fin_warm - VIS_FIN else 1
	for a: Dictionary in actors:
		(a.w as Windsurfer).vis_every = ve
	pre_tick()
	main.player.tick(dt)
	tick(dt)
	return true

## Aperçu sans agrandissement : la résolution dynamique du jeu s'arrête tant que l'option est cochée.
func _apercu(on: bool) -> void:
	if on:
		main.perf.hold = true
		var vp := get_viewport()
		if not is_equal_approx(vp.scaling_3d_scale, 1.0):
			vp.scaling_3d_scale = 1.0
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	elif _net_on:
		main.perf.hold = false
		main._apply_quality()
	_net_on = on

## Pas de jeu de cette image ; règle aussi l'horloge du jeu.
func frame_dt() -> float:
	if _queue.is_empty() and phase in ["pre", "vue"] and (X.net or _net_on):
		_apercu(X.net)
	if phase == "banc":
		main.time_s = _base + t - _dt      # tools/trailer_test.gd mène le temps lui-même
		return _dt
	var now := Time.get_ticks_usec()
	var real := clampf(float(now - _last_us) / 1e6, 0.001, 0.25) if _last_us > 0 else 1.0 / 60.0
	var whole := minf(float(now - _last_us) / 1e6, 1.0) if _last_us > 0 else real
	_last_us = now
	var old := t
	match phase:
		"pre":
			t = minf(t + 1.0 / 30.0, _time_at(0.0))
			if t >= _time_at(0.0) - 0.0005:
				_begin()
		"vue", "son":
			_scr += minf(real, 0.1) if phase == "vue" else whole      # le son doit durer autant que la vidéo
			if phase == "vue" and montage.joue:
				_scr = montage.avance(real)
			elif phase == "vue" and montage.capte:
				_scr = montage.pas_capte(_scr - minf(real, 0.1), real)
			t = _time_at(minf(_scr, duration()))
			if _scr >= duration():
				if phase == "son":
					_sound_end()
				elif montage.on:
					montage.scene_finie()
				elif not _suite.is_empty():
					_scr = duration()
					t = old
					if not _loading:
						_loading = true
						(func() -> void:
							_loading = false
							_suite_next()).call_deferred()
				else:
					relance()      # en boucle
					old = t
		"film":
			_wait_encoder()
			_film_scale()
			_fi += 1
			_scr = float(_fi) / float(X.fps)
			main.rec.hold = false
			if _fi >= _n:
				phase = "fin"
				_late = 0
			else:
				t = _time_at(_scr)
		"fin":
			main.rec.hold = true
			_late += 1
			if (_late > 3 and main.rec.idle()) or _late > 400:
				_film_end()
				old = t
	_dt = maxf(t - old, 0.0)
	main.time_s = _base + t - _dt
	# particules et animations des shaders : au même ralenti que le jeu (Godot borne une image à 8/60 s)
	_ts_k = 1.0 / minf(real, 8.0 / 60.0)
	Engine.time_scale = clampf(_dt * _ts_k, 0.001, 4.0)
	if phase == "film" and _sm.on():
		_sm.k = 0
		Engine.time_scale = 0.001
	if _black != null:
		_black.visible = phase == "pre" and not montage.gele()
	return _dt

## Passes de lissage : la même image du jeu redessinée, caméra décalée d'une fraction de pixel. Vrai = rien d'autre
## ne doit avancer à cette image (appelé en tête de main._process).
func sub_step() -> bool:
	if phase == "charge":
		Engine.time_scale = 0.001
		if _black != null:
			_black.visible = not montage.gele()
		_charge()
		return true
	if phase == "attente" or montage.cache_on:
		return true
	if _pause and phase == "vue":
		# image arrêtée : seule la caméra bouge, pour la régler
		Engine.time_scale = 0.001
		_last_us = 0
		if not _cam.has("jeu"):
			camera_tick(0.0)
		return true
	if phase != "film" or not _sm.on():
		return false
	if _sm.k + 1 >= _sm.n:
		return false      # moyenne finie : l'image suivante du film peut être calculée
	_sm.k += 1
	_last_us = Time.get_ticks_usec()
	main.rec.hold = true
	_film_scale()
	_sm.aim(camera, float(_out().y))
	# le temps ne reprend (particules, animations des shaders) qu'au dessin de l'image suivante
	Engine.time_scale = clampf(_dt * _ts_k, 0.001, 4.0) if _sm.k + 1 >= _sm.n else 0.001
	return true

func _drawn() -> void:
	if phase == "film" and _sm.on():
		_sm.add(get_viewport().get_texture())

func _begin() -> void:
	_scr = 0.0
	if _queue.is_empty():
		phase = "vue"
		montage.scene_part()
		return
	# la première image du plan est dessinée maintenant et relue à l'image suivante
	_film_scale()
	_fi = 0
	_n = int(C_now().get("_n", int(duration() * float(X.fps))))
	if _wav != null:
		_sound_go()
		return
	var rec: Control = main.rec
	rec.FPS = int(X.fps)
	rec.out_size = _out()
	rec.crop_px = Rect2()
	rec.jpg_q = 0.96
	rec.quiet = true
	rec.locked = true
	rec.hold = true
	rec.muet = true
	rec.direct = true
	rec.nom = _file_name()
	if rec.start():
		phase = "film"
		_film_ms = Time.get_ticks_msec()
	else:
		stop_film()

func _wait_encoder() -> void:
	var n := 0
	while not main.rec.room() and n < 2000:
		OS.delay_msec(2)
		n += 1

func pre_tick() -> void:
	# une image de film peut prendre une demi-seconde à calculer : la planche (_hitch_reset) et le corps
	# du rider (_sm_dt), calés sur l'horloge du PC, suivent ici le temps du film
	var now := Time.get_ticks_usec()
	seed(int(t * 1000.0))      # main sur la planche, dérive en l'air : les mêmes à chaque prise (plans raccord)
	for a: Dictionary in actors:
		_drive(a)
		var w: Windsurfer = a.w
		w._tick_us = now
		if int(w.rider.get("_sm_us")) > 0:
			w.rider.set("_sm_us", now - int(_dt * 1e6))

## Après le joueur : les autres riders, leurs traînées et le bateau.
func tick(dt: float) -> void:
	var others := 0
	for a: Dictionary in actors:
		if a.n >= 0:
			others += 1
			(a.w as Windsurfer).tick(dt)
			main.crowd.trails.track(a.n, a.w, main.time_s)
	if others > 0:
		main.crowd.visible = true
		main.crowd.trails.send(main.crowd.riders, others, camera.global_position, main.time_s, main.ocean)
	_boat_tick()
	_freestyle(dt)
	special.tick(dt)

## Spock, Vulcan, Culo, Flaka : la pose du jeu, par-dessus celle du rider.
func _freestyle(dt: float) -> void:
	if str(_man.get("k", "")) != "eau" or t < 0.0 or t >= float(_man.dur):
		return
	var w: Windsurfer = actors[0].w
	if _fs == null:
		_fs = FreestyleContest.new()
		_fs.main = main
		add_child(_fs)
	var i := clampi(int(t * FS_HZ), 0, _man.th.size() - 1)
	var h0 := _fs._h
	_fs.move = actors[0].act.eau
	_fs.mt = _man.th[i]
	_fs._h = _man.h[i]
	if not actors[0].fait:
		actors[0].fait = true
		_fs._mdir = -w.side
		_fs._spl_cd = 0.0
		h0 = 0.0
		w.sound.emit("sail_flap")
	_fs.after_player(dt, w)
	if h0 > 0.0 and _fs._h <= 0.0:
		w.sound.emit("land_soft")
		_fs._splash(w, 0.5)
	elif _fs._h <= 0.0:
		_fs._spl_cd -= dt
		if _fs._spl_cd <= 0.0:
			_fs._spl_cd = 0.11
			_fs._splash(w, clampf(0.35 + 0.25 * absf(sin(_fs.mt * TAU)), 0.2, 0.7))

## Virement et figures de wing : lancés comme par la touche du jeu, au temps 0 du plan.
func _man_start(a: Dictionary) -> void:
	var w: Windsurfer = a.w
	a.fait = true
	w.hooked = false
	if a.man.k == "vire":
		w.state = Windsurfer.S.TACK
		w.man_t = 0.0
		w.tack_from = w.yaw
		w.tack_d = -signf(w.twa) * absf(float(a.man.turn))
		w._tk_dur = a.man.dur
		w.flip_from_side = w.side
		w._tk_v0 = w.vf
		return
	var wc: Object = w.wing_ctl
	wc.fig = a.act.wing
	wc.fig_t = 0.0
	wc._fig_press = 0.82            # figure propre
	wc._fig_yaw0 = w.yaw
	wc._fig_side0 = w.side
	wc._fig_wb0 = wc._wb
	wc._fig_turn = 0.0              # le cap suit le tracé
	w.sound.emit("sail_flap")

func _drive(a: Dictionary) -> void:
	var w: Windsurfer = a.w
	if special.tombe(w):
		return
	var tr: Track = a.tr
	var ax: Dictionary = a.pad.axis
	ax.clear()
	if w.force_ratio < 0.78:
		ax["border"] = 0.7
	elif w.force_ratio > 0.95:
		ax["deborder"] = 0.7
	w.stamina = 1.0
	w.energy.value = 1.0
	var lent: bool = a.get("lent", false)
	w.in_straps = 0.0 if lent else 1.0
	w.planing = 0.0 if lent else 1.0
	var d := tr.dir(t)
	var v := tr.speed(t)
	w.yaw = _yaw(d)
	w.yaw_rate = -tr.rate(t)
	w.vf = v
	w.vh = Vector3(d.x, 0.0, d.y) * v
	if surf.w != null:
		w.vague_v = surf.allure(t)
	var was := tr.pos(t - _dt)
	w.pos.x = was.x
	w.pos.z = was.y
	if a.jibe and not a.jd and t >= float(ev.ap) - 2.2 + float(a.get("jt", 0.0)):
		a.jd = true
		w._jibe_start()
	if w.state == Windsurfer.S.JIBE and w._jb_race and not w.jibe_flipped and w.jibe_phi >= Windsurfer.JB_FLIP_C:
		w._jibe_flip()             # au moment parfait, pas en retard
	if a.has("man") and a.man.get("k", "eau") != "eau" and not a.fait and t >= 0.0:
		_man_start(a)
	if t >= float(a.tk) and t < float(a.ld):
		if w.state != Windsurfer.S.AIR:
			a.p0 = w.pitch
			if a.wing:
				w.wing_ctl.call("_take_off", 9.0)
			else:
				w._take_off()
				w._foil_air_h = 0.62 if a.foil else 0.0
			w.jump_charge = 0.0
		_fly(a)
		return
	if t < float(a.tk) and t > float(a.tk) - 0.78:
		ax["saut"] = 1.0           # le rider se ramasse avant le saut
	if t >= float(a.ld) and not a.down:
		if w.state == Windsurfer.S.AIR and t < float(a.ld) + 0.25:
			_touch(a)
		else:
			a.down = true
			if w.state == Windsurfer.S.AIR:
				w.state = Windsurfer.S.SAILING
	if w.state == Windsurfer.S.SAILING:
		if w.lean > 0.2:
			w.hooked = true
		if a.foil and not a.get("coque", false):
			w.foil_fly = 1.0
			w.pos.y = lerpf(w.pos.y, w.water_h + 0.62, 1.0 - exp(-5.0 * _dt))
			w.vy = 0.0

## Réception : la planche arrive juste à l'eau, le jeu fait le reste (gerbe, jambes qui encaissent, son).
func _touch(a: Dictionary) -> void:
	var w: Windsurfer = a.w
	var vy := maxf(_air_vy(a, a.ld), -7.5)
	if a.wing:
		var wc: Object = w.wing_ctl
		wc.h = 0.19
		wc.hv = vy
		wc.air_p = roundf(wc.air_p / TAU) * TAU + 0.05
		wc.air_s = roundf(wc.air_s / TAU) * TAU
		wc.air_r = roundf(wc.air_r / TAU) * TAU
	else:
		w.pos.y = w.water_h + w._foil_air_h - 0.03
		w.vy = vy
		w.pitch = roundf(w.pitch / TAU) * TAU + 0.1
		w.air_spin = 0.0
		w._style_reset()

static func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

const FLIPS := {"back": 1.0, "front": -1.0, "back2": 2.0, "front2": -2.0}      # tours
const SPINS := {"helico": 1.0, "helico2": 2.0}
const LOOPS := {"bloop": -1.0, "floop": 1.0}                                    # autour de l'axe de la planche (wing)

## Vol calculé : hauteur, assiette et figure à l'instant t.
func _fly(a: Dictionary) -> void:
	var w: Windsurfer = a.w
	var q := (a.tr as Track).pos(t)
	var y := _air_y(a, t)
	var ta := float(a.ld) - float(a.tk)
	var u := (t - float(a.tk)) / ta
	w.pos = Vector3(q.x, y, q.y)
	w.vy = _air_vy(a, t)
	w.max_height = maxf(w.max_height, y - w.water_h)
	var hold := smoothstep(0.14, 0.38, u) * (1.0 - smoothstep(0.64, 0.86, u))
	var turn := _ease((u - 0.08) / 0.78)
	var nose := lerpf(float(a.p0), 0.1 + 0.52 * smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.55, 0.97, u)), smoothstep(0.0, 0.16, u))
	var tours := float(FLIPS.get(a.fig, 0.0))
	var rot := TAU * tours * turn
	var spin := TAU * turn * float(a.side) * float(SPINS.get(a.fig, 0.0))
	if a.wing:
		var wc: Object = w.wing_ctl
		wc.h = y - w.water_h
		wc.hv = w.vy
		wc.air_p = nose * 0.5 + rot
		wc.air_s = spin
		wc.air_r = TAU * turn * float(a.side) * float(LOOPS.get(a.fig, 0.0))
		wc.grab = hold if a.fig in ["table", "pieds", "droit"] else 0.0
		w.air_rot = maxf(absf(rot), absf(wc.air_r))
		return
	w._air_drift = Vector2.ZERO
	w.pitch = nose + rot
	var du := 0.01
	w.air_pitch_rate = 0.0
	if rot != 0.0:
		w.air_pitch_rate = TAU * tours * (_ease((u + du - 0.08) / 0.78) - turn) / (du * ta)
	w.air_rot = rot
	w.air_spin = spin
	w.air_spin_rate = 0.0
	w._tt = hold if a.fig == "table" else 0.0
	w._tw = hold if a.fig == "tweak" else 0.0
	w._fo1 = hold if a.fig in ["pied", "pieds"] else 0.0
	w._fo2 = hold if a.fig == "pieds" else 0.0

## Appelé par le rider entre sa physique et sa pose : la place calculée a le dernier mot.
func settle(w: Windsurfer) -> void:
	var a: Dictionary = _by.get(w, {})
	if a.is_empty() or special.tombe(w):
		return
	var tr: Track = a.tr
	var q := tr.pos(t)
	w.pos.x = q.x
	w.pos.z = q.y
	w.yaw = _yaw(tr.dir(t))
	if w.state == Windsurfer.S.AIR and t >= float(a.tk) and t < float(a.ld):
		_fly(a)
	elif surf.w != null:
		if w.state == Windsurfer.S.AIR:
			w.state = Windsurfer.S.SAILING
		w._last_ws = main.waves.sample(q.x, q.y, main.time_s)
		w.water_h = w._last_ws.x
		w.pos.y = maxf(lerpf(w.pos.y, w.water_h + 0.02, 1.0 - exp(-14.0 * _dt)), w.water_h - 0.02)
		w.vy = 0.0
	elif w.state == Windsurfer.S.AIR:
		if special.tempete() and not a.wing:
			# la lame se dérobe sous lui : il la suit au lieu de s'envoler de dix mètres
			var bas := w.water_h + (0.62 if a.foil else 0.02)
			w.pos.y = minf(w.pos.y, maxf(bas, lerpf(w.pos.y, bas, 1.0 - exp(-9.0 * _dt))))
		w.vy = minf(w.vy, 1.6)      # un clapot le décolle à peine : pas de saut qui ne soit pas au programme

# --- Caméra ----------------------------------------------------------------------------------------

func camera_tick(dt: float) -> void:
	if phase == "" or actors.is_empty():
		return
	_titre.tick(self, _scr)
	if _cam.has("jeu"):
		camera.follow(dt)
		_lens(0.0, 0.0)
		_cadre()
		if phase == "film" and _sm.on():
			_sm.aim(camera, float(_out().y))
		return
	var tr: Track = actors[0].tr
	var s := _scr
	var hero := tr.pos(t)
	var suivi := hero
	if surf.w != null:
		surf.w.tick(main.time_s)
		suivi = surf.place(t)
		hero = suivi.lerp(hero, 0.7)
	var hy := _tab(_ry, t)
	var hw := _tab(_rw, t)
	if _ch("qui", s) > 0.0:
		var q := special.sujet(_ch("qui", s), hero, hy, hw)
		hero = q[0]
		suivi = q[0]
		hy = q[1]
		hw = q[2]
	# repère : suit le rider (k = 1) ou reste au point du plan (k = 0)
	var k := _ch("k", s)
	var tb: float = ev[_keys.b]
	var o := tr.pos(tb).lerp(suivi, k)
	var d := Vector2.from_angle(lerpf(tr.cam(tb), _ang_s(tr), k))
	var r := _windward_of(tr, d) * float(_keys.sg)
	var off: Vector2
	if _keys.xy:
		off = d * _ch("f", s) + r * _ch("w", s)
		if _keys.rot != 0.0:
			off = off.rotated(_keys.rot * float(_keys.sg))
	else:
		var az := deg_to_rad(_ch("az", s))
		off = (d * cos(az) + r * sin(az)) * (exp(_ch("d", s)) if _cam.has("dlog") else _ch("d", s))
	var p := Vector3(o.x + off.x, 0.0, o.y + off.y)
	p.y = lerpf(_tab(_rw, tb), hw, k) + _ch("y", s) + _ch("m", s) * (hy - hw)
	var tgt := Vector3(hero.x, hy + _ch("lh", s), hero.y)
	var cad := special.cadre(special.ras(p, s), tgt, off, s, dt)
	p = cad[0]
	tgt = cad[1]
	var floor_y := special.sol(maxf(_sea_y(p.x, p.z) + 0.28, main.terrain.height_fast(p.x, p.z) + 0.8), p)
	var over := (p.y - floor_y) / 0.12      # adouci près de l'eau ; plus haut, la hauteur demandée telle quelle
	if over < 20.0:
		p.y = floor_y + 0.12 * log(1.0 + exp(maxf(over, -20.0)))
	var recul := float(C_now().get("recul", 0.0))      # vise le milieu du groupe, m derrière le héros
	if recul != 0.0:
		tgt -= Vector3(d.x, 0.0, d.y) * recul
	var vise := _ch("vise", s)
	if vise < 0.999:
		var c := tr.pos(tb)
		tgt = Vector3(c.x, _tab(_rw, tb) + _ch("lh", s), c.y).lerp(tgt, vise)
	var fov := _ch("fov", s)
	var vs := _vue()
	var th := tan(deg_to_rad(fov) * 0.5)
	var f := (tgt - p).normalized()
	if _ch("avant", s) > 0.0:
		f = f.lerp(Vector3(d.x, -0.06, d.y), _ch("avant", s)).normalized()
	f = f.rotated(Vector3.UP, atan(_ch("ox", s) * th * vs.x / maxf(vs.y, 1.0)))
	var up := Vector3.UP if absf(f.y) < 0.995 else Vector3(d.x, 0.0, d.y)
	f = f.rotated(f.cross(up).normalized(), -atan(_ch("oy", s) * th))
	var b := Basis.looking_at(f, up)
	var roll := _ch("roll", s)
	if roll != 0.0:
		b = b * Basis(Vector3.BACK, deg_to_rad(roll))
	if C_now().get("tremble", true):
		var kk := 0.16 * fov / 50.0 * float(C_now().get("sec", 1.0))
		b = b * Basis.from_euler(Vector3(deg_to_rad(kk * (2.2 * _noise.get_noise_2d(s * 0.5, 3.0) + 0.7 * _noise.get_noise_2d(s * 2.3, 9.0))),
				deg_to_rad(kk * (2.6 * _noise.get_noise_2d(s * 0.45, 21.0) + 0.7 * _noise.get_noise_2d(s * 2.0, 33.0))),
				deg_to_rad(kk * 1.6 * _noise.get_noise_2d(s * 0.6, 47.0))))
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	camera.near = 0.08
	camera.far = 6000.0
	camera.fov = fov
	camera.global_transform = Transform3D(b.orthonormalized(), p)
	if phase == "film" and _sm.on():
		_sm.aim(camera, float(_out().y))
	_cadre()
	camera._update_underwater(p)
	special.apres(tgt, s)
	if camera.streaks != null:
		camera.streaks.emitting = false
	_lens(p.distance_to(tgt), fov)

## Taille du cadre filmé : la fenêtre, ou le cadre 16:9 de la page Trailer.
func _vue() -> Vector2:
	return montage.cadre().size if montage != null and montage.on and phase != "film" else get_viewport_rect().size

## Page Trailer : l'image du film tient dans un cadre de la fenêtre, avec le champ exact de la vidéo finale.
func _cadre() -> void:
	if montage == null or not montage.on or phase in ["film", "fin", "son"]:
		_cadre_off()
		return
	var r: Rect2 = montage.cadre()
	var v := get_viewport_rect().size
	var h := 2.0 * camera.near * tan(deg_to_rad(camera.fov) * 0.5) / r.size.y      # m du plan proche par pixel
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.size = h * v.y
	var e := v * 0.5 - r.get_center()
	camera.frustum_offset = Vector2(e.x, -e.y) * h
	_cadre_on = true

func _cadre_off() -> void:
	if _cadre_on:
		_cadre_on = false
		Smooth.release(camera)

## Filets de vent : cachés devant la vague de surf, ils font des rayures blanches sur la face lisse.
func _filets(on: bool) -> void:
	for t in [main.weather.trails, main.weather.trails_low]:
		t.layers = 1 if on else 0      # weather.gd remet visible à chaque image

func C_now() -> Dictionary:
	return _queue[_qi] if _qi < _queue.size() else C

## Cap lissé : un slalom ne fait pas osciller la caméra, un jibe la fait tourner avec lui.
func _ang_s(tr: Track) -> float:
	var s := 0.0
	for i in 9:
		s += tr.cam(t + (i - 4) * 0.28)
	return s / 9.0

## Côté au vent du cap de départ : il ne change pas de signe pendant un jibe.
func _windward_of(tr: Track, d: Vector2) -> Vector2:
	var d0 := Vector2.from_angle(tr.cam(tr.t0))
	return d.orthogonal() * signf(d0.orthogonal().dot(_windward(d0)))

func _lens(dist: float, fov: float) -> void:
	if dist <= 0.0 or not C_now().get("fond", true) or special.flou() <= 0.0:
		_lens_off()
		return
	if _attr == null:
		var ga := _saved.att as CameraAttributesPractical
		_attr = ga.duplicate() as CameraAttributesPractical if ga != null else CameraAttributesPractical.new()
		camera.attributes = _attr
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, false)
		RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	_attr.dof_blur_far_enabled = true
	_attr.dof_blur_far_distance = dist + maxf(7.0, dist * 0.35)
	_attr.dof_blur_far_transition = maxf(40.0, dist * 1.6)
	_attr.dof_blur_near_enabled = false
	var fl := special.flou()
	if fl > 1.0:
		# téléobjectif de course : net sur lui, tout le tour fondu, devant comme derrière
		var u := clampf((fl - 1.0) * 0.5, 0.0, 1.0)
		_attr.dof_blur_far_distance = dist + lerpf(maxf(5.0, dist * 0.25), maxf(1.6, dist * 0.05), u)
		_attr.dof_blur_far_transition = maxf(3.0, dist * lerpf(1.0, 0.35, u))
		_attr.dof_blur_near_enabled = dist > 2.0
		_attr.dof_blur_near_distance = dist - lerpf(dist * 0.4, maxf(1.6, dist * 0.07), u)
		_attr.dof_blur_near_transition = maxf(0.5, dist * 0.35)
		_attr.dof_blur_amount = lerpf(0.06, 0.16, u)
		return
	_attr.dof_blur_amount = clampf(0.034 * sqrt(40.0 / maxf(fov, 4.0)), 0.02, 0.06)

func _lens_off() -> void:
	if _attr == null:
		return
	_attr = null
	camera.attributes = _saved.att
	RenderingServer.camera_attributes_set_dof_blur_quality(int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_quality", 1)),
			bool(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_use_jitter", false)))
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_shape", 1)))

# --- Filmer ----------------------------------------------------------------------------------------

func _out() -> Vector2i:
	var v: Vector2i = SIZES.get(str(X.res), SIZES["2160"])
	return Vector2i(v.y, v.x) if X.fmt == "9:16" else v

static func label(c: Dictionary) -> String:
	if str(c.get("nom", "")) != "":
		return str(c.nom)
	return "%s, %s" % [Shots.by(Shots.ACTIONS, c.act).nom, str(Shots.by(Shots.CAMERAS, c.cam).nom).to_lower()]

func _file_name() -> String:
	var n := label(C_now()).to_lower()
	for p in [["é", "e"], ["è", "e"], ["ê", "e"], ["à", "a"], ["â", "a"], ["î", "i"], ["ô", "o"], ["û", "u"], ["ç", "c"]]:
		n = n.replace(p[0], p[1])
	var o := ""
	for ch in n:
		o += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while o.contains("__"):
		o = o.replace("__", "_")
	return "trailer_%02d_%s" % [_qi + 1, o.trim_suffix("_")]

func film(shots: Array) -> void:
	if active and montage != null and montage.on and not montage.rend:
		if not _loading and not phase in ["film", "fin", "son"] and not main.rec.recording:
			montage.filme(shots)
		return
	if not active or _loading or phase in ["film", "fin", "son"] or shots.is_empty() or main.rec.recording:
		return
	_queue = shots.duplicate(true)
	_qi = 0
	_made.clear()
	_film_look(true)
	_film_next()

func _film_next() -> void:
	var base := C.duplicate()
	base.merge(NEUTRE.duplicate(true), true)
	base.sport = "windsurf"
	base.merge(_queue[_qi], true)
	_queue[_qi] = base
	_prepare(base)
	_start("pre")

## Résolution de la 3D, redite à chaque image : tout changement de réglage (vent, houle) ou la résolution
## dynamique remettrait celle du jeu, et la vidéo serait pixelisée.
func _film_scale() -> void:
	var vp := get_viewport()
	var sc := 1.0 if X.fin else 0.75
	if not is_equal_approx(vp.scaling_3d_scale, sc):
		vp.scaling_3d_scale = sc
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if X.fin else Viewport.SCALING_3D_MODE_FSR
	if _sm.on():
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED      # la moyenne lisse mieux, et garde le détail

## Rendu de la prise : l'image est calculée à la taille du film, quelle que soit la fenêtre.
func _film_look(on: bool) -> void:
	var win := get_window()
	var vp := get_viewport()
	if on:
		_saved["cs"] = [win.content_scale_mode, win.content_scale_size, win.content_scale_aspect]
		_saved["fps"] = Engine.max_fps
		_saved["q"] = Settings.q.duplicate(true)
		main.perf.hold = true      # échelle 3D tenue pendant la prise
		if _root != null:
			_root.visible = false
		if X.qmax:
			for k in Settings.GFX_PRESETS[Settings.GFX_PRESETS.size() - 1]:
				Settings.q[k] = Settings.GFX_PRESETS[Settings.GFX_PRESETS.size() - 1][k]
			main._apply_quality()
		# le préréglage Élevé remet la résolution dynamique : elle ferait descendre la 3D pendant la prise
		Settings.q["render_auto"] = false
		# remi, 1er janv. : pas de flou de mouvement en vidéo ; ni grain, qui se compresse très mal
		Settings.q["motion_blur"] = false
		Settings.q["grain"] = false
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		win.content_scale_size = _out()
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if _sm.begin(int(X.lisse), _out()):
			RenderingServer.frame_post_draw.connect(_drawn)
			main.rec.source = _sm.texture()
		elif int(X.lisse) > 1:
			_msg("Lissage impossible sur cette carte : prise normale")
		_film_scale()
		main.post_mat.set_shader_parameter("grain_on", 0.0)
		main.post_mat.set_shader_parameter("mblur_on", 0.0)
	else:
		if RenderingServer.frame_post_draw.is_connected(_drawn):
			RenderingServer.frame_post_draw.disconnect(_drawn)
		main.rec.source = RID()
		_sm.end()
		Smooth.release(camera)
		win.content_scale_mode = _saved.cs[0]
		win.content_scale_size = _saved.cs[1]
		win.content_scale_aspect = _saved.cs[2]
		Engine.max_fps = _saved.fps
		main.perf.hold = false
		for k in _saved.q:
			Settings.q[k] = _saved.q[k]
		main._apply_quality()      # échelle 3D, synchro verticale, grain
		if _root != null:
			_root.visible = _panel_on
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _rec_end() -> void:
	var rec: Control = main.rec
	if rec.recording:
		rec.hold = true
		rec.stop()
	rec.FPS = 30
	rec.out_size = Vector2i.ZERO
	rec.jpg_q = rec.JPG_Q
	rec.quiet = false
	rec.muet = false
	rec.direct = false
	rec.nom = ""
	rec.hold = false
	rec.locked = false

func _film_end() -> void:
	Smooth.release(camera)
	var rec: Control = main.rec
	_rec_end()
	var out: String = rec.last_out()
	_made.append(out)
	_conv.append([rec.last_parts(), out, duration()])
	if C_now().has("_id"):
		montage.scene_filmee(C_now(), out)
	if X.son:
		# deuxième passage en temps réel, sans rien filmer : le son du jeu, calé sur la vidéo
		_wav = AudioEffectRecord.new()
		_start("pre")
		return
	_film_step()

func _film_step() -> void:
	if C_now().has("_id") and not (_conv.is_empty() and _conv_txt == ""):
		phase = "attente"          # film entier : la copie MP4 d'abord, sinon les AVI rempliraient le disque
		return
	_qi += 1
	if _qi < _queue.size():
		_film_next()
	else:
		_film_done()

func _film_done() -> void:
	phase = ""
	var n := _made.size()
	_queue.clear()
	_qi = 0
	_film_look(false)
	if montage.rend:
		montage.rendu_fini()
		return
	_msg("%d plan(s) filmé(s), rangés dans Vidéos/WINDCHASERS" % n if n > 0 else "Prise arrêtée")
	play()

## Échap pendant une prise : le plan en cours est gardé tel quel, la suite est annulée.
func stop_film() -> void:
	if _queue.is_empty():
		return
	if main.rec.recording:
		_rec_end()
		_made.append(main.rec.last_out())
		_conv.append([main.rec.last_parts(), main.rec.last_out(), float(_fi) / float(X.fps)])
	if _wav != null:
		_wav_off()
	_film_done()

func _sound_go() -> void:
	var mu := AudioServer.get_bus_index("Musique")
	_saved["mu"] = mu != -1 and AudioServer.is_bus_mute(mu)
	if mu != -1:
		AudioServer.set_bus_mute(mu, true)
	# on n'enregistre que le son : image légère, pour que le PC tienne le temps réel
	get_viewport().scaling_3d_scale = 0.25
	AudioServer.add_bus_effect(0, _wav)
	_wav.set_recording_active(true)
	phase = "son"

func _sound_end() -> void:
	_wav.set_recording_active(false)
	var w := _wav.get_recording()
	if w != null and not _made.is_empty():
		w.save_to_wav(str(_made[-1]).get_basename() + ".wav")
	_wav_off()
	_film_step()

func _wav_off() -> void:
	for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, i) == _wav:
			AudioServer.remove_bus_effect(0, i)
	var mu := AudioServer.get_bus_index("Musique")
	if mu != -1:
		AudioServer.set_bus_mute(mu, bool(_saved.get("mu", false)))
	_wav = null

## Copies MP4 une par une, hors prise (4K à 60 images/s : deux encodages à la fois saturent le PC).
## Le processus précédent efface son fichier .txt quand il a fini (rec_mp4.gd).
func _convert_tick() -> void:
	if _conv_txt != "" and FileAccess.file_exists(_conv_txt):
		return
	_conv_txt = ""
	if _conv.is_empty():
		if not active:
			set_process(false)
		return
	var c: Array = _conv.pop_front()
	var tout: bool = montage != null and montage.rend
	if RecMp4.launch(c[0], c[1], "-preset medium -crf 14", "-an", true, float(c[2]) if tout or bool(UITheme.qget("rec_trash", true)) else 0.0, tout):
		_conv_txt = str(c[1]).get_basename() + ".txt"

var _tick_s := 0.0
func _process(_d: float) -> void:
	_tick_s += 0.01
	if _tick_s < 0.3:
		return
	_tick_s = 0.0
	if not phase in ["film", "fin", "son"]:
		_convert_tick()
	if not active:
		return
	if phase == "attente" and _conv.is_empty() and _conv_txt == "":
		_film_step()
	if phase in ["film", "fin"]:
		main.rec.note = "%s %d/%d  |  %d %%  |  %s" % [tr("plan"), _qi + 1, _queue.size(), int(100.0 * _fi / maxf(_n, 1.0)), tr("Échap : arrêter")]
		if _fi > 5 and _fi < _n:
			main.rec.note += "  |  %s %d min" % [tr("reste environ"), ceili(float(Time.get_ticks_msec() - _film_ms) / _fi * (_n - _fi) / 60000.0)]
	elif _info != null and is_instance_valid(_info):
		var s := "%.1f s  ·  x%.2f" % [duration(), _speed_now()]
		_info.text = s if _suite.is_empty() else "%d/%d  %s  ·  %s" % [_si + 1, _suite.size(), tr(label(C)), s]

func _speed_now() -> float:
	return (_time_at(_scr + 0.01) - _time_at(_scr)) / 0.01 if _T.size() > 2 else 1.0

func _input(e: InputEvent) -> void:
	if not active or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k := (e as InputEventKey).physical_keycode
	var filming := phase in ["film", "fin", "son", "attente"] or not _queue.is_empty()
	if k == KEY_ESCAPE or k == KEY_F8:
		if montage.stoppe():
			pass
		elif filming:
			stop_film()
		else:
			close()
		get_viewport().set_input_as_handled()
	elif filming:
		get_viewport().set_input_as_handled()
	elif k == KEY_H:
		_panel_on = not _panel_on
		_root.visible = _panel_on
		if montage.on:
			montage._page(_panel_on)
		get_viewport().set_input_as_handled()
	elif montage.on and montage.touche(k):
		get_viewport().set_input_as_handled()
	elif k == KEY_SPACE:
		play()
		get_viewport().set_input_as_handled()

# --- Page ------------------------------------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		c.queue_free()
	var s := _s
	var th := UITheme.make(s)
	SetupPanel.style_buttons(th, s, ["Button", "AccentButton"], 0.55)
	for bt in ["Button", "AccentButton"]:
		th.set_font_size("font_size", bt, roundi(15 * s))
	SetupPanel.style_sliders(th, s)
	theme = th
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_root = Panel.new()
	_root.add_theme_stylebox_override("panel", UITheme.panel_box(s, UITheme.NIGHT_DEEP))
	_root.anchor_bottom = 1.0
	_root.offset_right = PANEL_W * s
	_root.visible = _panel_on
	add_child(_root)
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, roundi(18 * s))
	_root.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(8 * s))
	mc.add_child(v)
	var title := Label.new()
	title.text = "MODE TRAILER"
	title.add_theme_font_override("font", UITheme.font_title(1))
	title.add_theme_font_size_override("font_size", roundi(38 * s))
	v.add_child(title)
	_text(v, "Échap : quitter.  Espace : revoir.  H : masquer le panneau.")
	_tabs = GridContainer.new()
	_tabs.columns = 3
	_tabs.add_theme_constant_override("h_separation", roundi(6 * s))
	_tabs.add_theme_constant_override("v_separation", roundi(6 * s))
	v.add_child(_tabs)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", roundi(6 * s))
	sc.add_child(_body)
	_info = _text(v, "")
	var foot := GridContainer.new()
	foot.columns = 2
	foot.add_theme_constant_override("h_separation", roundi(6 * s))
	foot.add_theme_constant_override("v_separation", roundi(6 * s))
	_button(foot, "FILMER CE PLAN", func() -> void: film([C]), true)
	_button(foot, "AJOUTER À MA LISTE", func() -> void:
		liste.append(C.duplicate(true))
		_msg("Plan ajouté : %d dans ta liste" % liste.size())
		_fill())
	_button(foot, "FILMER MA LISTE", func() -> void: film(liste))
	_button(foot, "QUITTER", close)
	v.add_child(foot)
	add_child(montage)
	move_child(montage, _root.get_index())      # au-dessus de l'écran noir, sous le panneau
	_onglets()

func _onglets() -> void:
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	var grp := ButtonGroup.new()
	for td in [["film", "TRAILER"], ["scene", "SCÈNE"], ["plans", "PLANS"], ["act", "ACTION"], ["cam", "CAMÉRA"], ["ryt", "RALENTIS"], ["decor", "DÉCOR"], ["style", "STYLE"], ["export", "EXPORT"]]:
		var id: String = td[0]
		_toggle(_tabs, td[1], tab == id, grp, func() -> void:
			tab = id
			if id == "film" and not montage.on:
				montage.ouvre()
			_fill())
	_fill()

func _text(p: Control, s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", roundi(15 * _s))
	l.modulate = Color(1, 1, 1, 0.65)
	p.add_child(l)
	return l

func _head(s: String) -> void:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", UITheme.font_title(1))
	l.add_theme_font_size_override("font_size", roundi(21 * _s))
	_body.add_child(l)

func _button(p: Control, s: String, cb: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if accent:
		b.theme_type_variation = "AccentButton"
	b.pressed.connect(cb)
	p.add_child(b)
	return b

func _toggle(p: Control, s: String, on: bool, grp: ButtonGroup, cb: Callable) -> Button:
	var b := _button(p, s, cb)
	b.toggle_mode = true
	b.clip_text = true
	if grp != null:
		b.button_group = grp
	b.set_pressed_no_signal(on)
	return b

func _grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", roundi(6 * _s))
	g.add_theme_constant_override("v_separation", roundi(6 * _s))
	_body.add_child(g)
	return g

func _pick(list: Array, key: String, cols := 1) -> void:
	var g := _grid(cols)
	var grp := ButtonGroup.new()
	for e: Dictionary in list:
		var id: String = e.id
		_toggle(g, e.nom, str(C[key]) == id, grp, func() -> void:
			C[key] = id
			C.erase("nom")
			play())

func _slider(label_s: String, key: String, lo: float, hi: float) -> void:
	var l := _text(_body, "%s  x%.2f" % [tr(label_s), float(C[key])])
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = float(C[key])
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(x: float) -> void:
		C[key] = x
		C.erase("nom")
		l.text = "%s  x%.2f" % [tr(label_s), x])
	sl.drag_ended.connect(func(ch: bool) -> void:
		if ch:
			play())
	_body.add_child(sl)

func _switch(s: String, d: Dictionary, key: String, replay := true) -> void:
	_toggle(_body, s, bool(d[key]), null, func() -> void:
		d[key] = not bool(d[key])
		if replay:
			play())

func _seg(d: Dictionary, key: String, opts: Array, replay := false) -> void:
	var g := _grid(opts.size())
	var grp := ButtonGroup.new()
	for o in opts:
		var val: Variant = o[0]
		_toggle(g, o[1], str(d[key]) == str(val), grp, func() -> void:
			d[key] = val
			_fill.call_deferred()
			if replay:
				play())

func _fill() -> void:
	if _body == null:
		return      # fermé entre-temps
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	match tab:
		"film": montage.page_film()
		"scene": montage.page_scene()
		"plans":
			if not liste.is_empty():
				_head("MA LISTE")
				for i in liste.size():
					var row := _grid(2)
					_button(row, "%d. %s" % [i + 1, label(liste[i])], func() -> void:
						_plan(liste[i])
						play()).clip_text = true
					_button(row, "ENLEVER", func() -> void:
						liste.remove_at(i)
						_fill()).size_flags_horizontal = Control.SIZE_FILL
			_head("PLANS PRÊTS À FILMER")
			var g := _grid(1)
			var grp := ButtonGroup.new()
			for p: Dictionary in Shots.PLANS:
				_toggle(g, p.nom, str(C.get("nom", "")) == str(p.nom), grp, func() -> void:
					_plan(p)
					play())
			_button(_body, "FILMER LES %d PLANS PRÊTS" % Shots.PLANS.size(), func() -> void: film(Shots.PLANS), true)
		"act":
			_seg(C, "sport", [["windsurf", "WINDSURF"], ["windfoil", "WINDFOIL"], ["wingfoil", "WINGFOIL"]], true)
			_slider("Hauteur des sauts", "kh", 0.6, 1.8)
			_slider("Vitesse", "kv", 0.3, 2.0)
			_button(_body, "JOUER TOUTES LES FIGURES", play_suite)
			_button(_body, "FILMER TOUTES LES FIGURES (UNE VIDÉO CHACUNE)", func() -> void: film(Shots.suite(C.sport)))
			_pick(Shots.ACTIONS.filter(func(e: Dictionary) -> bool: return Shots.pour(e, C.sport)), "act")
		"cam":
			montage.regle_cam()
			_switch("Passer de l'autre côté du rider", C, "cote")
			_switch("Caméra à l'épaule (léger tremblement)", C, "tremble")
			_switch("Fond flou", C, "fond")
			_pick(Shots.CAMERAS, "cam")
		"ryt":
			_slider("Force du ralenti", "ks", 0.4, 3.0)
			_pick(Shots.RYTHMES, "ryt")
		"decor":
			_head("LIEU")
			_pick(Shots.LIEUX, "lieu", 2)
			_head("LUMIÈRE ET VENT")
			_switch("Raccord : même mer et même vent pour toutes les lumières", C, "raccord")
			_button(_body, "CE PLAN SOUS CINQ TEMPS, DANS MA LISTE", _five)
			_pick(Shots.LUMIERES, "lum", 2)
			montage.regle_decor()
		"style":
			_fill_style()
		"export":
			_head("TAILLE")
			_seg(X, "res", [["2160", "4K"], ["1440", "1440p"], ["1080", "1080p"]])
			_seg(X, "fmt", [["16:9", "16:9"], ["9:16", "9:16 TIKTOK"]])
			_head("IMAGES PAR SECONDE")
			_seg(X, "fps", [[60, "60"], [30, "30"]])
			_head("LISSAGE DU LOINTAIN")
			_seg(X, "lisse", [[1, "AUCUN"], [4, "x4"], [8, "x8"], [16, "x16"]])
			_text(_body, "Chaque image est dessinée 4, 8 ou 16 fois et la moyenne enlève le tremblement des phares, des îles et des bateaux. La prise dure d'autant plus longtemps.")
			_head("RENDU")
			_switch("Aperçu en pleine résolution (plus net, plus lent)", X, "net", false)
			_switch("Rendu sans agrandissement (plus net, plus de mémoire)", X, "fin", false)
			_switch("Graphismes au maximum pendant la prise", X, "qmax", false)
			_switch("Enregistrer aussi le son du jeu (fichier .wav à part)", X, "son", false)
			_text(_body, "Le jeu calcule chaque image sans se presser : il a l'air lent pendant la prise, la vidéo est fluide. Les vidéos n'ont pas de son, elles vont dans Vidéos/WINDCHASERS puis sont copiées en MP4.")

## Le même plan, même trajectoire et même caméra, de l'aube à la nuit : cinq vidéos qui se superposent au montage.
func _five() -> void:
	var nm := label(C)
	for k in Shots.CINQ:
		var c := C.duplicate(true)
		c.lum = k
		c.raccord = true
		c["nom"] = "%s, %s" % [tr(nm), tr(str(Shots.by(Shots.LUMIERES, k).nom)).to_lower()]
		liste.append(c)
	tab = "plans"
	_fill()

# --- Onglet STYLE ----------------------------------------------------------------------------------

func _look() -> Dictionary:
	return C.looks.get(C.sport, {})

## Change le style porté, sans relancer le plan.
func _porte(look: Dictionary) -> void:
	C.looks[C.sport] = look
	if not phase in ["film", "fin", "son"]:
		_habille(C)
	_fill.call_deferred()

func _fill_style() -> void:
	_seg(C, "sport", [["windsurf", "WINDSURF"], ["windfoil", "WINDFOIL"], ["wingfoil", "WINGFOIL"]], true)
	_head("STYLES")
	var g := _grid(2)
	var grp := ButtonGroup.new()
	var now := str(_look().get("nom", ""))
	_toggle(g, "MON MATÉRIEL", _look().is_empty(), grp, func() -> void: _porte({}))
	for src: Dictionary in [_prets, styles]:
		for id in src:
			var l: Dictionary = src[id]
			if str(l.get("sport", "")) == str(C.sport):
				_toggle(g, str(l.nom), now == str(l.nom), grp, func() -> void: _porte(l.duplicate(true)))
	_button(_body, "STYLE AU HASARD, RÉALISTE", func() -> void: _porte(Style.au_hasard(C.sport, int(Time.get_ticks_usec()) % 100000)))
	var h := _grid(2)
	_button(h, "GARDER CE STYLE", func() -> void:
		var l := _look().duplicate(true)
		var i := 1
		while styles.has("%s %d" % [tr("MON STYLE"), i]):
			i += 1
		l["nom"] = "%s %d" % [tr("MON STYLE"), i]
		l["sport"] = C.sport
		if not _look().has("nom"):       # parti du matériel du joueur : on garde tout ce qu'il porte
			Style.complete(l, main.player)
		styles[l.nom] = l
		_porte(l.duplicate(true))
		_save())
	var suppr := _button(h, "SUPPRIMER CE STYLE", func() -> void:
		styles.erase(now)
		_porte({})
		_save())
	suppr.disabled = not styles.has(now)
	_button(_body, "CHANGER LES AUTRES PLANCHISTES", func() -> void:
		C.autres = int(C.get("autres", 0)) + 1
		play())
	_head("TOUT RÉGLER")
	var ids := Style.groupes(C.sport)
	if not ids.any(func(e: Array) -> bool: return e[0] == _groupe):
		_groupe = "rider"
	var t := _grid(3)
	var tg := ButtonGroup.new()
	for e in ids:
		_toggle(t, e[1], _groupe == e[0], tg, func() -> void:
			_groupe = e[0]
			_fill.call_deferred())
	for f: Dictionary in Style.champs(_groupe, C.sport, main.player):
		_champ(f)

func _regle(f: Dictionary, v: Variant) -> void:
	var l := _look().duplicate(true)
	Style.regle(l, f, v)
	C.looks[C.sport] = l
	_habille(C)
	if str(f.s) == "" and f.type == "choix":
		_fill.call_deferred()       # autre modèle : autres réglages

## Une ligne de réglage : pastilles et couleur libre, choix, ou nombre.
func _champ(f: Dictionary) -> void:
	_text(_body, str(f.t))
	var v: Variant = Style.valeur(f, main.player)
	if f.type == "choix":
		var opts: Array = f.opts
		if opts.size() <= 5:
			var g := _grid(mini(opts.size(), 3))
			var grp := ButtonGroup.new()
			for o in opts:
				_toggle(g, str(o[0]), str(o[1]) == str(v), grp, func() -> void: _regle(f, o[1]))
			return
		var ob := OptionButton.new()
		ob.focus_mode = Control.FOCUS_NONE
		for o in opts:
			ob.add_item(str(o[0]))
			if str(o[1]) == str(v):
				ob.select(ob.item_count - 1)
		ob.item_selected.connect(func(i: int) -> void: _regle(f, opts[i][1]))
		_body.add_child(ob)
		return
	if f.type == "num":
		var l := _text(_body, "")
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var txt := func(x: float) -> String: return ("%d%s" if float(f.pas) >= 1.0 else "%.1f%s") % [x, f.u]
		l.text = txt.call(float(v))
		var sl := HSlider.new()
		sl.min_value = f.de
		sl.max_value = f.a
		sl.step = f.pas
		sl.value = float(v)
		sl.focus_mode = Control.FOCUS_NONE
		sl.value_changed.connect(func(x: float) -> void: l.text = txt.call(x))
		sl.drag_ended.connect(func(ch: bool) -> void:
			if ch:
				_regle(f, int(sl.value) if float(f.pas) >= 1.0 else float(sl.value)))
		_body.add_child(sl)
		return
	var box := HFlowContainer.new()
	box.add_theme_constant_override("h_separation", roundi(5 * _s))
	box.add_theme_constant_override("v_separation", roundi(5 * _s))
	_body.add_child(box)
	var cote := Vector2.ONE * roundf(26 * _s)
	var tous: Array = []
	var cur := str(v).trim_prefix("#").to_lower()
	var pick := ColorPickerButton.new()
	var choisi := func(x: Variant) -> void:
		_regle(f, x)
		var c := (x as Color).to_html(false) if x is Color else str(x).trim_prefix("#").to_lower()
		for b: Button in tous:
			_pastille(b, str(b.get_meta("v")) == c)
	for p in f.pal:
		var b := Button.new()
		b.set_meta("v", str(p).trim_prefix("#").to_lower())
		b.custom_minimum_size = cote
		b.focus_mode = Control.FOCUS_NONE
		_pastille(b, b.get_meta("v") == cur)
		b.pressed.connect(func() -> void: choisi.call(p))
		box.add_child(b)
		tous.append(b)
	if f.get("carbone", false):
		var b := Button.new()
		b.text = "CARBONE"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: choisi.call("carbon"))
		box.add_child(b)
	pick.custom_minimum_size = Vector2(cote.x * 2.0, cote.y)
	pick.edit_alpha = false
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = "Autre couleur"
	pick.color = Color.html(cur) if Color.html_is_valid(cur) else Color.DIM_GRAY
	pick.popup_closed.connect(func() -> void: choisi.call(pick.color))
	box.add_child(pick)

func _pastille(b: Button, on: bool) -> void:
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.html(str(b.get_meta("v")))
		sb.set_corner_radius_all(roundi(5 * _s))
		sb.set_border_width_all(roundi((3 if on else 1) * _s))
		sb.border_color = Color.WHITE if on else Color(1, 1, 1, 0.25 if st == "normal" else 0.7)
		b.add_theme_stylebox_override(st, sb)

func _msg(s: String) -> void:
	if main.hud != null and _root != null:
		var l := _text(_root.get_child(0).get_child(0), s)
		l.modulate = Color(1, 1, 1, 0.95)
		get_tree().create_timer(5.0, true, false, true).timeout.connect(func() -> void:
			if is_instance_valid(l):
				l.queue_free())
