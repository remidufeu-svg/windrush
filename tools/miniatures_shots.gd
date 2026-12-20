extends Node
## Miniatures artistiques du menu et du chargement : lance le vrai jeu sur la map et le mode
## voulus, laisse naviguer, fige la simulation puis pose une caméra libre (un plan différent
## par image). Rendu dans un SubViewport (suréchantillonné), réduit à la taille exacte.
##   godot --path . res://tools/miniatures_shots.tscn -- shot=<nom> out=<dossier> [t=..] [cam=f,l,u] [look=f,l,u] [fov=..]
## Noms : voir SHOTS. Une image par lancement. Ne pas lancer headless.
## Astuce : APPDATA pointé sur un dossier temporaire pour ne pas toucher aux sauvegardes du joueur.
## Repère des caméras « rel » : (avant de la planche, sous le vent, hauteur) autour du planchiste.

const SS := 1.5   # suréchantillonnage

var SHOTS := {
	# --- vignettes 16:10 (recadrées au centre par le menu : sujet au milieu, en haut) ---
	"preview_free": {"size": Vector2i(1280, 800), "mode": "free", "level": 4, "moment": 0, "sun": [22.0, 130.0],
		"t": 6.0, "cam": [-1.5, -1.35, 2.05], "look": [-0.05, 0.1, -0.05], "fov": 44.0, "dof": [5.5, 8.0]},
	"preview_wing": {"size": Vector2i(1280, 800), "mode": "wing", "level": 4, "moment": 2, "sun": [30.0, 150.0],
		"t": 14.0, "cam": [1.9, 3.3, 2.5], "look": [-0.1, 0.35, 1.45], "fov": 36.0, "dof": [8.0, 14.0]},
	"preview_foil": {"size": Vector2i(1280, 800), "mode": "foil", "level": 4, "moment": 4, "sun": [7.0, 28.0],
		"t": 11.0, "cam": [0.6, -5.6, 0.22], "look": [0.1, 0.0, 0.95], "fov": 36.0, "dof": [14.0, 30.0]},
	"preview_race": {"size": Vector2i(1280, 800), "mode": "race", "level": 5, "moment": 0, "sun": [28.0, 140.0],
		"t": 9.0, "cam": [-6.5, -1.4, 2.3], "look": [8.0, 0.6, 0.9], "fov": 46.0,
		"fleet": [[9.0, -2.5], [13.0, 2.5], [18.0, -5.0], [20.0, 6.0], [27.0, 0.5], [31.0, -7.0]]},
	"preview_speed": {"size": Vector2i(1066, 600), "mode": "speed", "level": 5, "moment": 4, "sun": [6.0, 160.0],
		"t": 9.0, "cam": [8.5, -0.5, 0.42], "look": [0.0, 0.25, 0.95], "fov": 24.0, "dof": [14.0, 20.0]},
	"preview_wave": {"size": Vector2i(1066, 600), "mode": "wave", "level": 5, "moment": 2, "sun": [24.0, 120.0],
		"t": 7.0, "jump": 1.0, "cam": [1.5, -6.5, 0.35], "look": [0.0, 0.0, 1.5], "fov": 46.0},
	"preview_storm": {"size": Vector2i(1280, 800), "mode": "storm", "level": 6, "moment": 0, "sun": [20.0, 40.0],
		"t": 8.0, "cam": [2.2, 2.9, 0.22], "look": [0.0, 0.2, 2.1], "fov": 62.0},
	"preview_freestyle": {"size": Vector2i(1066, 600), "mode": "free", "level": 4, "moment": 4, "sun": [6.0, 8.0],
		"t": 7.0, "jump": 0.55, "cam": [0.5, -7.0, 0.3], "look": [0.0, 0.0, 1.7], "fov": 40.0},
	# --- chargement ---
	"loading_solo": {"size": Vector2i(1920, 1200), "mode": "free", "level": 5, "moment": 0, "sun": [16.0, 25.0],
		"t": 8.0, "cam": [2.4, 3.4, 0.25], "look": [0.0, 0.2, 2.0], "fov": 56.0},
	"loading_duel": {"size": Vector2i(1920, 1200), "mode": "free", "level": 5, "moment": 4, "sun": [9.0, 150.0],
		"t": 9.0, "cam": [0.8, -9.5, 1.35], "look": [0.4, 1.0, 1.3], "fov": 34.0, "fleet": [[1.6, 4.2], [-22.0, 26.0]]},
	"loading_flotte": {"size": Vector2i(1920, 1200), "mode": "race", "level": 5, "moment": 2, "sun": [26.0, 60.0],
		"t": 9.0, "cam": [-9.0, -13.0, 24.0], "look": [5.0, 1.0, 0.0], "fov": 46.0,
		"fleet": [[4.0, 5.0], [9.0, -4.0], [-3.0, 10.0], [13.0, 6.0], [2.0, -9.0], [17.0, -1.0], [-9.0, 3.0]]},
	"loading_regate": {"size": Vector2i(1920, 1200), "mode": "race", "level": 5, "moment": 4, "sun": [8.0, 15.0],
		"t": 9.0, "cam": [24.0, -5.0, 0.8], "look": [0.0, 0.0, 1.8], "fov": 34.0,
		"fleet": [[5.0, -5.0], [3.0, 4.0], [-4.0, -8.0], [-2.0, 8.0], [10.0, 3.0], [-9.0, 0.0]]},
	"loading_dakala": {"size": Vector2i(1600, 900), "map": "dakala", "mode": "free", "level": 4, "moment": 4, "sun": [6.0, 10.0],
		"t": 7.0, "jump": 0.6, "cam": [1.0, -8.0, 0.3], "look": [0.0, 0.0, 2.0], "fov": 42.0},
	# --- maps (caméra absolue, posée par scout) ---
	"preview_porz": {"size": Vector2i(1280, 800), "mode": "free", "level": 3, "moment": 4, "sun": [8.0, 30.0], "t": 5.0},
	"preview_hookoka": {"size": Vector2i(1280, 800), "map": "hookoka", "mode": "free", "level": 4, "moment": 1, "sun": [9.0, 35.0], "t": 5.0},
	"preview_dakala": {"size": Vector2i(1280, 800), "map": "dakala", "mode": "free", "level": 3, "moment": 4, "sun": [10.0, 55.0], "t": 5.0},
}

