extends RefCounted
## Blockhaus en ruine du mur de l'Atlantique (remi, 25 déc.) : surtout sur la grande plage, quelques-uns
## dans les rochers en mer. Béton rongé, à moitié ensablés ou basculés, sans aucun insigne.
## Maillages : assets/bretagne/bunkers/*.glb (tools/bunkers/bake_bunkers.py), avant (embrasure) vers -Z.
## Tout suit le relief au chargement : seules les positions x, z sont à changer si la carte bouge.

const DIR := "res://assets/bretagne/bunkers/"
const MSG := "Dans un blockhaus !"
## Emprise au sol de chaque forme (repère local : x, z du centre, demi-largeur, demi-longueur) et hauteur du toit.
const FORMES := {
	"casemate": [Vector2(0.0, -0.3), Vector2(5.9, 5.8), 4.6],
	"observatoire": [Vector2(0.0, 0.3), Vector2(4.0, 4.5), 3.5],
	"tobrouk": [Vector2(0.0, 0.7), Vector2(2.1, 2.7), 1.4],
	"ruine": [Vector2(-0.8, 0.2), Vector2(5.4, 4.4), 3.8],
}
## [forme, position (x, z), cap de l'embrasure (deg, 0 = nord), enfoncement (m), tangage, roulis (deg), ensablement (m)]
const PLAGE := [
	["casemate", Vector2(960.5, 991.1), 8.0, 0.1, -2.0, 1.5, 1.2],
	["ruine", Vector2(863.6, 967.3), -14.0, 0.0, 1.5, -3.0, 0.8],
	["casemate", Vector2(1130.5, 923.95), -28.0, 0.7, -8.0, 12.0, 0.4],
	["tobrouk", Vector2(1013.2, 953.7), 12.0, 0.1, 3.0, -4.0, 0.4],
	["observatoire", Vector2(1343.0, 968.15), -12.0, 0.1, 2.0, 2.0, 0.9],
	["observatoire", Vector2(741.2, 910.35), 35.0, 0.5, -11.0, -8.0, 0.4],
	["tobrouk", Vector2(1261.4, 929.9), -30.0, 0.0, -7.0, 10.0, 0.4],
]
const MER := [
	["observatoire", Vector2(969.0, 27.2), 20.0, -0.7, 4.0, -7.0, 0.0],
	["casemate", Vector2(897.6, -153.0), 75.0, 0.2, -3.0, 4.0, 0.0],
	["ruine", Vector2(-1247.8, 224.4), 12.0, -0.4, 4.0, 5.0, 0.0],
]

static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/bunker.gdshader")
		_mat.set_shader_parameter("tex_beton", load("res://assets/bretagne/phare_p1/beton_nl.jpg"))
		_mat.set_shader_parameter("tex_roche", load("res://assets/textures/bretagne/granit_pack.png"))
	return _mat

## Pose d'un blockhaus sur le relief ; les fondations descendent 2,5 m sous le sol et cachent les creux.
static func pose(b: Array, sol: Callable) -> Transform3D:
	var p: Vector2 = b[1]
	var r: Basis = Basis(Vector3.UP, -deg_to_rad(b[2])) * Basis.from_euler(Vector3(deg_to_rad(b[4]), 0.0, deg_to_rad(b[5])))
	return Transform3D(r, Vector3(p.x, niveau(b, sol) - float(b[3]), p.y))

## Sol de référence : moyenne du terrain sous l'avant, les côtés et le centre.
static func niveau(b: Array, sol: Callable) -> float:
	var p: Vector2 = b[1]
	var f: Array = FORMES[b[0]]
	var s := 0.0
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0), Vector2.ZERO]:
		var w := p + ((f[0] as Vector2) + q * (f[1] as Vector2)).rotated(deg_to_rad(b[2]))
		s += float(sol.call(w.x, w.y))
	return s / 6.0

## La mer touche-t-elle ce blockhaus ? Fond sous l'eau à moins de 6 m de l'un des côtés.
static func au_bord(b: Array, sol: Callable) -> bool:
	var f: Array = FORMES[b[0]]
	for q: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		var w := (b[1] as Vector2) + ((f[0] as Vector2) + q * ((f[1] as Vector2) + Vector2(6.0, 6.0))).rotated(deg_to_rad(b[2]))
		if float(sol.call(w.x, w.y)) < -0.3:
			return true
	return false

