extends Node
## Banc du mode trailer (F8), jeu complet :
##   godot --headless --path . res://tools/trailer_test.tscn -- [plans=0,3,5]       joue les plans prêts, sans image
##   options : figures=windsurf|windfoil|wingfoil (toutes les figures), actions (toutes les actions), cameras (toutes les caméras), pas=2 (une image vidéo sur 2)
##   image : xvfb-run godot --path . --resolution 640x360 res://tools/trailer_test.tscn -- film=/dossier plans=0 [taille=960x540] [fps=30] [de=0] [a=99]
##   ui film=/dossier : la page par les vraies touches (F8, onglets, H, Échap), une image par onglet
##   ui film_entier film=/dossier : la page Trailer par les vrais clics (timeline, durée, place d'un rider, lecture, aperçu, rendu et assemblage de 3 scènes)
##   styles (un plan par style tout fait), hasard=sport, reglages (onglet STYLE : chaque valeur posée, relue, et rendue au joueur)
##   avec export : lisse=8 (passes), images=45 (début du plan seulement), rendu (vraie image 3D au lieu du code-barres ; export=360 possible), nofond (lointain net)
##   raccord : le premier plan choisi sous cinq temps ; export=1080 [son] : vraie prise, relue par trailer_export.py
##   scenes ou scenes=h1,r3 : scènes de la page Trailer, coupées comme dans le film (images nommées par scène)
##   instants=0.2,0.5,0.8 : seulement ces images de chaque plan (part de sa durée), pour juger le cadre
## Mesures par plan : hauteur et durée du vol, état à la réception, saccade de caméra (degrés par image au carré), rider hors cadre,
##   écart entre le rider dessiné et son tracé, caméra sous l'eau.

var main: Node
var tr: Control
var _busy := false
var _avant := []
var _film := ""
var _plans: Array = []
var _size := Vector2i(960, 540)
var _fps := 30
var _de := 0.0
var _a := 999.0
var _pas := 1
var _export := ""           # export=1080 : vraie prise du mode trailer, 3D coupée, numéro de chaque image en code-barres
var _inst: Array = []      # instants=0.2,0.5 : images fixes, en part de la durée du plan

