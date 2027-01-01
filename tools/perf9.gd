extends Node
## Banc de perf WINDCHASERS : mode libre, 9 IA, graphismes élevés, fenêtre en grand.
##   godot --path . --windowed --resolution 2560x1600 res://tools/perf9.tscn [-- out=nom.txt]
## Écrit perf9_result.txt (res:// en éditeur, sinon user://). Ne touche pas aux réglages enregistrés.

const WARM := 20.0
const BASE := 30.0
const STEP := 8.0
const SKIP := 1.5          # s ignorées au début de chaque test (le réglage se pose)

var main: Node
var _out := "perf9_result.txt"
var _t := 0.0
var _started := false
var _pilot: AiPilot
var _lines := PackedStringArray()
var _plan: Array = []      # [{name, kind, key}]
var _idx := -1
var _phase := "init"       # init | warm | test | done
var _win_t := 0.0
var _last_us := 0
var _fr := PackedFloat32Array()
var _gpu := 0.0
var _cpu := 0.0
var _tris := 0.0
var _draws := 0.0
var _ai_us := 0.0
var _n := 0
var _sect := {}
var _sect_prev := {}
var _saved = null
var _rs := 0.0
var _base := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.substr(4)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _w(s: String) -> void:
	print(s)
	_lines.append(s)

func _setup() -> void:
	# graphismes « élevé » en mémoire seulement (pas de save_cfg) ; échelle de rendu = celle du joueur
	var rs_user = Settings.q.get("render_scale", 0.8)
	var hi: Dictionary = Settings.GFX_PRESETS[3]
	for k in hi:
		Settings.q[k] = hi[k]
	Settings.q["render_scale"] = rs_user
	Settings.q["render_auto"] = true
	Settings.q["gfx_preset"] = 3
	Settings.q["vsync"] = false
	Settings.q["fullscreen"] = false
	Settings.q["ai_free"] = true
	Settings.q["ai_n"] = 9
	Settings.changed.emit("all")
	main.menu.hide_all()
	main.start_free(4)
	_pilot = AiPilot.new()
	_pilot.setup(main.player, main, 11)
	_pilot.style = "free"
	_pilot.skill = 0.8
	_pilot.configure()
	main.player.ai = _pilot
	_plan.append({"name": "REFERENCE", "kind": "ref", "dur": BASE})
	for k in PerfLog.BENCH_KEYS:
		_plan.append({"name": "sans " + k, "kind": "key", "key": k, "dur": STEP})
	_plan.append({"name": "REFERENCE finale (derive)", "kind": "ref", "dur": STEP})
	_plan.append({"name": "9 IA masquees (crowd.visible=false, CPU IA tourne)", "kind": "hide", "dur": STEP})
	_plan.append({"name": "0 IA (crowd.stop)", "kind": "nocrowd", "dur": STEP})
	_phase = "warm"
	_t = 0.0
	_w("# perf9 %s | %s | %s" % [Time.get_datetime_string_from_system(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	_w("# CPU %s (%d fils) | debug_build %s | editor %s | threads rendu %s" % [OS.get_processor_name(), OS.get_processor_count(), OS.is_debug_build(), OS.has_feature("editor"), str(ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1))])
	_w("# fenetre %s | viewport %s | ecran %s | mode fenetre %d" % [str(DisplayServer.window_get_size()), str(get_viewport().get_visible_rect().size), str(DisplayServer.screen_get_size()), DisplayServer.window_get_mode()])
	_w("# preset eleve, render_scale utilisateur %.2f, render_auto vrai, vsync coupe, ai_n 9 | vent %.0f nds" % [rs_user, Settings.wind_kts])
	_w("# chauffe %.0f s, ref %.0f s, tests %.0f s (premieres %.1f s ignorees)" % [WARM, BASE, STEP, SKIP])

func _drive(dt: float) -> void:
	var pl: Windsurfer = main.player
	var fw := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var wd := Settings.wind_to_dir()
	var side := Vector2(-wd.y, wd.x)
	var p := Vector2(pl.pos.x, pl.pos.z)
	# but : 400 m de travers au vent, dans le sens où l'on va déjà (bords de reaching)
	var s := 1.0 if fw.dot(side) >= 0.0 else -1.0
	_pilot.set_goal(p + side * s * 400.0)
	_pilot.update(dt)

func _reset_win() -> void:
	_fr = PackedFloat32Array()
	_gpu = 0.0
	_cpu = 0.0
	_tris = 0.0
	_draws = 0.0
	_ai_us = 0.0
	_n = 0
	_sect = {}
	_win_t = 0.0

func _begin_test(i: int) -> void:
	_idx = i
	var d: Dictionary = _plan[i]
	match d.kind:
		"key":
			var k: String = d.key
			_saved = Settings.q.get(k, true)
			Settings.q[k] = 0 if _saved is int else false
			Settings.changed.emit(k)
		"hide":
			main.crowd.visible = false
		"nocrowd":
			main.crowd.stop()
	_reset_win()
	_phase = "test"
	_sect_prev = PerfLog.sect.duplicate()

func _end_test() -> void:
	var d: Dictionary = _plan[_idx]
	var n := maxi(_n, 1)
	var sorted := _fr.duplicate()
	sorted.sort()
	var tot := 0.0
	for v in _fr:
		tot += v
	var avg_ms := tot / maxf(_fr.size(), 1) * 1000.0
	var p95 := 0.0
	var worst := 0.0
	if sorted.size() > 0:
		p95 = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))] * 1000.0
		worst = sorted[sorted.size() - 1] * 1000.0
	var parts := PackedStringArray()
	var ks: Array = _sect.keys()
	ks.sort_custom(func(a, b): return _sect[a] > _sect[b])
	for k in ks:
		parts.append("%s %.2f" % [k, _sect[k] / 1000.0 / n])
	var res := {"fps": 1000.0 / maxf(avg_ms, 0.001), "img": avg_ms, "p95": p95, "worst": worst, "gpu": _gpu / n, "cpu": _cpu / n,
		"tris": _tris / n, "draws": _draws / n, "ai": _ai_us / n / 1000.0}
	var gain := ""
	if d.kind == "ref" and _idx == 0:
		_base = res
	elif not _base.is_empty():
		gain = " | gain gpu %+.2f img %+.2f" % [_base.gpu - res.gpu, _base.img - res.img]
	_w("%-52s fps %6.1f | img %.2f ms (p95 %.1f, max %.1f) | gpu %.2f | cpu %.2f | IA tick %.2f | tris %.0f | draws %.0f | rendu x%.2f%s" % [
		d.name, res.fps, res.img, res.p95, res.worst, res.gpu, res.cpu, res.ai, res.tris, res.draws, _rs, gain])
	_w("    scripts ms/img: " + " ".join(parts))
	# restauration
	match d.kind:
		"key":
			Settings.q[d.key] = _saved
			Settings.changed.emit(d.key)
		"hide":
			main.crowd.visible = true
		"nocrowd":
			main.crowd.start_free()

