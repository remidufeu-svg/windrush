extends Node
## Captures des figures freestyle (SPOCK, VULCAN, CULO, FLAKA) à plusieurs instants :
##   godot --path . --resolution 640x400 res://tools/trick_shots.tscn
##   -> shots_tricks/<figure>_<k>.png (caméra de côté fixe)

const MOVES := ["spock", "vulcan", "culo", "flaka"]
const KS := [0.08, 0.22, 0.36, 0.5, 0.64, 0.78, 0.92]

var main: Node
var cam: Camera3D
var _t := 0.0
var _mi := 0
var _ki := -1
var _frames := 0
var _origin := Vector3.ZERO
var _yaw := 0.0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if _t < 2.0:
		return
	if main.disc == null or main.disc.id != "freestyle":
		main.start_discipline("freestyle")
		_t = 0.0
		return
	if _t < 7.0:
		return
	var p = main.player
	var fs: FreestyleContest = main.disc.freestyle
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 50.0
		add_child(cam)
		cam.make_current()
		main.hud.visible = false
	if _ki < 0:
		_ki = 0
		_frames = 0
		_origin = p.pos
		_yaw = p.yaw
	# planche tenue sur place, vitesse fictive pour la figure
	var fw := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	p.vf = 12.0
	p.vh = fw * 12.0
	fs.move = MOVES[_mi]
	fs._mdir = 1.0
	fs.mt = KS[_ki]
	fs._press_k = 0.7
	var side := Vector3(cos(_yaw), 0, -sin(_yaw))
	cam.global_position = p.pos + side * 7.0 + Vector3(0, 1.4, 0)
	cam.look_at(p.pos + Vector3(0, 1.6, 0))
	_frames += 1
	if _frames >= 4:
		var dir := ProjectSettings.globalize_path("res://shots_tricks")
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%d.png" % [MOVES[_mi], _ki]))
		print("CAPTURE ", MOVES[_mi], " ", _ki, " dy=", p.global_position.y - p.pos.y, " rot=", p.rotation)
		_frames = 0
		_ki += 1
		if _ki >= KS.size():
			_ki = 0
			_mi += 1
			if _mi >= MOVES.size():
				fs.move = ""
				get_tree().quit()