func _ready() -> void:
	process_priority = -100
	var S := preload("res://scripts/player/trailer_shots.gd")
	_plans = S.PLANS.duplicate(true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("film="):
			_film = a.substr(5)
		elif a.begins_with("taille="):
			_size = Vector2i(int(a.substr(7).get_slice("x", 0)), int(a.get_slice("x", 1)))
		elif a.begins_with("instants="):
			_inst = Array(a.substr(9).split(",")).map(func(e): return float(e))
		elif a.begins_with("export="):
			_export = a.substr(7)
		elif a.begins_with("fps="):
			_fps = int(a.substr(4))
		elif a.begins_with("de="):
			_de = float(a.substr(3))
		elif a.begins_with("a="):
			_a = float(a.substr(2))
		elif a.begins_with("pas="):
			_pas = int(a.substr(4))
		elif a == "actions":
			_plans = S.ACTIONS.map(func(e): return {"nom": e.id, "act": e.id, "cam": "lateral", "ryt": "ralenti", "lieu": "phare_rouge", "lum": "soleil"})
		elif a.begins_with("figures="):
			_plans = S.suite(a.substr(8))       # « toutes les figures » d'un sport
		elif a == "styles" or a.begins_with("hasard="):
			# un plan par style tout fait, ou trois styles au hasard d'un sport
			var St := preload("res://scripts/player/trailer_style.gd")
			var l := St.ready_made()
			if a != "styles":
				l = {}
				for g in 3:
					l["h%d" % g] = St.au_hasard(a.substr(7), 11 + g)
			_plans = l.values().map(func(k): return {"nom": k.nom, "act": "croisiere", "cam": "lateral", "ryt": "normal", "lieu": "phare_rouge",
				"lum": "soleil", "sport": k.sport, "looks": {k.sport: k}, "kd": 0.75})
		elif a == "cameras":
			_plans = S.CAMERAS.map(func(e): return {"nom": e.id, "act": "grand_saut", "cam": e.id, "ryt": e.get("ryt", "ralenti"), "lieu": "phare_rouge", "lum": "soleil"})
	for a in OS.get_cmdline_user_args():
		if a.begins_with("plans="):
			var l := []
			for i in a.substr(6).split(","):
				l.append(_plans[int(i)])
			_plans = l
		elif a == "raccord":
			# le premier plan choisi sous les cinq temps : tout doit être identique sauf le ciel
			var l := []
			for k in S.CINQ:
				var c: Dictionary = _plans[0].duplicate()
				c.merge({"lum": k, "raccord": true, "nom": k}, true)
				l.append(c)
			_plans = l
		elif a.begins_with("sport="):
			for p in _plans:
				p["sport"] = a.substr(6)

	Settings.apply_preset(int(OS.get_environment("QUAL")) if OS.has_environment("QUAL") else 3 if _film != "" else 0)
	for k in ["render_auto", "fullscreen", "vsync", "grain", "motion_blur"]:
		Settings.q[k] = false
	Settings.q["ai_n"] = 5
	Terrain.pending_page = "launch:"
	Terrain._set_id("bretagne")
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(_d: float) -> void:
	if main == null or not main.built or _busy:
		return
	_busy = true
	ScreenTransition._inst._changes.clear()
	if not OS.get_cmdline_user_args().has("ui"):
		# le rideau du lancement, encore en attente, rendrait une image à la caméra du jeu (F8 est refusé pendant ce temps-là)
		ScreenTransition._inst.set_process(false)
		ScreenTransition._inst._phase = 0
	main.set_process(false)
	main.camera.set_process(false)
	print("PRET ", Time.get_ticks_msec())
	main._shot_mode = true
	main.start_free(4)
	main._shot_mode = false
	tr = main.trailer
	tr.ouvre_film = OS.get_cmdline_user_args().has("film_entier")
	_avant = _porte(main.player)      # le matériel du joueur avant toute ouverture du mode
	if not OS.get_cmdline_user_args().has("ui"):
		tr.open()
	print("OUVERT ", tr.active, " ", Time.get_ticks_msec())
	for a in OS.get_cmdline_user_args():
		if a == "scenes" or a.begins_with("scenes="):
			# scènes de la page Trailer, coupées comme dans le film : scenes ou scenes=h1,r3
			var ids := a.substr(7).split(",", false)
			_plans = []
			for i in tr.montage.film.scenes.size():
				var id: String = tr.montage.scene(i).id
				if ids.is_empty() or ids.has(id):
					var c: Dictionary = tr.montage.complet(i)
					c["nom"] = id
					_plans.append(c)
	if OS.get_cmdline_user_args().has("ui"):
		if OS.get_cmdline_user_args().has("film_entier"):
			await _montage()
		else:
			await _ui()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("reglages"):
		_styles()
		get_tree().quit()
		return
	if _export != "":
		await _export_run()
		get_tree().quit()
		return
	for i in _plans.size():
		if _film != "":
			await _shoot(i)
		else:
			_measure(i)
	if _film == "":
		tr.close()
		print("FERME mode=%s rider=%s score=%d" % [main.mode, main.player.state_name(), main.player.score])
		for i in 30:
			main._process(1.0 / 30.0)
	get_tree().quit()

## Onglet STYLE : chaque réglage de chaque sport est vraiment changé et relu ; rien ne doit rester chez le joueur après.
func _styles() -> void:
	const St := preload("res://scripts/player/trailer_style.gd")
	var w: Windsurfer = main.player
	# d'abord ouvrir puis fermer sur le style gardé de la dernière fois
	tr.close()
	_rendu(w)
	tr.open()
	for sp in ["windsurf", "windfoil", "wingfoil"]:
		tr.C.sport = sp
		tr.C.looks = {}
		tr.play()
		for base in [{}, St.au_hasard(sp, 5)]:
			tr._porte(base.duplicate(true))
			var n := 0
			for g in St.groupes(sp):
				for f: Dictionary in St.champs(g[0], sp, w):
					var vals: Array = f.pal.slice(0, 2) + [Color(0.2, 0.4, 0.6)] if f.type == "col" else (f.opts.map(func(o): return o[1]) if f.type == "choix" else [f.de, f.a])
					if f.get("carbone", false):
						vals.append("carbon")
					if str(f.s) == "" and f.type == "choix":
						vals.append(St.valeur(f, w))      # autre modèle = autres lignes : on revient au premier
					if f.k == "country":
						vals = vals.slice(0, 2)
					for v in vals:
						tr._regle(f, v)
						var lu = St.valeur(f, w)
						var veut: String = (v as Color).to_html(false) if v is Color else str(v).trim_prefix("#")
						n += 1
						if (absf(float(lu) - float(v)) > 0.06) if f.type == "num" else str(lu).trim_prefix("#").to_lower() != veut.to_lower():
							print("ECART %s %s : voulu %s, lu %s" % [sp, f.k, veut, lu])
				tr._groupe = g[0]
				tr.tab = "style"
				tr._fill()
			print("REGLAGES %s %s : %d valeurs posees et relues" % [sp, "style" if base.has("nom") else "mon materiel", n])
	tr.close()
	_rendu(w)

func _porte(w: Windsurfer) -> Array:
	const St := preload("res://scripts/player/trailer_style.gd")
	return [St.Custom._file().encode_to_text(), FileAccess.get_file_as_string(St.Custom.PATH), Settings.board_model, Settings.sail_model, Settings.boom_model, Settings.sail_m2,
		w._gs("board_model"), w._gs("sail_model"), w.area, w.board_vol, w.foil, St.SailDesignS.player(), St.RiderLook.player_look(), w.rig.design]

func _rendu(w: Windsurfer) -> void:
	var apres := _porte(w)
	for i in _avant.size():
		if _avant[i] != apres[i]:
			print("PAS RENDU %d : %s | %s" % [i, str(_avant[i]).left(300), str(apres[i]).left(300)])
	print("JOUEUR RENDU ", _avant == apres)

func _cfg(i: int) -> Dictionary:
	var c: Dictionary = tr.C.duplicate()
	c.sport = "windsurf"
	for k in ["kd", "ky", "kf", "kh", "ks"]:      # pas les réglages gardés d'une partie précédente
		c[k] = 1.0
	c.cote = false
	c.raccord = false
	c.recul = 0.0
	c.looks = {}
	c.merge(_plans[i], true)
	tr.C = c
	return c

func _step(s0: float, s1: float) -> void:
	tr.phase = "vue"
	tr._scr = s1
	tr.t = tr._time_at(s1)
	var dt: float = tr.t - tr._time_at(s0)
	tr._dt = dt
	main.time_s = tr._base + tr.t
	main.wind.t = main.time_s
	tr.pre_tick()
	main.player.tick(dt)
	tr.tick(dt)
	tr.camera_tick(dt)

func _measure(i: int) -> void:
	var t0 := Time.get_ticks_msec()
	var c := _cfg(i)
	tr._prepare(c)
	tr._warm(0.0)
	var n := int(tr.duration() * 60.0 / _pas)
	var h := 1.0 * _pas / 60.0
	var w: Windsurfer = main.player
	var hmax := 0.0
	var states := []
	var out := 0
	var jerk := 0.0
	var tj := 0.0
	var gap := 0.0
	var pop := 0.0          # les autres riders, hors saut prévu : ne doivent pas décoller
	var sig := 0.0          # empreinte du rider et de la caméra : deux plans raccord ont la même
	var wet := 0
	var pb := Basis.IDENTITY
	var pw := Vector3.ZERO
	var cam: Camera3D = main.camera
	var vu := {}            # figures vraiment lancées par le jeu
	for k in n:
		_step(maxf((k - 1) * h, 0.0), k * h)
		if w.is_wing() and w.wing_ctl.fig != "":
			vu["%s jusqu'à %.0f %%" % [w.wing_ctl.fig, 100.0 * w.wing_ctl.fig_t]] = w.wing_ctl.fig_t
		if w.state == Windsurfer.S.JIBE:
			vu["jibe %s flip %.1f" % [["lent", "planant", "racing"][w._jb_kind], w._jb_flip_q]] = 1.0
		for e in [["table", w._tt], ["tweak", w._tw], ["pied", w._fo1], ["pieds", w._fo2], ["grab", w.wing_ctl.grab if w.is_wing() else 0.0],
				["tours %.0f" % (w.air_rot / TAU), absf(w.air_rot) / TAU if absf(w.air_rot) > 6.0 else 0.0], ["hélico %.0f" % (w.air_spin / TAU), absf(w.air_spin) / TAU if absf(w.air_spin) > 6.0 else 0.0]]:
			if float(e[1]) > 0.9:
				vu[e[0]] = 1.0
		var st := w.state_name()
		if states.is_empty() or states[-1] != st:
			states.append(st)
		hmax = maxf(hmax, w.pos.y - w.water_h)
		if k < 8 and OS.get_cmdline_user_args().has("debut"):
			print("   debut %.2f s h=%.2f vy=%.2f %s tilt=%.2f" % [k * h, w.pos.y - w.water_h, w.vy, st, w._rig_tilt])
		var q: Vector2 = tr.actors[0].tr.pos(tr.t)
		gap = maxf(gap, Vector2(w.global_position.x, w.global_position.z).distance_to(q))
		sig += cam.global_position.y + cam.global_rotation.y + w.global_rotation.x + w.pos.y
		for o: Dictionary in tr.actors:
			if tr.t < o.tk or tr.t > o.ld + 0.3:
				pop = maxf(pop, o.w.pos.y - o.w.water_h)
		# place du rider dans une image 16:9 (sans écran, la fenêtre est carrée)
		var lp: Vector3 = cam.global_transform.affine_inverse() * (w.global_position + Vector3.UP)
		var ty := tan(deg_to_rad(cam.fov) * 0.5) * -lp.z
		if lp.z > 0.0 or absf(lp.y) > ty or absf(lp.x) > ty * 16.0 / 9.0:
			if out == 0:
				print("  hors cadre a %.1f s : %.2f, %.2f, distance %.0f" % [k * h, lp.x / (ty * 16.0 / 9.0), lp.y / ty, -lp.z])
			out += 1
		if cam.global_position.y < tr._sea_y(cam.global_position.x, cam.global_position.z) + 0.1:
			wet += 1
		var b := cam.global_basis
		if k > 0:
			var e := (pb.inverse() * b).get_euler() / h
			if k > 1 and (e - pw).length() / h > jerk:
				jerk = (e - pw).length() / h
				tj = k * h
			pw = e
		pb = b
	var dep: float = main.terrain.height_fast(w.pos.x, w.pos.z)
	if not vu.is_empty():
		print("  figure : ", vu.keys()[-1] if w.is_wing() and str(vu.keys()[-1]).contains("jusqu") else ", ".join(vu.keys()))
	print("%-2d %-34s %4.1f s  h=%4.1f  %s  hors=%d/%d  saccade=%.0f a %.1f s  ecart=%.2f  hop=%.2f  empreinte=%.5f  noyee=%d  fond=%.0f  riders=%d  (%d ms)" % [i, c.nom, tr.duration(), hmax,
		">".join(states), out, n, rad_to_deg(jerk), tj, gap, pop, sig, wet, dep, tr.actors.size(), Time.get_ticks_msec() - t0])

func _shoot(i: int) -> void:
	var c := _cfg(i)
	DirAccess.make_dir_recursive_absolute(_film)
	tr._prepare(c)
	tr._warm(0.0)
	print("FILM %s %.1f s" % [c.nom, tr.duration()])
	tr.visible = false
	for l in main.get_children():
		if l is CanvasLayer and l.layer != 0:
			l.visible = false
	main.hud.visible = false
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = _size
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	vp.disable_3d = false
	var h := 1.0 / _fps
	var n := int(minf(tr.duration(), _a) * _fps)
	var k0 := int(_de * _fps)
	RenderingServer.render_loop_enabled = false
	if not _inst.is_empty():
		# quelques images fixes par plan : de quoi juger le cadre sans tout dessiner
		var k := 0
		for j in _inst.size():
			var kj := int(_inst[j] * n)
			while k <= kj:
				RenderingServer.render_loop_enabled = k >= kj - 1
				vp.disable_3d = k < kj - 1
				_play(k, h)
				if k >= kj - 1:
					await (get_tree().process_frame if DisplayServer.get_name() == "headless" else RenderingServer.frame_post_draw)
				k += 1
			print("  rider vu en %s, camera %s, rider %s" % [main.camera.unproject_position(main.player.global_position) / vp.get_visible_rect().size, main.camera.global_position, main.player.global_position])
			if DisplayServer.get_name() == "headless":
				continue
			var im := vp.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.save_jpg(_film + ("/%s_%d.jpg" % [c.nom, j] if c.has("_s") else "/p%02d_%d.jpg" % [i, j]), 0.93)
			print("  image %s %d %d ms" % [c.nom, j, Time.get_ticks_msec()])
		return
	for k in range(maxi(k0 - 12, 0)):
		_play(k, h)
	RenderingServer.render_loop_enabled = true
	for k in range(maxi(k0 - 12, 0), n):
		_play(k, h)
		if k % _pas != 0:
			continue
		await RenderingServer.frame_post_draw
		if k < k0:
			continue
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(_film + "/p%02d_%04d.jpg" % [i, k], 0.93)
		if k % 10 == 0:
			print("  image %d/%d %d ms" % [k, n, Time.get_ticks_msec()])
		await get_tree().process_frame

func _key(k: int) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = on
		Input.parse_input_event(e)
		await get_tree().process_frame

## La page par les vraies touches et les vrais clics : F8, chaque onglet photographié (3D coupée), H, Échap.
func _ui() -> void:
	DirAccess.make_dir_recursive_absolute(_film)
	RenderingServer.render_loop_enabled = true
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1600, 1000)
	main.set_process(true)
	main.camera.set_process(true)
	for i in 60:
		get_viewport().disable_3d = true
		await get_tree().process_frame
	await _key(KEY_F8)
	for i in 10:
		await get_tree().process_frame
	print("F8 ", tr.active, " phase=", tr.phase)
	if not tr.active:
		return
	for nm in ["PLANS", "ACTION", "CAMÉRA", "RALENTIS", "DÉCOR", "STYLE", "EXPORT"]:
		var b: Button = null
		for o in tr.find_children("*", "Button", true, false):
			if o.text == nm and o.is_visible_in_tree():
				b = o
		if b == null:
			print("onglet introuvable ", nm)
			continue
		for on in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = on
			e.position = b.get_global_rect().get_center()
			e.global_position = e.position
			Input.parse_input_event(e)
			await get_tree().process_frame
		for i in 4:
			get_viewport().disable_3d = true
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_film + "/ui_%s.png" % tr.tab)
		print("onglet ", nm, " -> ", tr.tab)
	await _key(KEY_H)
	print("H, panneau visible : ", tr._root.visible)
	await _key(KEY_H)
	var q62: Dictionary = {"s": Settings.q.get("render_scale"), "a": Settings.q.get("render_auto")}
	Settings.q["render_scale"] = 0.62      # sinon l'échelle vaut déjà 1 et l'essai ne prouve rien
	Settings.q["render_auto"] = false
	main._apply_quality()
	var ech := get_viewport().scaling_3d_scale
	for on in [true, false]:
		tr.X.net = on
		for i in 5:
			await get_tree().process_frame
		print("aperçu net %s : echelle %.2f (avant %.2f), tenue %s" % [on, get_viewport().scaling_3d_scale, ech, main.perf.hold])
	Settings.q["render_scale"] = q62.s
	Settings.q["render_auto"] = q62.a
	main._apply_quality()
	tr._five()
	print("cinq temps, liste : ", tr.liste.size())
	tr.liste.clear()
	await _key(KEY_ESCAPE)
	for i in 30:
		await get_tree().process_frame
	for p in ["user://trailer_film.json", "user://trailer_rendu.json"]:
		DirAccess.remove_absolute(p)      # le film d'essai ne doit pas servir au banc suivant
	print("FERME actif=%s mode=%s pause=%s rider=%s" % [tr.active, main.mode, main.paused, main.player.state_name()])

