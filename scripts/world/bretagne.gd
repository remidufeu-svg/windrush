extends RefCounted
## Bretagne : 5e map (plan v5 validé par remi le 23 déc.), 4 x 2,5 km depuis la réduction de 15 %
## (tools/bretagne_echelle.gd), précalculée dans maps/bretagne
## (tools/bretagne_bake.gd). Même interface que porz.gd : Terrain.PG pointe sur l'un ou l'autre selon la
## map. Nord = -Z (le large), continent au sud. Sans class_name.

const DATA := "res://maps/bretagne/bretagne_data.res"
const OffshoreWind := preload("res://scripts/world/offshore_wind.gd")
const BaseSousMarine := preload("res://scripts/world/bretagne/base_sous_marine.gd")
const EpavesBois := preload("res://scripts/world/bretagne/epaves_bois.gd")
const MATS := ["bretagne_terrain", "bretagne_falaises", "bretagne_rock"]   # laisse de mer, flaques, caustiques
const DIR := "res://maps/bretagne/"
const SCENE := "res://maps/bretagne/bretagne.tscn"

static var _data: Resource
static var hgt := PackedFloat32Array()
static var gx0 := 0.0
static var gz0 := 0.0
static var step := 4.0
static var gw := 0
static var gh := 0
static var shore := PackedFloat32Array()     # par colonne : z du rivage du continent, part de plage
static var obj := {}

static func data() -> Resource:
	if _data != null:
		return _data
	_data = load(DATA)
	if _data == null:
		push_error("Bretagne : données absentes (%s)" % DATA)
		return null
	var himg: Image = _data.get_meta("hgt")
	gw = himg.get_width()
	gh = himg.get_height()
	hgt = himg.get_data().to_float32_array()
	shore = _data.get_meta("shore")
	obj = _data.get_meta("obj")
	var g: Dictionary = obj["grid"]
	gx0 = g["x0"]
	gz0 = g["z0"]
	step = g["step"]
	return _data

