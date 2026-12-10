extends Node
## Coût des IA : CPU (tick de la foule) et GPU (triangles, appels de dessin) avec et sans IA.
##   xvfb-run godot --fixed-fps 30 --path . --resolution 960x540 res://tools/ai_perf.tscn [-- spread]
## Les IA sont placées devant la caméra (10, 35, 80, 200, 450 m) puis on compare.

var main: Node
var _t := 0.0
var _phase := 0
var _acc := {}
var _n := 0
var _res := []
var _f := 0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _stage() -> void:
	var c: AiCrowd = main.crowd
	var pl: Windsurfer = main.player
	var fw := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var dists := [12.0, 35.0, 80.0, 200.0, 450.0]
	for i in c._active:
		var d: float = dists[i % dists.size()]
		var p := Vector2(pl.pos.x, pl.pos.z) + fw * (d + 8.0) + Vector2(-fw.y, fw.x) * (6.0 if i % 2 == 0 else -6.0)
		c._spawn(i, c._wet_point(p), fw)

func _sample() -> void:
	var rs := RenderingServer
	_acc.tris = float(_acc.get("tris", 0.0)) + rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_acc.draws = float(_acc.get("draws", 0.0)) + rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_acc.ai_us = float(_acc.get("ai_us", 0.0)) + main.crowd.last_us
	_acc.frame = float(_acc.get("frame", 0.0)) + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_n += 1

func _flush(label: String) -> void:
	print("%-12s tris %8.0f  draws %5.0f  tick IA %.2f ms  process %.1f ms" % [label, _acc.tris / _n, _acc.draws / _n, _acc.ai_us / _n / 1000.0, _acc.frame / _n])
	_acc = {}
	_n = 0

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	match _phase:
		0:
			if _t > 0.5:
				main.menu.hide_all()
				Settings.q["ai_count"] = 5
				Settings.q["ai_n"] = 5
				main.start_free(4)
				_phase = 1
				_t = 0.0
		1:
			if _t > 1.0:
				_stage()
				_phase = 2
				_t = 0.0
		2:
			_f += 1
			if _f > 15:
				_sample()
			if _f > 45:
				_f = 0
				_flush("avec IA")
				main.crowd.stop()
				_phase = 3
				_t = 0.0
		3:
			_f += 1
			if _f > 15:
				_sample()
			if _f > 45:
				_flush("sans IA")
				get_tree().quit()
