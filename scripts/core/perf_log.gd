class_name PerfLog
extends Node
## Journal de performances : toutes les 2 s, une ligne (fps, temps par image, CPU, GPU, temps des
## scripts par bloc, triangles, appels de dessin) dans perf_log.txt à la racine du projet
## (lancé depuis l'éditeur ; sinon user://perf_log.txt).
## F9 : banc d'essai, coupe chaque réglage graphique tour à tour et note le gain de temps GPU.
## Résolution dynamique (Settings.q "render_auto", vrai par défaut) : si le GPU dépasse le budget
## de 60 images/s, l'échelle de rendu 3D descend par petits pas (jusqu'à RS_MIN), puis remonte
## vers le réglage "render_scale" dès qu'il y a de la marge.

const EVERY := 2.0
const BENCH_KEYS := ["shadows", "ocean_detail", "ocean_foam", "ocean_sss", "ocean_micro", "ocean_refraction",
	"ocean_caustics", "gust_patches", "shore_waves", "clouds", "fog", "glow", "grading", "grain", "chromatic",
	"sun_rays", "speed_lines", "wake", "rider", "props", "weather_fx", "droplets"]
const GPU_HIGH := 15.0     # ms : au-dessus, on baisse la résolution (60 images/s = 16,7 ms)
const GPU_LOW := 11.5      # ms : en dessous, on remonte
const RS_MIN := 0.67
const RS_DOWN := 0.04
const RS_UP := 0.02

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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = "res://perf_log.txt" if OS.has_feature("editor") else "user://perf_log.txt"
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_line("# %s | %s | %s | ecran %s" % [Time.get_datetime_string_from_system(), RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_api_version(), str(DisplayServer.screen_get_size())])
		f.store_line("# processeur %s (%d fils) | debug %s | threads rendu %s | banc gdscript %.1f ms" % [OS.get_processor_name(), OS.get_processor_count(), OS.is_debug_build(), ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1), _cpu_bench()])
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

func _gpu_ms() -> float:
	var vp := get_viewport().get_viewport_rid()
	return RenderingServer.viewport_get_measured_render_time_gpu(vp)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_F9 and _bench == -2:
		_bench = -1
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
	var line := "fps %d | img %.1f ms | cpu %.1f ms | gpu %.1f ms | scripts %s | tris %d | draws %d | rendu %s x%.2f" % [
		Engine.get_frames_per_second(), _t * 1000.0 / _n, _cpu / _n, _gpu / _n, " ".join(parts),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		str(vp.get_visible_rect().size), vp.scaling_3d_scale]
	_append([line])
	_t = 0.0
	_gpu = 0.0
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
		return
	if g <= 0.0:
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
	var lo := minf(RS_MIN, want)
	var nxt := cur
	if avg > GPU_HIGH and cur > lo + 0.001:
		nxt = maxf(lo, cur - RS_DOWN)
	elif avg < GPU_LOW and cur < want - 0.001:
		nxt = minf(want, cur + RS_UP)
	if not is_equal_approx(nxt, cur):
		vp.scaling_3d_scale = nxt
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if nxt < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR

func _bench_tick(delta: float, g: float) -> void:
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
		_lines.append("sans %-18s gpu %.1f ms (gain %.1f)" % [k, avg, _base - avg])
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
