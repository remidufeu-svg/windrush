extends RefCounted
## Les plans des cartes du menu : un par fonction, joués par tools/card_shots.gd (b).
## Règles communes : beau temps, soleil à la même hauteur, un acteur net, le fond flou, jamais le même cadre,
## et une zone calme en bas à gauche pour le texte de la carte.

const NOMS := ["race", "free_windsurf", "waves", "tidebull", "race_foil", "free_foil", "waves_foil", "race_wing", "free_wing",
	"waves_wing", "sport_windsurf", "sport_windfoil", "sport_wingfoil", "downwind", "fig8", "speed", "storm", "lobby", "split", "port_gwen",
	"tournament", "tournament_3", "tournament_5", "tournament_7"]

const MODE := Vector2i(1440, 1200)       # cartes RACE, FREE, WAVES, TIDE BULL, multijoueur
const SPORT := Vector2i(1680, 960)       # cartes WINDSURF, WINDFOIL, WINGFOIL
const COURSE := Vector2i(1080, 1260)     # cartes des courses
const DEPART := Vector2i(1280, 900)      # spots de départ de la page CONDITIONS (assets/ui/departs)
## Les deux bords au travers du vent de 300 degrés : bâbord et tribord.
const N := Vector2(0.5, -0.866)
const S := Vector2(-0.5, 0.866)
const PHARE_ROUGE := Vector2(1713.6, -598.4)
const PHARE_CARRE := Vector2(-1700.0, -544.0)
const PHARE_DAMIER := Vector2(108.8, -680.0)

func noms() -> Array:
	return NOMS

func _wind() -> Vector2:
	return -Settings.wind_to_dir()

## Côté au vent d'un cap.
func _side(d: Vector2) -> Vector2:
	var r := Vector2(-d.y, d.x)
	return r * signf(r.dot(_wind()))

func _dof(b, far: float, far_t: float, amount: float, near := 0.0, near_t := 2.0) -> void:
	b.dof = {"near": near, "far": far, "near_t": near_t, "far_t": far_t, "amount": amount}

## Peloton : décalages (avant, au vent) par rapport au meneur ; hero = le joueur est le meneur.
func _pack(b, p: Vector2, d: Vector2, v: float, gears: Array, offs: Array, hero := true) -> Array:
	var r := _side(d)
	var out := []
	for i in offs.size():
		var q: Vector2 = p + d * offs[i].x + r * offs[i].y
		out.append(b.actor(-1 if (hero and i == 0) else (i - 1 if hero else i), q, d, v, gears[i % gears.size()]))
	return out

## Charge le saut puis s'arrête près du sommet (vitesse verticale stop_vy).
func _jump(b, a, stop_vy := 0.4, charge := 0.93) -> void:
	var st := {"done": false}
	b.hook = func() -> void:
		var c: float = a.w.wing_ctl.charge if a.w.is_wing() else a.w.jump_charge
		if not st.done and c < charge:
			a.pad.axis["saut"] = 1.0
		else:
			st.done = true
			a.pad.axis.erase("saut")
	await b.sim(20)
	await b.sim(90, true, func() -> bool:
		return a.w.state == Windsurfer.S.AIR and (a.w.wing_ctl.hv if a.w.is_wing() else a.w.vy) < stop_vy)

## Décalages rangés pour l'image : la caméra voit le meneur sous l'angle ang, chaque suivant est à x mètres sur sa gauche
## à l'image et z mètres plus loin.
func _rank(ang: float, d: Vector2, xz: Array) -> Array:
	var t := deg_to_rad(ang)
	var out := [Vector2.ZERO]
	for q: Vector2 in xz:
		q.x *= signf(d.y)      # sur l'autre bord, l'image est en miroir
		out.append(Vector2(-q.y * cos(t) - q.x * sin(t), -q.y * sin(t) + q.x * cos(t)))
	return out

