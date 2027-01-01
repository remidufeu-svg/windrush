class_name PerfLog
extends Node
## Journal de performances : toutes les 2 s, une ligne (fps, temps par image, CPU, GPU, temps des
## scripts par bloc, triangles, appels de dessin) dans perf_log.txt à la racine du projet
## (lancé depuis l'éditeur ; sinon user://perf_log.txt).
## Le journal de la partie d'avant est gardé dans perf_log_avant.txt : quand le jeu rame, on le relance, et c'est justement
## ce journal-là qu'il faut lire. Une chute qui dure fait aussi noter l'état de la carte graphique.
## F9 ou Ctrl+L (portable sans Fn) : banc d'essai, coupe chaque réglage graphique tour à tour et note le gain de temps GPU.
## Résolution dynamique (Settings.q "render_auto", vrai par défaut) : si le GPU dépasse le budget
## de 45 images/s, l'échelle de rendu 3D descend (jusqu'à RS_MIN, un peu plus bas s'il le faut pour tenir 45), puis remonte
## vers le réglage "render_scale" dès qu'il y a de la marge. L'échelle trouvée est gardée d'une partie à l'autre.
## remi 26 déc. (freeze à chaque lancement de la map) : cette échelle est aussi gardée sur le disque (start_scale), et
## réglée à couvert avant de découvrir la map (fit), au lieu de l'être sous les yeux du joueur.

const EVERY := 2.0
const BENCH_KEYS := ["shadows", "ocean_detail", "ocean_foam", "ocean_sss", "ocean_micro", "ocean_refraction",
	"ocean_caustics", "gust_patches", "shore_waves", "clouds", "fog", "glow", "grading", "grain", "chromatic",
	"sun_rays", "speed_lines", "wake", "rider", "props", "weather_fx", "droplets",
	"ssao", "ocean_ssr", "clouds_hq", "cloud_shadows", "relief_light", "local_tone", "volumetric_fog", "rig_reflect", "auto_exposure",
	"breakers_3d", "fxaa", "vignette", "embruns", "veg_trees", "veg_bush", "veg_mass", "rocks_coast", "rocks_detail"]
## Effets légers : la scène bouge plus que leur coût entre deux mesures. En fin de banc, chacun est coupé et remis
## FINE_N fois de suite, et on garde la médiane des écarts entre tranches voisines.
const FINE_KEYS := ["relief_light", "local_tone", "volumetric_fog"]
const FINE_N := 8          # paires avec / sans
const FINE_S := 1.0        # s par tranche, les 0,4 premières ignorées (mesure GPU en retard, réglage qui s'applique)
const SHOW_KEYS := ["gfx_preset", "render_scale", "render_auto", "ocean_detail", "ocean_ssr", "fxaa", "shadows",
	"ssao", "volumetric_fog", "clouds_hq", "cloud_shadows", "relief_light", "local_tone", "rocks_detail", "photo_fx", "ai_n", "ai_free", "ai_race"]
