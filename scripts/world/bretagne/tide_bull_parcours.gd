extends Node3D
## Parcours TIDE BULL de la map Bretagne (remi, 23 dec.) : anneaux gonflables tenus par des pylones
## en acier, trois sauts iconiques (LE GRAND BULL, FACE A FACE, LE CONTENEUR), petits murs a sauter et
## rampes flottantes. Construit par build(), mis a jour chaque image par update() (meme appel que
## tide_buoy.gd). Sans class_name : preload("res://scripts/world/bretagne/tide_bull_parcours.gd").
##
## Repere : metres, centre de la map (X = x_carte - 2240, Z = y_carte - 1360). Placer le noeud en (0,0,0).
## Les points passent par Windsurfer._award : ils vont dans le score, donc dans TIDE BULL CHALLENGE
## (qui ne compte que ce qui est marque dans la zone).
## Les rampes sont de vraies surfaces : tide_deck.gd, lu a la fin de WaveField.sample.

const Kit := preload("res://scripts/world/bretagne/tide_kit.gd")
const Deck := preload("res://scripts/world/bretagne/tide_deck.gd")

## Zone (quadrilatere du plan v5) et bouees geantes, repere centre.
const ZONE := [Vector2(520, -664), Vector2(1016, -736), Vector2(1112, -464), Vector2(616, -384)]
const BUOYS := [Vector2(520, -664), Vector2(768, -700), Vector2(1016, -736), Vector2(1112, -464),
	Vector2(864, -424), Vector2(616, -384), Vector2(720, -552), Vector2(912, -572)]

const FOOTPRINT := Vector2(600, 360)
const FOUNDATION := 7.0

const RING_R := 4.6                 # rayon libre des anneaux (m) : gree de 4,6 m debout + marge
const RING_TUBE := 0.58
const RING_LOW_Y := 3.4             # centre d'un anneau de passage au-dessus de l'eau
const RING_AIR_Y := 6.3             # centre de l'anneau du GRAND BULL
const RIG_H := 4.4                  # haut du mat au-dessus de la planche (m)
const TRAVEL := 3.0                 # course maxi des chariots sur les pylones (m)
const WALL_W := 8.0
const WALL_R := 0.42                # muret : dessus a 0,54 m, un saut normal passe
const BOX_L := Kit.BOX_L
const BOX_R := Kit.BOX_W * 0.5

## [type, x, z, cap (deg, 0 = nord, 90 = est), options]
## anneau : scheme, air ; rampe : L, W, H, saut ; x z = milieu de la LEVRE pour une rampe.
## Vent dominant ONO 300 : les 4 lignes sont au travers (cap 30 ou 210), praticables a l'aller et au
## retour, sauf les deux sauts a sens unique (rampes) que l'on contourne par le cote.
const LAYOUT := [
	# Ligne 1 (ouest) : mise en jambes, deux sens
	["anneau", 602.0, -474.0, 30.0, {"scheme": "bleu"}],
	["mur", 620.0, -505.0, 30.0, {}],
	["mur", 635.0, -531.0, 30.0, {}],
	["mur", 650.0, -557.0, 30.0, {}],
	["anneau", 670.0, -592.0, 30.0, {"scheme": "noir"}],
	# Ligne 2 : LE GRAND BULL, cap 210 (on descend vers la cote)
	["anneau", 813.0, -652.0, 210.0, {"scheme": "noir"}],
	["rampe", 768.0, -574.0, 210.0, {"L": 18.0, "W": 9.0, "H": 3.6, "saut": "LE GRAND BULL"}],
	["anneau", 764.5, -567.9, 210.0, {"scheme": "argent", "air": true, "lien": 6}],
	["mur", 727.0, -503.0, 210.0, {}],
	# Ligne 3 : FACE A FACE, dans les deux sens
	["anneau", 822.0, -484.0, 30.0, {"scheme": "bleu"}],
	["rampe", 863.0, -555.0, 30.0, {"L": 13.0, "W": 8.0, "H": 2.5, "saut": "FACE A FACE", "vers": 11}],
	["rampe", 867.5, -562.8, 210.0, {"L": 13.0, "W": 8.0, "H": 2.5, "saut": "FACE A FACE", "vers": 10}],
	["anneau", 908.0, -633.0, 30.0, {"scheme": "noir"}],
	# Ligne 4 (est) : LE CONTENEUR, cap 30, sous le portique
	["anneau", 957.0, -524.0, 30.0, {"scheme": "noir"}],
	["rampe", 992.0, -584.6, 30.0, {"L": 14.0, "W": 8.0, "H": 2.8, "saut": "LE CONTENEUR"}],
	["conteneur", 995.5, -590.7, 30.0, {"lien": 14}],
	["portique", 995.5, -590.7, 30.0, {}],
	["mur", 1022.0, -636.6, 30.0, {}],
	# Petites rampes, pour les figures : a l'abattee (cap 75) et au retour (cap 190)
	["rampe", 700.0, -650.0, 75.0, {"L": 9.0, "W": 5.0, "H": 1.5, "saut": ""}],
	["rampe", 700.0, -446.0, 75.0, {"L": 9.0, "W": 5.0, "H": 1.5, "saut": ""}],
	["rampe", 940.0, -474.0, 75.0, {"L": 9.0, "W": 5.0, "H": 1.5, "saut": ""}],
	["rampe", 1046.0, -540.0, 190.0, {"L": 9.0, "W": 5.0, "H": 1.5, "saut": ""}],
]