func _race_gear() -> Array:
	return [{"style": "race", "seed": 3}, {"style": "race", "seed": 8}, {"style": "speed", "seed": 21},
		{"style": "race", "seed": 34}, {"style": "race", "seed": 55}, {"style": "race", "seed": 90}]

# --- Tournoi : un décor et un obstacle naturel par carte -------------------------------------------

## Peloton qui passe devant un obstacle (course_nature.gd) avec le repère l au fond, à dist mètres du meneur.
## o : ang, d, up, ox, oy, fov de cadre ; roc = (m derrière le meneur dans l'image, m sur sa droite) ; rang = suivants (_rank) ; sol.
func _manche(b, nom: String, taille: Vector2i, l: Vector2, dist: float, kind: String, o := {}) -> void:
	b.size = taille
	b.scene("windsurf", 18.0, 0.6, 0.15, 15.0, -1.0, {"sol": o.get("sol", Vector2(-0.8, 0.6))})
	var cap: Vector2 = o.get("cap", N)
	var ang := float(o.get("ang", 150.0))
	var p: Vector2 = b.devant(l, cap, ang, dist)
	var a := _pack(b, p - cap * 13.0 * 95.0 / 30.0, cap, 13.0, _race_gear(), _rank(ang, cap, o.get("rang", [])))
	var u := (l - p).normalized()
	var roc: Vector2 = o.get("roc", Vector2(24, 12))
	var c := p + u * roc.x + u.orthogonal() * -roc.y
	var nat = b.main.race.nature
	nat.main = b.main
	nat._rng.seed = int(o.get("graine", 4))
	nat.call("_" + kind, c)
	nat.groups = [{"kind": kind, "c": c, "r": nat.RADIUS[kind]}]
	# le jeu tourne en Free Ride pendant la photo : il doit y trouver les tas de la manche
	var sg = b.main.sargasses
	var zones: Image = sg.zones
	sg.zones = sg._race
	sg.use(sg.zones)
	b.main.rock_surf.set_extra(nat._foam)
	nat.update(0.0)
	b.hook = func() -> void:
		nat.update(b.dt)
		sg.float_tufts(b.dt)
	b.cadre(a[0], ang, float(o.get("d", 15.0)), float(o.get("up", 2.2)), float(o.get("ox", -0.3)), float(o.get("oy", 0.0)), float(o.get("fov", 40.0)))
	_dof(b, float(o.get("net", 45.0)), 90.0, 0.03)
	await b.sim(71)
	await b.sim(24, true)
	await b.shoot(nom)
	nat.clear()
	sg.zones = zones

## Sargasses du Free Ride (assets/bretagne/sargasses.png) : passage à travers les tas d'un recoin fermé.
func sargasses(b, nom := "sargasses", p := Vector2(-655.0, 735.0), cap := S, o := {}) -> void:
	b.size = MODE
	b.scene("windsurf", 18.0, 0.6, 0.15, 15.0, -1.0, {"sol": Vector2(-0.8, 0.6)})
	var a := _pack(b, p, cap, 11.0, _race_gear(), _rank(165.0, cap, []))
	var sg = b.main.sargasses
	sg.use(sg.zones)
	b.hook = func() -> void: sg.float_tufts(b.dt)
	b.cadre(a[0], float(o.get("ang", 165.0)), float(o.get("d", 15.0)), float(o.get("up", 4.0)), -0.35, 0.0, 45.0)
	await b.sim(71)
	await b.sim(24, true)
	await b.shoot(nom)

func tournament(b) -> void:
	await _manche(b, "tournament", MODE, Vector2(571.2, -892.0), 190.0, "aiguilles",
		{"ang": 158.0, "roc": Vector2(34, 6), "rang": [Vector2(-7, 9), Vector2(-15, 26)], "ox": -0.42, "fov": 38.0, "up": 1.8})

