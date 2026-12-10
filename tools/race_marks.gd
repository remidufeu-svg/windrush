extends Node
## Bouées de course (logo, collision), ligne de départ rouge/bleue, houle du freestyle :
##   godot --headless --path . res://tools/race_marks.tscn -- test
##   godot --path . --resolution 1600x900 res://tools/race_marks.tscn -- shots   (shots_race/)

var main: Node
var _t := 0.0
var _step := 0
var _mode := "test"
var _ok := 0
var _ko := 0
var _cam: Camera3D

func _ready() -> void:
	for a in ["test", "shots", "hud"]:
		if OS.get_cmdline_user_args().has(a):
			_mode = a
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
	var dir := ProjectSettings.globalize_path("res://shots_race")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("CAPTURE ", n)

func _next() -> void:
	_t = 0.0
	_step += 1

func _buoy(n: String) -> Dictionary:
	for b in main.race._buoys:
		if b.node.name == n:
			return b
	return {}

var _glance_hits := 0

func _put(p2: Vector2, yaw: float, v: float) -> void:
	var p = main.player
	p.respawn({"pos": Vector3(p2.x, 0.0, p2.y), "yaw": yaw})
	var fw := Vector3(-sin(yaw), 0, -cos(yaw))
	p.vf = v
	p.vh = fw * v
	if v > 4.0:
		p.planing = 1.0

