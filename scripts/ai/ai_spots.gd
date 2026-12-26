extends RefCounted
## Bretagne : quatre spots aux coins de la map, un par sport (demande de remi du 23 déc.), plus la rade
## au centre. Une seule troupe d'IA (celles de AiCrowd, réglage « ai_n ») : elle n'existe que sur le spot
## le plus proche du joueur, les autres zones ne coûtent rien. Le nombre de riders dépend du vent.
## Bouées proches (300 à 400 m) posées en travers du vent ; en vague, pas de bouée : les riders font des
## va-et-vient entre le large et le récif sans sortir de la zone.

const LOAD := 650.0        # m du centre : la troupe arrive sur le spot
const UNLOAD := 1000.0     # m : elle est retirée
## id, libellé, centre, longueur du circuit, fond mini, rayon de la zone, fréquentation selon le vent
## (vent mini, vent plein, vent où ça baisse, vent maxi, en nds)
const SPOTS := [
	{"id": "wave", "nom": "Spot vague", "c": Vector2(-1530.0, 144.5), "len": 0.0, "fond": 3.0, "r": 280.5, "vent": [11.0, 17.0, 60.0, 70.0]},
	{"id": "mix", "nom": "Spot mixte", "c": Vector2(-1504.5, -714.0), "len": 340.0, "fond": 5.0, "r": 357.0, "vent": [6.0, 12.0, 60.0, 70.0]},
	{"id": "foil", "nom": "Spot foil", "c": Vector2(1275.0, -663.0), "len": 380.0, "fond": 6.0, "r": 365.5, "vent": [7.0, 10.0, 24.0, 32.0]},
	{"id": "wing", "nom": "Spot wing", "c": Vector2(1079.5, 739.5), "len": 300.0, "fond": 2.5, "r": 306.0, "vent": [10.0, 14.0, 28.0, 36.0]},
	{"id": "rade", "nom": "", "c": Vector2(-17.0, 362.0), "len": 400.0, "fond": 5.0, "r": 470.0, "vent": [6.0, 12.0, 60.0, 70.0]},
]

var crowd: Node
var cur := -1
var _queue: Array = []
var _cd := 0.0
var _used := {}

func _init(p_crowd: Node) -> void:
	crowd = p_crowd

func spot() -> Dictionary:
	return SPOTS[cur] if cur >= 0 else {}

func is_wave() -> bool:
	return cur >= 0 and SPOTS[cur].id == "wave"

## Riders présents sur un spot pour ce vent (0 = personne n'est sorti).
static func count(s: Dictionary, kts: float, n: int) -> int:
	var v: Array = s.vent
	var k := smoothstep(float(v[0]), float(v[1]), kts) * (1.0 - smoothstep(float(v[2]), float(v[3]), kts))
	return clampi(roundi(k * n), 1 if k > 0.12 else 0, n)

## Spot choisi au départ : toute la troupe y est dès qu'il y a de quoi naviguer, même par vent trop fort
## pour le foil ou la wing (ils sortent alors en windsurf).
const DEPART_KTS := 6.0
static func _is_depart(s: Dictionary) -> bool:
	return s.id == Terrain.PG_BRETAGNE.depart_info()[3]

static func present(s: Dictionary, kts: float, n: int) -> int:
	return n if _is_depart(s) and kts >= DEPART_KTS else count(s, kts, n)

## À chaque image du mode libre, avant les tâches des IA.
func tick(dt: float) -> void:
	_cd -= dt
	if _cd > 0.0:
		return
	_cd = 0.3
	if not _queue.is_empty():
		_arrive(_queue.pop_front())   # un rider à la fois : pas d'à-coup à l'arrivée sur la zone
		return
	_scan()

## Lancement du mode libre, écran encore couvert : le spot de départ se remplit tout de suite, un rider
## par appel (le premier passage sur un spot fabrique le matériel, trop long pour être fait en jeu).
## Renvoie le nombre de riders encore attendus.
func prime() -> int:
	if _queue.is_empty():
		_scan()
	else:
		_arrive(_queue.pop_front())
	return _queue.size()