# 20 déc. : cible 45 images/s (22 ms par image, ~3 ms de CPU hors GPU) : le GPU ne doit pas dépasser ~18 ms
const GPU_HIGH := 18.5     # ms : au-dessus, on baisse la résolution
const GPU_LOW := 15.0      # ms : en dessous, on remonte vers le réglage
const RS_MIN := 0.62       # 20 déc. : à 0,67 le GPU restait à 20,6 ms en ultra (IA + SSAO + MSAA + TAA) : plancher un peu plus bas pour tenir 45
const RS_DOWN := 0.06
const RS_UP := 0.015
const GPU_FAR := 24.0      # ms : loin du budget, on saute tout de suite à l'échelle estimée (avant : 5 à 6 s à 15-30 images/s à chaque lancement)
# 26 déc. (remi : « 45 FPS constant ») : au plancher normal, si le GPU seul empêche 45 images/s, on descend encore jusqu'à
# RS_45_LINES lignes calculées (0,54 sur un écran de 1600 lignes, 0,40 sur une télé 4K, rien de plus sur un écran 1080).
const GPU_45 := 19.5       # ms
const RS_45_LINES := 860.0
# PC faibles, écrans 4K : si l'image reste sous ~33 images/s, jusqu'à RS_SOS_LINES.
const GPU_SOS := 27.0      # ms
const RS_SOS_WAIT := 3     # secondes d'affilée au-dessus du budget avant chaque pas sous RS_MIN
const RS_SOS_LINES := 540.0
const FIT_SKIP := 4        # images ignorées après un changement : la mesure GPU a quelques images de retard
const FIT_N := 4           # images mesurées ; on garde la plus rapide (la carte graphique sort du repos)
const FIT_MAX_MS := 1200   # durée maxi de l'ajustement à couvert
# Prise vidéo à 30 images/s : le GPU a 33 ms par image au lieu de 22, on s'en sert pour calculer plus de pixels.
const REC_HIGH := 27.0     # ms
const REC_LOW := 23.5      # ms
const REC_EVERY := 0.5     # s
const LOG_MAX := 4000000   # octets (environ 4 h) : au-delà, on garde le début (LOG_HEAD) et la fin (LOG_TAIL)
const LOG_HEAD := 1000000
const LOG_TAIL := 2000000
const SLOW_MS := 45.0      # ms par image (22 images/s) : chute
const SLOW_LINES := 3      # lignes d'affilée (2 s chacune) avant de noter l'état du PC
const SLOW_EVERY := 60.0   # s entre deux relevés
const VRAM_JUMP := 60.0     # Mo : au-delà, la ligne suivante dit ce qui a grossi
const FOUND_PATH := "user://rendu_auto.cfg"

static var _found := {}          # réglage, préréglage et taille d'image -> échelle trouvée
static var _found_read := false

## Chronométrage par bloc (main._process) : PerfLog.b() avant, PerfLog.e("nom") après.
static var sect := {}
static var _st := PackedInt64Array()

static func b() -> void:
	_st.append(Time.get_ticks_usec())

static func e(nm: String) -> void:
	if _st.is_empty():
		return
	var t0: int = _st[_st.size() - 1]
	_st.resize(_st.size() - 1)
	sect[nm] = int(sect.get(nm, 0)) + (Time.get_ticks_usec() - t0)

## Blocages (1er janv.) : chaque image de plus de HITCH_MS a sa ligne, avec le dernier événement noté par mark().
## Les moyennes sur 2 s ne permettaient pas de retrouver un blocage d'une seule image.
const HITCH_MS := 80.0
static var _ev := ""
static var _ev_at := 0
var _last_us := 0
var _pipes := 0

static func mark(nm: String) -> void:
	_ev = nm
	_ev_at = Time.get_ticks_msec()

static func _pipe_count() -> int:
	var n := 0
	for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(m))
	return n

func _hitch() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	var first := _last_us == 0
	_last_us = now
	if first or ms < HITCH_MS:
		return
	var p := _pipe_count()
	var ev := "aucun" if _ev == "" else "%s (%.1f s avant)" % [_ev, (Time.get_ticks_msec() - _ev_at) / 1000.0]
	_append(["#   blocage %s : %.0f ms | scripts %.0f ms | gpu %.1f ms | shaders compilés +%d | dernier événement : %s" % [
		Time.get_time_string_from_system(), ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, _gpu_ms(), p - _pipes, ev]])
	_pipes = p

static func _found_key(want: float) -> String:
	var sz := DisplayServer.window_get_size()
	return "%.2f_%d_%dx%d" % [want, int(Settings.q.get("gfx_preset", -1)), sz.x, sz.y]

## Échelle de rendu à appliquer pour le réglage want : celle que la résolution dynamique a déjà trouvée
## avec les mêmes réglages, sinon want.
static func start_scale(want: float) -> float:
	if not Settings.q.get("render_auto", true) or DisplayServer.get_name() == "headless":
		return want
	if not _found_read:
		_found_read = true
		var c := ConfigFile.new()
		if c.load(FOUND_PATH) == OK and c.has_section("echelle"):
			for k in c.get_section_keys("echelle"):
				_found[k] = float(c.get_value("echelle", k))
	var key := _found_key(want)
	if not _found.has(key):
		return minf(want, _first_scale(key))
	return clampf(float(_found[key]), minf(0.33, want), want)

