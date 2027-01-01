extends Node
## Visage vivant du planchiste (remi 1er janv. 2027 : « visage figé ») : clignements, regard, yeux plissés
## au soleil, effort, sourire. Yeux et paupières sont dessinés par rider_skin.gdshader ; bouche, sourcils et
## joues sont des blend shapes précalculées (tools/rider_face_bake.gd -> assets/characters/custom/face_*.res).
## Les mêmes blend shapes donnent des traits différents à chaque adversaire (MORPHS, rider_look.ai_look).
## Posé par RiderLook.apply sous le perso : jeu, accueil, CUSTOM, lobby et zodiacs l'ont sans rien faire.
## 1er janv. 2027, remi : « les animations faciales sont un peu bizarres », puis « ils bougent les yeux à droite, à
## gauche, ils tournent un peu la tête ». Le regard partait au hasard, sans la tête, et la bouche tremblait sans
## arrêt. Maintenant le rider REGARDE quelque chose (devant, l'eau sous le nez, sa voile, le vent qui arrive, un
## voisin) : les yeux partent d'abord, la tête suit en douceur, et les expressions restent petites et lentes.
## La tête est tournée PAR-DESSUS la pose de MeshyRider : les adversaires dont la pose est figée en profitent aussi.
## Au-delà de NEAR m (ramenés à un objectif normal) le visage est au repos, au-delà de NEAR_HEAD la tête aussi.
## Pas de class_name : const RiderFace = preload("res://scripts/player/rider_face.gd").