const COLORS := {"bleu": ["ANNEAU BLEU", 200, 60], "noir": ["ANNEAU NOIR", 300, 80], "argent": ["ANNEAU ARGENT", 800, 300]}
const PASS_CD := 12.0               # le meme obstacle ne repaie qu'apres 12 s (comme le BULL PASS)
const JUMP_PTS := {"LE GRAND BULL": [600, 250], "FACE A FACE": [500, 200], "LE CONTENEUR": [500, 200], "": [100, 40]}
const JUMP_NAMES := {"LE GRAND BULL": "LE GRAND BULL", "FACE A FACE": "FACE À FACE", "LE CONTENEUR": "LE CONTENEUR", "": "RAMPE"}

## Instance active (une seule par partie) : lue par WaveField et TideBullChallenge.
static var current = null
## Decalage de tout le parcours (bancs d'essai) ; reste a zero dans la map Bretagne.
static var origin := Vector2(-122.4, 84.3)   # réduction de la carte de 15 % : le parcours garde sa taille, il est déplacé d'un bloc

signal passed(kind: String, pts: int)

var items: Array = []
var passes := 0                     # anneaux franchis depuis le debut
var _frame := 0
var _clk := 0.0          # temps ecoule, pour les pieces recalees une image sur N
var _reach := Rect2()    # rectangle a 41 m autour de toutes les pieces
var _away := false       # joueur hors de _reach a l'image d'avant
var _prev := Vector3(1e9, 0, 0)
var _jump := {}
var _hit_cd := 0.0
var _was_state := -1

# --- Donnees -----------------------------------------------------------------------------

static func dir_of(cap: float) -> Vector2:
	var a := deg_to_rad(cap)
	return Vector2(sin(a), -cos(a))

static func in_zone(p: Vector2, margin := 0.0) -> bool:
	for i in 4:
		var a: Vector2 = ZONE[i] + origin
		var b: Vector2 = ZONE[(i + 1) % 4] + origin
		var e := (b - a).normalized()
		if e.cross(p - a) < margin:
			return false
	return true

static func zone_center() -> Vector2:
	return Vector2(816, -562) + origin

## Bouees geantes : meme format que TideBuoy.zone_spots (x, z, orientation).
static func buoy_spots() -> Array:
	var out: Array = []
	for i in BUOYS.size():
		var p: Vector2 = BUOYS[i] + origin
		var a := (zone_center() - p).angle()
		out.append(Vector3(p.x, p.y, a + PI * 0.5))
	return out

## Depart du TIDE BULL CHALLENGE : ligne 2, au travers, face a l'anneau noir puis au GRAND BULL.
static func spawn() -> Dictionary:
	var d := dir_of(210.0)
	var p := Vector2(813, -652) + origin - d * 52.0
	return {"pos": Vector3(p.x, 0.0, p.y), "yaw": atan2(-d.x, -d.y)}