## Réglage encore jamais mesuré (préréglage changé pendant la partie...) : l'échelle trouvée avec un autre réglage sur
## le même écran, sinon RS_MIN en 4K. Partir du réglage entier (x1,00 en 4K) prenait 700 Mo de mémoire vidéo d'un coup :
## la carte débordait et restait lente jusqu'à la fermeture du jeu. La résolution remonte ensuite s'il y a de la marge.
static func _first_scale(key: String) -> float:
	var scr := key.get_slice("_", 2)
	var out := INF
	for k: String in _found:
		if k.get_slice("_", 2) == scr:
			out = minf(out, float(_found[k]))
	if out < INF:
		return maxf(out, 0.33)
	var sz := scr.split("x")
	return RS_MIN if float(sz[0]) * float(sz[1]) > 4.2e6 else 1.0

static func _found_save() -> void:
	var c := ConfigFile.new()
	for k: String in _found:
		c.set_value("echelle", k, _found[k])
	c.save(FOUND_PATH)

## Échelle visée d'un coup, pour un temps GPU g mesuré à l'échelle cur (coût supposé proportionnel aux pixels).
static func fit_scale(cur: float, want: float, g: float) -> float:
	var lo := minf(RS_MIN, want)
	if g > GPU_HIGH and cur > lo + 0.001:
		return clampf(cur * sqrt((GPU_HIGH - 1.0) / g), lo, cur - 0.01)
	if g < GPU_LOW and cur < want - 0.001:
		return clampf(cur * sqrt(GPU_LOW / maxf(g, 1.0)), cur, want)
	return cur

static var _opened := false   # journal de ce lancement déjà commencé
var _path := ""
var _t := 0.0
var _gpu := 0.0
var _cpu := 0.0
var _n := 0
var _bench := -2      # -2 : pas de banc ; -1 : référence ; >= 0 : clé coupée
var _bt := 0.0
var _bacc := 0.0
var _bn := 0
var _base := 0.0
var _saved = null
var _lines := PackedStringArray()
var _rs_t := 0.0
var _rs_g := 0.0
var _rs_n := 0
var _rs_max := -1.0
var _rs_over := 0       # secondes d'affilée au-dessus de GPU_45
var _rs_dirty := false   # échelle trouvée pas encore écrite sur le disque
var _fit_ms := -1        # -1 : pas d'ajustement en cours
var _fit_i := 0
var _fit_g := 0.0
var _gpu_sp := 0.0
var _rec_from := 0.0    # échelle avant la prise vidéo, 0 = pas de prise
var _bscale := 1.0      # banc : échelle de rendu figée (main la remet au réglage à chaque changement, ce qui faussait les mesures)
const SPLIT := preload("res://scripts/game/split_screen.gd")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = "res://perf_log.txt" if OS.has_feature("editor") else "user://perf_log.txt"
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if _opened:
		return   # changement de map : la scène se recharge, le même journal continue
	_opened = true
	if FileAccess.file_exists(_path):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(_path), ProjectSettings.globalize_path(_path.replace(".txt", "_avant.txt")))
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_line("# %s | %s | %s | ecran %s" % [Time.get_datetime_string_from_system(), RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_api_version(), str(DisplayServer.screen_get_size())])
		f.store_line("# processeur %s (%d fils) | debug %s | threads rendu %s | banc gdscript %.1f ms" % [OS.get_processor_name(), OS.get_processor_count(), OS.is_debug_build(), ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1), _cpu_bench()])
		var shown := {}
		for k: String in SHOW_KEYS:
			shown[k] = Settings.q.get(k, "?")
		f.store_line("# reglages " + str(shown))
		f.store_line("# img = temps moyen par image ; cpu = pire temps des scripts sur la seconde ; scripts = moyenne par image")
		f.store_line("# processeur = vitesse mesurée à cet instant, 100 % = la meilleure depuis le lancement ; plus bas : un autre programme ou une bride le ralentit")

