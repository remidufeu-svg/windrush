extends Node
## Test du système d'énergie (scripts/player/energy.gd) :
##   godot --headless --path . res://tools/energy_test.tscn -- test
##   godot --path . --resolution 1600x900 res://tools/energy_test.tscn -- shots   (captures shots_energy/)

var main: Node
var _t := 0.0
var _step := 0
var _mode := "test"
var _ok := 0
var _ko := 0
var _v0 := 0.0

func _ready() -> void:
	if OS.get_cmdline_user_args().has("shots"):
		_mode = "shots"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _check(cond: bool, what: String) -> void:
	if cond:
		_ok += 1
		print("OK   ", what)
	else:
		_ko += 1
		print("FAIL ", what)

func _shot(n: String) -> void:
	var dir := ProjectSettings.globalize_path("res://shots_energy")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("CAPTURE ", n)

func _next() -> void:
	_t = 0.0
	_step += 1

func _fast(v: float = 9.0) -> void:
	var p = main.player
	var fw := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	p.vf = v
	p.vh = fw * v

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	var p = main.player
	var e: Energy = p.energy if p != null else null
	match _step:
		0:
			if _t > 1.0:
				main.start_free(3)
				_next()
		1:
			if _t > (8.0 if _mode == "shots" else 1.5):
				_check(e.on, "énergie active en mode libre")
				_check(is_equal_approx(e.value, 1.0), "énergie pleine au départ")
				p.state = Windsurfer.S.SAILING
				_fast(4.0)
				_v0 = p.vf
				Input.action_press("pomper")
				_next()
		2:
			Input.action_release("pomper")
			if _t > (0.06 if _mode == "shots" else 0.2):
				_check(e.value < 1.0 and e.value > 0.9, "pompage coûte de l'énergie (%.3f)" % e.value)
				_check(e.pump_t < 0.5, "touche de pompage signalée au HUD")
				if _mode == "shots":
					_shot("1_pompage")
				_next()
		3:
			# chute : coût et pas de recharge immédiate
			var before := e.value
			p._fall("catapult", "test")
			_check(e.value <= before - Energy.CATAPULT_COST + 0.001, "chute coûte de l'énergie (%.3f -> %.3f)" % [before, e.value])
			_next()
		4:
			if _t > 3.5:
				# R : coût
				var before := e.value
				Input.action_press("recommencer")   # R se maintient ~0,9 s
				_v0 = before
				_next()
		5:
			if _t > 1.4:
				Input.action_release("recommencer")
				_check(e.value < _v0, "R coûte de l'énergie (%.3f -> %.3f)" % [_v0, e.value])
				# vide : à bout de souffle
				e.spend(1.0)
				_next()
		6:
			if _t > 0.3:
				_check(e.exhausted, "énergie vide -> à bout de souffle")
				_check(is_equal_approx(e.pump_k(), 0.3), "pompage affaibli à vide")
				if _mode == "shots":
					_shot("2_vide")
				_v0 = e.value
				_next()
		7:
			p.state = Windsurfer.S.SAILING
			_fast(6.0)
			if _t > 3.0:
				_check(e.value > _v0 + 0.05, "recharge naturelle (%.3f -> %.3f)" % [_v0, e.value])
				var before := e.value
				p._award(800, "TEST", "trick", true)
				_check(e.value > before, "figure stylée -> gain d'énergie")
				if _mode == "shots":
					_shot("3_recharge")
				_next()
		8:
			# freestyle : coût de figure et refus à vide
			main.start_discipline("freestyle")
			_next()
		9:
			if _t > 1.5:
				_check(e.on and is_equal_approx(e.value, 1.0), "freestyle : énergie active et pleine")
				p.state = Windsurfer.S.SAILING
				_fast(5.0)
				p.on_water = true
				var fs: FreestyleContest = main.disc.freestyle
				fs._try_start(p)
				_check(fs.move != "" and e.value < 1.0 - Energy.MOVE_COST + 0.01, "figure au sol coûte %.2f" % (1.0 - e.value))
				fs.move = ""
				e.spend(1.0)
				fs._try_start(p)
				_check(fs.move == "", "à bout de souffle : figure refusée")
				_next()
		10:
			main.start_race()
			_next()
		11:
			if _t > 1.0:
				_check(not e.on and is_equal_approx(e.value, 1.0), "course : énergie désactivée")
				_next()
		12:
			main.start_discipline("speed")
			_next()
		13:
			if _t > 1.0:
				_check(not e.on, "vitesse : énergie désactivée")
				print("RESULTAT ", _ok, " ok, ", _ko, " échecs")
				get_tree().quit(1 if _ko > 0 else 0)
