extends Node
## Prises de vue des cartes du menu (assets/ui/cards/<nom>.jpg) : modes, sports, parcours, multijoueur.
##   godot --path . --resolution 640x480 --fixed-fps 30 res://tools/card_shots.tscn -- [noms] [sortie=/dossier]
## Les plans (lieu, lumière, acteurs, cadre, mise au point) sont dans tools/card_shots_list.gd ; sans nom, tous sont refaits.
## Option « dev=/dossier » : reste ouvert, relit et exécute <dossier>/cmd.gd à chaque création de <dossier>/go.
## Les images brutes sont ensuite accordées entre elles par tools/card_grade.py.

var _liste := "res://tools/card_shots_list.gd"      # option « liste=res://... » : une autre série de plans

## Commandes simulées d'un planchiste (joueur ou IA) : écoute réglée toute seule, saut à la demande.
class Pad extends AiPilot:
	var pad := -1
	var tap := {}
	var axis := {}
	func strength(a: String) -> float:
		return axis.get(a, 0.0)
	func held(a: String) -> bool:
		return axis.get(a, 0.0) > 0.5
	func tapped(a: String) -> bool:
		return tap.get(a, false)

class Stub extends Control:
	var active := true

var main: Node
var cam: Camera3D
var dt := 1.0 / 30.0
var actors: Array = []           # [{w, dir: Vector2, v, pad, turn}]
var view := Callable()           # () -> [position, cible, fov, inclinaison (deg)]
var hook := Callable()           # appelé à chaque pas, avant la physique
var focus := Callable()          # () -> point net
var dof := {"near": 0.0, "far": 6.0, "near_t": 2.0, "far_t": 10.0, "amount": 0.06}
var size := Vector2i(1440, 1200)
var out := ""
var suffix := ""                 # essais : ajouté au nom du fichier
var draft := 1.0                 # essais : 0.5 = image deux fois plus petite
var props_on := false            # garde le décor vivant pendant la préparation (rampes du TIDE BULL)
var warm_scale := 0.2
var _dev := ""
var _busy := false
var _started := false

func _ready() -> void:
	process_priority = -100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("dev="):
			_dev = a.substr(4)
		elif a.begins_with("liste="):
			_liste = a.substr(6)
		elif a.begins_with("sortie="):
			out = a.substr(7)
	if out == "":
		out = ProjectSettings.globalize_path("res://shots/cards")
	DirAccess.make_dir_recursive_absolute(out)
	Settings.apply_preset(3)
	Settings.q["droplets"] = false
	Settings.q["speed_lines"] = false
	Settings.q["grain"] = false
	Settings.q["weather_fx"] = false    # pas de gouttes sur l'objectif
	Settings.q["vignette"] = false
	Settings.q["chromatic"] = false
	Settings.q["render_auto"] = false
	Settings.q["fullscreen"] = false
	Settings.q["vsync"] = false
	Settings.q["ai_n"] = 5
	Settings.meteo_auto = false
	Settings.meteo_custom = true
	Terrain.pending_page = "launch:"
	Terrain._set_id("bretagne")
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(_d: float) -> void:
	if main == null or not main.built or _busy:
		return
	if not _started:
		_started = true
		ScreenTransition._inst._changes.clear()
		main.set_process(false)
		cam = main.camera
		cam.set_process(false)
		cam.set_physics_process(false)
		var st := Stub.new()
		st.visible = false
		add_child(st)
		main.studio = st
		# toile translucide : elle écrit sa profondeur, sinon la mise au point la prend pour le fond et la floute
		var sh := load("res://shaders/sail.gdshader") as Shader
		sh.code = sh.code.replace("depth_draw_opaque", "depth_draw_always")
		sh = load("res://shaders/wing_window.gdshader") as Shader
		sh.code = sh.code.replace("depth_draw_opaque", "depth_draw_always")
		print("PRET ", Time.get_ticks_msec())
		if _dev == "":
			_busy = true
			await _all()
			get_tree().quit()
			return
	if _dev != "":
		if FileAccess.file_exists(_dev + "/go"):
			DirAccess.remove_absolute(_dev + "/go")
			_busy = true
			var g := GDScript.new()
			g.source_code = FileAccess.get_file_as_string(_dev + "/cmd.gd")
			if g.reload() == OK:
				await g.new().run(self)
			print("FINI ", Time.get_ticks_msec())
			_busy = false
		else:
			OS.delay_msec(100)