## Pylones (fixes) pour Props.obstacles : [a, b, demi-largeur, altitude du dessus, message].
static func obstacles() -> Array:
	var out: Array = []
	for it: Array in LAYOUT:
		var h := 0.0
		var dx := Kit.tower_dx(RING_R, RING_TUBE)
		if it[0] == "anneau":
			h = 17.0 if it[4].get("air", false) else 13.8
		elif it[0] == "portique":
			h = 15.0
		else:
			continue
		var d := dir_of(it[3])
		var r := Vector2(-d.y, d.x)
		for s: float in [-1.0, 1.0]:
			var c := origin + Vector2(it[1], it[2]) + r * dx * s
			out.append([c - d * 0.05, c + d * 0.05, 0.75, h, "Dans le pylône !"])
	return out

## Ecume autour des pieds : meme format que OffshoreWind.foam_rocks (x, z, hauteur, rayon).
func foam_rocks() -> Array:
	var out: Array = []
	for o in obstacles():
		out.append(Vector4(o[0].x, o[0].y, 0.6, 1.8))
	return out

# --- Construction --------------------------------------------------------------------------

static func build(_seed := 0) -> Node3D:
	var n: Node3D = (load("res://scripts/world/bretagne/tide_bull_parcours.gd") as GDScript).new()
	n.name = "TideBullParcours"
	n._make()
	return n

func _make() -> void:
	for it: Array in LAYOUT:
		var d := dir_of(it[3])
		var o: Dictionary = it[4]
		var b := {"kind": it[0], "c": origin + Vector2(it[1], it[2]), "d": d, "r": Vector2(-d.y, d.x), "o": o,
			"h": 0.0, "su": 0.0, "sv": 0.0, "init": false, "cd": 0.0, "acc": 0.0, "next": 0, "side": 0.0}
		var n: Node3D
		match str(it[0]):
			"anneau":
				var air: bool = o.get("air", false)
				n = Kit.ring(RING_R, RING_TUBE, o["scheme"], 17.0 if air else 13.4, air)
				b["y"] = RING_AIR_Y if air else RING_LOW_Y
				b["mob"] = n.get_node("Mobile")
			"rampe":
				n = Kit.ramp(o["L"], o["W"], o["H"])
				b["L"] = float(o["L"])
				b["W"] = float(o["W"])
				b["H"] = float(o["H"])
				b["on"] = false
				# deux perches marquent l'entree de la rampe
				b["tot"] = []
				for s: float in [-1.0, 1.0]:
					var t := Kit.pole()
					n.add_child(t)
					t.position = Vector3(s * (b.W * 0.5 + 2.2), 0.0, b.L + 5.0)
					b.tot.append(t)
			"mur":
				n = Kit.wall(WALL_W, WALL_R)
			"conteneur":
				n = Kit.box()
			"portique":
				n = Kit.gantry(Kit.tower_dx(RING_R, RING_TUBE), 15.0)
		b["node"] = n
		add_child(n)
		n.position = Vector3(b.c.x, 0.0, b.c.y)
		n.rotation.y = -deg_to_rad(it[3])
		items.append(b)
		var here := Rect2(b.c, Vector2.ZERO).grow(41.0)
		_reach = here if items.size() == 1 else _reach.merge(here)

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self:
		current = null
	Deck.deck = null

# --- Mise a jour -----------------------------------------------------------------------------

## Meme signature que TideBuoy.update.
func update(delta: float, main: Node, waves, t: float, cam_p: Vector3, cam_f := Vector2.ZERO) -> void:
	if not is_visible_in_tree():
		Deck.deck = null
		return
	_frame += 1
	_clk += delta
	Deck.mute = true
	for i in items.size():
		var b: Dictionary = items[i]
		if b.cd > 0.0:
			b.cd = maxf(0.0, float(b.cd) - delta)
		if _frame < int(b.next) or b.kind == "portique":
			continue
		var every := Props.lod_every(b.c, cam_p, cam_f, 14400.0, 160000.0)
		b.next = _frame + every - (_frame + i) % every
		_float(b, waves, t, minf(_clk - float(b.acc), 0.25))
		b.acc = _clk
	Deck.mute = false
	_hit_cd = maxf(0.0, _hit_cd - delta)
	var pl = main.get("player")
	if pl != null:
		_player(pl, delta)
	_crowd(delta, main, pl)