func tournament_3(b) -> void:
	await _manche(b, "tournament_3", COURSE, Vector2(1368.5, -280.5), 170.0, "tetes",
		{"cap": S, "ang": 150.0, "roc": Vector2(11, -5), "ox": 0.3, "rang": [Vector2(9, 22)], "sol": Vector2(0.3, -0.95)})

func tournament_5(b) -> void:
	await _manche(b, "tournament_5", COURSE, Vector2(1275.0, -875.5), 240.0, "bois",
		{"ang": 172.0, "roc": Vector2(9, 9), "up": 5.0, "d": 21.0, "rang": [Vector2(-6, 14), Vector2(5, 27)]})

func tournament_7(b) -> void:
	await _manche(b, "tournament_7", COURSE, PHARE_CARRE, 170.0, "ilot",
		{"ang": 32.0, "roc": Vector2(24, 10), "up": 1.2, "d": 11.5, "rang": [Vector2(-4, 15)]})

# --- Windsurf ------------------------------------------------------------------------------------

## Peloton au ras de l'eau, au téléobjectif, juste après une bouée floue au premier plan.
func race(b) -> void:
	b.size = MODE
	b.scene("windsurf", 19.0, 0.6, 0.15, 15.0, -1.0, {"sol": Vector2(-0.8, 0.6)})
	var rc = b.main.race
	rc.spot_seed = 5
	rc.start("downwind")
	var d: Vector2 = rc.headings[0]
	var m: Vector2 = rc.gybe_marks[0]
	var v := 13.0
	var a := _pack(b, m - d * (13.0 + v * 95.0 / 30.0), d, v, _race_gear(),
		[Vector2(0, 3), Vector2(-7, -3), Vector2(-13, 5), Vector2(-20, -1), Vector2(-27, 7)], false)
	b.focus = func() -> Vector3: return b.pos(a[0])
	_dof(b, 14.0, 34.0, 0.06, 7.0, 6.0)
	var w := _wind()
	b.view = func() -> Array:
		var c := Vector3(m.x + d.x * 14.0 + w.x * 4.8, 0, m.y + d.y * 14.0 + w.y * 4.8)
		c.y = b.sea(c) + 0.8
		return [c, b.vise(c, b.pos(a[0]) + Vector3.UP * 2.0, -0.28, 0.14, 20.0), 20.0, 0.0, 0.8]
	await b.sim(71)
	await b.sim(24, true)
	await b.shoot("race")
	rc.stop()

## Seul vers le phare, vu de dos, le sillage qui file.
func free_windsurf(b) -> void:
	b.size = MODE
	b.scene("windsurf", 17.0, 0.5, 0.15, 15.0, -1.0, {"sol": Vector2(0.95, -0.2)})
	var a = b.actor(-1, b.devant(PHARE_CARRE, N, 200.0, 210.0), N, 12.0)
	b.cadre(a, 198.0, 13.0, 2.8, 0.34, 0.1, 32.0)
	_dof(b, 30.0, 90.0, 0.04)
	await b.sim(110)
	await b.sim(24, true)
	await b.shoot("free")

## Grand saut au-dessus de la déferlante, caméra au ras de l'eau.
func waves(b) -> void:
	b.size = MODE
	b.scene("windsurf", 25.0, 3.4, 0.0, 15.0, -1.0, {"sol": Vector2(-0.9, 0.4), "shore": true, "chop": 1.5, "surf": 4.0, "t": 83.0})
	var a = b.actor(-1, Vector2(-1564.0, 230.0), N, 13.0)
	b.cadre(a, 50.0, 11.5, 1.3, 0.1, 0.3, 42.0, -5.0)
	_dof(b, 8.0, 30.0, 0.05)
	await b.sim(40)
	await _jump(b, a, 0.8)
	await b.shoot("waves")

