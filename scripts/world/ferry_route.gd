extends RefCounted
## Routes des ferries, calculées au chargement à partir de la carte (profondeurs, rochers, balises, éoliennes, mouillages).
## Aucun trajet figé : si les îles bougent ou si la carte change d'échelle, les routes suivent.

const CELL := 32.0
const DRAFT := 5.0               # m d'eau exigés
const CLEAR := 48.0              # m entre l'axe de la route et tout obstacle
const AVOID := 55.0              # m : contournement du joueur
const SNAP := 620.0              # m : écart maxi entre un lieu et l'eau navigable où le ferry le dessert

var grid := AStarGrid2D.new()
var org := Vector2.ZERO
var size := Vector2i.ZERO
var stops := PackedVector2Array()
var _sea := {}                   # cases navigables reliées entre elles

## obs : listes au format Props.obstacles ; places : lieux de la carte [nom, position].
func setup(terrain: Terrain, bounds: Rect2, obs: Array, places: Array) -> void:
	org = bounds.position
	size = Vector2i((bounds.size / CELL).ceil())
	grid.region = Rect2i(Vector2i.ZERO, size)
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = org + Vector2(CELL, CELL) * 0.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var shallow: Array[Vector2i] = []
	for j in size.y:
		for i in size.x:
			var c := Vector2i(i, j)
			var p := grid.get_point_position(c)
			var low := i == 0 or j == 0 or i == size.x - 1 or j == size.y - 1
			# cinq sondes par case : un écueil isolé tient entre deux centres
			for o: Vector2 in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				if low:
					break
				low = terrain.depth_at(p.x + o.x * CELL * 0.3, p.y + o.y * CELL * 0.3) < DRAFT
			if low:
				shallow.append(c)
	# marge d'une case autour des fonds interdits, puis route plus chère près des côtes : le ferry tient le large
	for c in shallow:
		_mark(c, 1)
	for c in shallow:
		for dj in range(-2, 3):
			for di in range(-2, 3):
				var q := c + Vector2i(di, dj)
				if grid.is_in_boundsv(q) and not grid.is_point_solid(q):
					grid.set_point_weight_scale(q, 2.5)
	for o: Array in obs:
		_block_segment(o[0], o[1], float(o[2]) + CLEAR)
	_sea = _largest_sea()
	stops.clear()
	for pl: Array in places:
		var s := nearest(pl[1], SNAP, true)   # assez au large pour y faire demi-tour
		if s.x != INF and not stops.has(s):
			stops.append(s)

func _mark(c: Vector2i, r: int) -> void:
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var q := c + Vector2i(di, dj)
			if grid.is_in_boundsv(q):
				grid.set_point_solid(q)

func _block_segment(a: Vector2, b: Vector2, r: float) -> void:
	var c0 := cell(Vector2(minf(a.x, b.x) - r, minf(a.y, b.y) - r))
	var c1 := cell(Vector2(maxf(a.x, b.x) + r, maxf(a.y, b.y) + r))
	for j in range(c0.y, c1.y + 1):
		for i in range(c0.x, c1.x + 1):
			var p := grid.get_point_position(Vector2i(i, j))
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < r:
				grid.set_point_solid(Vector2i(i, j))

func cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - org) / CELL).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)

func navigable(p: Vector2) -> bool:
	return _ok(cell(p))

## Assez d'eau tout autour pour faire demi-tour.
func can_turn(p: Vector2) -> bool:
	return navigable(p) and _wide(cell(p))

func _ok(c: Vector2i) -> bool:
	return _sea.has(c) and not grid.is_point_solid(c)

func _wide(c: Vector2i) -> bool:
	return grid.get_point_weight_scale(c) < 1.5

func _largest_sea() -> Dictionary:
	var seen := {}
	var best := {}
	for j in size.y:
		for i in size.x:
			var c := Vector2i(i, j)
			if grid.is_point_solid(c) or seen.has(c):
				continue
			var zone := {c: true}
			var todo: Array[Vector2i] = [c]
			while not todo.is_empty():
				var q: Vector2i = todo.pop_back()
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n := q + d
					if grid.is_in_boundsv(n) and not zone.has(n) and not grid.is_point_solid(n):
						zone[n] = true
						todo.append(n)
			seen.merge(zone)
			if zone.size() > best.size():
				best = zone
	return best

## Point navigable le plus proche de p, à moins de rmax ; Vector2(INF, INF) si aucun. open : loin des hauts-fonds.
func nearest(p: Vector2, rmax: float, open := false) -> Vector2:
	var c := cell(p)
	var n := ceili(rmax / CELL)
	var best := Vector2(INF, INF)
	var bd := rmax
	for j in range(c.y - n, c.y + n + 1):
		for i in range(c.x - n, c.x + n + 1):
			var q := Vector2i(i, j)
			if _ok(q) and (not open or _wide(q)):
				var w := grid.get_point_position(q)
				if w.distance_to(p) < bd:
					bd = w.distance_to(p)
					best = w
	return best

## Route de a à b : points tous les ~32 m, virages adoucis. Vide si aucune route. avoid : point à contourner (le joueur).
func path(a: Vector2, b: Vector2, avoid := Vector2(INF, INF)) -> PackedVector2Array:
	if avoid.x == INF:
		return _path(a, b)
	var closed: Array[Vector2i] = []
	var c := cell(avoid)
	for dj in range(-2, 3):
		for di in range(-2, 3):
			var q := c + Vector2i(di, dj)
			if _ok(q) and grid.get_point_position(q).distance_to(avoid) < AVOID:
				closed.append(q)
	for q in closed:
		grid.set_point_solid(q)
	var out := _path(a, b)
	for q in closed:
		grid.set_point_solid(q, false)
	return out

func _path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var s := nearest(a, 600.0)
	var e := nearest(b, 600.0)
	if s.x == INF or e.x == INF:
		return PackedVector2Array()
	var raw := grid.get_point_path(cell(s), cell(e))
	if raw.size() < 3:
		return raw
	# lignes droites tant que l'eau est libre, puis points réguliers et lissage
	var line := PackedVector2Array([raw[0]])
	var i := 0
	while i < raw.size() - 1:
		var j := mini(i + 40, raw.size() - 1)
		while j > i + 1 and not _free(raw[i], raw[j]):
			j -= 1
		var n := maxi(1, roundi(raw[i].distance_to(raw[j]) / CELL))
		for k in range(1, n + 1):
			line.append(raw[i].lerp(raw[j], float(k) / float(n)))
		i = j
	for pass_i in 6:
		var prev := line.duplicate()
		for k in range(1, line.size() - 1):
			var m := prev[k] * 0.5 + (prev[k - 1] + prev[k + 1]) * 0.25
			if navigable(m):
				line[k] = m
	return line

func _free(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / (CELL * 0.4))
	for k in range(1, n):
		var c := cell(a.lerp(b, float(k) / float(n)))
		if not _ok(c) or grid.get_point_weight_scale(c) > grid.get_point_weight_scale(cell(a)) + 0.1:
			return false
	return true
