class_name ShoreSound
extends Node
## Bruit de la côte selon l'endroit (remi, 26 déc. 2026 : garder les trois et choisir selon le lieu).
##
## Le trait de côte (continent, îles, têtes de roche) est relevé une fois sur le relief, et chaque point rangé :
## - plage : pente douce, pas de roche autour ;
## - rochers : roches à fleur d'eau, chaos, bord raide mais bas ;
## - sauvage : falaise ou paroi haute.
## Un lecteur 3D par genre, posé sur le point le plus proche de ce genre. Le passage de l'un à l'autre se fait donc tout seul
## avec la distance, et la côte la plus proche passe devant les autres.

enum { BEACH, ROCKS, WILD }
const FILES := ["shore_beach_loop", "shore_rocks_loop", "shore_wild_loop"]
const IDS := ["shore_beach", "shore_rocks", "shore_wild"]
const STEP := 16.0           # m, maille du relevé
const WILD_H := 9.0          # m de hauteur à moins de 35 m de l'eau : falaise
const ROCKY_H := 3.2         # m : bord raide
const FAR := Vector3(1e6, 0.0, 1e6)

## [plage, rochers, sauvage] : points (x, z) du trait de côte.
var pts: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
## Distance au point le plus proche de chaque genre (m).
var dist: Array[float] = [1e6, 1e6, 1e6]
var players: Array[AudioStreamPlayer3D] = []

var _to: Array[Vector3] = [FAR, FAR, FAR]
var _turn := 0
var _built := false


func _ready() -> void:
	for i in 3:
		var st := load("res://assets/sounds/%s.ogg" % FILES[i]) as AudioStreamOggVorbis
		if st == null:
			continue
		st.loop = true
		var p := AudioStreamPlayer3D.new()
		p.name = FILES[i]
		p.stream = st
		p.bus = &"Ambiance"
		p.unit_size = 45.0
		p.max_distance = 900.0
		p.panning_strength = 0.7
		p.attenuation_filter_cutoff_hz = 5000.0
		p.volume_db = -80.0
		p.position = FAR
		add_child(p)
		SoundTune.attach(p, IDS[i])
		players.append(p)


func start() -> void:
	for p in players:
		if not p.playing:
			p.play(randf() * p.stream.get_length() * 0.9)


## Relevé du trait de côte : une fois, au premier appel avec un terrain.
func build(terrain) -> void:
	_built = true
	var nx := int((Terrain.X1 - Terrain.X0) / STEP)
	var nz := int((Terrain.Z1 - Terrain.Z0) / STEP)
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	for j in nz:
		for i in nx:
			h[j * nx + i] = terrain.height(Terrain.X0 + (i + 0.5) * STEP, Terrain.Z0 + (j + 0.5) * STEP)
	# roches à fleur d'eau, rangées par maille de 32 m
	var near := {}
	for r in Terrain.rocks() + Terrain.reef_heads():
		var c := Vector2i(floori(r.x / 32.0), floori(r.y / 32.0))
		near[c] = int(near.get(c, 0)) + 1
	for j in range(2, nz - 2):
		for i in range(2, nx - 2):
			var a := h[j * nx + i]
			if a < 0.0:
				continue
			if h[j * nx + i - 1] >= 0.0 and h[j * nx + i + 1] >= 0.0 and h[(j - 1) * nx + i] >= 0.0 and h[(j + 1) * nx + i] >= 0.0:
				continue
			var top := a
			for dj in range(-2, 3):
				for di in range(-2, 3):
					top = maxf(top, h[(j + dj) * nx + i + di])
			var p := Vector2(Terrain.X0 + (i + 0.5) * STEP, Terrain.Z0 + (j + 0.5) * STEP)
			var c := Vector2i(floori(p.x / 32.0), floori(p.y / 32.0))
			var rocky := 0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					rocky += int(near.get(c + Vector2i(di, dj), 0))
			pts[WILD if top > WILD_H else (ROCKS if top > ROCKY_H or rocky >= 2 else BEACH)].append(p)
	# têtes de roche isolées, loin de toute terre
	for c: Vector2i in near:
		pts[ROCKS].append((Vector2(c) + Vector2(0.5, 0.5)) * 32.0)


## Une image. at : oreilles du joueur ; db : niveau général de la côte.
func tick(terrain, at: Vector3, db: float, dt: float) -> void:
	if not _built:
		if terrain == null or not terrain.has_method("height"):
			return
		build(terrain)
	# un genre par image : trois images pour tout mettre à jour
	_turn = (_turn + 1) % 3
	var here := Vector2(at.x, at.z)
	var bd := INF
	var q := Vector2(1e6, 1e6)
	for p in pts[_turn]:
		var d := here.distance_squared_to(p)
		if d < bd:
			bd = d
			q = p
	dist[_turn] = sqrt(bd)
	_to[_turn] = Vector3(q.x, 0.8, q.y)
	var best := minf(dist[0], minf(dist[1], dist[2]))
	for i in players.size():
		var p := players[i]
		if p.position.distance_to(_to[i]) > 400.0:
			p.position = _to[i]
		else:
			p.position = p.position.lerp(_to[i], 1.0 - exp(-dt * 1.5))
		# la côte la plus proche passe devant : les autres reculent en plus de leur distance
		var g := (best + 25.0) / (dist[i] + 25.0)
		var want := maxf(db + linear_to_db(maxf(g, 0.0001)), -80.0)
		p.volume_db = lerpf(p.volume_db, want, 1.0 - exp(-dt * 3.0))


## Point de côte le plus proche, tous genres confondus.
func nearest() -> Vector3:
	var k := 0
	for i in 3:
		if dist[i] < dist[k]:
			k = i
	return _to[k]