## Au-dessus de la rampe du GRAND BULL, à travers l'anneau.
func tidebull(b) -> void:
	b.size = MODE
	b.scene("windsurf", 24.0, 1.4, 0.15, 15.0, -1.0, {"sol": Vector2(-0.95, 0.1), "t": 60.0})
	b.props_on = true
	var a = b.actor(-1, Vector2(690.6, -567.7) - S * 40.0, S, 15.0)
	var ring := Vector3(642.1, 6.3, -483.6)
	b.focus = func() -> Vector3: return b.pos(a) + Vector3.UP
	_dof(b, 14.0, 40.0, 0.05)
	b.view = func() -> Array:
		var c := ring + Vector3(S.x, 0, S.y) * 17.0 + Vector3(-0.866, 0, -0.5) * 7.0
		c.y = b.sea(c) + 1.0
		return [c, b.vise(c, ring, 0.14, 0.06, 47.0), 47.0, 3.0, 1.0]
	await b.sim(260, false, func(): return Vector2(a.w.pos.x - 645.6, a.w.pos.z + 489.7).dot(S) > -14.0)
	await b.sim(60, true, func(): return Vector2(a.w.pos.x - 642.1, a.w.pos.z + 483.6).dot(S) > -1.0)
	await b.shoot("tidebull")

# --- Windfoil ------------------------------------------------------------------------------------

## Trois foils côte à côte, très longue focale : ils foncent sur la caméra.
func race_foil(b) -> void:
	b.size = MODE
	b.scene("windfoil", 15.0, 0.4, 0.15, 15.0, -1.0, {"sol": Vector2(-0.7, 0.75)})
	var g := [{"style": "foil", "seed": 5}, {"style": "foil", "seed": 14}, {"style": "foil", "seed": 27}, {"style": "foil", "seed": 41}, {"style": "foil", "seed": 62}]
	var a := _pack(b, Vector2(520.0, -880.0), S, 14.0, g,
		_rank(22.0, S, [Vector2(4.2, 6), Vector2(8.5, 14), Vector2(-3.6, 17), Vector2(2.5, 30)]))
	b.cadre(a[0], 22.0, 27.0, 0.7, 0.32, 0.1, 21.0, 0.0, 2.0)
	_dof(b, 12.0, 30.0, 0.07)
	await b.sim(60)
	await b.sim(24, true)
	await b.shoot("race_foil")

## Vers la grande plage, vu de dos et d'un peu haut, la trace fine du foil sur l'eau.
func free_foil(b) -> void:
	b.size = MODE
	b.scene("windfoil", 14.0, 0.25, 0.15, 15.0, -1.0, {"sol": Vector2(-0.95, 0.3), "chop": 0.6})
	var a = b.actor(-1, Vector2(1030.0, 500.0), S, 11.0)
	b.cadre(a, 158.0, 9.5, 3.6, 0.3, -0.1, 42.0, 4.0)
	_dof(b, 18.0, 60.0, 0.05)
	await b.sim(110)
	await b.sim(24, true)
	await b.shoot("free_foil")

## Foil sorti de l'eau au-dessus de la crête.
func waves_foil(b) -> void:
	b.size = MODE
	b.scene("windfoil", 22.0, 3.0, 0.05, 15.0, -1.0, {"sol": Vector2(-0.9, -0.1), "shore": true, "chop": 1.2, "surf": 4.0, "t": 83.0})
	var a = b.actor(-1, Vector2(-1572.0, 246.0), N, 13.0)
	b.cadre(a, 128.0, 12.5, 1.2, 0.02, 0.2, 43.0, 6.0)
	_dof(b, 8.0, 30.0, 0.05)
	await b.sim(40)
	await _jump(b, a, 0.8)
	await b.shoot("waves_foil")

# --- Wingfoil ------------------------------------------------------------------------------------