## La vraie prise, du bouton FILMER au fichier : tools/trailer_export.py relit les numéros dans la vidéo.
## La 3D est coupée (sans carte graphique, une image 4K prendrait une minute) : on juge l'enregistreur, pas le rendu.
func _export_run() -> void:
	tr.X.res = _export
	tr.X.fps = _fps if _fps != 30 else 60
	tr.X.son = OS.get_cmdline_user_args().has("son")
	tr.X.lisse = 1
	tr.SIZES["360"] = Vector2i(640, 360)
	var nmax := 1 << 30
	for a in OS.get_cmdline_user_args():
		if a.begins_with("lisse="):
			tr.X.lisse = int(a.substr(6))
		elif a.begins_with("images="):
			nmax = int(a.substr(7))
	var rendu := OS.get_cmdline_user_args().has("rendu")
	var cl := CanvasLayer.new()
	cl.layer = 120
	add_child(cl)
	var bar := Bar.new()
	bar.tr = tr
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(bar)
	cl.visible = not rendu
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 800)
	RenderingServer.render_loop_enabled = true
	main.set_process(true)
	main.camera.set_process(true)
	var l := []
	for i in _plans.size():
		l.append(_cfg(i).duplicate())
		if OS.get_cmdline_user_args().has("nofond"):
			l[-1]["fond"] = false
	var avant := [get_window().content_scale_mode, get_window().content_scale_size, Engine.max_fps, Settings.q.duplicate(true)]
	tr.film(l)
	var sc := 9.0
	var t0 := Time.get_ticks_msec()
	var i := 0
	while tr.phase != "" and Time.get_ticks_msec() - t0 < 1500000:
		get_viewport().disable_3d = not (rendu and tr.phase == "film")
		if tr.phase == "film":
			tr._n = mini(tr._n, nmax)
			sc = minf(sc, get_viewport().scaling_3d_scale)
			if i % 37 == 0 and not rendu:
				OS.delay_msec(300)      # à-coups du PC : la vidéo ne doit pas les voir
		i += 1
		await get_tree().process_frame
		if tr.phase in ["vue"]:
			break
	print("EXPORT %s images=%d duree=%.2f s echelle3D_min=%.2f taille=%s (%d ms)" % [tr._made, tr._n, tr.duration(), sc, tr._out(), Time.get_ticks_msec() - t0])
	var apres := [get_window().content_scale_mode, get_window().content_scale_size, Engine.max_fps, Settings.q.duplicate(true)]
	print("REGLAGES RENDUS ", avant == apres)
	for k in 200:
		await get_tree().process_frame

