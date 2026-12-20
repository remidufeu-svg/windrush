extends RefCounted
## Porz Gwenn : 4e map, inspirée de Port-Blanc (Côtes-d'Armor), d'après le plan v5 validé par
## remi le 14 déc. La map est précalculée (maps/porz_gwenn, tools/porz_bake.gd) : relief, rochers,
## bâti et décor sont dans la scène porz_gwenn.tscn, ouvrable dans l'éditeur ; ce script lit
## les données du jeu (hauteurs, image de la mer, balisage, obstacles) dans porz_data.res.
## Nord = -Z (le large), la côte du continent est au sud (z ≈ 250 à 600).
## Préchargé par Terrain (const PG), sans class_name.

const DATA := "res://maps/porz_gwenn/porz_data.res"
const OffshoreWind := preload("res://scripts/world/offshore_wind.gd")
const SCENE := "res://maps/porz_gwenn/porz_gwenn.tscn"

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
		push_error("Porz Gwenn : données absentes (%s)" % DATA)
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

## Balisage de Port Gwen : Vector4(x, z, marque, variante). Marques : 0 danger isolé, 1-4 cardinales
## N E S O, 5 latérale bâbord (rouge), 6 tribord (verte, IALA A : le rouge est à gauche en entrant du
## large vers le port), 7 eaux saines, 8 marque spéciale. Variantes : 0 perche, 1 petite bouée,
## 2 grosse bouée, 3 balise sur rocher. Logique : perches sur les petits fonds et dans le chenal
## intérieur, grosses bouées au large, balises sur les têtes de roche, petites bouées entre deux.
static func beacons() -> Array:
	return [
		# cardinales et dangers : positions d'origine, variante selon la profondeur
		Vector4(485.33, -1629.33, 1, 1), Vector4(216.67, -2010.67, 1, 2), Vector4(216.67, -1889.33, 3, 2),
		Vector4(-1352.0, -832.0, 4, 2), Vector4(-745.33, -554.67, 3, 3), Vector4(1352.0, -199.33, 2, 3),
		Vector4(-918.67, -1352.0, 1, 3), Vector4(1300.0, -910.0, 2, 1),
		Vector4(-130.0, -1092.0, 0, 1), Vector4(-390.0, -875.33, 0, 1), Vector4(996.67, -407.33, 0, 3),
		Vector4(104.0, -1230.67, 0, 3), Vector4(-216.67, -1776.67, 0, 3), Vector4(953.33, -1993.33, 0, 3),
		# danger isolé sur perche : Roc'h Louet et l'Épave
		Vector4(-70.0, -488.0, 0, 0), Vector4(92.0, -373.0, 0, 0),
		# cardinales Est sur perche, à l'est de la crête de chaos
		Vector4(-480.0, -600.0, 2, 0), Vector4(-480.0, -350.0, 2, 0),
		# eaux saines à l'entrée du chenal
		Vector4(1407.0, -1859.0, 7, 1),
		# chenal : entrée en grosses bouées, puis petites bouées, puis perches (rouge à gauche en entrant)
		Vector4(1340.0, -1664.0, 5, 2), Vector4(1260.0, -1716.0, 6, 2),
		Vector4(1023.0, -1173.0, 5, 1), Vector4(971.0, -1253.0, 6, 1),
		Vector4(749.0, -994.0, 5, 0), Vector4(673.0, -1052.0, 6, 0),
		Vector4(628.0, -844.0, 5, 0), Vector4(534.0, -854.0, 6, 0),
		Vector4(600.0, -609.0, 5, 0), Vector4(510.0, -639.0, 6, 0),
		Vector4(523.0, -387.0, 5, 0), Vector4(447.0, -445.0, 6, 0),
		Vector4(411.0, -250.0, 5, 0), Vector4(317.0, -270.0, 6, 0),
		# marques spéciales : zone de baignade devant la plage et parc à huîtres
		Vector4(-225.0, 82.0, 8, 1), Vector4(-165.0, 82.0, 8, 1), Vector4(-104.0, 82.0, 8, 1), Vector4(-43.0, 82.0, 8, 1),
		Vector4(550.0, 300.0, 8, 0), Vector4(720.0, 300.0, 8, 0),
	] + OffshoreWind.buoys()

static func lighthouse() -> Vector2:
	return _v2(obj["lighthouse"]) if data() != null else Vector2.INF

## Rochers qui affleurent (écume des vagues qui percutent) : Vector4(x, z, rayon, sommet).
static func rocks() -> Array:
	return _data.get_meta("rocks4") if data() != null else []

## Obstacles pour la planche : [a, b, demi-largeur, hauteur du dessus, message].
## Bateaux au mouillage pour leur ombre sur l'eau : [Vector4(x, z, axe), Vector4(long, larg, mât, 0)].
static func boat_shadows() -> Array:
	if data() == null or not _data.has_meta("boats"):
		return []
	return _data.get_meta("boats")

static func obstacles() -> Array:
	return (_data.get_meta("obstacles") as Array).duplicate() if data() != null else []

static func places() -> Array:
	var out: Array = []
	if data() == null:
		return out
	for p in obj["places"]:
		out.append([str(p[0]), _v2(p[1])])
	out.append(["au large", Vector2(0.0, -1930.0)])
	# lieux remarquables ajoutés au bake (14 déc.)
	out.append(["le sémaphore", _v2(obj["semaphore"]) + Vector2(0.0, -60.0)])
	out.append(["le vieux sémaphore", _v2(obj["sema2"]) + Vector2(0.0, -60.0)])
	out.append(["le phare vert", _v2(obj["phare_vert"]) + Vector2(0.0, -60.0)])
	out.append(["les ruines", _v2(obj["castle"]) + Vector2(0.0, -60.0)])
	return out

## Page matériel (setup_stage) : sur l'île du Château, au sec.
static func stage_spot() -> Vector2:
	return _v2(obj["stage"]) if data() != null and obj.has("stage") else Vector2(-893.0, -725.0)

static func free_spawn() -> Vector3:
	var p := _v2(obj["free_spawn"]) if data() != null else Vector2(-260.0, -287.0)
	return Vector3(p.x, 0.0, p.y)

## STORM CHALLENGE (remi 14 déc. : la course Storm se passe en Bretagne) : au large du
## plateau des Femmes, dans la zone de vagues (hauts-fonds de 2 à 8 m où la houle déferle).
static func storm_spawn() -> Vector3:
	return Vector3(-1240.0, 0.0, -1330.0)

static func _rect(key: String, fallback: Rect2) -> Rect2:
	if data() == null:
		return fallback
	var a: Array = obj[key]
	return Rect2(a[0], a[1], a[2], a[3])

static func ai_box() -> Rect2:
	return _rect("ai_box", Rect2(-1133.0, -1267.0, 2000.0, 1100.0))

## Zone navigable : au-delà, « Trop au large ».
static func play_bounds() -> Rect2:
	return _rect("bounds", Rect2(-1600.0, -2200.0, 3200.0, 2600.0))

## Zone des parcours de course : [centre souhaité, coin min, coin max]. race.gd y cherche,
## selon le vent du moment, la position et l'orientation d'un parcours sûr (fond, rochers).
static func race_area() -> Array:
	if data() == null:
		return [Vector2(-280.0, -833.0), Vector2(-1467.0, -2000.0), Vector2(1267.0, -333.0)]
	var r: Array = obj["race_area"]
	return [_v2(r[0]), _v2(r[1]), _v2(r[2])]