## Vitesse du processeur pour les scripts : boucle fixe de calcul (à comparer d'une machine à l'autre).
static func _cpu_bench() -> float:
	var t0 := Time.get_ticks_usec()
	var acc := Vector3.ZERO
	var x := 0.0
	for i in 200000:
		x += sin(float(i) * 0.001)
		acc += Vector3(x, 1.0, 0.5).normalized()
	return (Time.get_ticks_usec() - t0) / 1000.0 + acc.x * 0.0

## Écran partagé : la vue principale ne dessine plus la 3D, le GPU est dans les deux SubViewport.
func _split_gpu() -> float:
	var sp: Node = SPLIT.live
	if sp == null or not sp.active:
		return 0.0
	var g := 0.0
	for v: SubViewport in sp._vp:
		var rid := v.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	return g

## Même boucle en court (environ 0,3 ms), à chaque ligne : plus lente = processeur pris par autre chose
## (conversion vidéo, autre programme) ou bridé (batterie, chaleur). Renvoie 1 à la meilleure
## vitesse vue depuis le lancement, 0,5 si deux fois plus lent.
var _probe_ref := 0.0
func _probe() -> float:
	var best := 1.0e9
	for k in 3:
		var t0 := Time.get_ticks_usec()
		var x := 0.0
		for i in 2000:
			x += sin(float(i) * 0.001)
		best = minf(best, float(Time.get_ticks_usec() - t0))
	best = maxf(best, 1.0)
	_probe_ref = best if _probe_ref <= 0.0 else minf(_probe_ref, best)
	return _probe_ref / best

## État de la carte NVIDIA : un premier relevé quand la partie est fluide, puis un à chaque chute qui dure, menus compris.
## nvidia-smi tourne à côté du jeu et sa réponse est lue plus tard : aucune attente. Windows seulement.
## Dans l'ordre : température, fréquence, puissance, mémoire prise par TOUS les programmes (Godot, bureau...), mémoire
## totale, raison d'une bride (0x4 puissance, 0x20 et 0x40 chaleur, 0x80 alimentation).
const PC_ASK := ["--query-gpu=temperature.gpu,clocks.gr,power.draw,memory.used,memory.total,clocks_throttle_reasons.active", "--format=csv,noheader"]
var _slow_n := 0
var _slow_at := -INF
var _good_n := 0
var _q_last := {}   # réglages déjà notés
var _good_done := false
var _ask := {}      # programme lancé (pid, stdio), vide sinon

## Saut de mémoire vidéo : images, maillages et taille de toutes les vues 3D ou 2D gardées, même arrêtées.
var _vram_last := 0.0
func _watch_vram() -> void:
	var now := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	if _vram_last > 0.0 and absf(now - _vram_last) > VRAM_JUMP:
		var out := "#   memoire video %+.0f Mo | images %.0f | maillages %.0f | mode %s" % [now - _vram_last,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, str(get_parent().get("mode"))]
		for v: SubViewport in get_tree().root.find_children("*", "SubViewport", true, false):
			if v.size.x * v.size.y > 200000:
				out += " | %s %dx%d x%.2f%s" % [_owner_name(v), v.size.x, v.size.y, v.scaling_3d_scale,
					" arretee" if v.render_target_update_mode == SubViewport.UPDATE_DISABLED else ""]
		_append([out])
	_vram_last = now

func _owner_name(v: Node) -> String:
	var o := v
	while o.get_parent() != null and o.get_script() == null:
		o = o.get_parent()
	var sc := o.get_script() as Script
	return sc.resource_path.get_file() if sc and sc.resource_path != "" else str(v.get_path()).right(40)

func _watch_pc(img: float) -> void:
	_watch_q()
	if not _ask.is_empty() and not OS.is_process_running(_ask.pid):
		_append(["#   carte : " + (_ask.stdio as FileAccess).get_line().strip_edges().left(300)])
		_ask = {}
	if not DisplayServer.window_is_focused():
		_slow_n = 0
		return
	_slow_n = _slow_n + 1 if img > SLOW_MS else 0
	_good_n = _good_n + 1 if img < 28.0 else 0
	var now := Time.get_ticks_msec() / 1000.0
	if _slow_n >= SLOW_LINES and now - _slow_at > SLOW_EVERY:
		_slow_at = now
		_ask_pc("chute")
	elif _good_n >= 10 and not _good_done:
		_good_done = true
		_ask_pc("fluide")