func _look(from: Vector3, at: Vector3, fov := 55.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 4000.0
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	_cam.make_current()

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if _mode == "test":
		_test()
	elif _mode == "hud":
		_hud_shots()
	else:
		_shots()

func _test() -> void:
	var r: Race = main.race
	match _step:
		0:
			if _t > 1.0:
				main.start_race()
				_next()
		1:
			if _t > 0.3:
				_check(r.phase == "prep", "course en procédure")
				_check(r.line_state == "red", "ligne rouge avant le départ")
				_check(r.zone_visible, "zone interdite hachurée visible")
				_check(r.line_visible, "pointillés visibles")
				var a := _buoy("DepartA")
				_check(not a.is_empty() and a.node.get_child_count() >= 5, "bouée avec logo (2 faces)")
				# percute DepartA à 8 m/s
				var h: Vector2 = r.headings[0]
				var c: Vector2 = a.pos
				_put(c - h * 4.0, atan2(-h.x, -h.y), 8.0)
				_next()
		2:
			if _t > 1.2:
				_check(r.hits >= 1, "collision rapide détectée (%d)" % r.hits)
				_check(main.player.state == Windsurfer.S.FALL or main.player.state == Windsurfer.S.WATER, "chute après la bouée")
				var b := _buoy("DepartA")
				_check(b.off.length() > 0.02 or b.vel.length() > 0.02, "la bouée bouge sous le choc (%.2f m, %.2f m/s)" % [b.off.length(), b.vel.length()])
				# contact lent : repoussé, pas de chute
				var h: Vector2 = r.headings[0]
				_put(b.pos - h * 1.6, atan2(-h.x, -h.y), 1.2)
				main.player.state = Windsurfer.S.SAILING
				r._hit_cd = 0.0
				_next()
		3:
			if _t > 0.8:
				var b := _buoy("DepartA")
				var p: Vector2 = Vector2(main.player.pos.x, main.player.pos.z)
				var d: Vector2 = (p - (b.pos + b.off)).rotated(b.spin)
				var hw: float = b.hw + 0.25
				_check(absf(d.x) >= hw - 0.05 or absf(d.y) >= hw - 0.05, "contact lent : rider hors de la bouée")
				_check(main.player.state != Windsurfer.S.FALL, "contact lent : pas de chute")
				# départ : derrière la ligne
				var h: Vector2 = r.headings[0]
				_put(r.start_c - h * 20.0, atan2(-h.x, -h.y), 0.0)
				r.countdown = 0.05
				_next()
		4:
			if _t > 0.4:
				_check(r.phase == "racing", "départ donné")
				_check(r.line_state == "blue", "ligne bleue au départ")
				_check(not r.zone_visible, "zone interdite masquée au départ")
				var h: Vector2 = r.headings[0]
				_put(r.start_c + h * 3.0, atan2(-h.x, -h.y), 6.0)
				_next()
		5:
			if _t > 0.6:
				_check(r.leg >= 1, "ligne franchie")
				_check(not r.line_visible, "ligne de départ masquée après le franchissement")
				# départ volé : ligne rouge
				main.start_race()
				var h: Vector2 = r.headings[0]
				_put(r.start_c + h * 10.0, atan2(-h.x, -h.y), 0.0)
				r.countdown = 0.05
				_next()
		6:
			if _t > 0.4:
				_check(r.phase == "ocs", "départ volé")
				_check(r.line_state == "red" and r.zone_visible, "ligne rouge + zone en départ volé")
				main.start_discipline("freestyle")
				_next()
		7:
			if _t > 1.0:
				var w: WaveField = main.waves
				_check(w.swell_style == "jump" and w.chop < 0.5, "freestyle : houle de saut, peu de clapot")
				var mx := -9.0
				var mn := 9.0
				var p0: Vector3 = main.player.pos
				for i in 200:
					var s: Vector4 = w.sample(p0.x + i * 0.5, p0.z + i * 0.5, main.time_s)
					mx = maxf(mx, s.x)
					mn = minf(mn, s.x)
				print("     creux-crête autour du spawn : %.2f m (swell_m %.2f, prof %.1f, A0 %.2f)" % [mx - mn, Settings.swell_m, w._depth(p0.x, p0.z), w.a_list[0].w])
				_check(mx - mn > 0.7, "houle marquée (%.2f m)" % (mx - mn))
				main._to_menu_now()
				_next()
		8:
			if _t > 0.5:
				_check(main.waves.chop == 1.0 and main.waves.swell_style == "", "mer remise après le freestyle")
				_check(not main.race.line_visible, "ligne masquée hors course")
				main.start_discipline("wave")
				_next()
		9:
			if _t > 1.0:
				var w: WaveField = main.waves
				_check(w.surf > 2.0, "vague : vagues de bord agrandies")
				# creux-crête max le long d'une ligne vers la côte depuis le spawn
				var p0: Vector3 = main.player.pos
				var best := 0.0
				for k in 40:
					var mx := -9.0
					var mn := 9.0
					for i in 120:
						var s: Vector4 = w.sample(p0.x + k * 3.0 - 60.0, p0.z + i * 0.6 - 36.0, main.time_s + k * 0.37)
						mx = maxf(mx, s.x)
						mn = minf(mn, s.x)
					best = maxf(best, mx - mn)
				print("     vague : creux-crête max près du spawn %.2f m" % best)
				_check(best > 2.0, "vagues de plus de 2 m (%.2f)" % best)
				main._to_menu_now()
				_next()
		10:
			if _t > 0.5:
				_check(main.waves.surf == 1.0, "vagues de bord remises hors mode Vague")
				# anti-traversée : une image de 0,25 s à 24 m/s (6 m) au travers d'une bouée
				var hb := BuoyHit.new()
				var pl = main.player
				pl.respawn({"pos": Vector3(500.0, 0.0, 500.0), "yaw": 0.0})
				pl.vh = Vector3(0, 0, -24.0)
				pl.vf = 24.0
				var c := Vector2(500.0, 497.0)
				hb.begin(pl, 0.25)
				pl.pos = Vector3(500.0, 0.0, 494.0)
				hb.begin(pl, 0.25)
				var nn := hb.check(c, 0.58, 0.3, true, 2.0, "test")
				_check(nn != Vector2.ZERO and hb.hits == 1, "bouée percutée même en la traversant en une image")
				_check(pl.pos.z > 497.5, "planche arrêtée devant la bouée (z %.2f)" % pl.pos.z)
				# bouées de baignade et balises du mode libre
				main.start_free()
				_next()
		11:
			if _t > 0.6:
				var pr = main.props
				var b: Dictionary = pr._swim[0]
				var bp: Vector2 = b.pos
				_put(bp + Vector2(0.0, 6.0), 0.0, 9.0)
				_next()
		12:
			if _t > 1.2:
				_check(main.props._hit.hits >= 1, "mode libre : bouée de baignade percutée (%d)" % main.props._hit.hits)
				var b: Dictionary = main.props._danger[0]
				var bp: Vector2 = b.pos
				main.props._hit._cd = 0.0
				_put(bp + Vector2(0.0, 8.0), 0.0, 9.0)
				_next()
		13:
			if _t > 1.5:
				_check(main.props._hit.hits >= 2, "mode libre : balise percutée (%d)" % main.props._hit.hits)
				# frôler une balise en biais à 9 m/s : on glisse le long, pas de chute
				var b: Dictionary = main.props._danger[0]
				var bp: Vector2 = b.pos
				main.props._hit._cd = 0.0
				_glance_hits = main.props._hit.hits
				_put(bp + Vector2(1.3, 10.0), 0.0, 9.0)
				_next()
		14:
			if _t > 1.6:
				var hb = main.props._hit
				_check(hb.hits == _glance_hits and hb.scraped >= 1, "frôler une balise en biais : on glisse sans tomber (%d frottement)" % hb.scraped)
				_check(main.player.state != Windsurfer.S.FALL and main.player.state != Windsurfer.S.WATER, "pas de chute en frôlant")
				print("RESULTAT %d OK, %d FAIL" % [_ok, _ko])
				get_tree().quit()

func _shots() -> void:
	var r: Race = main.race
	match _step:
		0:
			if _t > 2.5:
				main.start_race()
				var h: Vector2 = r.headings[0]
				_put(r.start_c - h * 25.0 + Vector2(-h.y, h.x) * 10.0, atan2(-h.x, -h.y), 6.0)
				main.camera.reset()
				_next()
		1:
			if _t > 3.0:
				_shot("1_depart_rouge_jeu")
				var h: Vector2 = r.headings[0]
				var perp := Vector2(-h.y, h.x)
				var c := r.start_c - h * 30.0 - perp * 20.0
				var at := r.start_c + h * 6.0
				main.hud.visible = false
				_look(Vector3(c.x, 9.0, c.y), Vector3(at.x, 0.0, at.y), 60.0)
				_next()
		2:
			if _t > 1.0:
				_shot("2_depart_rouge_vue")
				var a := _buoy("DepartA")
				var p: Vector2 = a.pos
				var sp: float = a.spin
				var face := Vector2(0.0, 1.0).rotated(-sp)
				var cp := p + face * 4.5 + face.orthogonal() * 0.6
				_look(Vector3(cp.x, 1.6, cp.y), Vector3(p.x, 0.4, p.y), 40.0)
				_next()
		3:
			if _t > 1.0:
				_shot("3_bouee_logo")
				r.countdown = 0.05
				_next()
		4:
			if _t > 1.0:
				var h: Vector2 = r.headings[0]
				var perp := Vector2(-h.y, h.x)
				var c := r.start_c - h * 30.0 - perp * 20.0
				var at := r.start_c + h * 6.0
				_look(Vector3(c.x, 9.0, c.y), Vector3(at.x, 0.0, at.y), 60.0)
				_next()
		5:
			if _t > 0.6:
				_shot("4_depart_bleu_vue")
				_cam.clear_current()
				main.hud.visible = true
				main.start_discipline("freestyle")
				_next()
		6:
			if _t > 1.5 and _t - get_process_delta_time() <= 1.5:
				var p = main.player
				p.vf = 10.0
				p.vh = Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * 10.0
				p.planing = 1.0
			if _t > 5.0:
				_shot("5_freestyle_houle")
				var p0: Vector3 = main.player.pos
				main.hud.visible = false
				_look(p0 + Vector3(-40.0, 7.0, 30.0), p0 + Vector3(0.0, 0.0, -20.0), 60.0)
				_next()
		7:
			if _t > 1.0:
				_shot("6_freestyle_houle_vue")
				_cam.clear_current()
				main.hud.visible = true
				main.start_discipline("wave")
				_next()
		8:
			if _t > 6.0:
				_shot("7_vague_jeu")
				var p0: Vector3 = main.player.pos
				main.hud.visible = false
				_look(p0 + Vector3(-45.0, 6.0, -25.0), p0 + Vector3(0.0, 0.0, 30.0), 62.0)
				_next()
		9:
			if _t > 1.0:
				_shot("8_vague_vue")
				get_tree().quit()


## Captures HUD de régate : bouée à empanner (côté), bouée hors champ, risée, bannière
## d'arrivée, écran de fin.
func _hud_shots() -> void:
	var r: Race = main.race
	match _step:
		0:
			if _t > 2.5:
				main.menu.race_format = "downwind"
				main.start_race()
				_next()
		1:
			if _t > 7.0:
				# départ donné, en route vers la bouée 1
				r.countdown = 0.05
				_next()
		2:
			if _t > 0.3:
				r.leg = 1
				var m: Vector2 = r.gybe_marks[0]
				var h: Vector2 = r.headings[0]
				_put(m - h * 90.0 + Vector2(-h.y, h.x) * 12.0, atan2(-h.x, -h.y), 9.0)
				main.camera.reset()
				main.hud.notify("Risée en approche · du SO · 3 s", "gust")
				_next()
		3:
			if _t > 1.2:
				_shot("h1_bouee_cote_risee")
				# bouée derrière : flèche au bord
				var m: Vector2 = r.gybe_marks[0]
				var h: Vector2 = r.headings[0]
				_put(m + h * 60.0, atan2(-h.x, -h.y), 9.0)
				main.camera.reset()
				_next()
		4:
			if _t > 1.5:
				_shot("h2_bouee_hors_champ")
				r.leg = r.headings.size()
				var f: Vector2 = r.finish_c
				var hl: Vector2 = r.headings[-1]
				_put(f - hl * 160.0, atan2(-hl.x, -hl.y), 9.0)
				main.camera.reset()
				_next()
		5:
			if _t > 1.5:
				_shot("h3_arrivee_ciel")
				r.elapsed = 187.4
				r.splits = [0.0, 60.0]
				r._finish()
				_next()
		6:
			if _t > 1.2:
				_shot("h4_fin")
				get_tree().quit()
