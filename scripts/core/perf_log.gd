class_name PerfLog
extends Node
## Journal de performances : toutes les 2 s, une ligne (fps, temps par image, CPU, GPU, temps des
## scripts par bloc, triangles, appels de dessin) dans perf_log.txt à la racine du projet
## (lancé depuis l'éditeur ; sinon user://perf_log.txt).
## F9 ou Ctrl+L (portable sans Fn) : banc d'essai, coupe chaque réglage graphique tour à tour et note le gain de temps GPU.
## Résolution dynamique (Settings.q "render_auto", vrai par défaut) : si le GPU dépasse le budget
## de 60 images/s, l'échelle de rendu 3D descend par petits pas (jusqu'à RS_MIN, plus bas si le jeu rame encore), puis remonte
## vers le réglage "render_scale" dès qu'il y a de la marge.

const EVERY := 2.0
const BENCH_KEYS := ["shadows", "ocean_detail", "ocean_foam", "ocean_sss", "ocean_micro", "ocean_refraction",
	"ocean_caustics", "gust_patches", "shore_waves", "clouds", "fog", "glow", "grading", "grain", "chromatic",
	"sun_rays", "speed_lines", "wake", "rider", "props", "weather_fx", "droplets",
	"ssao", "ocean_ssr", "msaa", "clouds_hq", "cloud_shadows", "volumetric_fog", "rig_reflect", "auto_exposure",
	"breakers_3d", "fxaa", "vignette", "embruns", "veg_trees", "veg_bush", "veg_mass", "rocks_coast", "rocks_detail"]
const SHOW_KEYS := ["gfx_preset", "render_scale", "render_auto", "ocean_detail", "ocean_ssr", "msaa", "fxaa", "taa", "shadows",
	"ssao", "volumetric_fog", "clouds_hq", "cloud_shadows", "rocks_detail", "photo_fx", "ai_n", "ai_free", "ai_race"]
# 20 déc. : cible 45 images/s (22 ms par image, ~3 ms de CPU hors GPU) : le GPU ne doit pas dépasser ~18 ms
const GPU_HIGH := 18.5     # ms : au-dessus, on baisse la résolution
const GPU_LOW := 15.0      # ms : en dessous, on remonte vers le réglage
const RS_MIN := 0.62       # 20 déc. : à 0,67 le GPU restait à 20,6 ms en ultra (IA + SSAO + MSAA + TAA) : plancher un peu plus bas pour tenir 45
const RS_DOWN := 0.06
const RS_UP := 0.015
# 26 déc. (PC faibles, écrans 4K) : si l'image reste sous ~33 images/s au plancher normal, on descend encore, jusqu'à
# RS_SOS_LINES lignes calculées. Un PC qui tient la cadence n'y arrive jamais.
const GPU_SOS := 27.0      # ms
const RS_SOS_WAIT := 3     # secondes d'affilée au-dessus de GPU_SOS avant chaque pas
const RS_SOS_LINES := 540.0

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
var _rs_sos := 0        # secondes d'affilée au-dessus de GPU_SOS
var _gpu_sp := 0.0
var _bscale := 1.0      # banc : échelle de rendu figée (main la remet au réglage à chaque changement, ce qui faussait les mesures)
const SPLIT := preload("res://scripts/game/split_screen.gd")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = "res://perf_log.txt" if OS.has_feature("editor") else "user://perf_log.txt"
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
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

func _process(delta: float) -> void:
	var g := _gpu_ms()
	if _bench > -2:
		_bench_tick(delta, g)
		return
	_auto_scale(delta, g)
	_t += delta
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
	var line := "fps %d | img %.1f ms | cpu %.1f ms | gpu %s | scripts %s | tris %d | draws %d | rendu %s x%.2f" % [
		Engine.get_frames_per_second(), _t * 1000.0 / _n, _cpu / _n, gtxt, " ".join(parts),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		str(vp.get_visible_rect().size), vp.scaling_3d_scale]
	_append([line])
	_t = 0.0
	_gpu = 0.0
	_gpu_sp = 0.0
	_cpu = 0.0
	_n = 0

## Résolution dynamique : moyenne GPU sur 1 s, pas lents et hystérésis (pas de va-et-vient).
func _auto_scale(delta: float, g: float) -> void:
	var vp := get_viewport()
	var want: float = float(Settings.get_q("render_scale"))
	if not Settings.q.get("render_auto", true) or DisplayServer.get_name() == "headless":
		_rs_max = want
		return
	if not is_equal_approx(want, _rs_max):
		# le joueur a changé l'échelle (ou main l'a réappliquée) : on repart de son réglage
		_rs_max = want
		_rs_t = 0.0
		_rs_g = 0.0
		_rs_n = 0
		_rs_sos = 0
		return
	if g <= 0.0:
		return
	# menus et pause : 3D coupée, le temps GPU ne dit rien de la charge du jeu, on garde l'échelle trouvée
	if vp.disable_3d and (SPLIT.live == null or not SPLIT.live.active):
		return
	_rs_t += delta
	_rs_g += g
	_rs_n += 1
	if _rs_t < 1.0:
		return
	var avg := _rs_g / _rs_n
	_rs_t = 0.0
	_rs_g = 0.0
	_rs_n = 0
	var cur := vp.scaling_3d_scale
	_rs_sos = _rs_sos + 1 if avg > GPU_SOS else 0
	var nxt := next_scale(cur, want, avg, _rs_sos, vp.get_visible_rect().size.y)
	if nxt < cur:
		_rs_sos = 0
	if not is_equal_approx(nxt, cur):
		vp.scaling_3d_scale = nxt
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if nxt < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR

## Échelle de rendu suivante. avg : temps GPU moyen (ms) ; sos : secondes d'affilée au-dessus de GPU_SOS ;
## lines : hauteur de l'écran en pixels.
static func next_scale(cur: float, want: float, avg: float, sos: int, lines: float) -> float:
	var lo := minf(RS_MIN, want)
	if avg > GPU_HIGH and cur > lo + 0.001:
		return maxf(lo, cur - RS_DOWN)
	if sos >= RS_SOS_WAIT:
		var floor_sos := minf(lo, clampf(RS_SOS_LINES / maxf(lines, 1.0), 0.33, 0.5))
		return maxf(floor_sos, cur - RS_DOWN)
	if avg < GPU_LOW and cur < want - 0.001:
		return minf(want, cur + RS_UP)
	return cur

func _bench_tick(delta: float, g: float) -> void:
	var vpb := get_viewport()
	if not is_equal_approx(vpb.scaling_3d_scale, _bscale):
		vpb.scaling_3d_scale = _bscale
		vpb.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if _bscale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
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
		_bench = -2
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
	if f.get_length() > 200000:
		return
	f.seek_end()
	for l in lines:
		f.store_line(l)