## Réglages changés depuis la ligne d'avant, avec l'heure : « ssao false > true ».
func _watch_q() -> void:
	var ch := PackedStringArray()
	for k in Settings.q:
		if not _q_last.is_empty() and _q_last.get(k) != Settings.q[k]:
			ch.append("%s %s > %s" % [k, _q_last.get(k), Settings.q[k]])
	if not ch.is_empty():
		_append(["# %s réglages changés : %s" % [Time.get_time_string_from_system(), ", ".join(ch)]])
	_q_last = Settings.q.duplicate(true)

func _ask_pc(why: String) -> void:
	if OS.get_name() != "Windows" or not _ask.is_empty():
		return
	_append(["# %s | ecran %s, %.0f Hz, fenetre %s" % [why, str(DisplayServer.screen_get_size()),
		DisplayServer.screen_get_refresh_rate(), str(DisplayServer.window_get_size())]])
	_ask = OS.execute_with_pipe("nvidia-smi", PackedStringArray(PC_ASK), false)

## Page de menu qui cache la mer : ses vues 3D (nom, taille, temps GPU), que « gpu » ne compte pas.
func _menu_views() -> String:
	var out := ""
	for v: SubViewport in get_tree().root.find_children("*", "SubViewport", true, false):
		if v.disable_3d or v.render_target_update_mode == SubViewport.UPDATE_DISABLED or v.get_camera_3d() == null:
			continue
		if v.get_parent() is CanvasItem and not (v.get_parent() as CanvasItem).is_visible_in_tree():
			continue
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)   # le temps vient à la ligne suivante
		out += " | vue %s %dx%d %.1f ms" % [_owner_name(v), v.size.x, v.size.y,
			RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())]
	return out

var _dt_max := 0.0
var _dt_avg := 0.0
var _dt_long := 0

func _gpu_ms() -> float:
	var vp := get_viewport().get_viewport_rid()
	return RenderingServer.viewport_get_measured_render_time_gpu(vp)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and (ev.physical_keycode == KEY_F9 or (ev.ctrl_pressed and ev.physical_keycode == KEY_L)) and _bench == -2:
		_bench = -1
		_bscale = get_viewport().scaling_3d_scale
		_bt = 0.0
		_bacc = 0.0
		_bn = 0
		_lines = PackedStringArray(["# banc F9 " + Time.get_datetime_string_from_system()])

func _exit_tree() -> void:
	if _rs_dirty:
		_found_save()

func _process(delta: float) -> void:
	_hitch()
	var g := _gpu_ms()
	if _bench > -2:
		_bench_tick(delta, g)
		return
	_auto_scale(delta, g)
	_t += delta
	# régularité des images (remi 1er janv. : « ça saccade même à 55 FPS ») : la plus longue de la période
	# et le nombre d'images au moins 1,6 fois plus longues que la précédente moyenne
	_dt_max = maxf(_dt_max, delta)
	if _dt_avg > 0.0 and delta > 1.6 * _dt_avg:
		_dt_long += 1
	_gpu += g
	_cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_gpu_sp += _split_gpu()
	_n += 1
	if _t < EVERY:
		return
	var vp := get_viewport()
	var parts := PackedStringArray()
	var ks: Array = sect.keys()
	ks.sort_custom(func(a, x2): return sect[a] > sect[x2])
	for k in ks:
		parts.append("%s %.1f" % [k, sect[k] / 1000.0 / _n])
	sect.clear()
	var gtxt := "%.1f ms" % (_gpu / _n)
	if _gpu_sp > 0.0:
		gtxt = "%.1f ms (ecran partage, 2 vues)" % (_gpu_sp / _n)
	_dt_avg = _t / _n
	var line := "fps %d | img %.1f ms | img max %.1f ms | saccades %d | cpu %.1f ms | gpu %s | scripts %s | tris %d | draws %d | rendu %s x%.2f | vram %d Mo%s" % [
		Engine.get_frames_per_second(), _t * 1000.0 / _n, _dt_max * 1000.0, _dt_long, _cpu / _n, gtxt, " ".join(parts),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		str(vp.get_visible_rect().size), vp.scaling_3d_scale,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, "" if DisplayServer.window_is_focused() else " | fenetre en arriere-plan"]
	if vp.disable_3d and (SPLIT.live == null or not SPLIT.live.active):
		line += _menu_views()
	_watch_pc(_t * 1000.0 / _n)
	_append([Time.get_time_string_from_system() + " " + line + " | processeur %d %%" % roundi(100.0 * _probe()) + (" | prise video" if _rec_from > 0.0 else "")])
	_pipes = _pipe_count()
	_watch_vram()
	_t = 0.0
	_dt_max = 0.0
	_dt_long = 0
	_gpu = 0.0
	_gpu_sp = 0.0
	_cpu = 0.0
	_n = 0

