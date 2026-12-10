class_name PerfLog
extends Node
## Journal de performances : toutes les 2 s, une ligne (fps, temps CPU, temps GPU, triangles,
## appels de dessin) dans perf_log.txt à la racine du projet (lancé depuis l'éditeur).
## F9 : banc d'essai, coupe chaque réglage graphique tour à tour et note le gain de temps GPU.

const EVERY := 2.0
const BENCH_KEYS := ["shadows", "ocean_detail", "ocean_foam", "ocean_sss", "ocean_micro", "ocean_refraction",
	"ocean_caustics", "gust_patches", "shore_waves", "clouds", "fog", "glow", "grading", "grain", "chromatic",
	"sun_rays", "speed_lines", "wake", "rider", "props", "weather_fx", "droplets"]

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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = "res://perf_log.txt" if OS.has_feature("editor") else "user://perf_log.txt"
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_line("# %s | %s | %s | ecran %s" % [Time.get_datetime_string_from_system(), RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_api_version(), str(DisplayServer.screen_get_size())])

func _gpu_ms() -> float:
	var vp := get_viewport().get_viewport_rid()
	return RenderingServer.viewport_get_measured_render_time_gpu(vp)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F9 and _bench == -2:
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
	_t += delta
	_gpu += g
	_cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_n += 1
	if _t < EVERY:
		return
	var vp := get_viewport()
	var line := "fps %d | cpu %.1f ms | gpu %.1f ms | tris %d | draws %d | rendu %s x%.2f" % [
		Engine.get_frames_per_second(), _cpu / _n, _gpu / _n,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		str(vp.get_visible_rect().size), vp.scaling_3d_scale]
	_append([line])
	_t = 0.0
	_gpu = 0.0
	_cpu = 0.0
	_n = 0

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
		_lines.append("reference gpu %.1f ms" % avg)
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
	Settings.q[key] = 0 if _saved is int else false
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
