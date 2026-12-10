extends Node
## IA dans le couloir de vitesse (headless) : godot --headless --fixed-fps 30 --path . res://tools/speed_ai_test.tscn
var main: Node
var _t := 0.0
var _go := false
var _next := 5.0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	if not _go:
		Settings.q["ai_race"] = 2
		main.start_discipline("speed")
		_go = true
		print("SPD start mode=", main.crowd.mode, " n=", main.crowd._active)
		return
	_t += delta
	if _t >= _next:
		_next += 10.0
		var sr: SpeedRun = main.disc.speed
		var c: AiCrowd = main.crowd
		var line := "SPD t=%d" % int(_t)
		for i in c._active:
			var w: Windsurfer = c.riders[i]
			var l := sr.local(w.pos)
			line += "  [%s %s u=%d y=%d v=%.1f %s best=%.1f]" % [c.pilots[i].nick, c.mem[i].phase, int(l.x), int(l.y), w.vh.length(), w.state_name(), float(c.mem[i].best)]
		print(line)
	if _t > 240.0:
		print("SPD ranking ", main.crowd.speed_ranking())
		get_tree().quit()