func _apply_scale(s: float) -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = s
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR

func _set_scale(s: float) -> void:
	_apply_scale(s)
	# mode photo, Ciné Studio et écran partagé ont leur propre échelle : rien à retenir
	var m := get_parent()
	if (SPLIT.live != null and SPLIT.live.active) or (m.get("photo") != null and m.photo.active) or (m.get("studio") != null and m.studio.active) \
			or (m.get("trailer") != null and m.trailer.active):
		return
	_found[_found_key(float(Settings.get_q("render_scale")))] = s
	_rs_dirty = true

## Prise du Ciné Studio en qualité max : l'échelle posée par le Studio ne bouge plus.
var hold := false

func rec_begin() -> void:
	_rec_from = get_viewport().scaling_3d_scale
	_rs_reset()

func rec_end() -> void:
	if not is_inside_tree():
		return   # le jeu se ferme pendant la prise
	if _rec_from > 0.0 and Settings.q.get("render_auto", true) and DisplayServer.get_name() != "headless":
		_apply_scale(_rec_from)
	_rec_from = 0.0
	_rs_reset()

## Échelle suivante pendant une prise : jamais sous celle d'avant la prise (from).
static func rec_scale(cur: float, from: float, want: float, avg: float) -> float:
	if avg > REC_HIGH or (avg < REC_LOW and avg > 0.0):
		return clampf(cur * sqrt((REC_HIGH + REC_LOW) * 0.5 / avg), minf(from, want), minf(want, cur + 0.1))
	return cur

func fit_begin() -> void:
	_fit_ms = -1

## Lancement d'une session, écran encore couvert : à appeler à chaque image jusqu'à true. Mesure la vue de
## départ et règle l'échelle en un ou deux sauts, pour que la map soit fluide dès qu'elle apparaît.
func fit() -> bool:
	if _bench > -2 or not Settings.q.get("render_auto", true) or DisplayServer.get_name() == "headless" \
			or get_viewport().disable_3d or (SPLIT.live != null and SPLIT.live.active):
		return true
	if _fit_ms < 0:
		_fit_ms = Time.get_ticks_msec()
		_fit_i = 0
	_fit_i += 1
	if _fit_i <= FIT_SKIP:
		_fit_g = INF
		return false
	_fit_g = minf(_fit_g, _gpu_ms())
	if _fit_i < FIT_SKIP + FIT_N:
		return false
	var cur := get_viewport().scaling_3d_scale
	var nxt := cur if _fit_g <= 0.0 else fit_scale(cur, float(Settings.get_q("render_scale")), _fit_g)
	if is_equal_approx(nxt, cur):
		return true
	_set_scale(nxt)
	_fit_i = 0
	return Time.get_ticks_msec() - _fit_ms > FIT_MAX_MS

func _rs_reset() -> void:
	_rs_t = 0.0
	_rs_g = 0.0
	_rs_n = 0
	_rs_over = 0