## Flottaison : moyenne de la mer sous la piece (la houle porte, le clapot est filtre).
func _float(b: Dictionary, waves, t: float, dt: float) -> void:
	var c: Vector2 = b.c
	var d: Vector2 = b.d
	var r: Vector2 = b.r
	var hu := 2.5
	var hv := 3.0
	if b.kind == "rampe":
		hu = float(b.L) * 0.42
		hv = float(b.W) * 0.45
		c -= d * float(b.L) * 0.5
	elif b.kind == "anneau":
		# l'anneau du GRAND BULL suit sa rampe, pas sa propre vague : la fenetre reste alignee
		var ln := int(b.o.get("lien", -1))
		if ln >= 0:
			var q: Dictionary = items[ln]
			b.h = clampf(float(q.h), -TRAVEL, TRAVEL)
			b.init = true
			(b.mob as Node3D).position.y = float(b.y) + float(b.h)
			return
	var s0: float = waves.sample(c.x + d.x * hu, c.y + d.y * hu, t).x
	var s1: float = waves.sample(c.x - d.x * hu, c.y - d.y * hu, t).x
	var s2: float = waves.sample(c.x + r.x * hv, c.y + r.y * hv, t).x
	var s3: float = waves.sample(c.x - r.x * hv, c.y - r.y * hv, t).x
	var h := (s0 + s1 + s2 + s3) * 0.25
	var su := clampf((s0 - s1) / (2.0 * hu), -0.16, 0.16)
	var sv := clampf((s2 - s3) / (2.0 * hv), -0.14, 0.14)
	var first: bool = not b.init
	b.h = h if first else lerpf(b.h, h, 1.0 - exp(-dt * 4.0))
	b.su = su if first else lerpf(b.su, su, 1.0 - exp(-dt * 2.2))
	b.sv = sv if first else lerpf(b.sv, sv, 1.0 - exp(-dt * 2.2))
	b.init = true
	if b.kind == "anneau":
		b.h = clampf(b.h, -TRAVEL, TRAVEL)
		(b.mob as Node3D).position.y = float(b.y) + float(b.h)
		return
	# assiette (petits angles) : cisaillement identique a deck_y, donc pont vu = pont touche
	var n: Node3D = b.node
	var bs := Basis(Vector3(r.x, b.sv, r.y), Vector3.UP, Vector3(-d.x, -float(b.su), -d.y))
	var y0: float = b.h
	if b.kind == "rampe":
		y0 += float(b.su) * float(b.L) * 0.5
	n.transform = Transform3D(bs, Vector3(b.c.x, y0, b.c.y))

# --- Joueur ------------------------------------------------------------------------------------

func _player(pl, dt: float) -> void:
	var pos: Vector3 = pl.pos
	var st: int = pl.state
	var p := Vector2(pos.x, pos.z)
	var q := Vector2(_prev.x, _prev.z)
	var jumped := q.distance_to(p) > 4.0       # depart, reapparition
	var sailing: bool = st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE or st == Windsurfer.S.AIR
	Deck.deck = null
	if jumped:
		_jump = {}
		_was_state = -1
	# perfs : loin de tout le parcours, rien à tester (une dernière boucle éteint les rampes)
	var away := not _reach.has_point(p)
	for i in (0 if away and _away else items.size()):
		var b: Dictionary = items[i]
		if p.distance_squared_to(b.c) > 1600.0:
			if b.kind == "rampe":
				b.on = false
			continue
		match str(b.kind):
			"rampe":
				_ramp(b, pl, p, pos.y, st, dt)
			"anneau":
				if sailing and not jumped:
					_ring(b, pl, q, _prev.y, p, pos.y, st)
			"mur", "conteneur":
				_block(b, pl, q, p, st, jumped)
	_away = away
	_track_jump(pl, p, st)
	_prev = pl.pos
	_was_state = st

