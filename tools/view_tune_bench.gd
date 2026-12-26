extends "res://tools/tack_bench.gd"
## Mode réglage (F4), sans la carte, environ 20 s : régler une vue ne doit toucher ni le planchiste
## ni les autres vues, et la molette sur le panneau ne doit changer aucune valeur.
##   godot --headless --path . res://tools/view_tune_bench.tscn --      options : wing, foil, libre, vent=
## Le jeu avance 8 s, se met en pause, F4 s'ouvre, chaque curseur du POV est poussé, puis on passe
## aux autres vues. Sortie : une ligne OK / RATÉ par contrôle, et le nombre de ratés.

const TuneMode := preload("res://scripts/player/tune_mode.gd")

class Host extends Node:
	var player: Node
	var paused := true

var _bad := 0
var _t: Control

func _ready() -> void:
	_kts = 22.0
	for a in OS.get_cmdline_user_args():
		if a == "wing":
			_wing = true
		elif a == "foil":
			_foil = true
		elif a == "libre":
			_free = true
		elif a.begins_with("vent="):
			_kts = float(a.substr(5))
	get_window().size = Vector2i(1920, 1080)
	_build()
	if _foil:
		Settings.board_model = "foil"
		w.apply_gear()
	var host := Host.new()
	host.player = w
	add_child(host)
	_t = TuneMode.new()
	_t.main = host
	_t.camera = m.camera
	add_child(_t)
	for i in 5:
		await get_tree().process_frame
	for side: float in [1.0, -1.0]:
		await _pov(side)
	await _wheel()
	print("RATÉS : %d" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)

func _check(ok: bool, txt: String) -> void:
	print(("OK    " if ok else "RATÉ  ") + txt)
	if not ok:
		_bad += 1

func _bones() -> Array:
	return (w.rider as MeshyRider)._g.duplicate()

## Plus grand déplacement d'un os (cm).
func _moved(a: Array, b: Array) -> float:
	var d := 0.0
	for i in a.size():
		d = maxf(d, (a[i] as Transform3D).origin.distance_to((b[i] as Transform3D).origin) * 100.0)
	return d

func _head_scale() -> float:
	var r := w.rider as MeshyRider
	return r._sk.get_bone_pose_scale(r._idx["Head"]).x

## Image du jeu en pause : la caméra et le panneau tournent, le planchiste non.
func _still(n: int) -> void:
	for i in n:
		m.camera.follow(DT)
		_t._process(DT)
		await get_tree().process_frame