## Résolution dynamique : moyenne GPU sur 1 s, pas lents et hystérésis (pas de va-et-vient).
func _auto_scale(delta: float, g: float) -> void:
	if hold:
		if get_viewport().scaling_3d_scale < 0.99:
			_apply_scale(1.0)   # un réglage réappliqué pendant la prise l'a baissée
		_rs_reset()
		return
	var vp := get_viewport()
	var want: float = float(Settings.get_q("render_scale"))
	if not Settings.q.get("render_auto", true) or DisplayServer.get_name() == "headless":
		_rs_max = want
		return
	if not is_equal_approx(want, _rs_max):
		# le joueur a changé l'échelle (ou main l'a réappliquée) : on repart de son réglage
		_rs_max = want
		_rs_reset()
		return
	if ScreenTransition.holding():
		_rs_reset()   # lancement à couvert : fit() s'en charge
		return
	if g <= 0.0:
		return
	# menus et pause : 3D coupée, le temps GPU ne dit rien de la charge du jeu, on garde l'échelle trouvée
	if vp.disable_3d and (SPLIT.live == null or not SPLIT.live.active):
		_rs_reset()
		if _rs_dirty:
			_rs_dirty = false
			_found_save()
		return
	_rs_t += delta
	_rs_g += g
	_rs_n += 1
	if _rs_t < (REC_EVERY if _rec_from > 0.0 else 1.0):
		return
	var avg := _rs_g / _rs_n
	_rs_t = 0.0
	_rs_g = 0.0
	_rs_n = 0
	var cur := vp.scaling_3d_scale
	if _rec_from > 0.0:
		var r := rec_scale(cur, _rec_from, want, avg)
		if absf(r - cur) > 0.01:
			_apply_scale(r)
		return
	_rs_over = _rs_over + 1 if avg > GPU_45 else 0
	var nxt := next_scale(cur, want, avg, _rs_over, vp.get_visible_rect().size.y)
	if nxt < cur:
		_rs_over = 0
	if not is_equal_approx(nxt, cur):
		_set_scale(nxt)

## Échelle de rendu suivante. avg : temps GPU moyen (ms) ; over : secondes d'affilée au-dessus de GPU_45 ;
## lines : hauteur de l'écran en pixels.
static func next_scale(cur: float, want: float, avg: float, over: int, lines: float) -> float:
	var lo := minf(RS_MIN, want)
	if avg > GPU_HIGH and cur > lo + 0.001:
		if avg > GPU_FAR:
			return clampf(cur * sqrt((GPU_HIGH - 1.0) / avg), lo, cur - RS_DOWN if cur - RS_DOWN > lo else lo)
		return maxf(lo, cur - RS_DOWN)
	if over >= RS_SOS_WAIT:
		var h := maxf(lines, 1.0)
		var f45 := minf(lo, clampf(RS_45_LINES / h, 0.39, RS_MIN))
		if avg > GPU_SOS:
			var sos := minf(lo, clampf(RS_SOS_LINES / h, 0.33, 0.5))
			return minf(cur, maxf(sos, maxf(cur * sqrt((GPU_HIGH - 1.0) / avg), cur - RS_DOWN * 2.0)))
		if cur > f45 + 0.001:
			return maxf(f45, cur - RS_UP * 2.0)
	if cur < lo - 0.001:
		# sous le plancher normal : on remonte dès que l'échelle visée tient dans le budget
		var up := minf(lo, cur + RS_UP * 2.0)
		if avg * (up * up) / (cur * cur) < GPU_HIGH - 0.5:
			return up
	elif avg < GPU_LOW and cur < want - 0.001:
		return minf(want, cur + RS_UP)
	return cur

## Mesure fine : tranches alternées avec / sans le même effet.
var _fine := -1            # -1 : pas de mesure fine ; sinon indice dans FINE_KEYS
var _fine_on := true
var _fine_t: Array[float] = []   # temps GPU moyen de chaque tranche : avec, sans, avec, sans...

func _fine_start() -> void:
	_saved = Settings.q.get(FINE_KEYS[_fine], true)
	_fine_t.clear()
	_fine_set(true)

