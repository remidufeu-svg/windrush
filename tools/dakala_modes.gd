extends Node
## Dakala en jeu : Storm, régate, carte. godot --path . res://tools/dakala_modes.tscn
var main: Node
var _t := 0.0
var _step := -1
var STEPS := ["storm", "race"]

func _ready() -> void:
	if OS.get_cmdline_user_args().has("map"):
		STEPS = ["map"]
	Terrain._set_id("hookoka" if OS.get_cmdline_user_args().has("hookoka") else "dakala")
	if OS.get_cmdline_user_args().has("hookoka") and not OS.get_cmdline_user_args().has("map"):
		STEPS = ["storm", "race", "free"]
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var dir := ProjectSettings.globalize_path("res://shots/dakala_modes")
	if _step < 0:
		DirAccess.make_dir_recursive_absolute(dir)
		main._shot_mode = STEPS[0] != "map"
		_step = 0
		_start()
		return
	_t += delta
	if main.menu.visible:
		main.menu.hide_all()
	if _t > 7.0:
		get_viewport().get_texture().get_image().save_png(dir.path_join("%d_%s.png" % [_step, STEPS[_step]]))
		var p: Vector3 = main.player.global_position
		print("SHOT ", STEPS[_step], " joueur=", p, " fond=", main.terrain.depth_at(p.x, p.z))
		if STEPS[_step] == "race":
			var bs := []
			for b in main.race.get("buoys") if main.race.get("buoys") != null else []:
				bs.append(b)
			print("  parcours ", main.race.get("PREFER"), " ", main.race.get("BAY_MIN"), " ", main.race.get("BAY_MAX"))
		_step += 1
		_t = 0.0
		if _step >= STEPS.size():
			get_tree().quit()
			return
		_start()

func _start() -> void:
	match STEPS[_step]:
		"storm":
			main.start_storm()
		"race":
			main.forecast.visible = false
			main.start_race()
		"map":
			main._open_forecast()
		"free":
			main.forecast.close() if main.forecast.has_method("close") else null
			main.forecast.visible = false
			main.start_free(5)
	main.paused = false
