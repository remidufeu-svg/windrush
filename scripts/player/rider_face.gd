extends Node
## Visage vivant du planchiste (remi 1er janv. 2027 : « visage figé ») : clignements, regard, yeux plissés
## au soleil, effort, sourire. Yeux et paupières sont dessinés par rider_skin.gdshader ; bouche, sourcils et
## joues sont des blend shapes précalculées (tools/rider_face_bake.gd -> assets/characters/custom/face_*.res).
## Les mêmes blend shapes donnent des traits différents à chaque adversaire (MORPHS, rider_look.ai_look).
## Posé par RiderLook.apply sous le perso : jeu, accueil, CUSTOM, lobby et zodiacs l'ont sans rien faire.
## Au-delà de NEAR m (ramenés à un objectif normal), rien n'est calculé.
## Pas de class_name : const RiderFace = preload("res://scripts/player/rider_face.gd").

const DIR := "res://assets/characters/custom/"
const NODE := "RiderFace"
const NEAR := 11.0
const BALL := 0.012            # rayon du globe oculaire (m), BALL_R dans rider_skin
const SHAPES := ["brow_down", "smile", "open", "m_jaw", "m_nose", "m_cheek"]
const MORPHS := {"f_jaw": "m_jaw", "f_nose": "m_nose", "f_cheek": "m_cheek"}   # clé du look -> forme
## Cotes des visages au repos (mm, têtes du GLB) : ouverture des yeux (coin x mini, x maxi, haut, bas) de
## l'oeil à x < 0 puis à x > 0, hauteur des pupilles et avant du globe (y, z), ligne des lèvres, sourcils, couleur de paupière (UV).
const HEADS := {
	"50": {"r": [-43.5, -23.5, 1639.2, 1631.8], "l": [21.5, 42.0, 1639.6, 1632.2], "ey": [1636.0, 68.0],
		"mouth": 1568.8, "brow": 1650.0, "lid": Vector2(0.8936, 0.645)},
	"21": {"r": [-43.8, -15.4, 1637.9, 1626.9], "l": [13.8, 43.0, 1637.9, 1626.9], "ey": [1632.0, 74.6],
		"mouth": 1566.0, "brow": 1648.0, "lid": Vector2(0.7859, 0.4999)},
	"30": {"r": [-44.6, -19.6, 1644.2, 1635.6], "l": [18.6, 43.6, 1644.2, 1635.6], "ey": [1640.4, 73.1],
		"mouth": 1567.5, "brow": 1653.0, "lid": Vector2(0.0537, 0.7045)},
	"40": {"r": [-47.6, -19.5, 1640.9, 1632.8], "l": [19.0, 46.4, 1640.9, 1632.8], "ey": [1637.0, 66.3],
		"mouth": 1564.2, "brow": 1652.0, "lid": Vector2(0.9465, 0.1414)},
}
static var _mesh := {}

var _head: MeshInstance3D
var _mat: ShaderMaterial
var _rider: Node            # MeshyRider du perso, null dans les menus
var _idx := {}
var _rng := RandomNumberGenerator.new()
var _on := true
var _skip := 0
var _t := 0.0
var _blink_t := 1.0         # temps avant le prochain clignement
var _blink := -1.0          # avancement du clignement en cours (s), < 0 = aucun
var _twice := false
var _gz := Vector2.ZERO
var _gz_to := Vector2.ZERO
var _gz_t := 0.0
var _mood := 0.0            # sourire du moment
var _mood_to := 0.0
var _mood_t := 2.0
var _v := {"brow_down": 0.0, "smile": 0.0, "open": 0.0}
var _squint := 0.0
var _last := {}


