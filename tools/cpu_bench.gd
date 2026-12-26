extends Node
## Coût des scripts par image (temps CPU moyen de chaque bloc PerfLog et de chaque noeud), sans carte graphique :
##   godot --headless --fixed-fps 60 --path . res://tools/cpu_bench.tscn -- [ia=12] [meteo=7] [lieu=port|large|x,z] [sport=windsurf] [duree=20]
## pres=10 : deux adversaires tenus à 10 et 14 m devant le joueur (le cas le plus cher).
## Les noeuds sont mesurés en coupant leur _process tour à tour ; « reste » = moteur et scripts non chronométrés.

const PLACES := {"port": Vector2(952, 850), "large": Vector2(-510, -170)}

var main: Node
var opt := {"ia": "12", "meteo": "7", "lieu": "port", "sport": "windsurf", "duree": "20", "pres": "0"}
var _t := -1.0
var _n := 0
var _us := 0
var _acc := 0
var _sect := {}
var _phase := 0
var _nodes: Array = []
var _k := -1
var _base := 0.0
var _out: Array = []
var _batch := 0
var _last := 0
var _fr := PackedFloat32Array()      # durée de chaque image (ms)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	Terrain._set_id("bretagne")
	Settings.rider_kg_set = true
	Settings.q["ai_n"] = int(opt.ia)
	Settings.meteo_custom = true
	Settings.meteo = int(opt.meteo)
	process_priority = 1000
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _collect(n: Node) -> void:
	if n != self and n.get_script() != null and (n.has_method("_process") or n.has_method("_physics_process")) \
			and (n.is_processing() or n.is_physics_processing()):
		_nodes.append(n)
	for c in n.get_children():
		_collect(c)

func _process(dt: float) -> void:
	if main == null or not main.built:
		return
	if _t < 0.0:
		GameMenu.sport = str(opt.sport)
		main.start_free(int(opt.meteo))
		_t = 0.0
		return
	if ScreenTransition.holding():
		return
	_t += dt
	var pl: Windsurfer = main.player
	pl.dbg_easy = true
	if float(opt.pres) > 0.0:
		for i in mini(2, main.crowd._active):
			var w: Windsurfer = main.crowd.riders[i]
			var at := pl.pos + Vector3(-sin(pl.yaw), 0.0, -cos(pl.yaw)).rotated(Vector3.UP, 0.25 if i == 0 else -0.25) * float(opt.pres) * (1.0 + 0.4 * i)
			w.pos.x = at.x
			w.pos.z = at.z
	if _t < 4.0:
		var p: Vector2
		if PLACES.has(opt.lieu):
			p = PLACES[opt.lieu]
		else:
			var xz: PackedStringArray = str(opt.lieu).split(",")
			p = Vector2(float(xz[0]), float(xz[1]))
		pl.pos.x = p.x
		pl.pos.z = p.y
		PerfLog.sect.clear()
		_us = Time.get_ticks_usec()
		_n = 0
		_last = _us
		return
	_n += 1
	_fr.append((Time.get_ticks_usec() - _last) / 1000.0)
	_last = Time.get_ticks_usec()
	for k in PerfLog.sect:
		_sect[k] = int(_sect.get(k, 0)) + int(PerfLog.sect[k])
	PerfLog.sect.clear()
	if _t < 4.0 + float(opt.duree):
		return
	var tot := (Time.get_ticks_usec() - _us) / 1000.0 / _n
	print("COUT %s total %.2f ms par image, %d IA actives, position %s" % [str(opt), tot, main.crowd._active, main.player.pos.round()])
	_fr.sort()
	print("  images : médiane %.1f ms, 95 %% sous %.1f, 99 %% sous %.1f, pire %.1f" % [_fr[_fr.size() / 2], _fr[_fr.size() * 95 / 100], _fr[_fr.size() * 99 / 100], _fr[_fr.size() - 1]])
	var ks := _sect.keys()
	ks.sort_custom(func(a, b): return _sect[a] > _sect[b])
	for k in ks:
		if _sect[k] / 1000.0 / _n > 0.02:
			print("  %-16s %.2f ms" % [k, _sect[k] / 1000.0 / _n])
	# coût propre de chaque script : appel direct de _process, chronométré
	_collect(main)
	var by := {}
	for n in _nodes:
		if n == main or not n.is_processing():
			continue
		var t0 := Time.get_ticks_usec()
		for r in 8:
			n._process(0.0005)
		var us := (Time.get_ticks_usec() - t0) / 8.0
		var nm: String = n.get_script().resource_path.get_file()
		if not by.has(nm):
			by[nm] = [0.0, 0]
		by[nm][0] += us
		by[nm][1] += 1
	var bs := by.keys()
	bs.sort_custom(func(a, b): return by[a][0] > by[b][0])
	for k in bs.slice(0, 22):
		print("  noeud %-24s %.3f ms  (x%d)" % [k, by[k][0] / 1000.0, by[k][1]])
	print("  noeuds %d, dans l'arbre %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), get_tree().get_node_count()])
	get_tree().quit()
