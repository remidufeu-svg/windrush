extends Node
## Rochers de Port Gwen : obstacles (grille props.obstacles_near) et ressac (rock_surf).
##   godot --path . res://tools/rock_probe.tscn -- [porz_gwenn|hookoka|dakala]
var main: Node
var _t := 0.0
var _done := false
var _amp := {}

func _ready() -> void:
	var id := "porz_gwenn"
	for a in OS.get_cmdline_user_args():
		id = a
	Terrain._set_id(id)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built or _done:
		return
	_t += delta
	var rs = main.rock_surf
	if _t < 0.5:
		return
	var waves = main.waves
	var t: float = main.time_s
	# amplitude max de vague sur chaque rocher pendant 6 s
	var rocks: Array = rs._rocks
	var step := maxi(1, rocks.size() / 400)
	for i in range(0, rocks.size(), step):
		var r: Vector4 = rocks[i]
		var a0: float = waves.phase_of(0, r.x, r.y, t).z
		var a2: float = waves.phase_of(2, r.x, r.y, t).z
		_amp[i] = maxf(_amp.get(i, 0.0), maxf(a0, a2))
	if _t < 6.0:
		return
	_done = true
	var obs: Array = main.props.obstacles
	var nr := 0
	for o in obs:
		if o.size() >= 5 and str(o[4]) == "Dans les rochers !":
			nr += 1
	# la grille retrouve chaque obstacle à sa position
	var miss := 0
	var t0 := Time.get_ticks_usec()
	for o in obs:
		var a: Vector2 = o[0]
		if not main.props.obstacles_near(a.x, a.y).has(o):
			miss += 1
	var t1 := Time.get_ticks_usec()
	var tot := 0
	for k in 1000:
		tot += main.props.obstacles_near(randf_range(-2000, 2000), randf_range(-2500, 500)).size()
	var t2 := Time.get_ticks_usec()
	var hit := 0
	for i in _amp:
		if _amp[i] > 0.18:
			hit += 1
	print("MAP ", Terrain.map_id, " obstacles ", obs.size(), " (rochers ", nr, ") grille manque ", miss, " build+check ", (t1 - t0) / 1000.0, " ms, 1000 requêtes ", (t2 - t1) / 1000.0, " ms, moy ", tot / 1000.0, " par case")
	print("RESSAC rochers ", rocks.size(), " testés ", _amp.size(), " avec vague > 0.18 m : ", hit, " meteo ", Settings.q.get("meteo", -1))
	get_tree().quit()
