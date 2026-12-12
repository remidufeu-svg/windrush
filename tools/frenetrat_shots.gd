extends Node
## Captures de la map Frénétrat : godot --path . res://tools/frenetrat_shots.tscn -- <dossier> [plan] [few]
## Lance le mode libre sur Frénétrat, masque le HUD et photographie la côte ; "plan" = vue de dessus
## ombrée calculée depuis Terrain.height (sans rendu 3D).

const VIEWS := [
	["1_aerienne_sud", Vector3(0.0, 620.0, 560.0), Vector3(0.0, 0.0, -420.0)],
	["2_aerienne_nord", Vector3(250.0, 520.0, -1500.0), Vector3(0.0, 0.0, -150.0)],
	["3_phare", Vector3(150.0, 40.0, -420.0), Vector3(430.0, 8.0, -720.0)],
	["4_plage", Vector3(-60.0, 4.0, -260.0), Vector3(20.0, 4.0, 30.0)],
	["5_pointe_est", Vector3(200.0, 12.0, -520.0), Vector3(620.0, 15.0, -380.0)],
	["6_pointe_ouest", Vector3(-150.0, 12.0, -520.0), Vector3(-620.0, 10.0, -300.0)],
	["7_depart_libre", Vector3(-96.0, 3.0, -95.0), Vector3(-96.0, 2.0, -600.0)],
	["8_ile_anse", Vector3(610.0, 6.0, -700.0), Vector3(600.0, 6.0, -880.0)],
	["9_chaussee", Vector3(470.0, 14.0, -640.0), Vector3(590.0, 4.0, -860.0)],
	["10_anse_galets", Vector3(-380.0, 8.0, -560.0), Vector3(-470.0, 6.0, -330.0)],
	["11_plage_est", Vector3(700.0, 10.0, -620.0), Vector3(800.0, 6.0, -340.0)],
	["12_ile_aerienne", Vector3(380.0, 160.0, -700.0), Vector3(620.0, 0.0, -900.0)],
]

var main: Node
var cam: Camera3D
var _t := 0.0
var _i := -1
var _dir := ""
var VIEWS_ := VIEWS

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Terrain._set_id("frenetrat")
	_dir = ProjectSettings.globalize_path("res://shots/" + (args[0] if args.size() > 0 else "frenetrat"))
	DirAccess.make_dir_recursive_absolute(_dir)
	if args.has("plan"):
		_plan()
		get_tree().quit()
		return
	if args.has("few"):
		VIEWS_ = [VIEWS[0], VIEWS[2], VIEWS[3]]
	if args.has("new"):
		VIEWS_ = VIEWS.slice(7)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

## Vue de dessus ombrée : 1 px = 4 m, mer bleue selon la profondeur, terre ombrée.
func _plan() -> void:
	var t := Terrain.new()
	var x0 := -1300.0
	var x1 := 1300.0
	var z0 := -1500.0
	var z1 := 500.0
	var px := 3.0
	var w := int((x1 - x0) / px)
	var h := int((z1 - z0) / px)
	var hs := PackedFloat32Array()
	hs.resize(w * h)
	for j in h:
		for i in w:
			hs[j * w + i] = t.height(x0 + i * px, z0 + j * px)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var L := Vector3(-0.6, 0.7, -0.4).normalized()
	for j in h:
		for i in w:
			var v := hs[j * w + i]
			var hx := hs[j * w + mini(i + 1, w - 1)] - hs[j * w + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, h - 1) * w + i] - hs[maxi(j - 1, 0) * w + i]
			var n := Vector3(-hx / (2.0 * px), 1.0, -hz / (2.0 * px)).normalized()
			var sh := clampf(n.dot(L) * 1.25, 0.25, 1.15)
			var c: Color
			if v < 0.0:
				var d := clampf(-v / 25.0, 0.0, 1.0)
				c = Color(0.55, 0.78, 0.78).lerp(Color(0.06, 0.2, 0.32), sqrt(d))
				if v > -1.2:
					c = c.lerp(Color(0.8, 0.85, 0.75), 0.35)
			elif v < 2.6:
				c = Color(0.88, 0.82, 0.66) * sh
			else:
				var steep := 1.0 - smoothstep(0.6, 0.85, n.y)
				c = Color(0.42, 0.5, 0.33).lerp(Color(0.78, 0.8, 0.74), steep) * sh
			img.set_pixel(i, j, c)
	# phare
	var lh: Vector2 = Terrain.lighthouse()
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var pi_ := int((lh.x - x0) / px) + dx
			var pj := int((lh.y - z0) / px) + dy
			if pi_ >= 0 and pj >= 0 and pi_ < w and pj < h:
				img.set_pixel(pi_, pj, Color(0.9, 0.1, 0.1))
	for b: Vector3 in Terrain.beacons():
		var bi := int((b.x - x0) / px)
		var bj := int((b.y - z0) / px)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if bi + dx >= 0 and bj + dy >= 0 and bi + dx < w and bj + dy < h:
					img.set_pixel(bi + dx, bj + dy, Color(1.0, 0.85, 0.0))
	var fs: Vector3 = Terrain.free_spawn_pos()
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			img.set_pixel(clampi(int((fs.x - x0) / px) + dx, 0, w - 1), clampi(int((fs.z - z0) / px) + dy, 0, h - 1), Color(1, 1, 1))
	img.save_png(_dir.path_join("0_plan.png"))
	print("PLAN ", w, "x", h)
	t.free()

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	if _i < 0:
		main.start_free(4)
		main.hud.visible = false
		main.menu.hide_all()
		cam = Camera3D.new()
		cam.fov = 60.0
		cam.far = 6000.0
		main.add_child(cam)
		_i = 0
		_t = 0.0
		return
	cam.make_current()
	if main.menu.visible:
		main.menu.hide_all()
	var v = VIEWS_[_i]
	cam.look_at_from_position(v[1], v[2], Vector3.UP if absf((v[2] - v[1]).normalized().y) < 0.99 else Vector3(0, 0, -1))
	_t += delta
	if _t > 2.0:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join(str(v[0]) + ".png"))
		print("CAPTURE ", v[0], " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		_i += 1
		_t = 0.0
		if _i >= VIEWS_.size():
			get_tree().quit()