const DIR := "res://assets/characters/custom/"
const NODE := "RiderFace"
const NEAR := 11.0
const NEAR_HEAD := 26.0
const EYE_MAX := Vector2(0.30, 0.13)   # rad : débattement des yeux dans la tête
const EYE_UNI := Vector2(0.35, 0.14)   # rad pour gaze = 1 (rider_skin)
const HEAD_FREE := 0.06        # rad : en dessous, les yeux suffisent, la tête ne bouge presque pas
const HEAD_W := 3.4            # raideur du ressort de la tête (environ 0,7 s pour tourner)
const HEAD_V := 1.1            # rad/s : vitesse maxi de la tête
const HEAD_REL := 1.30         # rad : tête / épaules au plus, mouvement compris
## Expressions : [sourcils froncés, sourire, paupières plissées, chances en mer, chances à terre]
const MOODS := [
	[0.0, 0.0, 0.0, 4.0, 5.0],       # neutre
	[0.30, 0.0, 0.07, 3.0, 0.5],     # concentré
	[0.10, 0.06, 0.16, 2.0, 0.2],    # plisse les yeux, soleil et embruns
	[-0.16, 0.0, -0.03, 1.0, 1.0],   # attentif, sourcils un peu levés
	[0.0, 0.30, 0.08, 1.4, 3.0],     # content
]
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
var _skip := 0
var _t := 0.0
var _blink_t := 1.0         # temps avant le prochain clignement
var _blink := -1.0          # avancement du clignement en cours (s), < 0 = aucun
var _twice := false
var _level := 2                # 2 = visage et tête, 1 = tête seule, 0 = rien
var _look := Vector2.ZERO      # point regardé (lacet, tangage), compté depuis le regard de la pose (rad)
var _look_t := 0.0
var _peer: WeakRef             # voisin regardé
var _jit := Vector2.ZERO       # petits déplacements de l'oeil pendant une fixation
var _jit_t := 0.0
var _eye := Vector2.ZERO
var _hd := Vector2.ZERO        # tête, par-dessus la pose
var _hd_v := Vector2.ZERO
var _hd_to := Vector2.ZERO
var _w := 0.0                  # 1 = navigation tranquille, 0 = manoeuvre, geste, saut, chute
var _vor := Vector2.ZERO
var _gz0 := Vector2.ZERO
var _effort := 0.0
var _mood := [0.0, 0.0, 0.0]
var _mood_to: Array = MOODS[0]
var _mood_k := 1.0
var _mood_t := 2.0
var _v := {"brow_down": 0.0, "smile": 0.0, "open": 0.0}
var _put_h := Quaternion.IDENTITY   # dernière rotation posée ici (tête, cou)
var _put_n := Quaternion.IDENTITY
var _rev := -1
static var _seen := {}         # visages proches : instance -> [WeakRef, image]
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
		_level = _near()
		if _level > 0 and _rider != null:
			_seen[get_instance_id()] = [weakref(self), Engine.get_process_frames()]
	if _level == 0 or _mat == null or not is_instance_valid(_head):
		return
	if dt <= 0.0:
		if _rider != null:
			_turn_head()        # temps arrêté : la pose peut être recalculée quand même, la tête ne doit pas sauter
		return
	_t += dt
	# --- ce que vit le rider (lecture seule) ---
	var effort := 0.0
	var scare := 0.0
	var life := 1.0
	var calm := 0.0
	var sea := _rider != null
	if sea:
		effort = clampf(absf(float(_rider.get("_pump"))) * 1.2, 0.0, 1.0)
		effort = maxf(effort, 0.8 * float(_rider.get("_air_t")))
		effort = maxf(effort, clampf(float(_rider.get("_land_abs")) * 1.5, 0.0, 1.0))
		scare = clampf(float(_rider.get("flail")), 0.0, 1.0)
		life = float(_rider.head_life())
		calm = 1.0 if _rider.head_calm() else 0.0
	# l'effort monte vite et retombe lentement : avant, les sourcils battaient à chaque coup de pompage
	_effort = lerpf(_effort, effort, 1.0 - exp(-dt * (4.0 if effort > _effort else 0.9)))
	_w = move_toward(_w, calm, dt * (0.9 if calm > _w else 2.5))
	_gaze_tick(dt, sea, life)
	if sea:
		_turn_head()
	if _level < 2:
		return
	_mood_t -= dt
	if _mood_t <= 0.0:
		_mood_t = _rng.randf_range(4.0, 11.0)
		_mood_to = _pick_mood(sea)
		_mood_k = _rng.randf_range(0.6, 1.0)
	for i in 3:
		_mood[i] = lerpf(_mood[i], float(_mood_to[i]) * _mood_k * life, 1.0 - exp(-dt * 1.3))
	var k := 1.0 - exp(-dt * 5.0)
	_v.smile = lerpf(_v.smile, _mood[1] * (1.0 - _effort) * (1.0 - scare), k)
	_v.brow_down = lerpf(_v.brow_down, clampf((0.08 if sea else 0.0) + _mood[0] * (1.0 - scare) + 0.45 * _effort * life - 0.4 * scare, -0.4, 0.6), k)
	# bouche fermée en navigation : elle ne s'entrouvre que dans l'effort et la chute
	_v.open = lerpf(_v.open, clampf(0.16 * _effort * life + 0.4 * scare, 0.0, 0.4), k)
	for s: String in _v:
		_shape(s, _v[s])
	_uni("mouth_open", snappedf(_v.open, 0.01))
	_uni("gaze", (_eye / EYE_UNI).snapped(Vector2(0.01, 0.01)))
	# --- paupières ---
	_blink_t -= dt
	if _blink_t <= 0.0:
		_start_blink()
	var b := 0.0
	if _blink >= 0.0:
		_blink += dt
		b = smoothstep(0.0, 0.07, _blink) * (1.0 - smoothstep(0.10, 0.28, _blink))
		if _blink > 0.28:
			_blink = -1.0
			if _twice:
				_twice = false
				_blink = 0.0
	if sea and _rider._ge == "visage":
		b = maxf(b, smoothstep(0.75, 0.97, float(_rider._ge_hand)))     # il s'essuie les yeux : il les ferme
	# la paupière du haut suit l'oeil : elle descend quand il regarde en bas
	var want: float = (0.10 if sea else 0.03) + float(_mood[2]) + 0.14 * _effort * life + 0.12 * _v.smile - 0.25 * scare - 1.3 * minf(_eye.y, 0.0) - 0.5 * maxf(_eye.y, 0.0)
	_squint = lerpf(_squint, clampf(want, 0.0, 0.42), k)
	_uni("lid", Vector2(snappedf(lerpf(_squint, 1.0, b), 0.01), snappedf(clampf(_squint * 0.9 + 0.3 * b, 0.0, 1.0), 0.01)))