## Rampe : on y monte par le pied, on peut y atterrir ; les joues et le dos repoussent.
func _ramp(b: Dictionary, pl, p: Vector2, y: float, st: int, dt: float) -> void:
	var rel := p - (b.c as Vector2)
	var along := rel.dot(b.d)
	var u: float = float(b.L) + along
	var v := rel.dot(b.r)
	var hw: float = float(b.W) * 0.5
	var inside: bool = u > 0.0 and along < 0.0 and absf(v) < hw
	if inside:
		var dk := Deck.deck_y(b, u, v)
		if b.on or u < float(b.L) * 0.42 or y > dk - 0.5:
			b.on = true
			Deck.deck = b
			if st == Windsurfer.S.FALL or st == Windsurfer.S.WATER or st == Windsurfer.S.WATERSTART:
				# tombe sur le pont : on glisse jusqu'au pied
				var g: Vector2 = -(b.d as Vector2) * 3.2 * dt
				pl.pos += Vector3(g.x, 0.0, g.y)
			else:
				_launch(b, pl, along, v, st, dt)
			return
	else:
		b.on = false
		# en approche par le pied, ou en l'air au-dessus : le pont est deja solide pour l'image suivante
		if absf(v) < hw and u > -4.0 and u <= 0.0:
			Deck.deck = b
			return
	# joue ou dos : repousse
	var m := 0.55
	if along >= m or u <= float(b.L) * 0.30 or absf(v) >= hw + m:
		return
	var top := Deck.deck_y(b, clampf(u, 0.0, b.L), clampf(v, -hw, hw))
	if y > top - 0.4:
		if along < 0.0 and st == Windsurfer.S.AIR:
			Deck.deck = b
		return
	var dv := hw + m - absf(v)
	var db := m - along
	var n: Vector2 = (b.d as Vector2) if db < dv else (b.r as Vector2) * signf(v)
	_bump(pl, n, minf(db, dv), "Dans la rampe !", b)

## Bout du pont : on decolle avec la pente de la levre. Sans cela le ressort qui plaque la planche
## sur l'eau (windsurfer.gd) la tirerait vers le bas de toute la hauteur de la rampe.
func _launch(b: Dictionary, pl, along: float, v: float, st: int, dt: float) -> void:
	if st != Windsurfer.S.SAILING and st != Windsurfer.S.JIBE:
		return
	var v2 := Vector2(pl.vh.x, pl.vh.z)
	var va := v2.dot(b.d)
	var vs := v2.dot(b.r)
	if va > 2.0 and along + va * dt * 1.6 > 0.0:
		var pop: float = 1.6 * clampf(float(pl.jump_charge), 0.0, 1.0)      # appel charge sur la rampe
		pl.vy = va * (Deck.slope(b.L, b.L, b.H) + float(b.su)) + pop
		pl._take_off()
		pl.sound.emit("pump")
	elif absf(v) + absf(vs) * dt * 1.6 > float(b.W) * 0.5 and vs * v > 0.0 and deck_h(b, along, v) > 0.6:
		pl.vy = 0.0
		pl._take_off()                    # sorti par le cote : on tombe, sans etre aspire

static func deck_h(b: Dictionary, along: float, v: float) -> float:
	return Deck.deck_y(b, float(b.L) + along, v) - float(b.h)

## Rebond souple sur du gonflable : la vitesse vers l'obstacle est rendue a 35 %, chute si plein pot.
func _bump(pl, n: Vector2, depth: float, msg: String, b: Dictionary) -> void:
	var np: Vector3 = pl.pos
	np.x += n.x * (depth + 0.02)
	np.z += n.y * (depth + 0.02)
	pl.pos = np
	var v2 := Vector2(pl.vh.x, pl.vh.z)
	var into := v2.dot(n)
	if into >= 0.0:
		return
	if into < -6.5 and _hit_cd <= 0.0:
		_hit_cd = 1.5
		_jump = {}
		pl.hit_obstacle(msg)
		return
	v2 -= n * into * 1.35
	pl.vh = Vector3(v2.x, pl.vh.y, v2.y)
	pl.vf = v2.dot(Vector2(-sin(pl.yaw), -cos(pl.yaw)))
	if into < -2.5 and _hit_cd <= 0.0:
		_hit_cd = 0.4
		pl.sound.emit("land")

