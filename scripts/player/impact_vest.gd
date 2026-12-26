extends RefCounted
## Gilet IMPACT procédural (remi 21 déc. : l'ancien gilet Meshy était un bloc informe). Le gilet
## est la surface du torse du perso gonflée de 1 à 2 cm dans la zone du gilet (mêmes os, mêmes
## poids : il suit le corps dans toutes les poses), découpée par une distance signée (encolure en
## V, emmanchures, bas) et arrondie sur les bords. Zip, panneaux de mousse, galon, sangles,
## boucles et logo sont dessinés dans shaders/impact_vest.gdshader à partir de la position de
## repos (UV = x, y ; UV2 = z, distance au bord ; COLOR = normale de repos, pour la maille).
## Pas de class_name : const ImpactVest = preload("res://scripts/player/impact_vest.gd").

const SHADER := "res://shaders/impact_vest.gdshader"
const NODE := "ImpactVest"
const PATTERNS := ["UNI", "FLANCS", "ÉPAULES", "BANDE"]
const DEFAULTS := {"vest_pat": 0, "vest_col2": "#101114", "vest_straps": true, "vest_logo": true}

const Y_BOT := 1.085          # bas du gilet (au-dessus du harnais)
const ARM_C := Vector2(0.236, 1.400)   # emmanchure : disque autour de l'épaule (pose de repos)
const ARM_R := 0.100
const NECK_C := Vector2(0.0, 1.500)
const NECK_R := 0.080
const V_Y := 1.385            # pointe de l'encolure en V
const V_SLOPE := 1.15
const X_MAX := 0.205
const THICK := 0.010          # mousse + néoprène
const PANEL := 0.005          # surépaisseur des panneaux de poitrine et du dos

static var _mesh: ArrayMesh = null


## Distance signée au bord du gilet (m, positive à l'intérieur), en pose de repos.
static func edge(p: Vector3) -> float:
	var ax := absf(p.x)
	var e := p.y - Y_BOT
	e = minf(e, X_MAX - ax)
	e = minf(e, Vector2(ax, p.y).distance_to(ARM_C) - ARM_R)
	var back := Vector2(p.x, p.y).distance_to(NECK_C) - NECK_R
	var front := minf((V_Y + V_SLOPE * ax - p.y) * 0.656, back + 0.004)
	return minf(e, lerpf(back, front, smoothstep(-0.07, -0.01, p.z)))


static func _thick(p: Vector3, e: float) -> float:
	var panel := smoothstep(1.10, 1.18, p.y) * (1.0 - smoothstep(1.28, 1.46, p.y)) * (1.0 - smoothstep(0.06, 0.17, absf(p.x)))
	return (THICK + PANEL * panel) * smoothstep(-0.003, 0.011, e) + 0.0012


static func build(body: Mesh) -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var src := body.surface_get_arrays(0)
	var sv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var sb: PackedInt32Array = src[Mesh.ARRAY_BONES]
	var sw: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	var si: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var per := sb.size() / maxi(sv.size(), 1)
	var remap := PackedInt32Array()
	remap.resize(sv.size())
	remap.fill(-1)
	var ev := PackedFloat32Array()
	ev.resize(sv.size())
	for i in sv.size():
		var p := sv[i]
		ev[i] = edge(p) if (p.y > Y_BOT - 0.03 and p.y < 1.56 and absf(p.x) < X_MAX + 0.03) else -1.0
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var rn := PackedColorArray()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var idx := PackedInt32Array()
	for t in range(0, si.size(), 3):
		var i0 := si[t]
		var i1 := si[t + 1]
		var i2 := si[t + 2]
		if maxf(ev[i0], maxf(ev[i1], ev[i2])) <= 0.0 or minf(ev[i0], minf(ev[i1], ev[i2])) < -0.03:
			continue
		for i in [i0, i1, i2]:
			if remap[i] < 0:
				remap[i] = v.size()
				var p := sv[i]
				v.append(p + sn[i] * _thick(p, ev[i]))
				n.append(sn[i])
				rn.append(Color(sn[i].x * 0.5 + 0.5, sn[i].y * 0.5 + 0.5, sn[i].z * 0.5 + 0.5))
				uv.append(Vector2(p.x, p.y))
				uv2.append(Vector2(p.z, ev[i]))
				for k in per:
					b.append(sb[i * per + k])
					w.append(sw[i * per + k])
			idx.append(remap[i])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = rn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_BONES] = b
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	_mesh = m
	return m


static func _lk(look: Dictionary, key: String) -> Variant:
	return look.get(key, DEFAULTS.get(key))


## Pose (ou cache) le gilet à côté du maillage du corps, sur le même squelette.
static func ensure(body: MeshInstance3D, look: Dictionary, show: bool, logo_tex: Texture2D) -> MeshInstance3D:
	if body == null or body.mesh == null:
		return null
	var par := body.get_parent()
	var mi := par.get_node_or_null(NODE) as MeshInstance3D
	if not show:
		if mi != null:
			mi.visible = false
		return null
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = NODE
		par.add_child(mi)
		mi.transform = body.transform
		mi.mesh = build(body.mesh)
		mi.skin = body.skin
		mi.skeleton = body.skeleton
		var m := ShaderMaterial.new()
		m.shader = load(SHADER)
		m.set_shader_parameter("knit_n", load("res://assets/textures/gear/knit_n.jpg"))
		m.set_shader_parameter("knit_a", load("res://assets/textures/gear/knit_a.jpg"))
		mi.set_surface_override_material(0, m)
	mi.visible = true
	var mat := mi.get_surface_override_material(0) as ShaderMaterial
	mat.set_shader_parameter("base_col", Color.html(str(look.get("vest_col", "#101114"))))
	mat.set_shader_parameter("col2", Color.html(str(_lk(look, "vest_col2"))))
	mat.set_shader_parameter("pattern", int(_lk(look, "vest_pat")))
	mat.set_shader_parameter("straps", 1.0 if bool(_lk(look, "vest_straps")) else 0.0)
	var logo_on := bool(_lk(look, "vest_logo")) and logo_tex != null
	mat.set_shader_parameter("logo_tex", logo_tex if logo_on else null)
	mat.set_shader_parameter("logo_on", 1.0 if logo_on else 0.0)
	var lum := Color.html(str(look.get("vest_col", "#101114"))).get_luminance()
	mat.set_shader_parameter("logo_col", Color(0.05, 0.05, 0.06, 0.92) if lum > 0.45 else Color(0.93, 0.93, 0.91, 0.92))
	return mi
