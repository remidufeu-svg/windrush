class_name StormChallenge
extends Node
## STORM CHALLENGE : manche chronométrée au bord de la côte, dans une grosse tempête.
## Le but est d'enchaîner les figures (sauts, rotations, surf de vague) : le score de la
## manche est celui du planchiste, remis à zéro au départ. Meilleur score gardé sur le disque.

signal message(text: String, kind: String)

const HEAT_S := 180.0
const SAVE_PATH := "user://storm_challenge.cfg"
## Départ : devant la plage, dans la zone des vagues de bord.
const SPAWN := Vector3(60.0, 0.0, -110.0)

var active := false
var done := false
var left := HEAT_S
var best := 0
var last := 0
var _warned := {}
var terrain: Terrain
var _banners: Node3D

const LOGO_PATH := "res://assets/ui/storm_challenge_logo.png"
## Banderoles du STORM CHALLENGE plantées sur la plage, face à la mer (x le long du rivage).
const BANNER_X := [-40.0, 10.0, 60.0, 110.0, 160.0]

func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		best = int(cf.get_value("storm", "best", 0))

func start() -> void:
	active = true
	done = false
	left = HEAT_S
	_warned = {}
	# plus de banderoles sur la plage (remi, 10 déc.)
	message.emit("STORM CHALLENGE : 3 minutes pour enchaîner les figures dans les vagues", "info")

func stop() -> void:
	active = false
	done = false
	_show_banners(false)

func _show_banners(on: bool) -> void:
	if on and _banners == null and terrain != null:
		_build_banners()
	if _banners != null:
		_banners.visible = on

## Panneaux au logo sur deux poteaux, en haut de plage (construits une fois, cachés hors du mode).
func _build_banners() -> void:
	_banners = Node3D.new()
	_banners.name = "StormBanners"
	add_child(_banners)
	var tex: Texture2D = load(LOGO_PATH) if ResourceLoader.exists(LOGO_PATH) else null
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.75
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.86, 0.86, 0.84)
	pole_mat.metallic = 0.6
	pole_mat.roughness = 0.4
	var w := 7.0
	var h := w * (tex.get_height() / float(tex.get_width()) if tex else 0.75)
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.07
	pole.height = h + 2.0
	pole.radial_segments = 6
	pole.rings = 1
	for x in BANNER_X:
		var z: float = terrain.shore_z(x) + 14.0
		var y: float = maxf(terrain.height(x, z), 0.0)
		var root := Node3D.new()
		root.position = Vector3(x, y, z)
		# face à la mer (z négatif), légèrement tourné vers le centre de la plage
		root.rotation.y = -x * 0.0012
		_banners.add_child(root)
		var m := MeshInstance3D.new()
		m.mesh = quad
		m.material_override = mat
		m.position = Vector3(0.0, 1.6 + h * 0.5, 0.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		for sx in [-1.0, 1.0]:
			var pm := MeshInstance3D.new()
			pm.mesh = pole
			pm.material_override = pole_mat
			pm.position = Vector3(sx * (w * 0.5 + 0.08), pole.height * 0.5, 0.0)
			root.add_child(pm)

## À appeler chaque image tant que la manche tourne. score = points du planchiste.
func update(dt: float, score: int) -> void:
	if not active or done:
		return
	left = maxf(left - dt, 0.0)
	for mark in [60, 30, 10]:
		if left <= float(mark) and not _warned.has(mark):
			_warned[mark] = true
			message.emit("Plus que %d s" % mark, "info")
	if left <= 0.0:
		_finish(score)

func _finish(score: int) -> void:
	done = true
	last = score
	if score > best:
		best = score
		var cf := ConfigFile.new()
		cf.set_value("storm", "best", best)
		cf.save(SAVE_PATH)
		message.emit("Fin de manche : %d points. Nouveau record !" % score, "trick")
	else:
		message.emit("Fin de manche : %d points (record %d). R pour rejouer" % [score, best], "info")

func hud_data() -> Dictionary:
	if not active:
		return {}
	return {"left_s": left, "best": best, "done": done, "last": last}
