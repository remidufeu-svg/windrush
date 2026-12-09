class_name SetupStage
extends Node3D
## Scène de réglage : la planche posée sur deux tréteaux devant le club, gréement monté,
## nez face au vent. La voile faseille avec le vent réel (rafales comprises) et se reconstruit
## à chaque réglage : on voit tout de suite la taille, la bordure, l'aileron et le pied de mât.

const SPOT := Vector2(-132.0, 26.0)
const STAND_H := 0.72

var main: Node
var hull: Node3D
var board: Node3D
var rig: SailRig
var _fin_built := -1.0
var _t := 0.0
var _flap := 0.0
var _yaw := 0.0

func setup(p_main: Node) -> void:
	main = p_main
	var ground: float = main.terrain.height(SPOT.x, SPOT.y)
	position = Vector3(SPOT.x, maxf(ground, 0.3), SPOT.y)
	_build_stands()
	hull = Node3D.new()
	hull.position = Vector3(0, STAND_H, 0)
	add_child(hull)
	rig = SailRig.new()
	hull.add_child(rig)
	rebuild()
	visible = false

func _build_stands() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.3, 0.2)
	wood.roughness = 0.85
	var pad := StandardMaterial3D.new()
	pad.albedo_color = Color(0.12, 0.16, 0.22)
	pad.roughness = 0.95
	for z in [-0.75, 0.85]:
		var top := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.08, 0.16)
		top.mesh = bm
		top.material_override = pad
		top.position = Vector3(0, STAND_H - 0.08, z)
		add_child(top)
		for x in [-0.36, 0.36]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.06, STAND_H, 0.06)
			leg.mesh = lm
			leg.material_override = wood
			leg.position = Vector3(x, STAND_H * 0.5 - 0.06, z)
			leg.rotation.z = signf(x) * 0.16
			add_child(leg)

## Relit les réglages : aileron (reconstruit la planche), voile et pied de mât.
var _board_key := ""
func rebuild() -> void:
	var key := "%s|%s" % [Settings.fin_cm, Settings.board_model]
	if key != _board_key:
		if board:
			board.queue_free()
		board = Gear.build_board(Color(1.0, 0.42, 0.18), Settings.fin_cm, Settings.board_model)
		hull.add_child(board)
		hull.move_child(board, 0)
		_board_key = key
	rig.configure(Settings.sail_m2, Settings.outhaul, Settings.sail_model)
	rig.position = _mast_foot()
	Gear.set_mast_foot(board, Settings.mast_foot)

func _mast_foot() -> Vector3:
	return Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, Settings.mast_foot)

func tick(dt: float) -> void:
	if not visible:
		return
	_t += dt
	# nez au vent : la voile se met en drapeau et faseille sous le vent
	var wf := Settings.wind_from_dir()
	_yaw = lerp_angle(_yaw, atan2(-wf.x, -wf.y), 1.0 - exp(-1.5 * dt))
	rotation.y = _yaw
	var g: float = main.wind.gust_factor(global_position.x, global_position.z)
	var w01 := clampf(Settings.wind_ms() * g / 12.0, 0.0, 1.4)
	# voile lattée sur tréteaux : à peine un frémissement de chute
	_flap = lerpf(_flap, 0.04 + 0.06 * w01, 1.0 - exp(-3.0 * dt))
	# le gréement oscille autour du lit du vent
	var swing := sin(_t * 0.9) * 0.04 + sin(_t * 2.3 + 1.0) * 0.015 * w01
	rig.rotation = Vector3(0, swing, 0)
	var camber := lerpf(0.1, 0.03, Settings.outhaul)
	rig.set_state(1.0, 0.02 + absf(swing) * 0.5, camber, 0.6, _flap, dt)

## Point visé et distance de la caméra pour chaque partie du matériel.
func focus(part: String) -> Dictionary:
	var mast := hull.to_global(_mast_foot())
	match part:
		"sail":
			var h := 2.0 + Settings.sail_m2 * 0.12
			return {"target": mast + Vector3(0, h, 0) + global_transform.basis.z * 1.2, "dist": 6.5 + Settings.sail_m2 * 0.35, "pitch": 0.05}
		"outhaul":
			var hands := rig.hand_targets(1.0)
			var f: Vector3 = hands.get("front", mast)
			var b: Vector3 = hands.get("back", mast)
			var clew := b + (b - f).normalized() * 0.7
			return {"target": clew, "dist": 2.4, "pitch": 0.25}
		"board":
			return {"target": hull.to_global(Vector3(0, 0.1, 0.1)), "dist": 3.6, "pitch": 0.55}
		"fin":
			return {"target": hull.to_global(Vector3(0, -0.35, 1.05)), "dist": 2.0, "pitch": -0.12}
		"mastfoot":
			return {"target": mast + Vector3(0, 0.05, 0), "dist": 2.2, "pitch": 0.45}
	return {"target": hull.global_position + Vector3(0, 1.8, 0), "dist": 8.5, "pitch": 0.15}