var main: Node
var vp: SubViewport
var spec: Dictionary
var shot := ""
var out := "shots_miniatures"
var scout := ""          # "x,y,z,yaw_deg,pitch_deg;..." : plusieurs vues absolues
var _t := 0.0
var _phase := 0
var _frames := 0
var _views: Array = []
var _view_i := 0

func _ready() -> void:
	process_priority = -100
	var args := {}
	for a in OS.get_cmdline_user_args():
		var i := a.find("=")
		if i > 0:
			args[a.substr(0, i)] = a.substr(i + 1)
	shot = args.get("shot", "preview_free")
	out = args.get("out", out)
	scout = args.get("scout", "")
	spec = (SHOTS[shot] as Dictionary).duplicate(true)
	for k in ["t", "fov", "level", "moment", "jump"]:
		if args.has(k):
			spec[k] = float(args[k])
	for k in ["cam", "look", "sun", "dof", "abs"]:
		if args.has(k):
			spec[k] = Array(args[k].split_floats(","))
	_setup_settings()
	Terrain.set_map(str(spec.get("map", "porz_gwenn")))
	vp = SubViewport.new()
	vp.size = Vector2i(Vector2(spec.size) * SS)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.audio_listener_enable_3d = false
	add_child(vp)
	main = load("res://scenes/main.tscn").instantiate()
	vp.add_child(main)

## Réglages graphiques au maximum, sans effets « vidéo » ; rien n'est enregistré volontairement.
func _setup_settings() -> void:
	for k in Settings.GFX_PRESETS[3]:
		Settings.q[k] = Settings.GFX_PRESETS[3][k]
	for k in ["grain", "chromatic", "speed_lines", "fullscreen", "show_fps", "render_auto", "vignette"]:
		Settings.q[k] = false
	Settings.q["photo_fx"] = true
	Settings.q["vignette"] = true
	Settings.q["msaa"] = 2
	Settings.q["ai_n"] = 9
	Settings.q["ai_free"] = true
	Settings.sound_on = false
	Settings.music_on = false
	Settings.ciel = 1
	Settings.moment = int(spec.get("moment", 0))
	Settings.meteo = int(spec.get("level", 4))
	Settings.meteo_custom = true
	Settings.meteo_auto = false

