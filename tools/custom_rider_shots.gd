extends Control
## Banc de CUSTOM > RIDER seule, sur le fond des menus : chaque onglet en image, avec de vrais clics.
##   godot --path . --resolution 1920x1080 res://tools/custom_rider_shots.tscn -- sortie=/tmp/rider [onglets=face,suit] [test]
## "test" : clics sur chaque réglage, sauvegarde relue, une ligne « BILAN » (marche aussi en --headless).
## user:// est modifié : lancer avec un HOME à part (HOME=/tmp/h).
const CustomPage := preload("res://scripts/ui/custom_page.gd")
const SetupBg := preload("res://scripts/ui/setup_bg.gd")
const Custom := preload("res://scripts/core/custom.gd")
const Look := preload("res://scripts/player/rider_look.gd")

var _out := "/tmp/rider"
var _list := ["face", "body", "suit", "helmet", "vest", "cap", "glasses"]
var _test := false
var page: Control
var rider: Control
var _bad := 0


class Bg extends Control:
	func _draw() -> void:
		draw_texture_rect(SetupBg.blue_tex(), Rect2(Vector2.ZERO, size), false)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("sortie="):
			_out = a.trim_prefix("sortie=")
		elif a.begins_with("onglets="):
			_list = Array(a.trim_prefix("onglets=").split(","))
		elif a == "test":
			_test = true
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1920, 1080)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := Bg.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	DirAccess.make_dir_recursive_absolute(_out)
	page = CustomPage.new()
	add_child(page)
	page.call("build", UITheme.ui_scale(self))
	var t0 := Time.get_ticks_msec()
	page.call("set_space", 1, "RIDER")
	rider = page.get("_rider")
	print("ouverture : %d ms" % (Time.get_ticks_msec() - t0))
	await _run()
	get_tree().quit(1 if _bad > 0 else 0)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _click(c: Control, at := Vector2(0.5, 0.5)) -> void:
	var p := c.get_global_transform() * (c.size * at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		get_viewport().push_input(e, true)
	await _wait(1)


func _run() -> void:
	await _wait(3)
	if _test:
		await _check()
		return
	for id: String in _list:
		await _click(rider.get("_tabs"), Vector2((_idx(id) + 0.5) / 7.0, 0.5))
		var booth: Node = rider.get("_booth")
		while not (booth.get("queue") as Array).is_empty():
			await _wait(1)
		var pv: Object = rider.get("_prev")
		for i in 60:
			pv.call("_process", 0.05)
		await _wait(3)
		get_viewport().get_texture().get_image().save_png(_out.path_join(id + ".png"))


func _idx(id: String) -> int:
	var tabs: Array = rider.TABS
	for i in tabs.size():
		if tabs[i][0] == id:
			return i
	return 0


func _check() -> void:
	var n := 0
	var screen := get_viewport_rect()
	for d in rider.TABS:
		await _click(rider.get("_tabs"), Vector2((_idx(d[0]) + 0.5) / 7.0, 0.5))
		if rider.get("_tab") != d[0]:
			_fail("onglet %s" % d[0])
		var rows: Dictionary = rider.get("_rows")
		for key: String in rows:
			for c: Control in rows[key]:
				if not c.is_visible_in_tree():
					continue
				if not screen.encloses(c.get_global_rect()):
					_fail("%s sort de l'écran" % key)
				if c.has_meta("v"):
					await _click(c)
					_same(key, c.get_meta("v"))
					n += 1
				else:
					for v in [0.25, 0.75]:
						await _click(c, Vector2(v, 0.8))
						_same(key, v > 0.5)
						n += 1
	# un réglage d'une pièce retirée la fait porter ; casque et casquette s'excluent
	rider.call("_save", "cap", false)
	rider.call("_save", "helmet", true)
	rider.call("_save", "cap_col", "#101114")
	_same("cap", true)
	_same("helmet", false)
	# une sauvegarde d'avant, avec les deux, n'est pas touchée à l'ouverture
	Custom.set_many("rider", {"cap": true, "helmet": true, "head": "30"})
	rider.call("refresh")
	_same("cap", true)
	_same("helmet", true)
	for key: String in Look.DEFAULTS:
		if key not in rider.get("_rows") and key not in ["build_k", "f_jaw", "f_nose", "f_cheek"]:
			_fail("réglage absent de la page : " + key)
	print("BILAN : %d clics, %d erreur(s)" % [n, _bad])


func _same(key: String, v: Variant) -> void:
	var f := ConfigFile.new()
	f.load(Custom.PATH)
	var got: Variant = f.get_value("rider", key, Look.DEFAULTS[key])
	if str(got) != str(v):
		_fail("%s : %s au lieu de %s" % [key, got, v])


func _fail(t: String) -> void:
	_bad += 1
	print("ERREUR ", t)