func _pov(side: float) -> void:
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(100.0 * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	m.camera.mode = 4
	m.camera.reset()
	for i in 60 * 8:
		_hold(100.0 * side)
		if _free:
			(w.rider as MeshyRider)._style = {"free_body": 1.0}
		_frame()
	print("BORD %+d  %s, %.1f nds" % [int(side), w.state_name(), w.vh.length() * 1.944])
	var ref := _bones()
	var rig := w.rig.transform
	_t._tab = "cam"
	_t.open()
	await _still(3)
	_check(_moved(ref, _bones()) < 0.05, "ouvrir F4 : planchiste déplacé de %.1f cm" % _moved(ref, _bones()))
	var cams := var_to_str([Tuning.cam_of(0), Tuning.cam_of(1)])
	var body := var_to_str(Tuning.snapshot().slice(1, 9))
	var base := Tuning.snapshot()
	var worst := 0.0
	var worst_k := ""
	for p: Array in Tuning.cam_params(4):
		if p[0] == "__" or p[0] == "hide_head":
			continue
		var sl: HSlider = _t._spins[p[0]][0]
		sl.value = lerpf(p[2], p[3], 0.7)
		await _still(1)
		var d := _moved(ref, _bones())
		if d > worst:
			worst = d
			worst_k = p[0]
	await _still(60)
	worst = maxf(worst, _moved(ref, _bones()))
	_check(worst < 0.05, "curseurs du POV : planchiste déplacé de %.1f cm (%s)" % [worst, worst_k])
	_check(w.rig.transform.is_equal_approx(rig), "curseurs du POV : gréement immobile")
	_check(var_to_str([Tuning.cam_of(0), Tuning.cam_of(1)]) == cams, "curseurs du POV : caméras poursuite et rapprochée inchangées")
	_check(var_to_str(Tuning.snapshot().slice(1, 9)) == body, "curseurs du POV : réglages du corps et de la voile inchangés")
	for v: int in [0, 1]:
		_t._set_view(v)
		await _still(3)
		_check(_moved(ref, _bones()) < 0.05 and _head_scale() > 0.5, "vue %s : planchiste déplacé de %.1f cm, tête %s" % [NAMES[v], _moved(ref, _bones()), "visible" if _head_scale() > 0.5 else "ABSENTE"])
	_t._set_view(4)
	await _still(3)
	_check(_head_scale() < 0.5, "retour au POV : tête masquée")
	# les vrais réglages du corps agissent toujours, et RETOUR les défait
	if not _wing:
		_t._set_tab("rider")
		await _still(3)
		_check(_moved(ref, _bones()) < 0.05 and _head_scale() > 0.5, "onglet PERSONNAGE : planchiste déplacé de %.1f cm, tête visible" % _moved(ref, _bones()))
		# pose de pause installée (recalculée plusieurs fois sans lissage), point de comparaison
		for i in 80:
			w.tune_refresh_rig()
		var fresh := _bones()
		var key0 := Tuning.rider_key()
		await get_tree().create_timer(0.8).timeout
		_t._cur = Tuning.snapshot()
		Tuning.add_point("both", "bassin", "t", 1, -0.12)
		_t._changed()
		await _still(60)
		var on := _moved(fresh, _bones())
		_check(on > 1.0, "bassin baissé de 12 cm : planchiste déplacé de %.1f cm" % on)
		_t._undo_last()
		await _still(60)
		# la pose en pause dépend un peu du chemin suivi (quelques cm) : on contrôle la valeur
		_check(Tuning.rider_key() == key0 and _t._rider_key == key0, "RETOUR : réglage du bassin rendu et réappliqué")
	Tuning.restore(base)
	_t.close(true)

func _wheel() -> void:
	_t.open()
	for tab: String in ["cam", "rider", "sail"]:
		_t._set_tab(tab)
		await _still(5)
		var key := Tuning.snap_key(Tuning.snapshot())
		var sc: ScrollContainer = _t._body.get_parent()
		var n := 0
		for k: String in _t._spins:
			for c: Control in [_t._spins[k][0], _t._spins[k][1]]:
				sc.ensure_control_visible(c)
				await get_tree().process_frame
				await get_tree().process_frame
				var at := c.get_global_rect().get_center()
				if not sc.get_global_rect().has_point(at):
					continue
				n += 1
				for b: int in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
					for down: bool in [true, false]:
						var e := InputEventMouseButton.new()
						e.button_index = b as MouseButton
						e.pressed = down
						e.factor = 1.0
						e.position = at
						e.global_position = at
						get_viewport().push_input(e, true)
		sc.scroll_vertical = 0
		await get_tree().process_frame
		var at0 := (_t._spins.values()[0][0] as Control).get_global_rect().get_center()
		var e2 := InputEventMouseButton.new()
		e2.button_index = MOUSE_BUTTON_WHEEL_DOWN
		e2.pressed = true
		e2.factor = 1.0
		e2.position = at0
		e2.global_position = at0
		get_viewport().push_input(e2, true)
		await get_tree().process_frame
		_check(Tuning.snap_key(Tuning.snapshot()) == key, "molette, onglet %s : %d champs survolés, aucune valeur changée" % [tab, n])
		if sc.get_v_scroll_bar().max_value > sc.size.y + 1.0:
			_check(sc.scroll_vertical > 0, "molette, onglet %s : la liste défile (%d px)" % [tab, sc.scroll_vertical])
	_t.close(true)