## Duel de wings, l'une floue au premier plan, la bouée derrière.
func race_wing(b) -> void:
	b.size = MODE
	b.scene("wingfoil", 16.0, 0.5, 0.15, 15.0, -1.0, {"sol": Vector2(-0.8, 0.5)})
	var g := [{"wing": true, "seed": 4}, {"wing": true, "seed": 9}, {"wing": true, "seed": 17}, {"wing": true, "seed": 31}]
	var a := _pack(b, b.devant(PHARE_DAMIER, N, 38.0, 170.0) - N * 36.0, N, 11.0, g,
		_rank(38.0, N, [Vector2(4.6, 7), Vector2(6.0, 17), Vector2(11.0, 25)]))
	b.cadre(a[0], 38.0, 11.0, 1.6, 0.3, 0.1, 30.0, -4.0)
	_dof(b, 5.0, 14.0, 0.06)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("race_wing")

## Contre-plongée : la wing devant le ciel, la grande plage au loin.
func free_wing(b) -> void:
	b.size = MODE
	b.scene("wingfoil", 15.0, 0.4, 0.2, 15.0, -1.0, {"sol": Vector2(-0.9, -0.3), "chop": 0.7})
	var a = b.actor(-1, Vector2(900.0, 560.0), S, 10.0)
	b.cadre(a, 70.0, 9.0, 0.45, 0.25, 0.3, 42.0, 5.0)
	_dof(b, 8.0, 40.0, 0.05)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("free_wing")

## Saut en wing, vu de côté et de loin, l'homme petit devant la mer formée.
func waves_wing(b) -> void:
	b.size = MODE
	b.scene("wingfoil", 22.0, 3.2, 0.03, 15.0, -1.0, {"sol": Vector2(-0.9, 0.4), "shore": true, "chop": 1.4, "surf": 4.0, "t": 83.0})
	var a = b.actor(-1, Vector2(-1564.0, 230.0), N, 12.0)
	b.cadre(a, 72.0, 13.0, 2.6, 0.25, 0.4, 42.0, -6.0)
	_dof(b, 10.0, 40.0, 0.05)
	await b.sim(40)
	await _jump(b, a, 0.8)
	await b.shoot("waves_wing")

# --- Les trois sports ------------------------------------------------------------------------------

func sport_windsurf(b) -> void:
	b.size = SPORT
	b.scene("windsurf", 19.0, 0.6, 0.12, 15.0, -1.0, {"sol": Vector2(-0.75, 0.65)})
	var a = b.actor(-1, b.devant(PHARE_ROUGE, N, 48.0, 190.0), N, 13.0)
	b.cadre(a, 40.0, 7.5, 0.45, 0.3, 0.1, 30.0, 4.0)
	_dof(b, 6.0, 14.0, 0.06)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("sport_windsurf")

func sport_windfoil(b) -> void:
	b.size = SPORT
	b.scene("windfoil", 16.0, 0.4, 0.12, 15.0, -1.0, {"sol": Vector2(-0.75, 0.65), "chop": 0.7})
	var a = b.actor(-1, Vector2(1190.0, -544.0), S, 12.0)
	b.cadre(a, 65.0, 7.4, 0.35, 0.25, 0.1, 35.0, -4.0, 1.5)
	_dof(b, 6.0, 14.0, 0.06)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("sport_windfoil")

func sport_wingfoil(b) -> void:
	b.size = SPORT
	b.scene("wingfoil", 16.0, 0.4, 0.12, 15.0, -1.0, {"sol": Vector2(-0.75, 0.65), "chop": 0.7})
	var a = b.actor(-1, Vector2(1000.0, 640.0), N, 10.0)
	b.cadre(a, 35.0, 6.8, 0.4, 0.3, 0.12, 34.0, 3.0)
	_dof(b, 6.0, 14.0, 0.06)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("sport_wingfoil")

# --- Les courses -----------------------------------------------------------------------------------