func _finish() -> void:
	_phase = "done"
	var path := "res://" + _out if OS.has_feature("editor") else "user://" + _out
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		path = "user://" + _out
		f = FileAccess.open(path, FileAccess.WRITE)
	if f:
		for l in _lines:
			f.store_line(l)
		f.close()
	print("ecrit : ", ProjectSettings.globalize_path(path))
	get_tree().quit()

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if not _started:
		if _t < 0.5:
			return
		_started = true
		_setup()
		return
	if _pilot != null:
		_drive(minf(delta, 0.05))
	_rs = get_viewport().scaling_3d_scale
	match _phase:
		"warm":
			if _t > WARM:
				_w("# chauffe finie (%.0f s) : rendu x%.2f" % [WARM, _rs])
				_begin_test(0)
		"test":
			_win_t += delta
			# sections PerfLog : delta par image (PerfLog les remet à zéro toutes les 2 s)
			if _win_t > SKIP:
				_fr.append(delta)
				_n += 1
				_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
				_cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				_tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				_ai_us += main.crowd.last_us
				for k in PerfLog.sect:
					var cur: int = PerfLog.sect[k]
					var prev: int = _sect_prev.get(k, 0)
					_sect[k] = int(_sect.get(k, 0)) + (cur - prev if cur >= prev else cur)
			_sect_prev = PerfLog.sect.duplicate()
			if _win_t >= float(_plan[_idx].dur):
				_end_test()
				if _idx + 1 >= _plan.size():
					_finish()
				else:
					_begin_test(_idx + 1)