## Spot le plus proche du joueur : on y entre, ou on quitte celui qui est trop loin.
func _scan() -> void:
	var pp := Vector2(crowd.main.player.pos.x, crowd.main.player.pos.z)
	if cur >= 0 and pp.distance_to(SPOTS[cur].c) > UNLOAD:
		leave()
	var best := -1
	var bd := LOAD
	for i in SPOTS.size():
		var d := pp.distance_to(SPOTS[i].c)
		if d < bd:
			bd = d
			best = i
	if best >= 0 and best != cur:
		enter(best)

func leave() -> void:
	cur = -1
	_queue.clear()
	crowd.spot_clear()

func enter(k: int) -> void:
	leave()
	cur = k
	_used = {}
	var s: Dictionary = SPOTS[k]
	var m := _marks(s)
	crowd.spot_marks(m[0], m[1], s.id != "wave")
	for i in mini(present(s, Settings.wind_kts, crowd.count_wanted()), crowd.riders.size()):
		_queue.append(i)
	if s.nom != "" and crowd.main.hud != null and not _queue.is_empty():
		crowd.main.hud.notify(s.nom, "info")

## Sport du rider i sur le spot courant : "wave", "foil", "wing", "speed", "jump" ou "free".
func _sport(i: int) -> String:
	var s: Dictionary = SPOTS[cur]
	if s.id in ["foil", "wing"] and Settings.wind_kts > float(s.vent[2]) and count(s, Settings.wind_kts, 5) == 0:
		return ["speed", "jump", "free"][i % 3]
	match str(s.id):
		"wave": return "wave"
		"foil": return "foil"
		"wing": return "wing"
		"mix": return ["wing", "foil", "jump", "speed", "free", "wave"][i % 6]
	return ["speed", "jump", "free"][i % 3]

func _arrive(i: int) -> void:
	var p := Vector2.ZERO
	if is_wave():
		p = wave_point(i % 2 == 0)
	else:
		var ab: Vector2 = crowd.mark_b - crowd.mark_a
		p = crowd.mark_a + ab * randf_range(0.1, 0.9) + ab.orthogonal().normalized() * randf_range(-45.0, 45.0)
	crowd.spot_rider(i, _sport(i), p, _used)

## Bouées en travers du vent, autour du centre, avec assez d'eau tout le long.
func _marks(s: Dictionary) -> Array:
	var c: Vector2 = s.c
	var from: Vector2 = -Settings.wind_to_dir()
	var ln := float(s.len)
	if ln <= 0.0:
		return [c + from * 60.0, c - from * 60.0]
	var best := [c, c]
	var bs := -1e9
	for k in 36:
		var u := Vector2.UP.rotated(TAU * k / 36.0)
		var twa := absf(rad_to_deg(u.angle_to(from)))
		if twa < 70.0 or twa > 118.0:
			continue
		var a := c - u * ln * 0.5
		var dmin := 1e9
		for q in 12:
			var e := a + u * ln * (q - 1) / 9.0
			dmin = minf(dmin, crowd.main.terrain.depth_at(e.x, e.y))
		var sc := minf(dmin - float(s.fond), 0.0) * 10.0 - absf(twa - 95.0) * 0.1
		if sc > bs:
			bs = sc
			best = [a, a + u * ln]
	return best

## Spot de vague : point du large (dehors) ou point près du récif, dans la zone.
func wave_point(out: bool) -> Vector2:
	var c: Vector2 = SPOTS[0].c
	for k in 20:
		var q := c + Vector2(randf_range(-190.0, 190.0), randf_range(-150.0, -90.0) if out else randf_range(20.0, 70.0))
		if crowd.main.terrain.depth_at(q.x, q.y) > 3.0:
			return q
	return c