## Vue plongeante : la file qui descend vers les bouées.
func downwind(b) -> void:
	b.size = COURSE
	b.scene("windsurf", 19.0, 0.6, 0.15, 15.0, -1.0, {"sol": Vector2(-0.8, 0.6)})
	var rc = b.main.race
	rc.spot_seed = 5
	rc.start("downwind")
	var d: Vector2 = rc.headings[0]
	var m: Vector2 = rc.gybe_marks[0]
	var v := 13.0
	var a := _pack(b, m - d * (24.0 + v * 95.0 / 30.0), d, v, _race_gear(),
		[Vector2(0, 4), Vector2(-9, -2), Vector2(-17, 6), Vector2(-26, 0), Vector2(-34, 8), Vector2(-44, 3)])
	b.cadre(a[2], 168.0, 26.0, 11.0, -0.1, -0.15, 42.0)
	b.focus = func() -> Vector3: return b.pos(a[1])
	_dof(b, 40.0, 90.0, 0.03)
	await b.sim(71)
	await b.sim(24, true)
	await b.shoot("downwind")
	rc.stop()

## Deux planchistes se croisent, chacun sur son bord.
func fig8(b) -> void:
	b.size = COURSE
	b.scene("windsurf", 19.0, 0.6, 0.15, 15.0, -1.0, {"sol": Vector2(-0.8, 0.6)})
	var o := Vector2(120.0, -420.0)
	var k := 13.0 * 99.0 / 30.0
	var g := _race_gear()
	var a = b.actor(-1, o - N * k, N, 13.0)
	b.actor(0, o + N * 1.0 - _side(N) * 15.0 - S * k, S, 13.0, g[1])
	b.actor(1, o + N * 16.0 - _side(N) * 26.0 - S * k, S, 13.0, g[3])
	b.actor(2, o - N * 13.0 - _side(N) * 2.0 - N * k, N, 13.0, g[2])
	b.cadre(a, 150.0, 11.0, 2.6, -0.25, 0.1, 42.0, 3.0)
	_dof(b, 14.0, 40.0, 0.04)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("fig8")

## Vitesse pure : de profil, très bas, la gerbe derrière.
func speed(b) -> void:
	b.size = COURSE
	b.scene("windsurf", 28.0, 0.3, 0.15, 15.0, -1.0, {"sol": Vector2(-0.8, 0.6), "chop": 0.7})
	var a = b.actor(-1, Vector2(1000.0, 560.0), N, 19.0)
	b.cadre(a, 34.0, 7.5, 0.9, -0.12, 0.2, 40.0, 9.0)
	_dof(b, 4.0, 12.0, 0.08)
	await b.sim(60)
	await b.sim(24, true)
	await b.shoot("speed")

## Descente au vent portant dans une grosse houle, sous un grand soleil.
func storm(b) -> void:
	b.size = COURSE
	b.scene("windsurf", 36.0, 4.6, 0.55, 15.0, -1.0, {"sol": Vector2(-0.4, 0.9), "chop": 1.6})
	var d := S.rotated(-0.35) if S.rotated(-0.35).dot(_wind()) < 0.0 else S.rotated(0.35)
	var g := _race_gear()
	var a := _pack(b, Vector2(300.0, -1000.0), d, 15.0, g, _rank(30.0, d, [Vector2(5.5, 14), Vector2(-4.0, 26), Vector2(12.0, 38)]))
	b.cadre(a[0], 30.0, 10.5, 1.3, 0.1, 0.15, 40.0, -6.0)
	_dof(b, 10.0, 40.0, 0.05)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("storm")

# --- Multijoueur -----------------------------------------------------------------------------------

## Ligne de front : six voiles de couleur côte à côte.
func lobby(b) -> void:
	b.size = MODE
	b.scene("windsurf", 18.0, 0.5, 0.15, 15.0, -1.0, {"sol": Vector2(-0.7, 0.75)})
	var a := _pack(b, Vector2(545.0, -1003.0), S, 13.0, _race_gear(),
		_rank(12.0, S, [Vector2(4.6, 3), Vector2(9.4, 1), Vector2(-4.4, 2), Vector2(-9.0, 4), Vector2(14.0, 5)]).slice(0, 5), false)
	b.cadre(a[0], 12.0, 24.0, 1.4, 0.2, 0.04, 36.0)
	_dof(b, 20.0, 50.0, 0.05)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("lobby")