static func build(sol: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "Blockhaus"
	var i := 0
	for b: Array in PLAGE + MER:
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [b[0], i]
		mi.mesh = _maillage(b[0])
		mi.material_override = material()
		mi.transform = pose(b, sol)
		mi.visibility_range_end = 2600.0
		mi.set_instance_shader_parameter("sol", niveau(b, sol))
		mi.set_instance_shader_parameter("marin", 1.0 if au_bord(b, sol) else 0.0)
		root.add_child(mi)
		if float(b[6]) > 0.0:
			root.add_child(_sable(b, sol, i))
		i += 1
	return root

static func _maillage(forme: String) -> Mesh:
	var s: Node = (load(DIR + forme + ".glb") as PackedScene).instantiate()
	var m := (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	s.free()
	return m

## Sable accumulé contre les murs : une nappe au matériau du terrain, qui plonge sous la plage au bord.
static func _sable(b: Array, sol: Callable, graine: int) -> MeshInstance3D:
	const PAS := 0.75
	const MARGE := 7.0
	var f: Array = FORMES[b[0]]
	var p: Vector2 = b[1]
	var demi: Vector2 = f[1]
	var a := deg_to_rad(b[2])
	var nz := FastNoiseLite.new()
	nz.seed = 40 + graine
	nz.frequency = 0.11
	var nx := int(2.0 * (demi.x + MARGE) / PAS) + 1
	var ny := int(2.0 * (demi.y + MARGE) / PAS) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in ny:
		for i in nx:
			var q := Vector2(i, j) * PAS - demi - Vector2(MARGE, MARGE)
			var w := p + ((f[0] as Vector2) + q).rotated(a)
			var d := Vector2(maxf(absf(q.x) - demi.x + 0.6, 0.0), maxf(absf(q.y) - demi.y + 0.6, 0.0)).length()
			# plus haut d'un côté que de l'autre, creusé par le vent devant l'embrasure
			var k := 0.62 + 0.75 * nz.get_noise_2dv(w) + 0.22 * q.x / demi.x
			if q.y < 0.0:
				k *= 1.0 - 0.75 * exp(-pow(q.x / (demi.x * 0.55), 2.0))
			var h := float(b[6]) * clampf(k, 0.0, 1.25) * exp(-pow(d / 2.2, 2.0)) - 0.25 * smoothstep(3.0, MARGE - 0.5, d)
			st.set_color(Color(0, 0, 0, 0))
			st.add_vertex(Vector3(w.x, float(sol.call(w.x, w.y)) + h, w.y))
	for j in ny - 1:
		for i in nx - 1:
			var o := j * nx + i
			for v: int in [o, o + 1, o + nx, o + 1, o + nx + 1, o + nx]:
				st.add_index(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "sable_%d" % graine
	mi.mesh = st.commit()
	mi.material_override = load("res://maps/bretagne/bretagne_terrain.tres")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	return mi

## Obstacles de la planche (format Props.obstacles) : une capsule dans la longueur, deux si la forme est carrée.
static func obstacles(sol: Callable) -> Array:
	var out: Array = []
	for b: Array in PLAGE + MER:
		var f: Array = FORMES[b[0]]
		var demi: Vector2 = f[1]
		var t := pose(b, sol)
		var haut := t.origin.y + float(f[2]) * t.basis.y.y
		var r := minf(demi.x, demi.y) * 0.5
		for s: float in [-1.0, 1.0]:
			var l: Vector2 = (f[0] as Vector2) + Vector2(0.0, s * (demi.y - r))
			var e := demi.x - r
			var g1 := t * Vector3(l.x - e, 0.8, l.y)
			var g2 := t * Vector3(l.x + e, 0.8, l.y)
			out.append([Vector2(g1.x, g1.z), Vector2(g2.x, g2.z), r, haut, MSG])
	return out

## Écume au pied de ceux que la mer atteint : Vector4(x, z, rayon, sommet), voir rock_surf.gd.
static func foam_rocks(sol: Callable) -> Array:
	var out: Array = []
	for b: Array in PLAGE + MER:
		if au_bord(b, sol):
			var p: Vector2 = b[1]
			out.append(Vector4(p.x, p.y, (FORMES[b[0]][1] as Vector2).x * 0.8, pose(b, sol).origin.y + float(FORMES[b[0]][2])))
	return out