class Bar extends Control:
	var tr: Control
	func _ready() -> void:
		process_priority = 1000       # après le mode trailer : le numéro de l'image en cours
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.2, 0.4, 0.6))
		var k: int = tr._fi
		var c := s.x / 24.0
		for i in 16:
			draw_rect(Rect2(c * (i + 4), c, c, c), Color.WHITE if (k >> i) & 1 else Color.BLACK)
		# trait vertical d'un pixel sur deux : gris uni si l'image a été agrandie
		for i in 200:
			draw_rect(Rect2(400 + i * 2, int(s.y * 0.6), 1, 100), Color.WHITE)
			draw_rect(Rect2(401 + i * 2, int(s.y * 0.6), 1, 100), Color.BLACK)

func _play(k: int, h: float) -> void:
	tr.phase = "banc"
	tr._scr = k * h
	var old: float = tr.t
	tr.t = tr._time_at(tr._scr)
	tr._dt = maxf(tr.t - old, 0.0)
	tr._last_us = 0
	main._process(tr._dt)
	Engine.time_scale = clampf(tr._dt / (1.0 / 30.0), 0.001, 4.0)
	main.hud.visible = false

func _clic(p: Vector2, b := MOUSE_BUTTON_LEFT, vers := Vector2.INF) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.position = p
	e.global_position = p
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	if vers != Vector2.INF:
		for i in 6:
			var m := InputEventMouseMotion.new()
			m.position = p.lerp(vers, (i + 1) / 6.0)
			m.global_position = m.position
			m.relative = (vers - p) / 6.0
			m.button_mask = MOUSE_BUTTON_MASK_LEFT if b == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
			Input.parse_input_event(m)
			await get_tree().process_frame
		p = vers
	var f := e.duplicate()
	f.pressed = false
	f.position = p
	f.global_position = p
	Input.parse_input_event(f)
	await _images(3)

