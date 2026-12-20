extends Node
## Banc GPU automatique : jeu libre avec IA aux réglages utilisateur, 60 s de chauffe, puis banc PerfLog (Ctrl+L).
##   godot --path . res://tools/perf_auto.tscn

var main: Node
var _perf: Node
var _t := 0.0
var _phase := 0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _find_perf() -> Node:
	for c in main.get_children():
		var s: Script = c.get_script()
		if s and s.resource_path.ends_with("perf_log.gd"):
			return c
	return null

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	match _phase:
		0:
			if _t > 1.0:
				main.menu.hide_all()
				main.start_free()
				_perf = _find_perf()
				print("perf_auto: partie libre lancee, perf_log=", _perf != null)
				_phase = 1
				_t = 0.0
		1:
			if _t > 60.0:
				var ev := InputEventKey.new()
				ev.physical_keycode = KEY_L
				ev.keycode = KEY_L
				ev.ctrl_pressed = true
				ev.pressed = true
				Input.parse_input_event(ev)
				print("perf_auto: banc declenche")
				_phase = 2
				_t = 0.0
		2:
			if _t > 3.0 and _perf and _perf._bench == -2:
				print("perf_auto: banc termine")
				get_tree().quit()
			elif _t > 300.0:
				print("perf_auto: delai depasse")
				get_tree().quit()