## Hauteur du sol (pas de 4 m, interpolée). Au nord du plan : le large, 30 m de fond.
static func height(x: float, z: float) -> float:
	if gw == 0 and data() == null:
		return -30.0
	if z < gz0:
		return -30.0
	var u := clampf((x - gx0) / step, 0.0, gw - 1.001)
	var v := clampf((z - gz0) / step, 0.0, gh - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var k := j * gw + i
	return lerpf(lerpf(hgt[k], hgt[k + 1], fu), lerpf(hgt[k + gw], hgt[k + gw + 1], fu), fv)

static func _shore_col(x: float) -> int:
	if gw == 0:
		data()
	return clampi(roundi((x - gx0) / step), 0, maxi(gw - 1, 0))

## Rivage du continent (z) à l'abscisse x (les îles n'en font pas partie).
static func shore_z(x: float) -> float:
	if shore.is_empty():
		return 300.0
	return shore[_shore_col(x) * 2]

## Part de plage (sable, galets) du rivage à l'abscisse x : 0 granit, 1 plage.
static func beach_k(x: float) -> float:
	if shore.is_empty():
		return 0.0
	return shore[_shore_col(x) * 2 + 1]

static func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

static func plan() -> Dictionary:
	return obj["plan"] if data() != null else {}

const MARKS := {"danger_isole": 0, "cardinale_nord": 1, "cardinale_est": 2, "cardinale_sud": 3, "cardinale_ouest": 4,
	"babord_rouge": 5, "tribord_vert": 6, "eaux_saines": 7, "speciale": 8}
## Tête de roche émergée la plus proche : une balise du plan tombée à moins de 14 m d'un caillou est poussée au large.
const DEPLACE := {Vector2(-106.65, -111.8): Vector2(-143.03, -116.51), Vector2(-578.0, -258.4): Vector2(-589.9, -280.5),
	Vector2(-742.14, 96.33): Vector2(-738.15, 117.08),
	Vector2(2.55, 26.9): Vector2(-17.38, 86.07)}     # cardinale sud, au sud de l'épave

## Bouées spéciales ajoutées à celles du plan (remi, 25 déc.), coordonnées monde : elles délimitent des
## zones existantes. Toujours des bouées flottantes, à garder hors des chenaux et à plus de 2,5 m de fond.
const SPECIALES := [
	# la réserve (complète les trois du plan)
	Vector2(-1882.75, -34.0), Vector2(-1840.25, -127.5), Vector2(-1615.0, -127.5), Vector2(-1615.0, 51.0), Vector2(-1840.25, 63.75),
	# l'épave, au sud du sémaphore : l'axe du tremplin (d'ouest en est, z de 0 à 10) reste libre
	Vector2(-105.45, -15.7), Vector2(-72.36, 54.13), Vector2(42.47, 54.15),
	# les bouchots
	Vector2(1561.6, 582.45), Vector2(1741.6, 572.45), Vector2(1931.6, 582.45), Vector2(1561.6, 782.45),
	# le parc à huîtres, entre les deux passes
	Vector2(241.4, 803.25),
	# zone de baignade de la grande plage
	Vector2(955.4, 858.5), Vector2(1152.6, 856.8),
	# parc éolien : milieu des côtés
	Vector2(1211.25, -1028.5), Vector2(1610.75, -901.0), Vector2(1330.25, -722.5), Vector2(922.25, -926.5),
	# le fort
	Vector2(453.08, -943.05), Vector2(571.2, -1056.45), Vector2(692.87, -943.18),
	# bouée de mesure au large
	Vector2(-127.5, -1173.0),
]

## Balisage IALA A : Vector4(x, z, marque, variante), comme porz.gd. Variante selon la profondeur :
## perche sous 4,5 m, petite bouée jusqu'à 11 m, grosse bouée au-delà.
static func beacons() -> Array:
	var out: Array = []
	for b in plan().get("balises", []):
		var p := _v2(b["pos"])
		for k: Vector2 in DEPLACE:
			if p.distance_to(k) < 1.0:
				p = DEPLACE[k]
		var m := int(MARKS[b["type"]])
		var d := -height(p.x, p.y)
		var v := 2 if d >= 11.0 else (1 if d >= 4.5 else 0)
		if m == 7:
			v = 1
		elif m == 8:
			v = 1   # la perche ne flotte pas, or la spéciale est toujours une bouée
		out.append(Vector4(p.x, p.y, m, v))
	# parc éolien : quatre bouées spéciales autour des six machines
	for q: Vector2 in [Vector2(892.5, -1028.5), Vector2(1530.0, -1028.5), Vector2(1649.0, -722.5), Vector2(1011.5, -722.5)]:
		out.append(Vector4(q.x, q.y, 8, 2))
	for q: Vector2 in SPECIALES:
		out.append(Vector4(q.x, q.y, 8, 2 if -height(q.x, q.y) >= 11.0 else 1))
	# base sous-marine : danger isolé, toujours des bouées flottantes
	for q: Vector2 in BaseSousMarine.bouees_danger():
		out.append(Vector4(q.x, q.y, MARKS["danger_isole"], 1))
	return out

## Éoliennes du plan : [position, phase des pales].
static func turbines() -> Array:
	var out: Array = []
	for p in plan().get("reperes", {}).get("eoliennes", []):
		out.append([_v2(p), fmod(float(out.size()) * 1.9, TAU)])
	return out

static func lighthouse() -> Vector2:
	return Vector2(1713.6, -598.4)

## Phares et repères dessinés sur la carte : [nom, position].
const REPERES := [["Phare à damier", Vector2(108.8, -680.0)], ["Phare de pierre", Vector2(-986.0, -817.7)], ["Phare carré", Vector2(-1700.0, -544.0)],
	["Phare rouge", Vector2(1713.6, -598.4)], ["Phare vert", Vector2(1422.1, 285.0)]]
const SEMAPHORE := Vector2(-11.45, -118.7)
const EPAVE := Vector3(-17.45, 14.3, -95.0)      # x, z, cap (deg)
const PORT := Vector2(-346.3, 791.5)                 # origine de digue_ports.gd
const PORT_ILE := Vector2(1478.1, 465.0)              # centre du port de l'île (PORT2 de digue_ports.gd)

## Bassins abrités par les digues (houle et clapot réduits, WaveField.port_k) : centre x, z, demi-largeurs.
static func port_basins() -> Array[Vector4]:
	return [Vector4(PORT.x - 30.0, PORT.y + 17.5, 130.0, 102.5), Vector4(PORT_ILE.x + 2.5, PORT_ILE.y - 20.0, 87.5, 50.0)]

## Rochers qui affleurent (écume des vagues qui percutent) : Vector4(x, z, rayon, sommet).
static func rocks() -> Array:
	return _data.get_meta("rocks4") if data() != null else []

static func boat_shadows() -> Array:
	return []

static func obstacles() -> Array:
	if data() == null:
		return []
	var out: Array = load("res://scripts/world/bretagne/hameaux.gd").obstacles(_data.get_meta("obstacles"))
	# lèvre du tremplin de l'épave : cuite à 2,3 m, plus haut que la planche qui arrive au bout de
	# la rampe (elle s'y écrasait au lieu de sauter). À 1,9 m elle n'arrête plus que l'arrivée à revers.
	for i in out.size():
		var o: Array = out[i]
		if is_equal_approx(float(o[3]), 2.3) and ((o[0] + o[1]) * 0.5 as Vector2).distance_to(Vector2(EPAVE.x, EPAVE.y)) < 5.0:
			out[i] = o.duplicate()
			out[i][3] = 1.9
	return out

static func places() -> Array:
	return [["le port", Vector2(-346.3, 801.5)], ["île du port", Vector2(1618.1, 365.0)], ["la grande plage", Vector2(1054.0, 816.0)],
		["le parc à huîtres", Vector2(280.5, 884.0)], ["les bancs de sable", Vector2(977.5, 425.0)], ["les bouchots", Vector2(1751.0, 680.0)],
		["la mer intérieure", Vector2(-1207.0, 731.0)], ["le château", Vector2(-606.05, -136.0)], ["le sémaphore", SEMAPHORE + Vector2(0, 60)],
		["île aux menhirs", Vector2(-836.95, 83.7)], ["la grotte", Vector2(1653.25, -161.5)], ["les arches", Vector2(1368.5, -280.5)],
		["le fort", Vector2(571.2, -892.0)], ["l'épave", Vector2(-17.45, 14.3)], ["la réserve", Vector2(-1727.2, -25.5)],
		["basse du large", Vector2(-680.0, -977.5)], ["parc éolien", Vector2(1275.0, -875.5)], ["la chapelle", Vector2(680.0, -11.9)],
		[BaseSousMarine.NOM, BaseSousMarine.POS], [EpavesBois.NOM, EpavesBois.CENTRE], ["le manoir", Vector2(-1115.2, -300.9)],
		["au large", Vector2(-127.5, -1445.0)]]

## Page matériel (setup_stage) : sur la grande plage, au sec.
static func stage_spot() -> Vector2:
	return Vector2(1054.0, 922.25)

## Départs du mode libre, choisis dans la page des conditions : [id, nom, ambiance, spot IA, position].
## Un départ par spot d'IA (AiSpots.SPOTS), au plus près de la côte ; le cap de départ (vent d'ONO) mène
## vers les riders. Images : assets/ui/departs/<id>.jpg, refaites par tools/depart_previews.tscn.
const DEPARTS := [
	["grande_plage", "Grande plage", "Au bord du sable", "wing", Vector2(986.0, 799.0)],
	["port", "Port", "À la sortie des quais", "rade", Vector2(-117.99, 527.63)],
	["recif", "Le récif", "Vagues au ras des rochers", "wave", Vector2(-1564.0, 161.5)],
	["large", "Au large", "Grosse houle, près du phare carré", "mix", Vector2(-1564.0, -654.5)],
	["eoliennes", "Parc éolien", "Eau profonde, entre les îlots", "foil", Vector2(1190.0, -544.0)],
]
const DEPART_FOND := 2.0      # m d'eau au moins sous la planche
static var depart := "grande_plage"

## Départ choisi (le premier si l'identifiant n'existe plus).
static func depart_info() -> Array:
	for d in DEPARTS:
		if d[0] == depart:
			return d
	return DEPARTS[0]

static func free_spawn() -> Vector3:
	var p: Vector2 = depart_info()[4]
	# relief retouché ou carte réduite : on glisse vers l'eau libre la plus proche
	for r in range(0, 200, 10):
		for k in (1 if r == 0 else 16):
			var q := p + Vector2(float(r), 0.0).rotated(TAU * k / 16.0)
			if _eau_libre(q):
				return Vector3(q.x, 0.0, q.y)
	return Vector3(p.x, 0.0, p.y)

static func _eau_libre(p: Vector2) -> bool:
	if height(p.x, p.y) > -DEPART_FOND:
		return false
	for k in 8:
		var q := p + Vector2(12.0, 0.0).rotated(TAU * k / 8.0)
		if height(q.x, q.y) > -DEPART_FOND * 0.5:
			return false
	return true

## Course Storm : au large de l'île ouest, dans les séries qui lèvent sur la basse du large.
static func storm_spawn() -> Vector3:
	return Vector3(-884.0, 0.0, -918.0)

## Départ des manches WAVES (spot vague, à l'ouest) et FREESTYLE (rade, eau profonde).
const WAVE_SPAWN := Vector3(-1564.0, 0.0, 161.5)
const FREESTYLE_SPAWN := Vector3(110.5, 0.0, 263.5)

static func ai_box() -> Rect2:
	return Rect2(-1827.5, -1147.5, 3612.5, 1938.0)

## Zone navigable : au-delà, « Trop au large » (1 000 m de plus au nord, 400 m à l'ouest et à l'est).
static func play_bounds() -> Rect2:
	var a: Array = obj["bounds"] if data() != null else [-2329, -2176, 4658, 3366]
	return Rect2(a[0], a[1], a[2], a[3])

## Courses : le lieu est tiré au hasard à chaque départ dans toute cette zone (race.gd).
static func race_zone() -> Rect2:
	return ai_box()

## Manches du mode TOURNOI : [nom, décor visé, obstacles naturels (course_nature.gd)]. Le parcours se pose au plus
## près du décor, à MANCHE_R au plus. Tous les lieux acceptent les trois parcours (slalom, huit, foil) par vent
## d'ONO à ±10° : à revérifier avec tools/tournament_test.tscn si la carte bouge.
const MANCHE_R := 430.0
const MANCHES := [
	["le fort", Vector2(571.2, -892.0), ["tetes", "aiguilles"]],
	["parc éolien", Vector2(1275.0, -875.5), ["bois"]],
	["Phare carré", Vector2(-1700.0, -544.0), ["aiguilles"]],
	["Phare à damier", Vector2(108.8, -680.0), ["ilot", "tetes"]],
	["Phare de pierre", Vector2(-986.0, -817.7), ["ilot", "aiguilles"]],
	["Phare rouge", Vector2(1713.6, -598.4), ["goemon", "tetes"]],
	["le château", Vector2(-606.05, -136.0), ["goemon"]],
	["les arches", Vector2(1368.5, -280.5), ["aiguilles", "bois"]],
	["l'épave", Vector2(-17.45, 14.3), ["bois", "goemon"]],
	["la réserve", Vector2(-1727.2, -25.5), ["ilot", "goemon"]],
	["la chapelle", Vector2(680.0, -11.9), ["tetes"]],
	["le manoir", Vector2(-1115.2, -300.9), ["ilot"]],
]

## Ports du bourg et de l'île, entrées comprises (x, z) : aucun parcours n'y passe.
const RACE_CLOSED := [Rect2(-556.3, 626.5, 390.0, 320.0), Rect2(1333.1, 350.0, 280.0, 255.0)]

## Rade centrale, entre le sémaphore, le port et les bancs de sable (repli de la course et de SPEED).
static func race_area() -> Array:
	return [Vector2(119.0, 280.5), Vector2(-357.0, -34.0), Vector2(680.0, 595.0)]

## Couloir de vitesse : eau plate de la mer intérieure, à l'abri de la dune.
static func speed_area() -> Array:
	return [Vector2(-1224.0, 722.5), Vector2(-1496.0, 561.0), Vector2(-816.0, 918.0)]

## Houle régulière au large (centre x, z, demi-longueur, demi-largeur) : elle nourrit la basse du large.
static func swell_zone() -> Vector4:
	return Vector4(-476.0, -1207.0, 289.0, 646.0)

## Vitesse verticale donnée par le tremplin de l'épave quand la planche franchit la lèvre entre les
## points p0 et p1 en un pas de dt secondes ; 0 sinon. La pente seule (34 %) donnait un saut mou.
const TREMPLIN_POP := 2.2
const TREMPLIN_VY_MAX := 9.0
static func tremplin(p0: Vector2, p1: Vector2, dt: float) -> float:
	if absf(p1.x - EPAVE.x) > 12.0 or absf(p1.y - EPAVE.y) > 12.0:
		return 0.0
	var a := deg_to_rad(EPAVE.z)
	var c := Vector2(EPAVE.x, EPAVE.y)
	var l0 := (p0 - c).rotated(a)   # monde -> local
	var l1 := (p1 - c).rotated(a)
	if l0.y < 2.5 or l1.y >= 2.5 or absf(l1.x) > 3.7 or l0.y - l1.y > 2.0:
		return 0.0
	var v := (l0.y - l1.y) / maxf(dt, 0.001)
	return minf(v * 0.342 * TREMPLIN_POP, TREMPLIN_VY_MAX) if v > 3.0 else 0.0

## Tremplin de l'épave vu comme une surface d'eau (WaveField.sample) : garde la plus haute des deux.
static func ramp(x: float, z: float, ws: Vector4) -> Vector4:
	var q := Vector2(x - EPAVE.x, z - EPAVE.y)
	if absf(q.x) > 20.0 or absf(q.y) > 20.0:
		return ws
	const A := Vector2(-1.0, 16.0)     # hauteur, z local : entrée
	const B := Vector2(2.35, 2.5)      # lèvre
	var a := deg_to_rad(EPAVE.z)
	var l := Vector2(q.x * cos(a) - q.y * sin(a), q.x * sin(a) + q.y * cos(a))   # monde -> local
	if absf(l.x) > 3.7 or l.y > A.y or l.y < B.y:
		return ws
	var t := (A.y - l.y) / (A.y - B.y)
	var y := lerpf(A.x, B.x, 0.62 * t + 0.38 * t * t)
	if y <= ws.x:
		return ws
	var s := -(B.x - A.x) * (0.62 + 0.76 * t) / (A.y - B.y)   # dy/dz local
	return Vector4(y, s * sin(a), s * cos(a), 0.0)
