extends Node
## Capture du classement Vitesse : xvfb-run godot --path . res://tools/speed_board_shot.tscn -- <png>
var main: Node
var _t := 0.0
var _go := false
var _done := false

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
		return
	_t += delta
	var c: AiCrowd = main.crowd
	if _t > 2.0:
		var vals := [31.4, 29.8, 33.1, 27.5, 30.2, 28.9]
		var j := 0
		for i in c._active:
			c.mem[i].best = vals[j % vals.size()]
			c.mem[i].runs = 1
			j += 1
		c._spd_pl_best = 30.6
		c._spd_pl_runs = 2
	if _t > 4.0 and not _done:
		_done = true
		await RenderingServer.frame_post_draw
		var args := OS.get_cmdline_user_args()
		var out: String = args[0] if args.size() > 0 else "/tmp/speed_board.png"
		get_viewport().get_texture().get_image().save_png(out)
		print("SHOT ", out, " ", c.speed_ranking())
		get_tree().quit()