## Pose (ou met à jour) le visage de la tête affichée.
static func ensure(sc: Node, head: MeshInstance3D, lk: Dictionary) -> void:
	if head == null:
		return
	var id := str(head.name).trim_prefix("Head_")
	var m := head.get_surface_override_material(0) as ShaderMaterial
	if not HEADS.has(id) or m == null:
		return
	if not _mesh.has(id):
		var p := DIR + "face_%s.res" % id
		_mesh[id] = load(p) if ResourceLoader.exists(p) else null
	if _mesh[id] == null:
		return
	if head.mesh != _mesh[id]:
		head.mesh = _mesh[id]
		head.set_surface_override_material(0, m)
	var h: Dictionary = HEADS[id]
	m.set_shader_parameter("is_head", 1.0)
	m.set_shader_parameter("eye_on", 1.0)
	m.set_shader_parameter("eye_r", _mm(h.r))
	m.set_shader_parameter("eye_l", _mm(h.l))
	# deux globes identiques, chacun au milieu de son ouverture, qui regardent dans la même direction
	m.set_shader_parameter("ball_r", Vector3((h.r[0] + h.r[1]) * 0.5, h.ey[0], h.ey[1]) * 0.001 - Vector3(0, 0, BALL))
	m.set_shader_parameter("ball_l", Vector3((h.l[0] + h.l[1]) * 0.5, h.ey[0], h.ey[1]) * 0.001 - Vector3(0, 0, BALL))
	m.set_shader_parameter("lid_uv", h.lid)
	m.set_shader_parameter("mouth_y", float(h.mouth) * 0.001)
	var f = sc.get_node_or_null(NODE)
	if f == null:
		f = (load("res://scripts/player/rider_face.gd") as Script).new()
		f.name = NODE
		f._rng.seed = sc.get_instance_id()
		f._t = f._rng.randf() * 100.0
		f._blink_t = f._rng.randf_range(0.3, 4.0)
		sc.add_child(f)
	f._head = head
	f._mat = m
	f._last.clear()
	f._idx.clear()
	for s in SHAPES:
		f._idx[s] = head.find_blend_shape_by_name(s)
	for k in MORPHS:
		f._shape(MORPHS[k], clampf(float(lk.get(k, 0.0)), -1.0, 1.0))


static func _mm(a: Array) -> Vector4:
	return Vector4(a[0], a[1], a[2], a[3]) * 0.001


func _ready() -> void:
	var n := get_parent()
	while n != null and not n.has_method("head_global"):
		n = n.get_parent()
	_rider = n


func _shape(s: String, v: float) -> void:
	if absf(float(_last.get(s, 0.0)) - v) < 0.004 and _last.has(s):
		return
	_last[s] = v
	if int(_idx.get(s, -1)) >= 0:
		_head.set_blend_shape_value(_idx[s], v)


func _uni(k: String, v: Variant) -> void:
	if _last.has(k) and _last[k] == v:
		return
	_last[k] = v
	_mat.set_shader_parameter(k, v)