## Duel : deux planchistes bord à bord.
func split(b) -> void:
	b.size = MODE
	b.scene("windsurf", 19.0, 0.6, 0.15, 15.0, -1.0, {"sol": Vector2(-0.75, 0.65)})
	var a := _pack(b, Vector2(60.0, -480.0), N, 13.0, [{}, {"style": "race", "seed": 34}], _rank(16.0, N, [Vector2(4.4, 4.5)]))
	b.cadre(a[0], 16.0, 11.0, 0.7, 0.3, 0.1, 36.0, -3.0)
	_dof(b, 9.0, 20.0, 0.06)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("split")

## La map : le fort en grand, un planchiste tout petit devant.
func port_gwen(b) -> void:
	b.size = MODE
	b.scene("windsurf", 17.0, 0.4, 0.15, 15.0, -1.0, {"sol": Vector2(-0.7, 0.75)})
	var a = b.actor(-1, Vector2(520.0, -880.0), S, 13.0)
	b.cadre(a, 24.0, 36.0, 7.0, 0.3, -0.28, 31.0)
	_dof(b, 200.0, 400.0, 0.02, 12.0, 10.0)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot("port_gwen")

# --- Les départs du mode libre ---------------------------------------------------------------------

## Un planchiste au point de départ p, le lieu l derrière lui, soleil dans le dos de la caméra. d = recul de la caméra,
## ecart = angle entre le lieu et l'axe du planchiste (deg).
func _depart(b, nom: String, sport: String, l: Vector2, p: Vector2, o := {}) -> void:
	b.size = DEPART
	var u := (p - l).normalized().rotated(deg_to_rad(float(o.get("ecart", 0.0))))
	b.scene(sport, float(o.get("kts", 17.0)), float(o.get("swell", 0.5)), 0.15, 15.0, -1.0,
		{"sol": u.rotated(deg_to_rad(float(o.get("sol", 40.0)))), "chop": 0.8})
	var dir: Vector2 = o.get("cap", N)
	var ang := rad_to_deg(atan2(u.dot(_side(dir)), u.dot(dir)))
	var v := float(o.get("v", 12.0))
	var a = b.actor(-1, p - dir * v * 3.3, dir, v)      # il arrive en p au moment de la photo
	print("  fond ", b.main.terrain.depth_at(p.x, p.y))
	b.cadre(a, ang, float(o.get("d", 17.0)), float(o.get("up", 2.6)), float(o.get("ox", 0.42)), float(o.get("oy", 0.02)), float(o.get("fov", 24.0)))
	_dof(b, 60.0, 200.0, 0.02)
	print("  angle ", ang)
	await b.sim(75)
	await b.sim(24, true)
	await b.shoot(nom)

func depart_grande_plage(b) -> void:
	await _depart(b, "grande_plage", "wingfoil", Vector2(1054.0, 922.25), Vector2(1005.0, 833.0), {"v": 10.0})

func depart_port(b) -> void:
	await _depart(b, "port", "windsurf", Vector2(-346.3, 791.5), Vector2(-117.99, 527.63))

func depart_recif(b) -> void:
	await _depart(b, "recif", "windsurf", Vector2(-1624.0, 561.5), Vector2(-1544.0, 127.0), {"swell": 1.4, "ecart": 9.0})

func depart_large(b) -> void:
	await _depart(b, "large", "windsurf", PHARE_CARRE, Vector2(-1564.0, -654.5), {"swell": 1.6})

## Trois machines : la plus proche à gauche, deux autres plus loin derrière.
func depart_eoliennes(b) -> void:
	await _depart(b, "eoliennes", "windfoil", Vector2(1372.0, -801.0), Vector2(1350.0, -660.0), {"fov": 30.0, "d": 14.0, "cap": S})