## Anneau : plan franchi pendant l'image, gree entier dans l'ouverture = BULL PASS.
func _ring(b: Dictionary, pl, q: Vector2, qy: float, p: Vector2, py: float, st: int) -> void:
	var d: Vector2 = b.d
	var s0 := (q - (b.c as Vector2)).dot(d)
	var s1 := (p - (b.c as Vector2)).dot(d)
	if s0 * s1 > 0.0 or s0 == s1:
		return
	var k := s0 / (s0 - s1)
	var x := (q.lerp(p, k) - (b.c as Vector2)).dot(b.r)
	var y := lerpf(qy, py, k) - float(b.y) - float(b.h)
	var worst := 0.0
	for e: float in [0.15, RIG_H * 0.5, RIG_H]:
		worst = maxf(worst, Vector2(x * (1.0 if e < RIG_H else 0.85), y + e).length())
	if worst > RING_R + 2.0 * RING_TUBE + 0.4:
		if absf(x) > RING_R:
			return                          # passe a cote (ou dessous, pour l'anneau en l'air)
		if y + RIG_H < -RING_R - 2.0 * RING_TUBE:
			return
	if worst > RING_R + 0.15:
		# touche le boudin : frolee = ralenti, franche = chute
		if worst > RING_R + 0.7 and pl.vh.length() > 6.0:
			if _hit_cd <= 0.0:
				_hit_cd = 1.5
				_jump = {}
				pl.hit_obstacle("Dans l'anneau !")
		else:
			pl.vf *= 0.8
			pl.sound.emit("land")
		return
	if float(b.cd) > 0.0 or pl.ai != null:
		return
	if b.o.get("air", false) and st != Windsurfer.S.AIR:
		return
	b.cd = PASS_CD
	passes += 1
	var inf: Array = COLORS[b.o["scheme"]]
	var pts: int = inf[1]
	var clean := absf(x) < 0.9
	if clean:
		pts = int(pts * 1.5)
	pl._award(pts, "BULL PASS  ·  %s%s" % [inf[0], "  ·  PLEIN CENTRE" if clean else ""], "trick", true, int(inf[2]))
	pl.sound.emit("pump")
	if not _jump.is_empty():
		_jump["ring"] = true
	passed.emit("anneau", pts)

## Muret et conteneur : boudin couche en travers. Par-dessus en l'air = points ; rase = racle ; sinon choc.
func _block(b: Dictionary, pl, q: Vector2, p: Vector2, st: int, jumped: bool) -> void:
	var can: bool = b.kind == "conteneur"
	var rad := BOX_R if can else WALL_R
	var hl := (BOX_L if can else WALL_W + 1.6) * 0.5
	var top := float(b.h) + (Kit.box_top() if can else Kit.wall_top(WALL_R))
	var d: Vector2 = b.d
	var s1 := (p - (b.c as Vector2)).dot(d)
	var x := (p - (b.c as Vector2)).dot(b.r)
	var y: float = pl.pos.y
	var s0 := (q - (b.c as Vector2)).dot(d)
	var reach := rad + 0.5
	var crossed := not jumped and s0 * s1 < 0.0
	if absf(x) > hl + 0.4 or (absf(s1) > reach and not crossed):
		return
	if crossed and y > top - 0.12 and st == Windsurfer.S.AIR:
		if pl.ai == null and float(b.cd) <= 0.0 and absf(x) < hl:
			b.cd = PASS_CD
			if can:
				_jump["can"] = true
			else:
				pl._award(150, "MUR SAUTÉ", "trick", true, 40)
				passed.emit("mur", 150)
		return
	if y > top - 0.12:
		return
	if y > top - 0.42 and pl.vh.length() > 4.0 and not can:
		# racle le dessus : la planche glisse sur le vinyle, elle perd de la vitesse
		if _hit_cd <= 0.0:
			_hit_cd = 0.5
			pl.vf *= 0.78
			pl.vy = maxf(pl.vy, 1.2)
			pl.sound.emit("land")
		return
	var from := s0 if absf(s0) > 0.01 and not jumped else s1
	var sg := signf(from) if from != 0.0 else 1.0
	_bump(pl, d * sg, reach - s1 * sg, "Dans le conteneur !" if can else "Mur percuté !", b)