func _fine_set(on: bool) -> void:
	_fine_on = on
	Settings.q[FINE_KEYS[_fine]] = on
	Settings.changed.emit(FINE_KEYS[_fine])
	_bt = 0.0
	_bacc = 0.0
	_bn = 0

func _fine_tick(delta: float, g: float) -> void:
	_bt += delta
	if _bt > 0.4:
		_bacc += g
		_bn += 1
	if _bt < FINE_S:
		return
	_fine_t.append(_bacc / maxf(_bn, 1))
	if _fine_t.size() < FINE_N * 2:
		_fine_set(not _fine_on)
		return
	var key: String = FINE_KEYS[_fine]
	_append(["cout fin %-14s %s [reglage etait %s]" % [key, fine_text(_fine_t), str(_saved)]])
	Settings.q[key] = _saved
	Settings.changed.emit(key)
	_fine += 1
	if _fine < FINE_KEYS.size():
		_fine_start()
	else:
		_fine = -1
		_bench = -2

## Médiane et étendue des écarts « avec - sans » (ms) : chaque tranche contre la moyenne de ses deux voisines, ce qui
## annule une scène qui s'alourdit ou s'allège peu à peu.
static func fine_text(t: Array[float]) -> String:
	var d: Array[float] = []
	for i in range(1, t.size() - 1):
		var e := t[i] - (t[i - 1] + t[i + 1]) * 0.5
		d.append(e if i % 2 == 0 else -e)
	d.sort()
	var n := d.size()
	return "%+.2f ms (milieu des mesures : %+.2f a %+.2f, %d ecarts)" % [(d[(n - 1) / 2] + d[n / 2]) * 0.5, d[n / 4], d[n - 1 - n / 4], n]

func _bench_tick(delta: float, g: float) -> void:
	var vpb := get_viewport()
	if not is_equal_approx(vpb.scaling_3d_scale, _bscale):
		vpb.scaling_3d_scale = _bscale
		vpb.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if _bscale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	if _fine >= 0:
		_fine_tick(delta, g)
		return
	_bt += delta
	if _bt > 0.8:
		_bacc += g
		_bn += 1
	if _bt < 2.0:
		return
	var avg := _bacc / maxf(_bn, 1)
	if _bench == -1:
		_base = avg
		_lines.append("reference gpu %.1f ms (rendu x%.2f)" % [avg, get_viewport().scaling_3d_scale])
	else:
		var k: String = BENCH_KEYS[_bench]
		_lines.append("sans %-18s gpu %.1f ms (gain %.1f) [reglage etait %s]" % [k, avg, _base - avg, str(_saved)])
		Settings.q[k] = _saved
		Settings.changed.emit(k)
	_bench += 1
	if _bench >= BENCH_KEYS.size():
		_append(_lines)
		_lines.clear()
		_fine = 0
		_fine_start()
		return
	var key: String = BENCH_KEYS[_bench]
	_saved = Settings.q.get(key, true)
	if _saved is int:
		Settings.q[key] = 0
	else:
		Settings.q[key] = false
	Settings.changed.emit(key)
	_bt = 0.0
	_bacc = 0.0
	_bn = 0

func _append(lines) -> void:
	var f := FileAccess.open(_path, FileAccess.READ_WRITE)
	if f == null:
		return
	if f.get_length() > LOG_MAX:
		f = _trim(f)
		if f == null:
			return
	f.seek_end()
	for l in lines:
		f.store_line(l)

## Longue partie : le milieu du journal est coupé, le début et les dernières minutes restent.
func _trim(f: FileAccess) -> FileAccess:
	var head := f.get_buffer(LOG_HEAD)
	f.seek(f.get_length() - LOG_TAIL)
	var tail := f.get_buffer(LOG_TAIL)
	f.close()
	var w := FileAccess.open(_path, FileAccess.WRITE)
	if w == null:
		return null
	# coupé à des fins de ligne, jamais au milieu d'une lettre accentuée
	w.store_buffer(head.slice(0, head.rfind(10) + 1))
	w.store_line("# ... milieu de la partie coupé ...")
	w.store_buffer(tail.slice(tail.find(10) + 1))
	return w