func _images(n: int) -> void:
	for i in n:
		get_viewport().disable_3d = true
		await get_tree().process_frame

## Attend que la scène demandée soit calculée ; rend la plus longue image (ms).
func _pret() -> int:
	var pire := 0
	await _images(2)
	while tr.phase == "charge":
		var z := Time.get_ticks_msec()
		await _images(1)
		pire = maxi(pire, Time.get_ticks_msec() - z)
	return pire

## 3D coupée, une prise propre est toute noire : la moindre lumière est un bout de la page.
func _page_filmee(nm: String, sorties: Array) -> void:
	for o: String in sorties:
		var png := _film + "/prise.png"
		OS.execute("ffmpeg", ["-nostdin", "-y", "-loglevel", "error", "-sseof", "-0.2", "-i", o.get_basename() + ".avi", "-frames:v", "1", "-vf", "scale=320:180", png])
		var im := Image.load_from_file(png)
		var maxi_ := 0.0
		for y in im.get_height():
			for x in im.get_width():
				maxi_ = maxf(maxi_, im.get_pixel(x, y).get_luminance())
		print("%s %s : lumiere maxi %.3f, %s" % [nm, o.get_file(), maxi_, "PROPRE" if maxi_ < 0.06 else "LA PAGE EST FILMEE"])