## Saut depuis une rampe : de la levre a la reception.
func _track_jump(pl, p: Vector2, st: int) -> void:
	if st == Windsurfer.S.AIR and _was_state != Windsurfer.S.AIR and _was_state != -1:
		_jump = {}
		for i in items.size():
			var b: Dictionary = items[i]
			if b.kind != "rampe" or float(b.cd) > 0.0:
				continue
			var rel := p - (b.c as Vector2)
			var a := rel.dot(b.d)
			if a > -float(b.L) * 0.35 and a < 3.0 and absf(rel.dot(b.r)) < float(b.W) * 0.5 + 0.5 \
					and Vector2(pl.vh.x, pl.vh.z).dot(b.d) > 3.0:
				_jump = {"i": i, "from": p}
				break
	elif st != Windsurfer.S.AIR and not _jump.is_empty() and _jump.has("i"):
		var b: Dictionary = items[int(_jump.i)]
		var name: String = b.o["saut"]
		var ok := st == Windsurfer.S.SAILING
		var dist: float = (_jump["from"] as Vector2).distance_to(p)
		var extra := ""
		var pts: int = JUMP_PTS[name][0]
		var fins: int = JUMP_PTS[name][1]
		match name:
			"LE GRAND BULL":
				ok = ok and _jump.has("ring")
			"LE CONTENEUR":
				ok = ok and _jump.has("can")
			"FACE A FACE":
				var o: Dictionary = items[int(b.o["vers"])]
				var rel := p - (o.c as Vector2)
				var on: bool = rel.dot(o.d) < 0.0 and rel.dot(o.d) > -float(o.L) and absf(rel.dot(o.r)) < float(o.W) * 0.5
				ok = ok and dist > (b.c as Vector2).distance_to(o.c)
				if on:
					extra = "  ·  TRANSFERT"
					pts += 300
					fins += 100
				if ok:
					o.cd = PASS_CD
		if ok and dist > 4.0 and pl.ai == null:
			b.cd = PASS_CD
			pl._award(pts, "%s%s  ·  %d m" % [JUMP_NAMES[name], extra, roundi(dist)], "trick", true, fins)
			passed.emit("saut", pts)
		_jump = {}
	elif st != Windsurfer.S.AIR:
		_jump = {}

# --- Planchistes IA : les pieces flottantes les repoussent, ils glissent le long -------------------

func _crowd(delta: float, main: Node, pl) -> void:
	var crowd = main.get("crowd")
	if crowd == null or not (crowd.get("riders") is Array):
		return
	for w in crowd.riders:
		if w == null or not is_instance_valid(w) or w == pl:
			continue
		var p := Vector2(w.pos.x, w.pos.z)
		if not in_zone(p, -20.0):
			continue
		for b: Dictionary in items:
			var hu := 0.0
			var hv := 0.0
			var c: Vector2 = b.c
			match str(b.kind):
				"rampe":
					hu = float(b.L) * 0.5
					hv = float(b.W) * 0.5
					c -= (b.d as Vector2) * hu
				"mur":
					hu = WALL_R
					hv = WALL_W * 0.5 + 0.8
				"conteneur":
					hu = BOX_R
					hv = BOX_L * 0.5
				_:
					continue
			var rel := p - c
			# vise la piece : glisse vers le cote le plus proche bien avant d'y arriver
			var vv := Vector2(w.vh.x, w.vh.z)
			if vv.length_squared() > 1.0:
				var dir := vv.normalized()
				var side := Vector2(-dir.y, dir.x)
				var ahead := -rel.dot(dir)
				var miss := rel.dot(side)
				var ru := absf((b.d as Vector2).dot(side)) * hu + absf((b.r as Vector2).dot(side)) * hv + 1.5
				if ahead > 0.0 and ahead < hu + 26.0 and absf(miss) < ru:
					var g := side * (signf(miss) if miss != 0.0 else 1.0) * 3.2 * delta
					w.pos.x += g.x
					w.pos.z += g.y
					rel += g
			var a := rel.dot(b.d)
			var v := rel.dot(b.r)
			var da := hu + 0.7 - absf(a)
			var dv := hv + 0.7 - absf(v)
			if da <= 0.0 or dv <= 0.0 or w.pos.y > float(b.h) + 1.0:
				continue
			var n: Vector2 = (b.r as Vector2) * (signf(v) if v != 0.0 else 1.0) if (dv < da or b.kind != "rampe") else (b.d as Vector2) * signf(a)
			var push := (dv if (dv < da or b.kind != "rampe") else da)
			push = minf(push, 0.35)              # ecarte en douceur, sans teleportation
			w.pos.x += n.x * push
			w.pos.z += n.y * push
			if dv >= da:                         # arrete au pied de la rampe : continue a s'en ecarter
				var g2 := (b.r as Vector2) * (signf(v) if v != 0.0 else 1.0) * 3.2 * delta
				w.pos.x += g2.x
				w.pos.z += g2.y
			var v2 := Vector2(w.vh.x, w.vh.z)
			var into := v2.dot(n)
			if into < 0.0:
				v2 -= n * into
				w.vh = Vector3(v2.x, w.vh.y, v2.y)
			break