func _pick_mood(sea: bool) -> Array:
	var c := 3 if sea else 4
	var sum := 0.0
	for m: Array in MOODS:
		sum += float(m[c])
	var x := _rng.randf() * sum
	for m: Array in MOODS:
		x -= float(m[c])
		if x <= 0.0:
			return m
	return MOODS[0]


## Choisit ce qu'il regarde, puis fait partir les yeux et la tête.
func _gaze_tick(dt: float, sea: bool, life: float) -> void:
	_look_t -= dt
	if _look_t <= 0.0:
		var old := _look
		_pick_look(sea)
		if _look.distance_to(old) > 0.3 and _rng.randf() < 0.6:
			_start_blink()      # on cligne souvent en déplaçant le regard
	var pl := _peer_dir()
	if pl != Vector2.INF:
		_look = pl
	_jit_t -= dt
	if _jit_t <= 0.0:
		_jit_t = _rng.randf_range(0.35, 1.3)
		_jit = Vector2(_rng.randf_range(-0.022, 0.022), _rng.randf_range(-0.012, 0.012))
	var to := _look * _w * life if sea else _look
	# la tête fait l'essentiel des grands regards, presque rien des petits
	var len := to.length()
	_hd_to = to * (maxf(len - HEAD_FREE, 0.0) / len * 0.85) if len > 0.001 and sea else Vector2.ZERO
	if sea:
		var rel: float = _rider.head_rel
		var lo := minf(-HEAD_REL - rel, 0.0)
		var hi := maxf(HEAD_REL - rel, 0.0)
		_hd_to.x = clampf(_hd_to.x, lo, hi)
	var h := minf(dt, 0.05)
	_hd_v += ((_hd_to - _hd) * HEAD_W * HEAD_W - _hd_v * 2.0 * HEAD_W) * h
	_hd_v = _hd_v.limit_length(HEAD_V)
	_hd += _hd_v * h
	# la pose bouge aussi la tête : petits mouvements = les yeux restent fixés sur leur point ;
	# grand virage, manoeuvre = ils partent devant elle
	if sea:
		var gz: Vector2 = _rider._gz
		var d := gz - _gz0
		_gz0 = gz
		d.x = wrapf(d.x, -PI, PI)
		if d.length() > 0.3:
			d = Vector2.ZERO
		_vor = (_vor - d * lerpf(-3.0, 1.0, _w)).limit_length(0.25) * exp(-dt * lerpf(7.0, 1.2, _w))
	var e := to + _jit - _hd + _vor
	e = Vector2(EYE_MAX.x * tanh(e.x / EYE_MAX.x), EYE_MAX.y * tanh(e.y / EYE_MAX.y))
	_eye = _eye.lerp(e, 1.0 - exp(-dt * 26.0))


func _pick_look(sea: bool) -> void:
	_peer = null
	if not sea:
		_look_t = _rng.randf_range(0.9, 3.2)
		_look = Vector2(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.05, 0.03))
		return
	var s: float = _rider._side      # voile à gauche (lacet +) pour s > 0
	if _rng.randf() < 0.45 and _find_peer():
		_look_t = _rng.randf_range(0.9, 2.2)
		return
	var x := _rng.randf()
	if x < 0.36:                      # devant, loin
		_look = Vector2(_rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.05, 0.06))
		_look_t = _rng.randf_range(1.3, 3.4)
	elif x < 0.56:                    # l'eau devant la planche
		_look = Vector2(_rng.randf_range(-0.14, 0.14), _rng.randf_range(-0.32, -0.18))
		_look_t = _rng.randf_range(0.7, 1.7)
	elif x < 0.77:                    # au vent : la rafale qui arrive
		_look = Vector2(-s * _rng.randf_range(0.35, 0.70), _rng.randf_range(-0.08, 0.03))
		_look_t = _rng.randf_range(1.0, 2.4)
	elif x < 0.91:                    # sa voile
		_look = Vector2(s * _rng.randf_range(0.30, 0.50), _rng.randf_range(0.14, 0.30))
		_look_t = _rng.randf_range(0.9, 1.8)
	else:                             # sous le vent, par la fenêtre de la voile
		_look = Vector2(s * _rng.randf_range(0.30, 0.55), _rng.randf_range(-0.08, 0.0))
		_look_t = _rng.randf_range(0.8, 1.6)


