extends Node3D
## Feu du phare P2 : 3 faisceaux, un tour en 15 s (un éclat toutes les 5 s). Se règle seul sur le
## cycle jour / nuit d'après la lumière directionnelle de la scène ; force_night >= 0 impose une valeur.

const TOUR := 15.0
const BEAMS := 3
const LEN := 420.0

var mat: ShaderMaterial
var force_night := -1.0
var phase := -1.0             # >= 0 : angle imposé (captures)

var _pivot: Node3D
var _beam: ShaderMaterial
var _flash: ShaderMaterial
var _spr: MeshInstance3D
var _omni: OmniLight3D
var _sun: DirectionalLight3D
var _t := 0.0
var _k := -1.0

func _ready() -> void:
	_pivot = Node3D.new()
	add_child(_pivot)
	_beam = ShaderMaterial.new()
	_beam.shader = load("res://shaders/bretagne/phare_p2_faisceau.gdshader")
	var m := _cone()
	m.surface_set_material(0, _beam)
	for i in BEAMS:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.rotation = Vector3(-0.006, TAU * i / BEAMS, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(mi)
	_flash = ShaderMaterial.new()
	_flash.shader = load("res://shaders/bretagne/phare_p2_eclat.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_spr = MeshInstance3D.new()
	_spr.mesh = q
	_spr.material_override = _flash
	_spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spr.extra_cull_margin = 300.0
	add_child(_spr)
	_omni = OmniLight3D.new()
	_omni.light_color = Color(1.0, 0.86, 0.62)
	_omni.omni_range = 16.0
	_omni.light_energy = 0.0
	_omni.distance_fade_enabled = true
	_omni.distance_fade_begin = 250.0
	_omni.distance_fade_length = 50.0
	add_child(_omni)
	_process(0.0)

func _find_sun() -> void:
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if _sun == null or l.light_energy > _sun.light_energy:
			_sun = l

## 0 en plein jour, 1 la nuit : hauteur du soleil, renforcée par une lumière faible (tempête, crépuscule).
func darkness() -> float:
	if force_night >= 0.0:
		return force_night
	if not is_instance_valid(_sun):
		return 0.0
	var h := _sun.global_transform.basis.z.y     # sinus de la hauteur du soleil
	var a := 1.0 - smoothstep(0.02, 0.16, h)
	var b := 1.0 - smoothstep(0.10, 0.45, _sun.light_energy)
	return clampf(maxf(a, b), 0.0, 1.0)

func _process(delta: float) -> void:
	_t += delta
	if not is_instance_valid(_sun) and Engine.get_process_frames() % 30 == 0:
		_find_sun()
	var k := darkness()
	if absf(k - _k) > 0.004:
		_k = k
		if mat:
			mat.set_shader_parameter("night", k)
		_beam.set_shader_parameter("k", k)
		_omni.light_energy = 1.6 * k
		_omni.visible = k > 0.01
		_pivot.visible = k > 0.01
	var ang := (phase if phase >= 0.0 else _t * TAU / TOUR)
	_pivot.rotation.y = ang
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# éclat quand un faisceau passe sur la caméra, lueur fixe sinon (de jour : léger, visible au large)
	var d := to_local(cam.global_position)
	var ca := atan2(-d.x, -d.z)
	var off := absf(wrapf((ca - ang) * BEAMS, -PI, PI)) / BEAMS
	var e := exp(-pow(off / 0.055, 2.0))
	_flash.set_shader_parameter("k", lerpf(0.10, 0.16, k) * k + e * lerpf(0.18, 1.6, k))

func _cone() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var r0 := 0.45
	var r1 := 9.5
	var zs := [1.3, 40.0, 140.0, LEN]
	for j in 3:
		for i in n:
			for e in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var a: float = TAU * e[0] / n
				var z: float = zs[e[1]]
				var f := z / LEN
				st.set_normal(Vector3(cos(a), sin(a), 0))
				st.set_uv(Vector2(float(e[0]) / n, f))
				var r := lerpf(r0, r1, f)
				st.add_vertex(Vector3(cos(a) * r, sin(a) * r, -z))
	return st.commit()