func _process(dt: float) -> void:
	_skip -= 1
	if _skip <= 0:
		_skip = 10
		_on = _near()
	if not _on or _mat == null or not is_instance_valid(_head):
		return
	_t += dt
	# --- ce que vit le rider (lecture seule) ---
	var effort := 0.0
	var scare := 0.0
	var sea := _rider != null
	if sea:
		effort = clampf(absf(float(_rider.get("_pump"))) * 1.2, 0.0, 1.0)
		effort = maxf(effort, 0.8 * float(_rider.get("_air_t")))
		effort = maxf(effort, clampf(float(_rider.get("_land_abs")) * 1.5, 0.0, 1.0))
		scare = clampf(float(_rider.get("flail")), 0.0, 1.0)
	# --- humeur : sourire léger de temps en temps, plus souvent à terre ---
	_mood_t -= dt
	if _mood_t <= 0.0:
		_mood_t = _rng.randf_range(3.0, 9.0)
		_mood_to = _rng.randf_range(0.25, 0.8) if _rng.randf() < (0.3 if sea else 0.45) else _rng.randf_range(-0.08, 0.1)
	_mood = lerpf(_mood, _mood_to, 1.0 - exp(-dt * 1.6))
	var breath := 0.5 + 0.5 * sin(_t * 1.9)
	var k := 1.0 - exp(-dt * 7.0)
	_v.smile = lerpf(_v.smile, _mood * (1.0 - effort) * (1.0 - scare), k)
	_v.brow_down = lerpf(_v.brow_down, clampf((0.18 if sea else 0.0) + 0.8 * effort - 0.7 * scare + 0.06 * sin(_t * 0.7), -0.7, 1.0), k)
	_v.open = lerpf(_v.open, clampf(0.45 * effort + 0.9 * scare + (0.10 * breath if sea else 0.0), 0.0, 1.0), k)
	for s: String in _v:
		_shape(s, _v[s])
	_uni("mouth_open", snappedf(_v.open, 0.01))
	# --- regard : petits sauts rapides entre des points fixes ---
	_gz_t -= dt
	if _gz_t <= 0.0:
		_gz_t = _rng.randf_range(0.5, 2.8)
		var far := _rng.randf() < 0.25
		_gz_to = Vector2(_rng.randf_range(-1.0, 1.0) * (0.85 if far else 0.3), _rng.randf_range(-0.5, 0.35) * (1.0 if far else 0.5))
		if far and _rng.randf() < 0.5:
			_start_blink()      # on cligne souvent en déplaçant le regard
	_gz = _gz.lerp(_gz_to, 1.0 - exp(-dt * 28.0))
	_uni("gaze", _gz.snapped(Vector2(0.01, 0.01)))
	# --- paupières ---
	_blink_t -= dt
	if _blink_t <= 0.0:
		_start_blink()
	var b := 0.0
	if _blink >= 0.0:
		_blink += dt
		b = smoothstep(0.0, 0.07, _blink) * (1.0 - smoothstep(0.10, 0.24, _blink))
		if _blink > 0.24:
			_blink = -1.0
			if _twice:
				_twice = false
				_blink = 0.0
	_squint = lerpf(_squint, clampf((0.16 if sea else 0.04) + 0.25 * effort + 0.15 * _v.smile - 0.3 * scare - 0.06 * _gz.y, 0.0, 0.5), k)
	_uni("lid", Vector2(snappedf(lerpf(_squint, 1.0, b), 0.01), snappedf(clampf(_squint * 1.1 + 0.3 * b, 0.0, 1.0), 0.01)))


func _start_blink() -> void:
	if _blink < 0.0:
		_blink = 0.0
		_twice = _rng.randf() < 0.15
	_blink_t = _rng.randf_range(1.8, 5.5)


func _near() -> bool:
	if _head == null or not _head.is_visible_in_tree() or (_rider != null and bool(_rider.get("hide_head"))):
		return false
	var cam := _head.get_viewport().get_camera_3d()
	if cam == null:
		return false
	var c := _head.global_transform.origin
	if _rider != null:
		c = _rider.head_global()
	return cam.global_position.distance_to(c) * tan(deg_to_rad(cam.fov * 0.5)) < NEAR * 0.5


## Expression fixe pour les bancs (tools/rider_shots.gd).
static func bench_pose(sc: Node, e: String) -> void:
	var f = sc.get_node_or_null(NODE)
	if f == null:
		return
	f.set_process(false)
	var d: Dictionary = {
		"repos": [0.0, 0.0, 0.0, Vector2.ZERO, Vector2(0.04, 0.04)],
		"yeux_fermes": [0.0, 0.0, 0.0, Vector2.ZERO, Vector2(1.0, 0.3)],
		"plisse": [0.5, 0.1, 0.0, Vector2.ZERO, Vector2(0.38, 0.45)],
		"effort": [0.9, 0.0, 0.5, Vector2.ZERO, Vector2(0.3, 0.35)],
		"sourire": [0.0, 0.8, 0.0, Vector2.ZERO, Vector2(0.15, 0.3)],
		"regard_g": [0.0, 0.0, 0.0, Vector2(0.9, 0.0), Vector2(0.04, 0.04)],
		"regard_d": [0.0, 0.0, 0.0, Vector2(-0.9, 0.0), Vector2(0.04, 0.04)],
	}
	var p: Array = d[e]
	f._shape("brow_down", p[0])
	f._shape("smile", p[1])
	f._shape("open", p[2])
	f._uni("mouth_open", p[2])
	f._uni("gaze", p[3])
	f._uni("lid", p[4])
