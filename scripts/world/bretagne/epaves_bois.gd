extends RefCounted
## Cimetière de bateaux (remi, 25 déc.) : dix vieux thoniers en bois échoués dans la vasière au sud-ouest de
## la mer intérieure. On slalome entre les coques, on saute par-dessus les trois plus basses.
## Maillages : assets/bretagne/epaves_bois/*.glb (tools/epaves_bois/bake_epaves.py), étrave vers -Z.
## Seuls CENTRE et EPAVES sont à changer si la carte bouge (décalages en mètres, à ne pas resserrer).

const CENTRE := Vector2(-1590.0, 1035.0)
const NOM := "le cimetière de bateaux"
const MSG := "Dans une épave !"
const DIR := "res://assets/bretagne/epaves_bois/"
## Longueur, puis (dessus, demi-largeur) de l'avant, du milieu et de l'arrière : affichés par bake_epaves.py.
const FORMES := {
	"dundee": [21.0, Vector2(5.34, 2.75), Vector2(4.45, 3.06), Vector2(4.76, 2.75)],
	"chalutier": [19.0, Vector2(5.34, 2.67), Vector2(4.43, 3.04), Vector2(4.72, 2.73)],
	"carcasse": [22.0, Vector2(4.08, 2.30), Vector2(3.73, 2.63), Vector2(3.95, 2.38)],
	"basse": [17.0, Vector2(2.19, 1.88), Vector2(2.04, 2.10), Vector2(2.64, 1.83)],
}
const VERT := Color(0.10, 0.25, 0.20)
const BLEU := Color(0.09, 0.20, 0.34)
const NOIR := Color(0.07, 0.07, 0.08)
const ROUGE := Color(0.36, 0.09, 0.06)
const BLANC := Color(0.62, 0.61, 0.56)
## [forme, décalage (x, z), cap de l'étrave (deg, 0 = nord), hauteur de la quille (m), tangage, gîte (deg), peinture]
const EPAVES := [
	["dundee", Vector2(-70, -37), 20.0, -1.9, 2.0, 13.0, BLEU],
	["carcasse", Vector2(-37, -8), 78.0, -2.1, -2.0, -9.0, NOIR],
	["chalutier", Vector2(-63, 27), -28.0, -1.7, 3.0, -15.0, VERT],
	["dundee", Vector2(-27, 45), 52.0, -1.6, -3.0, 18.0, ROUGE],
	["basse", Vector2(1, 13), 12.0, -0.95, 1.0, 4.0, NOIR],
	["chalutier", Vector2(-3, -34), -42.0, -2.2, 4.0, 11.0, BLANC],
	["carcasse", Vector2(33, 37), 18.0, -1.7, 2.0, 8.0, BLEU],
	["basse", Vector2(38, -9), 82.0, -1.0, 1.0, -5.0, VERT],
	["dundee", Vector2(76, 2), -24.0, -2.0, 2.0, -12.0, NOIR],
	["basse", Vector2(72, -40), 46.0, -0.95, 0.5, 6.0, ROUGE],
]

static var _bois: ShaderMaterial
static var _vase: ShaderMaterial

static func _materiau(vase: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/epave_bois.gdshader")
	m.set_shader_parameter("tex_grain", load("res://assets/textures/bretagne/granit_pack.png"))
	m.set_shader_parameter("vase", 1.0 if vase else 0.0)
	return m

static func pose(e: Array) -> Transform3D:
	var p: Vector2 = CENTRE + (e[1] as Vector2)
	var b := Basis(Vector3.UP, -deg_to_rad(e[2])) * Basis.from_euler(Vector3(deg_to_rad(e[4]), 0.0, deg_to_rad(e[5])))
	return Transform3D(b, Vector3(p.x, float(e[3]), p.y))

static func build(sol: Callable) -> Node3D:
	if _bois == null:
		_bois = _materiau(false)
		_vase = _materiau(true)
	var root := Node3D.new()
	root.name = "CimetiereDeBateaux"
	var formes := {}
	for i in EPAVES.size():
		var e: Array = EPAVES[i]
		if not formes.has(e[0]):
			var s: Node = (load(DIR + String(e[0]) + ".glb") as PackedScene).instantiate()
			formes[e[0]] = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
			s.free()
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [e[0], i]
		mi.mesh = formes[e[0]]
		mi.material_override = _bois
		mi.transform = pose(e)
		mi.set_instance_shader_parameter("peinture", e[6])
		mi.set_instance_shader_parameter("graine", float(i) * 7.3)
		mi.visibility_range_end = 1800.0
		root.add_child(mi)
		root.add_child(_banc(e, sol, i))
	return root

## Banc de vase où la coque est plantée : il affleure à un mètre autour d'elle puis plonge vers le fond.
static func _banc(e: Array, sol: Callable, graine: int) -> MeshInstance3D:
	const PAS := 0.8
	var f: Array = FORMES[e[0]]
	var basse: bool = e[0] == "basse"
	var t := pose(e)
	var demi := float(f[0]) * 0.5
	var large := (f[2] as Vector2).y
	var nz := FastNoiseLite.new()
	nz.seed = 90 + graine
	nz.frequency = 0.16
	var ext := Vector2(large + 10.0, demi + 9.0)
	var nx := int(2.0 * ext.x / PAS) + 1
	var ny := int(2.0 * ext.y / PAS) + 1
	var a := deg_to_rad(e[2])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in ny:
		for i in nx:
			var q := Vector2(i, j) * PAS - ext
			var w := Vector2(t.origin.x, t.origin.z) + q.rotated(a)
			var d := Vector2(q.x, maxf(absf(q.y) - demi * 0.7, 0.0)).length()
			var n := nz.get_noise_2dv(w)
			var h := (0.25 if basse else 0.6) + 0.5 * n - 0.28 * maxf(d - large * 0.75, 0.0)
			var g := float(sol.call(w.x, w.y))
			var bord := maxf(absf(q.x) / ext.x, absf(q.y) / ext.y)
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(w.x, maxf(h, g) - 0.5 * smoothstep(0.85, 1.0, bord), w.y))
	for j in ny - 1:
		for i in nx - 1:
			var o := j * nx + i
			for v: int in [o, o + 1, o + nx, o + 1, o + nx + 1, o + nx]:
				st.add_index(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "vase_%d" % graine
	mi.mesh = st.commit()
	mi.material_override = _vase
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 1200.0
	return mi

## Obstacles de la planche (format Props.obstacles) : trois capsules par coque, chacune à sa hauteur.
static func obstacles() -> Array:
	var out: Array = []
	for e: Array in EPAVES:
		var f: Array = FORMES[e[0]]
		var t := pose(e)
		var l := float(f[0])
		var i := 1
		for s: Vector2 in [Vector2(-0.44, -0.2), Vector2(-0.2, 0.2), Vector2(0.2, 0.42)]:
			var g: Vector2 = f[i]
			var r := g.y * (1.0 if i == 2 else 0.8) + (0.0 if e[0] == "basse" else 0.5)   # la vase affleure autour
			var p := t * Vector3(0.0, g.x * 0.7, l * s.x)
			var q := t * Vector3(0.0, g.x * 0.7, l * s.y)
			var haut := maxf((t * Vector3(g.y, g.x, l * s.x)).y, (t * Vector3(-g.y, g.x, l * s.x)).y)
			haut = maxf(haut, maxf((t * Vector3(g.y, g.x, l * s.y)).y, (t * Vector3(-g.y, g.x, l * s.y)).y))
			out.append([Vector2(p.x, p.z), Vector2(q.x, q.z), r, haut, MSG])
			i += 1
	return out
