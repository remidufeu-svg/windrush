extends SceneTree
## Précalcule les têtes du perso avec leurs expressions et leurs traits (blend shapes), la position de repos
## (UV2, COLOR) lue par rider_skin et des niveaux de détail. À relancer si une tête du GLB ou une forme change :
##   godot --headless --path . -s res://tools/rider_face_bake.gd
const Face := preload("res://scripts/player/rider_face.gd")
const SCENE := "res://assets/characters/windsurfer_custom.glb"

var my := 0.0
var by := 0.0


func _init() -> void:
	var sc := (load(SCENE) as PackedScene).instantiate()
	for id: String in Face.HEADS:
		var mi := sc.find_child("Head_" + id, true, false) as MeshInstance3D
		my = float(Face.HEADS[id].mouth) * 0.001
		by = float(Face.HEADS[id].brow) * 0.001
		var src := mi.mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var nv: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
		var ar := []
		ar.resize(Mesh.ARRAY_MAX)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
			ar[k] = src[k]
		var u2 := PackedVector2Array()
		var col := PackedColorArray()
		for p in pv:
			u2.append(Vector2(0.5 + p.x, 1.0 - p.y * 0.5))
			var z8 := clampf(0.5 + 2.0 * p.z, 0.0, 1.0) * 255.0   # profondeur sur deux octets (voir rider_hands._cut_body)
			col.append(Color(floorf(z8) / 255.0, 1.0, z8 - floorf(z8)))
		ar[Mesh.ARRAY_TEX_UV2] = u2
		ar[Mesh.ARRAY_COLOR] = col
		var im := ImporterMesh.new()
		im.set_blend_shape_mode(Mesh.BLEND_SHAPE_MODE_NORMALIZED)   # positions et normales entières : des écarts de normale ne survivent pas à la compression
		var shapes := []
		for s: String in Face.SHAPES:
			im.add_blend_shape(s)
			var v2 := PackedVector3Array()
			var n2 := PackedVector3Array()
			var most := 0.0
			for i in pv.size():
				var p := pv[i]
				var d := _d(s, p)
				most = maxf(most, d.length())
				v2.append(p + d)
				# normale : transposée de la jacobienne du déplacement (différences finies)
				var n := nv[i]
				if d.length_squared() > 1e-12:
					const H := 0.0004
					var g := Vector3((_d(s, p + Vector3(H, 0, 0)) - d).dot(n), (_d(s, p + Vector3(0, H, 0)) - d).dot(n), (_d(s, p + Vector3(0, 0, H)) - d).dot(n)) / H
					n2.append((n - g.limit_length(0.8)).normalized())
				else:
					n2.append(n)
			var b := []
			b.resize(Mesh.ARRAY_MAX)
			b[Mesh.ARRAY_VERTEX] = v2
			b[Mesh.ARRAY_NORMAL] = n2
			if src[Mesh.ARRAY_TANGENT] != null:
				b[Mesh.ARRAY_TANGENT] = src[Mesh.ARRAY_TANGENT]
			shapes.append(b)
			print(id, " ", s, " : ", snappedf(most * 1000.0, 0.1), " mm")
		var fl: int = mi.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar, shapes, {}, null, "tete", fl)
		im.generate_lods(25.0, 60.0, [])
		print(id, " ", pv.size(), " sommets, niveaux de détail : ", im.get_surface_lod_count(0))
		var out := im.get_mesh()
		print("  -> ", ResourceSaver.save(out, Face.DIR + "face_%s.res" % id, ResourceSaver.FLAG_COMPRESS))
	sc.free()
	quit()


func _g(x: float, c: float, w: float) -> float:
	var d := (x - c) / w
	return exp(-d * d)


## Déplacement (m) d'un point de la tête au repos pour la forme s à 1.
func _d(s: String, p: Vector3) -> Vector3:
	var ax := absf(p.x)
	var sg := clampf(p.x / 0.006, -1.0, 1.0)
	var front := smoothstep(0.015, 0.05, p.z)
	match s:
		"brow_down":
			var w := _g(ax, 0.020, 0.018) * _g(p.y, by + 0.002, 0.010) * front
			return Vector3(-0.0022 * sg, -0.0038, 0.0004) * w
		"smile":
			var w := _g(ax, 0.027, 0.013) * _g(p.y, my, 0.013) * front
			var c := _g(ax, 0.040, 0.016) * _g(p.y, my + 0.040, 0.018) * front
			return Vector3(0.0050 * sg, 0.0055, -0.0020) * w + Vector3(0.0010 * sg, 0.0028, 0.0030) * c
		"open":
			# mâchoire : rotation de 4,5° autour des oreilles ; coupure nette au milieu des lèvres, fondue aux coins
			var ww := lerpf(0.0008, 0.028, smoothstep(0.012, 0.032, ax))
			var w := smoothstep(my + ww * 0.3, my - ww, p.y) * smoothstep(-0.005, 0.045, p.z) * smoothstep(1.505, 1.535, p.y)
			var r := p - Vector3(p.x, 1.605, -0.005)
			return (r.rotated(Vector3.RIGHT, deg_to_rad(4.5)) - r) * w
		"m_jaw":
			var w := _g(ax, 0.060, 0.026) * _g(p.y, my + 0.002, 0.030) * smoothstep(-0.04, 0.0, p.z)
			return Vector3(0.0065 * sg, -0.0010, 0.0) * w
		"m_nose":
			var w := _g(p.x, 0.0, 0.017) * _g(p.y, 1.606, 0.020) * smoothstep(0.065, 0.092, p.z)
			return Vector3(p.x * 0.28, -0.0022, 0.0050) * w
		"m_cheek":
			var w := _g(ax, 0.050, 0.020) * _g(p.y, 1.596, 0.026) * front
			return Vector3(0.0042 * sg, 0.0, 0.0042) * w
	return Vector3.ZERO