func _start() -> void:
	main._shot_mode = true     # pas d'intro caméra ni d'intro Storm
	var lv := int(spec.level)
	var mode := str(spec.mode)
	GameMenu.sport = "wingfoil" if mode == "wing" else ("windfoil" if mode == "foil" else "windsurf")
	match mode:
		"race":
			main.menu.race_format = "downwind"
			main.start_free(lv)
		"wing":
			main.start_wing(lv)
		"foil":
			main.start_free(lv)
		"storm":
			main.start_storm()
		"wave":
			main.start_discipline("wave")
		"speed":
			main.start_discipline("speed")
		_:
			main.start_free(lv)
	main._shot_mode = false
	main.paused = false
	# seuls les planchistes demandés (fleet) restent sur l'eau
	if not spec.has("fleet") and main.crowd != null:
		main.crowd.stop()
	main.sky.set_moment(int(spec.moment))
	main.camera.mode = 0

func _hide_layers(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			if not (main.post != null and main.post.get_parent() == c):
				(c as CanvasLayer).visible = false
		else:
			_hide_layers(c)

func _autopilot() -> void:
	var p = main.player
	if p.is_wing():
		# wing : border et pomper jusqu'au vol
		if p.force_ratio < 0.7:
			Input.action_press("border", 0.8)
			Input.action_release("deborder")
		else:
			Input.action_release("border")
		return
	Input.action_release("border")
	Input.action_release("deborder")
	if p.force_ratio < 0.75:
		Input.action_press("border", 0.7)
	elif p.force_ratio > 0.9:
		Input.action_press("deborder", 0.7)
	if not p.hooked and p.lean > 0.2:
		p.hooked = true

func _fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

func _lee() -> Vector3:
	var f := _fwd(main.player.yaw)
	var d: Vector2 = Settings.wind_to_dir()
	var l := Vector3(d.x, 0.0, d.y)
	return (l - f * l.dot(f)).normalized()

func _rel(v: Array) -> Vector3:
	var p = main.player
	return p.pos + _fwd(p.yaw) * float(v[0]) + _lee() * float(v[1]) + Vector3.UP * float(v[2])

func _boost(w, speed: float) -> void:
	w.vf = speed
	w.vh = _fwd(w.yaw) * speed
	w.planing = 0.8

func _place_fleet() -> void:
	var c = main.crowd
	if c == null or not spec.has("fleet"):
		return
	var fleet: Array = spec.fleet
	if c.mode == "":
		c.start_free()
	var p = main.player
	var n := 0
	for i in c.riders.size():
		var r = c.riders[i]
		if n >= fleet.size() or i >= c._active:
			r.visible = false
			r.pos = p.pos + Vector3(900.0, 0.0, 900.0 + 20.0 * i)
			continue
		var at := _rel([fleet[n][0], fleet[n][1], 0.0])
		at.y = 0.0
		r.respawn({"pos": at, "yaw": p.yaw + randf_range(-0.04, 0.04)})
		r.visible = true
		_boost(r, p.vh.length())
		r.hooked = true
		r.sheet = p.sheet
		r.lean = p.lean
		r.in_straps = 1.0
		n += 1

var _placed := 0
var _jumped := false

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	_hide_layers(main)
	main.weather.wet = 0.0 if str(spec.mode) != "storm" else 0.15
	if main.camera.streaks != null:
		main.camera.streaks.visible = false
	var p = main.player
	match _phase:
		0:
			if _t < 0.6:
				return
			_start()
			_t = 0.0
			_phase = 1
		1:
			_autopilot()
			var total := float(spec.t)
			if _t > 1.0 and _placed == 0:
				_placed = 1
				if str(spec.mode) != "wing":
					_boost(p, 11.0)
				_place_fleet()
			if spec.has("fleet") and _t > total - 2.2 and _placed == 1:
				_placed = 2
				_place_fleet()
			if spec.has("jump") and not _jumped and _t > total - float(spec.jump):
				_jumped = true
				p.vy = 5.5
				p._take_off()
			if _t > total:
				print("ETAT speed=", p.vh.length(), " pos=", p.pos, " state=", p.state, " yaw=", p.yaw, " crowd=", main.crowd.mode)
				for a in ["border", "deborder"]:
					Input.action_release(a)
				# image figée : simulation arrêtée, caméra libre (comme le mode réglage F4)
				if spec.has("fleet"):
					for i in main.crowd.riders.size():
						var r = main.crowd.riders[i]
						var d: Vector3 = r.pos - p.pos
						if d.length() < 200.0:
							print("IA ", i, " avant=", snappedf(d.dot(_fwd(p.yaw)), 0.1), " sousvent=", snappedf(d.dot(_lee()), 0.1), " etat=", r.state, " vis=", r.visible, " actif=", main.crowd._active)
				main.paused = true
				main.tune.active = true
				main.camera.tune_free = true
				_t = 0.0
				_phase = 2
		2:
			_frames += 1
			if _frames == 3:
				main.post_mat.set_shader_parameter("freeze", 0.0)
				_views = _view_list()
				_aim(_views[0])
			if _frames > 3 and _t > 2.5:
				_save(_views[_view_i])
		3:
			get_tree().quit()

## Vues à rendre : la composition du plan, ou la liste « scout » (caméras absolues).
func _view_list() -> Array:
	if scout == "":
		return [{}]
	var l: Array = []
	for s in scout.split(";", false):
		l.append({"abs": Array(s.split_floats(","))})
	return l

func _aim(view: Dictionary) -> void:
	var cam: Camera3D = main.camera
	var pos: Vector3
	var look: Vector3
	var a: Array = view.get("abs", spec.get("abs", []))
	if not a.is_empty():
		# x, hauteur, z, cap (deg, 0 = nord), tangage (deg), [fov]
		pos = Vector3(a[0], a[1], a[2])
		var h := deg_to_rad(a[3])
		var e := deg_to_rad(a[4])
		look = pos + Vector3(sin(h) * cos(e), sin(e), -cos(h) * cos(e)) * 100.0
		if a.size() > 5:
			spec["fov"] = a[5]
	else:
		pos = _rel(spec.cam)
		look = _rel(spec.look)
	pos.y = maxf(pos.y, main.waves.height(pos.x, pos.z, main.time_s) + 0.18)
	cam.global_transform = Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	cam.fov = float(spec.get("fov", 45.0))
	cam.h_offset = 0.0
	cam.near = 0.08
	# soleil placé par rapport au regard : azimut 0 = plein contre-jour
	if spec.has("sun"):
		var d := look - pos
		var view_az := rad_to_deg(atan2(d.x, d.z))
		var mo: Dictionary = main.sky.mo.duplicate()
		mo["el"] = float(spec.sun[0])
		mo["az"] = view_az + float(spec.sun[1])
		main.sky._apply_mo(mo)
		main.sky.apply_settings()
	var at: CameraAttributesPractical = main.sky.cam_attr
	if at != null:
		at.dof_blur_far_enabled = spec.has("dof")
		if spec.has("dof"):
			at.dof_blur_far_distance = float(spec.dof[0])
			at.dof_blur_far_transition = float(spec.dof[1])
			at.dof_blur_amount = 0.06

func _save(view: Dictionary) -> void:
	var img := vp.get_texture().get_image()
	img.resize(spec.size.x, spec.size.y, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(out)
	var n := shot if scout == "" else "%s_%02d" % [shot, _view_i]
	var path := out.path_join(n + ".jpg")
	img.save_jpg(path, 0.9)
	print("SHOT ", path, " ", view)
	_view_i += 1
	if _view_i >= _views.size():
		_phase = 3
		return
	_aim(_views[_view_i])
	_t = 0.0
