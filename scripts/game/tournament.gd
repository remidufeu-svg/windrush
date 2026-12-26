extends RefCounted
## TOURNOI (remi 26 déc.) : 3, 5 ou 7 manches de course. Chaque manche se court dans un autre lieu de la
## map, avec son décor et ses obstacles naturels (Terrain.PG_BRETAGNE.MANCHES, course_nature.gd).
## Chaque place rapporte des points ; le total des manches fait le classement général.
## Créé par main (preload, pas de class_name). main.start_race lit la manche en cours, race_victory
## enregistre l'arrivée puis montre le classement.

const LENGTHS := [3, 5, 7]
## Points de la manche selon la place ; au-delà, 1 point.
const POINTS := [20, 16, 13, 11, 9, 7, 5, 4, 3, 2]
## Prime en FINS par manche du tournoi, selon la place au classement final.
const PRIZE := [500, 300, 200]
const FAR := 700.0          # écart mini entre deux manches qui se suivent (m)

var active := false
var n := 3
var heat := 0               # manche en cours, à partir de 0
var recorded := false       # l'arrivée de la manche en cours est déjà comptée
var venues: Array = []
var points := {}            # indice d'IA (-1 = joueur) -> total
var gained := {}            # points de la dernière manche
var places := {}            # places prises : pour départager
var _seeds: Array = []
var _rng := RandomNumberGenerator.new()


func begin(p_n: int) -> void:
	n = p_n if p_n in LENGTHS else LENGTHS[0]
	active = true
	heat = 0
	recorded = false
	points = {}
	gained = {}
	places = {}
	_seeds = []
	_rng.randomize()
	for i in n:
		_seeds.append(_rng.randi() % 1000000)
	_draw_venues()


func stop() -> void:
	active = false


## Lieux du tournoi : jamais deux fois le même, et deux manches de suite dans des coins différents.
func _draw_venues() -> void:
	var left: Array = Terrain.PG_BRETAGNE.MANCHES.duplicate()
	venues = []
	while venues.size() < n and not left.is_empty():
		var pool := left
		if not venues.is_empty():
			pool = left.filter(func(v: Array) -> bool: return (v[1] as Vector2).distance_to(venues[-1][1]) > FAR)
			if pool.is_empty():
				pool = left
		var v: Array = pool[_rng.randi() % pool.size()]
		left.erase(v)
		venues.append(v)


## Prépare race pour la manche en cours : lieu, parcours et tirage (le même si on la recommence).
func setup_race(race: Race, sport: String) -> void:
	var v: Array = venues[heat]
	race.format = "foil" if sport != "windsurf" else ("downwind" if heat % 2 == 0 else "fig8")
	race.venue = {"name": v[0], "pos": v[1], "r": Terrain.PG_BRETAGNE.MANCHE_R, "nature": v[2]}
	race.spot_seed = _seeds[heat]
	race.heat = label()


func label() -> String:
	return "manche %d / %d" % [heat + 1, n]


func last() -> bool:
	return heat >= n - 1


## Arrivée du joueur : points de tous selon l'ordre donné par AiCrowd.race_ranking().
func record(order: Array) -> void:
	if not active or recorded:
		return
	recorded = true
	gained = {}
	for i in order.size():
		var id := int(order[i])
		gained[id] = POINTS[i] if i < POINTS.size() else 1
		points[id] = int(points.get(id, 0)) + int(gained[id])
		if not places.has(id):
			places[id] = []
		places[id].append(i)


## Manche suivante, ou nouveau tournoi après la dernière. Sans arrivée comptée, on recourt la même.
func advance() -> void:
	if not recorded:
		return
	if last():
		begin(n)
		return
	heat += 1
	recorded = false


## Classement général : indices, du premier au dernier. Égalité : le plus de victoires, puis de
## deuxièmes places, etc., puis la dernière manche.
func ranking() -> Array:
	var ids: Array = points.keys()
	ids.sort_custom(func(a, b) -> bool:
		if points[a] != points[b]:
			return points[a] > points[b]
		var pa: Array = places[a].duplicate()
		var pb: Array = places[b].duplicate()
		pa.sort()
		pb.sort()
		if pa != pb:
			return pa < pb
		return places[a][-1] < places[b][-1])
	return ids


## Prime du joueur à la fin du tournoi (FINS).
func prize() -> int:
	var rk := ranking().find(-1)
	return int(PRIZE[rk]) * n if rk >= 0 and rk < PRIZE.size() else 0
