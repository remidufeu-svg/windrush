extends RefCounted
## Regroupe des primitives (cylindres, sphères, boîtes, tores) par matériau en un seul maillage : un appel de dessin par matériau.
## Sert au portique du bateau comité et au zodiac de sécurité (lot comite_a).

var _st := {}   # Material -> SurfaceTool

func add(mesh: Mesh, xf: Transform3D, mat: Material) -> void:
	if not _st.has(mat):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = s
	(_st[mat] as SurfaceTool).append_from(mesh, 0, xf)

## Tube droit de a à b (rayon r0 en a, r1 en b).
func tube(a: Vector3, b: Vector3, r0: float, r1: float, mat: Material, seg := 8) -> void:
	var d := b - a
	var h := d.length()
	if h < 0.0001:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = r1
	cm.bottom_radius = r0
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	add(cm, Transform3D(_basis_y(d / h), (a + b) * 0.5), mat)

func ball(c: Vector3, r: float, mat: Material, seg := 10, scale := Vector3.ONE) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = 2.0 * r
	sm.radial_segments = seg
	sm.rings = maxi(seg / 2, 4)
	add(sm, Transform3D(Basis.from_scale(scale), c), mat)

func box(c: Vector3, size: Vector3, mat: Material, rot := Basis.IDENTITY) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	add(bm, Transform3D(rot, c), mat)

## Tore : axe de l'anneau = axis (unitaire), R grand rayon, r rayon du tube.
func torus(c: Vector3, axis: Vector3, R: float, r: float, mat: Material, rings := 20, seg := 8) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = R - r
	tm.outer_radius = R + r
	tm.rings = rings
	tm.ring_segments = seg
	add(tm, Transform3D(_basis_y(axis), c), mat)

func commit(parent: Node3D, vis_end := 500.0, shadow := false) -> Array:
	var out: Array = []
	for mat in _st:
		var s: SurfaceTool = _st[mat]
		s.set_material(mat)
		var mi := MeshInstance3D.new()
		mi.mesh = s.commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = 40.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		parent.add_child(mi)
		out.append(mi)
	return out

static func _basis_y(y: Vector3) -> Basis:
	var side := y.cross(Vector3(0.0, 0.0, 1.0))
	if side.length() < 0.01:
		side = y.cross(Vector3(1.0, 0.0, 0.0))
	side = side.normalized()
	var fwd := side.cross(y).normalized()
	return Basis(side, y, fwd)