func _find_peer() -> bool:
	var now := Engine.get_process_frames()
	var ok := []
	for id: int in _seen.keys():
		var e: Array = _seen[id]
		var f: Node = (e[0] as WeakRef).get_ref()
		if f == null or now - int(e[1]) > 60:
			_seen.erase(id)
		elif f != self and f._rider != null and is_instance_valid(f._rider):
			var d := _dir_to(f._rider.head_global())
			if d != Vector2.INF:
				ok.append(e[0])
	if ok.is_empty():
		return false
	_peer = ok[_rng.randi() % ok.size()]
	return true


func _peer_dir() -> Vector2:
	if _peer == null:
		return Vector2.INF
	var f: Node = _peer.get_ref()
	var d: Vector2 = _dir_to(f._rider.head_global()) if f != null and is_instance_valid(f._rider) else Vector2.INF
	if d == Vector2.INF:
		_peer = null
		_look_t = 0.0
	return d


## Direction d'un point, comptée depuis le regard de la pose ; INF s'il est trop près, trop loin ou derrière.
func _dir_to(p: Vector3) -> Vector2:
	var sk: Skeleton3D = _rider._sk
	var l: Vector3 = (_rider.head_dir as Basis).inverse() * (sk.global_basis.orthonormalized().inverse() * (p - _rider.head_global()))
	var n := l.length()
	if n < 2.5 or n > 40.0:
		return Vector2.INF
	var d := Vector2(atan2(l.x, l.z), asin(clampf(l.y / n, -1.0, 1.0)))
	return d if absf(d.x) < 1.1 and absf(d.y) < 0.45 else Vector2.INF


## Tourne cou et tête par-dessus la pose. Si quelqu'un d'autre a écrit ces os (rediffusion, mode photo), on ne touche à rien.
func _turn_head() -> void:
	var ih: int = _rider._idx.get("Head", -1)
	var inn: int = _rider._idx.get("neck", -1)
	if ih < 0 or inn < 0 or _rider.pose_rev == 0:
		return
	var sk: Skeleton3D = _rider._sk
	var fresh: bool = _rider.pose_rev != _rev
	if not fresh and not (sk.get_bone_pose_rotation(ih).is_equal_approx(_put_h) and sk.get_bone_pose_rotation(inn).is_equal_approx(_put_n)):
		return
	_rev = _rider.pose_rev
	if not fresh and _hd_v.length() < 0.002 and _hd.distance_to(_hd_to) < 0.002:
		return                  # adversaire figé, tête arrivée : le squelette n'est pas recalculé
	var qn: Quaternion = _rider.neck_q
	var qh: Quaternion = _rider.head_q
	if _hd.length_squared() > 1e-7:
		qn = qn * _over(inn, 0.4)
		qh = qh * _over(ih, 0.6)
	_put_n = qn.normalized()
	_put_h = qh.normalized()
	sk.set_bone_pose_rotation(inn, _put_n)
	sk.set_bone_pose_rotation(ih, _put_h)


func _over(i: int, part: float) -> Quaternion:
	var r := Quaternion((_rider._rest[i] as Transform3D).basis.orthonormalized())
	# une tête qui tourne se penche toujours un peu
	return r.inverse() * Quaternion.from_euler(Vector3(-_hd.y, _hd.x, -0.12 * _hd.x) * part) * r


func _start_blink() -> void:
	if _blink < 0.0:
		_blink = 0.0
		_twice = _rng.randf() < 0.15
	_blink_t = _rng.randf_range(2.2, 6.5)


func _near() -> int:
	if _head == null or not _head.is_visible_in_tree() or (_rider != null and bool(_rider.get("hide_head"))):
		return 0
	var cam := _head.get_viewport().get_camera_3d()
	if cam == null:
		return 0
	var c := _head.global_transform.origin
	if _rider != null:
		c = _rider.head_global()
	var d := cam.global_position.distance_to(c) * tan(deg_to_rad(cam.fov * 0.5)) * 2.0
	return 2 if d < NEAR else (1 if d < NEAR_HEAD and _rider != null else 0)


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