func _all() -> void:
	var l = load(_liste).new()
	var want: Array = []
	for a in OS.get_cmdline_user_args():
		if l.has_method(a):
			want.append(a)
	if want.is_empty():
		want = l.noms()
	for n in want:
		await l.call(n, self)

# --- Préparation d'un plan ---------------------------------------------------------------------

## sport du joueur, vent (nds), houle (m), couverture nuageuse 0..1, heure, azimut du soleil (deg, < 0 = celui de l'heure)
func scene(sport: String, kts := 18.0, swell := 0.8, cover := 0.15, hour := 15.0, az := -1.0, extra := {}) -> void:
	view = Callable()
	focus = Callable()
	hook = Callable()
	props_on = false
	actors.clear()
	RenderingServer.render_loop_enabled = false
	Engine.time_scale = 1.0
	GameMenu.sport = sport
	main._shot_mode = true
	print("SCENE ", sport, " ", Time.get_ticks_msec())
	main.start_free(4)
	print("  partie ", Time.get_ticks_msec())
	Settings.set_value("wind_from_deg", 300.0)
	main._shot_mode = false
	main._hold_ms = -1
	main._beach_walk = false
	main.crowd.stop()
	main.crowd.mode = "photo"      # visibles, mais menés par ce banc
	main.crowd._active = 0
	for w: Windsurfer in main.crowd.riders:
		w.visible = false
	main.weather.storm = 0.0
	seed(7)
	main.time_s = float(extra.get("t", 60.0))      # même mer à chaque prise : une photo réussie se refait
	main.waves.shore_on = bool(extra.get("shore", false))
	main.waves.chop = float(extra.get("chop", 1.0))
	main.waves.surf = float(extra.get("surf", 1.0))
	main.weather._custom = {"kts": kts, "gust": 8.0, "swell": swell}
	var t: Dictionary = main.weather._target()
	for k in main.weather.cur:
		main.weather.cur[k] = t[k]
	main.weather._push(true)
	main.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	main.ocean.update_waves()
	if extra.has("sol"):      # direction (x, z) où se trouve le soleil
		var q: Vector2 = extra.sol
		az = fposmod(180.0 - rad_to_deg(atan2(q.x, -q.y)), 360.0)
	sky(cover, hour, az, float(extra.get("el", 24.0)))
	_hide()
	print("  meteo ", Time.get_ticks_msec())

func sky(cover: float, hour: float, az := -1.0, el := -99.0) -> void:
	main.sky.nuages_fixes = true
	main.sky.apply_weather(cover, 0.0, 0.0)
	main.sky._tod = hour
	var m: Dictionary = main.sky.mo_at(hour) if az < 0.0 and el < -90.0 else main.sky.mo_at(hour).duplicate()
	if az >= 0.0:
		m["az"] = az
	if el > -90.0:
		m["el"] = el
	main.sky._apply_mo(m)
	_sky = [cover]

var _sky := [0.3]

func _hide() -> void:
	for c in main.get_children():
		if c is CanvasLayer and c.layer != 0:
			c.visible = false
	main.hud.visible = false