func _bouton(nm: String) -> void:
	for o in tr.find_children("*", "Button", true, false):
		if o.text == nm and o.is_visible_in_tree():
			await _clic(o.get_global_rect().get_center())
			return
	print("bouton introuvable ", nm)

func _photo(nm: String) -> void:
	await _images(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_film + "/" + nm + ".png")

func _montage() -> void:
	DirAccess.make_dir_recursive_absolute(_film)
	RenderingServer.render_loop_enabled = true
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1600, 1000)
	main.set_process(true)
	main.camera.set_process(true)
	await _images(40)
	await _key(KEY_F8)
	await _images(6)
	var M: Control = tr.montage
	M.sans_3d = true
	var t0 := Time.get_ticks_msec()
	while M._fil != null:
		await _images(1)
	print("PAGE on=%s scenes=%d onglet=%s son pret en %d ms, %.3f s" % [M.on, M.film.scenes.size(), tr.tab, Time.get_ticks_msec() - t0, M._bande.stream.get_length()])
	M._bande.stream.save_to_wav(_film + "/bande.wav")
	await _photo("film")
	var P: Control = M._piste
	var ou := func(i: int, u: float, y: float) -> Vector2: return P.global_position + Vector2((M.temps_avant(i) + u * float(M.scene(i).temps) - P.x0) * P.ppt(), y * P.size.y)
	await _clic(ou.call(6, 0.5, 0.45))
	var z := Time.get_ticks_msec()
	var pire: int = await _pret()
	print("CLIC sur la scene 6 -> ", M.sel, " ", tr.C.nom, ", prete en ", Time.get_ticks_msec() - z, " ms, plus longue image ", pire, " ms")
	await _bouton("SCÈNE")
	await _photo("scene")
	var tot: float = M.temps_avant(M.film.scenes.size())
	var d0 := [M.scene(6).temps, M.scene(7).temps]
	await _clic(ou.call(6, 1.0, 0.45), MOUSE_BUTTON_LEFT, ou.call(6, 1.0, 0.45) - Vector2(P.ppt(), 0))
	print("BORD %s -> %s, total %.1f -> %.1f" % [d0, [M.scene(6).temps, M.scene(7).temps], tot, M.temps_avant(M.film.scenes.size())])
	await _key(KEY_LEFT)
	print("FLECHE -> ", M.sel)
	await _bouton("CAMÉRA")
	await _photo("camera")
	var c: Vector2 = M.cadre().get_center()
	var k0: float = tr.C.kaz
	await _pret()
	await _clic(c, MOUSE_BUTTON_RIGHT, c + Vector2(100, 0))
	print("TOURNE kaz %.0f -> %.0f, garde dans la scene : %s" % [k0, tr.C.kaz, M.modifiee(M.scene())])
	M.souris = "perso"
	var p0: Vector2 = tr._place[0]
	await _clic(c, MOUSE_BUTTON_LEFT, c + Vector2(60, 20))
	await _pret()
	print("RIDER deplace de %.1f m, pos=%s" % [p0.distance_to(tr._place[0]), tr.C.pos])
	await _images(25)
	print("ENREGISTRE ", M.scene().plan.get("pos"), " ", FileAccess.file_exists(M.PATH))
	M.annule()
	M.annule()
	await _images(3)
	await _key(KEY_P)
	print("PAUSE ", tr._pause)
	await _pret()
	M.va_a(0.5)
	await _pret()
	await _images(3)
	print("ARRET SUR %.2f s, pause=%s, rider=%s" % [tr._scr, tr._pause, main.player.state_name()])
	await _bouton("DÉCOR")
	await _photo("decor")
	# lecture en direct de trois petites scènes
	t0 = Time.get_ticks_msec()
	M.lire(26, 29)
	var vu := {}
	while M.joue and Time.get_ticks_msec() - t0 < 60000:
		vu[M._ji] = true
		await _images(1)
	print("LU EN DIRECT ", vu.keys(), " ", Time.get_ticks_msec() - t0, " ms, fin sur la scene ", M.sel, " phase ", tr.phase)
	# aperçu de ces trois scènes, puis lecture sans pause
	M.prepare_apercu()
	M._capt = [27, 28]
	t0 = Time.get_ticks_msec()
	while M.capte and Time.get_ticks_msec() - t0 < 60000:
		await _images(1)
	M.stoppe(false)
	for i in [26, 27, 28]:
		await _photo("lecture"); print("APERCU %d : %s" % [i, DirAccess.get_files_at(M.dossier(i))])
	t0 = Time.get_ticks_msec()
	M.lire(27, 29)
	while M.joue and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	print("LU DEPUIS L'APERCU en %d ms (attendu %d)" % [Time.get_ticks_msec() - t0, roundi(1000.0 * (M.debut(29) - M.debut(27)))])
	# échap pendant une lecture : la page reste ouverte
	M.lire(26)
	await _images(5)
	await _key(KEY_ESCAPE)
	print("ECHAP lecture=%s page=%s ouvert=%s" % [M.joue, M.on, tr.active])
	# rendu et assemblage : trois scènes
	tr.X.res = "1080"
	tr.X.lisse = 1
	M.note(tr.C)
	M.film.scenes = [M.scene(1), M.scene(26), M.scene(27)]
	M.sel = 0
	M.prepare_apercu()
	t0 = Time.get_ticks_msec()
	while (M.capte or M._video_pid != 0) and Time.get_ticks_msec() - t0 < 120000:
		await _images(1)
	M.stoppe(false)
	print("VIDEO D'APERCU en %d ms : %s" % [Time.get_ticks_msec() - t0, M._video])
	M.choisit(0, false)
	await _pret()
	await _bouton("FILMER CE PLAN")
	print("PRISE lancee=%s" % M.rend)
	t0 = Time.get_ticks_msec()
	while M.rend and Time.get_ticks_msec() - t0 < 100000:
		await _images(1)
	_page_filmee("PRISE SEULE", tr._made)
	tr.X.qmax = not tr.X.qmax      # autre réglage : la scène est à refaire
	M.rendre(M.a_rendre())
	t0 = Time.get_ticks_msec()
	while M.rend and Time.get_ticks_msec() - t0 < 200000:
		await _images(1)
	print("RENDU en %d ms, %d scenes, son remis=%s" % [Time.get_ticks_msec() - t0, M._rendu.size(), tr.X.son])
	_page_filmee("FILM ENTIER", tr._made)
	for id in M._rendu:
		var o: String = M._rendu[id].out
		OS.execute("ffmpeg", ["-nostdin", "-y", "-loglevel", "error", "-i", o.get_basename() + ".avi", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", o])
		print("  ", id, " ", o, " ", FileAccess.file_exists(o), " son ", FileAccess.file_exists(M._rendu[id].wav))
	print("RESTE A RENDRE ", M.a_rendre(), ", images ", range(3).map(M.images))
	await M.assemble()
	await get_tree().create_timer(4.0, true, false, true).timeout
	M.scene(1).plan["kd"] = 1.5
	print("APRES UNE RETOUCHE, a refaire : ", M.a_rendre())
	await _key(KEY_ESCAPE)
	await _images(20)
	print("FERME actif=%s mode=%s musique coupee=%s projection=%d" % [tr.active, main.mode, AudioServer.is_bus_mute(AudioServer.get_bus_index("Musique")), main.camera.projection])
