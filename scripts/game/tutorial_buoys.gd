extends Node3D
## Bouées du tutoriel : deux bouées gonflables orange que tutorial.gd pose devant le joueur.
## Pas de collision : on peut les frôler sans tomber. Pas de class_name : preload.

const HALF_W := 0.75
const HALF_H := 0.8
const DRAFT := 0.42

var main: Node
var _nodes: Array[MeshInstance3D] = []
var _up: Array[Vector3] = []
var points: Array[Vector2] = []   # bouées en place (x, z), dans l'ordre à suivre

func setup(m: Node) -> void:
	main = m
	var mesh := Race.inflatable_mesh(HALF_W, HALF_H)
	var mat := Props._paint(Race.ORANGE, 0.16, 0.18, 7.0, 0.0)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.set_instance_shader_parameter("y_off", HALF_H)
		mi.visible = false
		add_child(mi)
		_nodes.append(mi)
		_up.append(Vector3.UP)

func place(pts: Array[Vector2]) -> void:
	points = pts
	for i in _nodes.size():
		_nodes[i].visible = i < pts.size()
	tick(1.0)

## Flottaison : hauteur et pente de l'eau sous chaque bouée.
func tick(dt: float) -> void:
	for i in points.size():
		var p := points[i]
		var s: Vector4 = main.waves.sample(p.x, p.y, main.time_s)
		_up[i] = _up[i].lerp(Vector3(-s.y, 1.0, -s.z).normalized(), clampf(dt * 4.0, 0.0, 1.0)).normalized()
		_nodes[i].global_transform = Transform3D(Basis(Quaternion(Vector3.UP, _up[i])), Vector3(p.x, s.x + HALF_H - DRAFT, p.y))
