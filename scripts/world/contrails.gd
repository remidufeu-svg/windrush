extends Node
## Traînées d'avion très haut dans le ciel (10,5 km), rares : le plus souvent zéro ou une, jamais
## plus de MAX. Un avion avance en ligne droite ; sa traînée est fine et double près de lui, puis
## s'élargit, s'effiloche et disparaît avec l'âge. Dessinées par le ciel (contrails() dans
## shaders/sky_clouds.gdshaderinc) : aucun objet ni particule. Rien par ciel couvert ou bas.
## Créé par SkyEnv.build().

const MAX := 2
const SPEED := 0.23            # vitesse des avions (km/s), même valeur que TRAIL_V dans le shader
const GAP := Vector2(300.0, 800.0)   # attente entre deux avions (s)
const SIGHT := 35.0            # distance au sol où l'avion entre et sort du ciel visible (km)

var sky: Node          # SkyEnv
var _rng := RandomNumberGenerator.new()
var _planes: Array[Dictionary] = []   # p : tête (km, monde), d : direction, life : durée de la traînée (s), seed
var _next := 0.0
var _k := -1.0

func _init(p_sky: Node) -> void:
	sky = p_sky
	name = "Contrails"

func _ready() -> void:
	_rng.randomize()
	_next = _rng.randf_range(GAP.x, GAP.y) * 0.6
	# au lancement : souvent une traînée déjà en place, parfois deux, parfois aucune
	var r := _rng.randf()
	for i in (0 if r < 0.3 else (1 if r < 0.85 else 2)):
		_spawn(_rng.randf_range(0.35, 1.1))

## Nouvel avion ; done = part du trajet déjà faite (0 = il entre à peine dans le ciel).
func _spawn(done: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var c := Vector2.ZERO
	if cam != null:
		c = Vector2(cam.global_position.x, cam.global_position.z) * 0.001
	var a := _rng.randf_range(0.0, TAU)
	var d := Vector2(cos(a), sin(a))
	# passe à côté de la verticale, pas pile au-dessus
	var side := _rng.randf_range(6.0, 20.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
	_planes.append({
		"p": c + d.orthogonal() * side + d * lerpf(-SIGHT, SIGHT, done), "d": d,
		# air sec : traînée courte ; air humide : elle tient et s'étale
		"life": _rng.randf_range(50.0, 110.0) if _rng.randf() < 0.45 else _rng.randf_range(220.0, 420.0),
		"seed": _rng.randf_range(0.0, 50.0), "left": (SIGHT * 2.0 * (1.0 - done)) / SPEED})
	_planes[-1]["left"] += _planes[-1]["life"]

func _process(dt: float) -> void:
	if sky == null or sky.sky_mat == null:
		return
	_next -= dt
	if _next <= 0.0:
		_next = _rng.randf_range(GAP.x, GAP.y)
		if _planes.size() < MAX:
			_spawn(0.0)
	for i in range(_planes.size() - 1, -1, -1):
		var pl := _planes[i]
		pl["p"] += (pl["d"] as Vector2) * SPEED * dt
		pl["left"] -= dt
		if pl["left"] <= 0.0:
			_planes.remove_at(i)
	# météo : ciel couvert, bas ou sans aucun nuage voulu (quantité à 0 %) = pas de traînée
	var w: Vector3 = sky._last_w
	var k: float = (1.0 - smoothstep(0.12, 0.35, w.y)) * (1.0 - smoothstep(0.55, 0.78, w.x)) * smoothstep(-0.5, 0.0, w.x)
	if _planes.is_empty():
		k = 0.0
	if k <= 0.0 and _k == 0.0:
		return
	_k = k
	var pos: Array[Vector4] = []
	var par: Array[Vector4] = []
	for i in MAX:
		if i < _planes.size():
			var pl := _planes[i]
			pos.append(Vector4(pl["p"].x, pl["p"].y, pl["d"].x, pl["d"].y))
			par.append(Vector4(pl["life"], pl["seed"], k, 0.0))
		else:
			pos.append(Vector4(0, 0, 1, 0))
			par.append(Vector4.ZERO)
	var sm: ShaderMaterial = sky.sky_mat
	sm.set_shader_parameter("trail_pos", pos)
	sm.set_shader_parameter("trail_par", par)