## Ajoute un planchiste mené par le banc : n = -1 pour le joueur, sinon numéro d'IA. dir : cap (x, z).
func actor(n: int, p: Vector2, dir: Vector2, v: float, gear := {}) -> Dictionary:
	var w: Windsurfer = main.player if n < 0 else main.crowd.riders[n]
	var pad := Pad.new()
	if n < 0:
		w.inp = pad
	else:
		w.ai = pad
		pad.setup(w, main, 7 + n)
		pad.axis = {}
		if gear.get("wing", false):
			w.set_wing(true)
			var rng := RandomNumberGenerator.new()
			rng.seed = int(gear.get("seed", n))
			w.wing_ctl.call("ai_palette", rng)
		else:
			var rng := RandomNumberGenerator.new()
			rng.seed = int(gear.get("seed", 11 + n))
			main.crowd._equip(n, AiGear.choose(rng, float(gear.get("kts", 18.0)), str(gear.get("style", "race")), 0.9, {}))
		main.crowd._set_tier(n, 0)
		main.crowd.trails.reset(n)
	dir = dir.normalized()
	w.respawn({"pos": Vector3(p.x, 0.0, p.y), "yaw": atan2(-dir.x, -dir.y)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.visible = true
	w.lod = 0
	w.vis_every = 1
	w.dbg_easy = true
	w.dbg_plane()
	var a := {"w": w, "dir": dir, "v": v, "pad": pad, "n": n, "turn": 0.0, "free": false, "vol": 0.62}
	actors.append(a)
	return a

func _drive(a: Dictionary) -> void:
	var w: Windsurfer = a.w
	var pad: Pad = a.pad
	pad.axis.erase("border")
	pad.axis.erase("deborder")
	if w.force_ratio < 0.8:
		pad.axis["border"] = 0.7
	elif w.force_ratio > 0.95:
		pad.axis["deborder"] = 0.7
	if a.free or not (w.state == Windsurfer.S.SAILING):
		return
	if a.turn != 0.0:
		a.dir = (a.dir as Vector2).rotated(float(a.turn) * dt)
	var d: Vector2 = a.dir
	w.yaw = atan2(-d.x, -d.y)
	w.yaw_rate = -float(a.turn)
	w.vf = a.v
	w.vh = Vector3(d.x, 0.0, d.y) * float(a.v)
	w.planing = 1.0
	w.in_straps = 1.0
	if w.lean > 0.2:
		w.hooked = true
	w.stamina = 1.0
	if w.foil or w.is_wing():
		w.foil_fly = 1.0
		w.pos.y = w.water_h + float(a.vol)      # planche haute, foil visible
		w.vy = 0.0

func pos(a: Dictionary) -> Vector3:
	return (a.w as Node3D).global_position

## Repère de l'acteur : avant, au vent (côté du planchiste), haut.
func at(a: Dictionary, fwd: float, windward: float, up: float) -> Vector3:
	var d: Vector2 = a.dir
	var f := Vector3(d.x, 0.0, d.y)
	var r := Vector3(-d.y, 0.0, d.x) * float((a.w as Windsurfer).side)
	return pos(a) + f * fwd + r * windward + Vector3.UP * up

## Cadre classique : caméra à d mètres de l'acteur, à ang degrés de son avant (positif = au vent, négatif = sous le vent),
## up mètres au-dessus de l'eau ; ox, oy = place du sujet dans l'image (-1..1, droite et haut) ; haut = hauteur visée sur lui.
func cadre(a: Dictionary, ang: float, d: float, up: float, ox: float, oy: float, fov: float, roll := 0.0, haut := 1.7) -> void:
	focus = func() -> Vector3: return pos(a) + Vector3.UP * 1.2
	view = func() -> Array:
		var r := deg_to_rad(ang)
		var c := at(a, cos(r) * d, sin(r) * d, 0.0)
		c.y = sea(c) + up
		return [c, vise(c, pos(a) + Vector3.UP * haut, ox, oy, fov), fov, roll, up]

## Point à regarder depuis c pour que s tombe en (ox, oy) dans l'image.
func vise(c: Vector3, s: Vector3, ox: float, oy: float, fov: float) -> Vector3:
	var th := tan(deg_to_rad(fov) * 0.5)
	var f := (s - c).normalized()
	f = f.rotated(Vector3.UP, atan(ox * th * float(size.x) / float(size.y)))
	var rt := f.cross(Vector3.UP).normalized()
	f = f.rotated(rt, -atan(oy * th))
	return c + f * 100.0

## Position d'eau d'où l'acteur de cap dir, vu sous l'angle ang (comme cadre), a le repère l derrière lui à dist mètres.
func devant(l: Vector2, dir: Vector2, ang: float, dist: float) -> Vector2:
	dir = dir.normalized()
	var wf: Vector2 = -Settings.wind_to_dir()
	var r := Vector2(-dir.y, dir.x)
	r *= signf(r.dot(wf))
	return l + (dir * cos(deg_to_rad(ang)) + r * sin(deg_to_rad(ang))) * dist

func sea(p: Vector3) -> float:
	return maxf(main.waves.sample(p.x, p.z, main.time_s).x, main.terrain.height_fast(p.x, p.z))

func _place() -> void:
	if not view.is_valid():
		var p := pos(actors[0]) if not actors.is_empty() else Vector3.ZERO
		cam.look_at_from_position(p + Vector3(8, 3, 8), p)
		return
	var v: Array = view.call()
	var p: Vector3 = v[0]
	p.y = maxf(p.y, sea(p) + float(v[4]) if v.size() > 4 else sea(p) + 0.35)
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	cam.look_at_from_position(p, v[1], Vector3.UP)
	if v.size() > 3 and v[3] != 0.0:
		cam.rotate_object_local(Vector3.BACK, deg_to_rad(v[3]))
	cam.fov = v[2]
	cam.near = 0.08
	cam.far = 6000.0

func step() -> void:
	main.hour = 14.0
	for a in actors:
		_drive(a)
	if hook.is_valid():
		hook.call()
	_place()
	main._process(dt)
	for a in actors:
		if a.n >= 0:
			(a.w as Windsurfer).tick(dt)
			main.crowd.trails.track(a.n, a.w, main.time_s)
	if actors.any(func(a): return a.n >= 0):
		main.crowd.trails.send(main.crowd.riders, main.crowd.riders.size(), cam.global_position, main.time_s, main.ocean)
	main.sky.apply_weather(float(_sky[0]), 0.0, 0.0)
	if main.race.active:
		main.race._update_buoys(dt, false)
	_place()
	_hide()

## Avance de n images ; draw : dessinées en petit (particules, gerbes).
func sim(n: int, draw := false, until := Callable()) -> bool:
	# des ressources en attente dessinent la scène même boucle de rendu coupée : on coupe aussi la 3D
	RenderingServer.render_loop_enabled = draw
	get_viewport().disable_3d = not draw
	_res(Vector2i(320, 240), warm_scale)
	_decor(false)
	for i in n:
		await get_tree().process_frame
		step()
		if i % 10 == 0:
			print("  image %d %d ms" % [i, Time.get_ticks_msec()])
		if until.is_valid() and until.call():
			return true
	return false

func _res(s: Vector2i, k := 1.0) -> void:
	get_window().mode = Window.MODE_WINDOWED
	if get_window().size != s:
		get_window().size = s
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = k
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

## Décor caché pendant les images de préparation : seules les particules doivent tourner.
func _decor(on: bool) -> void:
	for n: Node3D in [main.ocean, main.terrain, main.props]:
		n.visible = on or (props_on and n == main.props)
	main.sky.env.background_mode = Environment.BG_SKY if on else Environment.BG_COLOR
	main.sky.env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if on else Environment.AMBIENT_SOURCE_COLOR
	main.sky.env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if on else Environment.REFLECTION_SOURCE_DISABLED
	main.sky.sun.visible = on

## Photo : la scène est figée, dessinée en grand, avec la mise au point. k > 1 : suréchantillonnage.
func shoot(n: String, k := 1.0, frames := 4) -> void:
	RenderingServer.render_loop_enabled = true
	Engine.time_scale = 0.0001
	get_viewport().disable_3d = false
	_decor(true)
	_res(Vector2i(Vector2(size) * draft), k)
	main.post_mat.set_shader_parameter("aspect", float(size.x) / float(size.y))
	for a in actors:      # gouttes figées dans le ciel : des points blancs sur une photo
		if (a.w as Windsurfer).drops != null:
			(a.w as Windsurfer).drops.visible = false
	var at_ := CameraAttributesPractical.new() if cam.attributes == null else cam.attributes.duplicate() as CameraAttributesPractical
	var old := cam.attributes
	var sky_attr: CameraAttributesPractical = main.sky.cam_attr
	if focus.is_valid():
		var d := cam.global_position.distance_to(focus.call())
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, false)
		RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
		for c: CameraAttributesPractical in [at_, sky_attr]:
			if c == null:
				continue
			c.dof_blur_amount = float(dof.amount)
			c.dof_blur_far_enabled = float(dof.amount) > 0.0
			c.dof_blur_far_distance = d + float(dof.far)
			c.dof_blur_far_transition = float(dof.far_t)
			c.dof_blur_near_enabled = float(dof.near) > 0.0
			c.dof_blur_near_distance = maxf(d - float(dof.near), 0.1)
			c.dof_blur_near_transition = float(dof.near_t)
	if old != null:
		cam.attributes = at_
	var t0 := Time.get_ticks_msec()
	for i in frames:
		await get_tree().process_frame
		_place()
		_hide()
		print("  pose %d %d ms" % [i, Time.get_ticks_msec() - t0])
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(out + "/%s.png" % (n + suffix))
	print("PHOTO %s %s %d ms, soleil %s" % [n, img.get_size(), Time.get_ticks_msec() - t0, main.sky.sun_dir()])
	for a in actors:
		var w: Windsurfer = a.w
		print("   acteur %d %s h=%.1f v=%.1f twa=%.0f bord=%+d pos=%s" % [a.n, w.state_name(), w.pos.y - w.water_h, w.vf, rad_to_deg(w.twa), int(w.side), w.pos])
	cam.attributes = old
	if sky_attr != null:
		sky_attr.dof_blur_far_enabled = false
		sky_attr.dof_blur_near_enabled = false
	Engine.time_scale = 1.0
	RenderingServer.render_loop_enabled = false
