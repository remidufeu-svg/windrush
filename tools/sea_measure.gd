extends Node
var main: Node
var _st := 0
var _t := 0.0
func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
func _hs(label: String, x0: float, z0: float) -> void:
	var w: WaveField = main.waves
	var mx := -99.0
	var mn := 99.0
	for i in 400:
		var s: Vector4 = w.sample(x0 + (i % 20) * 3.0, z0 + (i / 20) * 3.0, main.time_s)
		mx = maxf(mx, s.x)
		mn = minf(mn, s.x)
	print("MESURE %s : creux-crête %.2f m (prof %.1f)" % [label, mx - mn, w._depth(x0, z0)])
func _process(d: float) -> void:
	if main == null or not main.built:
		return
	_t += d
	match _st:
		0:
			main.start_storm()
			_t = 0.0
			_st = 1
		1:
			if _t > 2.0:
				var p: Vector3 = main.player.pos
				_hs("storm spawn", p.x, p.z)
				_hs("storm large", 0.0, -600.0)
				get_tree().quit()
		2:
			if _t > 2.0:
				var p: Vector3 = main.player.pos
				_hs("vague spawn", p.x, p.z)
				main._to_menu_now()
				main.start_discipline("freestyle")
				_t = 0.0
				_st = 3
		3:
			if _t > 2.0:
				var p: Vector3 = main.player.pos
				_hs("freestyle spawn", p.x, p.z)
				get_tree().quit()
