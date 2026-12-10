extends Node
## Vue du dessus des trois formats de course : godot --path . res://tools/race_shots.tscn
## Captures dans shots_race/.
var main: Node
var _t := 0.0
var _i := 0
const FMTS := ["classic", "downwind", "fig8"]

func _ready() -> void:
	process_priority = 100
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(d: float) -> void:
	if main == null or not main.built:
		return
	if _i >= FMTS.size():
		get_tree().quit()
		return
	if _t == 0.0:
		main.menu.race_format = FMTS[_i]
		main.start_race()
		var r = main.race
		print("FORMAT ", FMTS[_i], " start=", r.start_c, " finish=", r.finish_c, " marks=", r.gybe_marks, " kinds=", r.mark_kinds, " len=", r.course_len, " key=", r._course_key())
	_t += d
	var r = main.race
	var c: Vector2 = r.start_c
	for m in r.gybe_marks:
		c += m
	c /= float(r.gybe_marks.size() + 1)
	var cam: Camera3D = main.camera
	cam.global_position = Vector3(c.x, 520.0, c.y + 1.0)
	cam.look_at(Vector3(c.x, 0.0, c.y), Vector3(0, 0, -1))
	cam.fov = 60.0
	if _t > 2.0:
		var dir := ProjectSettings.globalize_path("res://shots_race")
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("course_%s.png" % FMTS[_i]))
		print("CAPTURE ", FMTS[_i])
		_i += 1
		_t = 0.0
