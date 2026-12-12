class_name Terrain
extends Node3D
## Frénétrat, côte de craie normande générée par code (relief dans scripts/world/frenetrat.gd) :
## grande plage au centre, pointe d'Amont à l'ouest et pointe du Phare à l'est, anse des Galets
## et plage de l'Est, île du phare au bout de la chaussée, récifs au pied des pointes.
## Nord = -Z (la mer), la plage est à z ≈ 0.
## Deux maps : "frenetrat" (cette côte, ex-Baie du Phare) et "dakala" (désert, lagon et dune,
## relief dans scripts/world/dakala.gd). La map se choisit dans le menu Jouer ; en changer
## recharge toute la scène (main.switch_map).

const DK := preload("res://scripts/world/dakala.gd")
const HK := preload("res://scripts/world/hookoka.gd")
const FR := preload("res://scripts/world/frenetrat.gd")
const MAP_CFG := "user://map.cfg"
const MAP_NAMES := {"frenetrat": "Frénétrat", "dakala": "Dakala", "hookoka": "Hookoka"}
static var map_id := ""
static var _dk := false
static var _hk := false
## Page du menu à rouvrir une fois la nouvelle map chargée ("" = accueil).
static var pending_page := ""

## Map choisie la dernière fois (Frénétrat par défaut).
static func load_choice() -> void:
	if map_id != "":
		return
	var cf := ConfigFile.new()
	var id := "frenetrat"
	if cf.load(MAP_CFG) == OK:
		id = str(cf.get_value("map", "id", "frenetrat"))
	_set_id(id)

static func set_map(id: String) -> void:
	_set_id(id)
	var cf := ConfigFile.new()
	cf.set_value("map", "id", map_id)
	cf.save(MAP_CFG)

static func _set_id(id: String) -> void:
	map_id = id if MAP_NAMES.has(id) else "frenetrat"
	_dk = map_id == "dakala"
	_hk = map_id == "hookoka"

static func is_dakala() -> bool:
	return _dk

## Hookoka : spot de vagues tropical (relief dans scripts/world/hookoka.gd).
static func is_hookoka() -> bool:
	return _hk

static func map_name() -> String:
	if map_id == "":
		load_choice()
	return str(MAP_NAMES.get(map_id, "Frénétrat"))

## Listes du décor de la map en cours (vides sur Dakala : ni récifs ni phare).
static func reefs() -> Array:
	return [] if _dk or _hk else REEFS
static func rocks() -> Array:
	return [] if _dk or _hk else ROCKS
static func reef_heads() -> Array:
	return [] if _dk or _hk else REEF_HEADS
static func reef_buoys() -> Array:
	return [] if _dk or _hk else REEF_BUOYS
## Balises (x, z, type IALA) : Dakala = dangers isolés sur les bancs, cardinales de part et d'autre de la passe.
static func beacons() -> Array:
	if _dk:
		# dangers isolés sur les hauts-fonds du lagon
		var out: Array = [Vector3(-470.0, -560.0, 0.0), Vector3(300.0, -620.0, 0.0), Vector3(120.0, -120.0, 0.0), Vector3(-180.0, -650.0, 0.0)]
		# chenal de la passe (IALA A, en entrant du large vers le lagon, cap au sud) :
		# rouge à bâbord = côté est, vert à tribord = côté ouest
		for zc: float in [-1010.0, -930.0, -850.0, -770.0]:
			var c: Vector2 = DK.pass_axis(zc)
			out.append(Vector3(c.x + c.y - 14.0, zc, 5.0))
			out.append(Vector3(c.x - c.y + 14.0, zc, 6.0))
		return out
	if _hk:
		# passes du récif (IALA A, en entrant du large cap au sud) : rouge à l'est, vert à l'ouest
		var hk_out: Array = []
		for g: Vector2 in HK.GAPS:
			var zr := HK.reef_z(g.x)
			hk_out.append(Vector3(g.x + g.y * 0.75, zr - 25.0, 5.0))
			hk_out.append(Vector3(g.x - g.y * 0.75, zr - 25.0, 6.0))
		return hk_out
	return BEACONS
static func lighthouse() -> Vector2:
	return Vector2.INF if _dk or _hk else LIGHTHOUSE

## Noms de lieux de la carte des prévisions : [texte, position (x, z)].
static func places() -> Array:
	if _hk:
		return [["plage", Vector2(-40.0, 60.0)], ["le récif", Vector2(150.0, -380.0)],
			["passe ouest", Vector2(-300.0, -470.0)], ["passe est", Vector2(430.0, -440.0)],
			["pointe ouest", Vector2(-780.0, -260.0)], ["pointe est", Vector2(720.0, -200.0)],
			["au large", Vector2(0.0, -1300.0)]]
	if _dk:
		return [["lagon", Vector2(-60.0, -380.0)], ["dune blanche", Vector2(-40.0, -830.0)],
			["la passe", Vector2(520.0, -820.0)], ["estran", Vector2(480.0, -90.0)],
			["îlot", Vector2(-300.0, -300.0)], ["pleine mer", Vector2(0.0, -1300.0)],
			["mesas", Vector2(-750.0, 420.0)]]
	return [["plage", Vector2(-20.0, 40.0)], ["phare", Vector2(560.0, -1000.0)],
		["pointe du Phare", Vector2(590.0, -540.0)], ["pointe d'Amont", Vector2(-700.0, -560.0)],
		["anse des Galets", Vector2(-465.0, -290.0)], ["plage de l'Est", Vector2(800.0, -290.0)],
		["la chaussée", Vector2(610.0, -760.0)], ["les Ormes", Vector2(-300.0, -600.0)],
		["au large", Vector2(0.0, -1350.0)]]

## Départ du mode libre (Dakala : dans le lagon, la dune en face).
static func free_spawn_pos() -> Vector3:
	if _hk:
		return Vector3(60.0, 0.0, -600.0)
	return Vector3(-80.0, 0.0, -250.0) if _dk else Vector3(-96.0, 0.0, -95.0)

## Départ du STORM CHALLENGE (Dakala : côté pleine mer, devant la plage de la flèche).
static func storm_spawn(fallback: Vector3) -> Vector3:
	if _hk:
		return Vector3(-60.0, 0.0, -680.0)
	return Vector3(-260.0, 0.0, -1010.0) if _dk else fallback

## Zone des parcours de course : [centre souhaité, coin min, coin max] (x, z).
## Zone de navigation des IA du mode libre : Rect2 (x, z).
static func ai_box() -> Rect2:
	if _hk:
		return Rect2(-1100.0, -1350.0, 2200.0, 800.0)
	if _dk:
		return Rect2(-950.0, -660.0, 1850.0, 600.0)
	return Rect2(-760.0, -1150.0, 1480.0, 1030.0)

static func race_area(prefer: Vector2, bay_min: Vector2, bay_max: Vector2) -> Array:
	if _dk:
		return [Vector2(-60.0, -380.0), Vector2(-1000.0, -720.0), Vector2(950.0, -40.0)]
	if _hk:
		return [Vector2(0.0, -880.0), Vector2(-1100.0, -1350.0), Vector2(1100.0, -580.0)]
	return [prefer, bay_min, bay_max]

const X0 := -1700.0
const X1 := 1700.0
const Z0 := -1700.0
const Z1 := 900.0
const DEPTH_W := 384
const DEPTH_H := 294

## Aiguilles et cailloux : (x, z, rayon, hauteur) ; aiguille si hauteur > 0,6 x rayon.
## L'île du phare est un relief à part (FR.isle_height).
const ROCKS := [
	# aiguilles de craie au bout des pointes
	Vector4(607.0, -652.0, 8.0, 15.0),
	Vector4(657.0, -586.0, 6.0, 9.0),
	Vector4(-704.0, -662.0, 7.0, 10.0),
	Vector4(-398.0, -400.0, 6.0, 7.0),
	# cailloux autour de l'île et dans l'anse de l'ouest
	Vector4(494.0, -986.0, 11.0, 4.5),
	Vector4(768.0, -818.0, 9.0, 3.0),
	Vector4(-960.0, -545.0, 10.0, 4.0),
]
## Phare : au sommet de la tête de l'île.
const LIGHTHOUSE := Vector2(548.0, -935.0)
## Récifs (« remontées rocheuses ») : (x, z, rayon, profondeur au sommet du plateau).
## Chaussées dans le prolongement des deux pointes, plateau des Ormes sur le haut-fond de l'ouest.
const REEFS := [
	Vector4(574.0, -694.0, 40.0, 1.1),     # chaussée du Phare, entre la pointe et l'île
	Vector4(561.0, -772.0, 42.0, 0.9),
	Vector4(552.0, -846.0, 32.0, 1.0),
	Vector4(-714.0, -702.0, 42.0, 1.0),    # chaussée d'Amont, au large de la pointe ouest
	Vector4(-748.0, -778.0, 44.0, 1.3),
	Vector4(-768.0, -846.0, 32.0, 1.6),
	Vector4(-300.0, -560.0, 52.0, 0.8),    # les Ormes, haut-fond isolé de l'ouest de la baie
]
## Têtes de roche qui découvrent sur les récifs (x, z, rayon, hauteur) : assez larges pour
## que l'image de profondeur (~9 m/pixel) les voie, donc solides pour la planche.
const REEF_HEADS := [
	Vector4(577.0, -676.0, 12.0, 2.6),
	Vector4(559.0, -752.0, 15.0, 3.2),
	Vector4(568.0, -800.0, 10.0, 1.8),
	Vector4(549.0, -840.0, 12.0, 2.4),
	Vector4(-708.0, -690.0, 13.0, 3.2),
	Vector4(-736.0, -748.0, 15.0, 3.6),
	Vector4(-760.0, -806.0, 11.0, 2.0),
	Vector4(-312.0, -572.0, 15.0, 3.6),
	Vector4(-282.0, -546.0, 12.0, 2.2),
	Vector4(-322.0, -538.0, 9.0, 1.5),
]
## Balisage IALA des récifs : Vector3(x, z, type) ; type 0 danger isolé (posé sur le récif),
## 1 cardinale nord, 2 est, 3 sud, 4 ouest (chacune du côté des eaux saines). Nord = -Z, est = +X.
const BEACONS := [
	Vector3(-292.0, -596.0, 0.0),
	Vector3(506.0, -760.0, 4.0),
	Vector3(628.0, -744.0, 2.0),
	Vector3(-782.0, -902.0, 1.0),
	Vector3(-655.0, -760.0, 2.0),
]
## Positions des balises (x, z), pour la mini-carte.
const REEF_BUOYS := [
	Vector2(-292.0, -596.0),
	Vector2(506.0, -760.0),
	Vector2(628.0, -744.0),
	Vector2(-782.0, -902.0),
	Vector2(-655.0, -760.0),
]

## Paroi rocheuse 3D posée devant la falaise du relief (qui est reculée dessous).
const CLIFF_RECESS := 7.0
const WALL_X0 := -1450.0
const WALL_X1 := 1450.0
const WALL_DX := 2.0
const WALL_ROWS := 36
const CAP_F := [0.05, 0.14, 0.28, 0.46, 0.7, 1.0]
const PROF_D0 := -14.0
const PROF_N := 72

var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var noise3 := FastNoiseLite.new()
## Pied de paroi (x, y, z) tous les ~6 m, pour les éboulis de Props.
var cliff_foot := PackedVector3Array()
var cliff_mesh: MeshInstance3D
var depth_img: Image
var depth_tex: ImageTexture
var map_img: Image
var map_tex: ImageTexture
var mesh_inst: MeshInstance3D
var material: ShaderMaterial
## Plafond des aiguilles dans le maillage du relief : les aiguilles 3D de Props les dessinent,
## le relief ne garde qu'un socle (sinon des lames étirées dépassent). Le fond (collisions) reste entier.
var _needle_cap := INF

func _init() -> void:
	noise.seed = 7
	noise.frequency = 0.0045
	noise.fractal_octaves = 4
	noise2.seed = 11
	noise2.frequency = 0.035
	noise2.fractal_octaves = 3
	noise3.seed = 23
	noise3.frequency = 0.02
	noise3.fractal_octaves = 3

func depth_rect() -> Rect2:
	return Rect2(X0, Z0, X1 - X0, Z1 - Z0)

func shore_z(x: float) -> float:
	if _hk:
		return HK.shore_z(x)
	if _dk:
		return DK.shore_z(x)
	# criques et caps rocheux : deux échelles de découpe ; les plages restent lisses
	var cut := noise.get_noise_1d(x * 0.7 + 300.0) * 16.0 + noise2.get_noise_1d(x * 0.25 + 90.0) * 10.0 \
		+ noise3.get_noise_1d(x * 1.6 + 500.0) * 6.0
	return FR.shore(x).x + cut * (1.0 - FR.beach_k(x))

## Part de plage en x (Frénétrat) : 1 sur le sable, 0 le long des falaises.
func beach_k(x: float) -> float:
	return 0.0 if _dk else FR.beach_k(x)

## Trait de côte lissé (sans les criques) : les vagues de bord se réfractent et suivent
## la forme générale de la baie, pas chaque petite découpe des rochers.
func shore_smooth_z(x: float) -> float:
	if _hk:
		return HK.shore_smooth_z(x)
	if _dk:
		return DK.ocean_z_smooth(x)
	# légère ondulation à grande échelle, pour que les crêtes ne soient jamais des droites
	var wob := noise.get_noise_1d(x * 0.12 + 1800.0) * 10.0
	return FR.shore(x).x + wob

## Largeur de la zone de vagues de bord (m depuis la côte) : varie le long du littoral,
## de ~150 m (pointes, fonds qui tombent vite) à ~800 m (bancs de sable qui portent loin).
func surf_width(x: float, z: float) -> float:
	if _hk:
		return HK.surf_width(x, z)
	if _dk:
		return maxf(DK.surf_width(x, z), 120.0)
	var n := noise3.get_noise_1d(x * 0.09 + 2600.0) * 0.6 + noise.get_noise_1d(x * 0.35 + 410.0) * 0.4
	var w := lerpf(150.0, 800.0, smoothstep(-0.4, 0.45, n))
	# devant les plages, le banc de sable porte toujours les vagues assez loin ;
	# au bout des pointes, le fond tombe vite et la zone est étroite
	w = maxf(w, 420.0 * FR.beach_k(x))
	w = minf(w, lerpf(800.0, 220.0, smoothstep(-470.0, -590.0, FR.shore(x).x)))
	# bord du large irrégulier, pas une ligne régulière
	w += noise2.get_noise_2d(x * 0.25 + 70.0, z * 0.25) * 75.0
	return maxf(w, 120.0)

## Côte vue par les vagues de bord, au point (x, z) :
## Vector3(distance signée à la côte lissée (< 0 en mer), cap de la normale vers la terre (rad), présence 0..1).
func coast_raw(x: float, z: float) -> Vector3:
	var s := shore_smooth_z(x)
	var ds := (shore_smooth_z(x + 2.0) - shore_smooth_z(x - 2.0)) * 0.25
	var nl := sqrt(1.0 + ds * ds)
	var dist := (z - s) / nl
	var ang := atan2(1.0, -ds)
	var w := surf_width(x, z)
	var band := 1.0 - smoothstep(w * 0.55, w, -dist)
	return Vector3(dist, ang, band)

## Même chose, lu dans l'image précalculée (identique au shader de la mer).
func coast_at(x: float, z: float) -> Vector3:
	if depth_img == null:
		return coast_raw(x, z)
	var u := (x - X0) / (X1 - X0) * float(DEPTH_W - 1)
	var v := (z - Z0) / (Z1 - Z0) * float(DEPTH_H - 1)
	if u < 0.0 or v < 0.0 or u > DEPTH_W - 1 or v > DEPTH_H - 1:
		return Vector3(-1000.0, PI * 0.5, 0.0)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var i1 := mini(i + 1, DEPTH_W - 1)
	var j1 := mini(j + 1, DEPTH_H - 1)
	var a := depth_img.get_pixel(i, j)
	var b := depth_img.get_pixel(i1, j)
	var c := depth_img.get_pixel(i, j1)
	var e := depth_img.get_pixel(i1, j1)
	var m := a.lerp(b, fu).lerp(c.lerp(e, fu), fv)
	return Vector3(m.g, m.a, m.b)

## Ravines étroites (~12 m) qui entaillent la falaise tous les 100 à 180 m : 1 au fond.
func gully(x: float) -> float:
	var p := x * 0.032 + noise.get_noise_1d(x * 0.5 + 40.0) * 2.2
	# rares : seulement là où le bruit le permet, jamais sur les plages ni au bout des pointes
	var keep := smoothstep(0.05, 0.3, noise3.get_noise_1d(x * 0.06 + 1200.0))
	return pow(maxf(0.0, cos(p)), 22.0) * keep * (1.0 - smoothstep(0.0, 0.25, FR.beach_k(x))) \
		* smoothstep(-520.0, -440.0, FR.shore(x).x)

## Présence de la paroi 3D (0 aux extrémités).
func wall_taper(x: float) -> float:
	var ax := absf(x)
	return (1.0 - smoothstep(0.0, 0.6, FR.beach_k(x))) * (1.0 - smoothstep(WALL_X1 - 50.0, WALL_X1, ax))

func height(x: float, z: float) -> float:
	if _hk:
		return HK.height(x, z)
	if _dk:
		return DK.height(x, z)
	return _height(x, z, CLIFF_RECESS)

## recess : recul de la rampe de falaise sous la paroi (0 = profil « vrai » de la paroi).
func _height(x: float, z: float, recess: float) -> float:
	var sh := FR.shore(x)
	# distance à la côte prise perpendiculairement au trait de base (les flancs des pointes)
	# la découpe des criques s'efface au large et dans les terres (pas de rayures nord-sud)
	var nl := sqrt(1.0 + sh.y * sh.y)
	var cutv := shore_z(x) - sh.x
	var d := (z - sh.x - cutv * (1.0 - smoothstep(80.0, 260.0, absf(z - sh.x) / nl))) / nl
	var bk := FR.beach_k(x)
	var rocky := 1.0 - bk
	var g := gully(x)
	var dc := d - recess * rocky * wall_taper(x) - 12.0 * g
	# Fond marin : pente douce devant les plages (avec une barre de sable), plus raide le long des roches.
	# Au large, distance vraie à la côte (la distance « verticale » rayerait le fond au droit des pointes).
	var ds := d
	if d < -60.0:
		ds = -lerpf(-d, FR.coast_dist(x, z), smoothstep(60.0, 200.0, -d))
	var sea := maxf(-0.35 + ds * 0.021 - ds * ds * 0.000016, -30.0)
	sea += 0.9 * exp(-pow((d + 165.0) / 45.0, 2.0)) * bk
	var sea_r := maxf(-1.5 + ds * 0.085, -30.0)
	# platier : banc de roche presque à fleur d'eau au pied des falaises
	if d > -38.0:
		sea_r = maxf(sea_r, -0.9 + noise2.get_noise_2d(x * 1.7, z * 1.7) * 1.1)
	# au large, le fond ne dépend plus de la nature de la côte
	var h_sea := lerpf(sea, sea_r, lerpf(rocky, 0.45, smoothstep(60.0, 260.0, -ds)))
	# Plage, dune puis lande (dans les valleuses derrière les plages) qui monte pour cacher les bords.
	var beach := d * 0.045
	if d > 55.0:
		beach = 2.48 + (d - 55.0) * 0.11
	beach = minf(beach, 8.0 + smoothstep(120.0, 650.0, d) * 34.0)
	# hauteur de falaise irrégulière : caps hauts, creux, ravines
	var cliff_h := FR.cliff_h(x)
	cliff_h *= 0.88 + 0.26 * noise.get_noise_2d(x * 1.3 + 700.0, d * 0.8) + 0.1 * noise2.get_noise_1d(x * 0.4)
	cliff_h *= 1.0 - 0.55 * g * (1.0 - smoothstep(40.0, 140.0, d))
	var cliff := cliff_h * smoothstep(-3.0, 20.0, dc) + smoothstep(90.0, 650.0, d) * 22.0
	# à terre, la valleuse derrière la plage se referme en remontant vers l'intérieur
	var rk := rocky
	if d > 0.0:
		rk = lerpf(rocky, 1.0 - FR.valley_k(x, d), smoothstep(0.0, 40.0, d))
	var h_land := lerpf(beach, cliff, rk)
	var h := lerpf(h_sea, h_land, smoothstep(-5.0, 5.0, d))
	var n := noise.get_noise_2d(x, z)
	var n2 := noise2.get_noise_2d(x, z)
	h += (n * 5.0 + n2 * 1.8) * rk * smoothstep(-45.0, 6.0, d)
	h += n * 3.5 * smoothstep(60.0, 220.0, d)
	# île du phare
	var hi := FR.isle_height(x, z, noise3.get_noise_2d(x * 1.5, z * 1.5), n2)
	if hi > h:
		h = hi
	# récifs du large : plateau rocheux bosselé qui remonte à ~0,5-2 m de la surface
	for rf: Vector4 in REEFS:
		var dr := Vector2(x - rf.x, z - rf.y).length()
		if dr < rf.z:
			var kr := 1.0 - dr / rf.z
			var top := -rf.w - 0.9 * (1.0 - smoothstep(0.35, 0.75, kr)) + noise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5
			h = maxf(h, lerpf(h, top, smoothstep(0.0, 0.45, kr)))
	for r: Vector4 in ROCKS:
		var dist := Vector2(x - r.x, z - r.y).length()
		if dist < r.z:
			var k := 1.0 - dist / r.z
			var top := r.w if r.w <= r.z * 0.6 else minf(r.w, _needle_cap)
			h = maxf(h, lerpf(-9.0, top, pow(k, 0.45)) + n2 * 2.2 * k)
	for r: Vector4 in REEF_HEADS:
		var dist := Vector2(x - r.x, z - r.y).length()
		if dist < r.z:
			var k := 1.0 - dist / r.z
			h = maxf(h, lerpf(-2.5, r.w, smoothstep(0.0, 0.55, k)) + n2 * 0.8 * k)
	return h

## Profondeur d'eau rapide (image précalculée, interpolée).
func depth_at(x: float, z: float) -> float:
	return -height_fast(x, z)

func height_fast(x: float, z: float) -> float:
	if depth_img == null:
		return height(x, z)
	var u := (x - X0) / (X1 - X0) * float(DEPTH_W - 1)
	var v := (z - Z0) / (Z1 - Z0) * float(DEPTH_H - 1)
	if u < 0.0 or v < 0.0 or u > DEPTH_W - 1 or v > DEPTH_H - 1:
		return -30.0
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var i1 := mini(i + 1, DEPTH_W - 1)
	var j1 := mini(j + 1, DEPTH_H - 1)
	var a := depth_img.get_pixel(i, j).r
	var b := depth_img.get_pixel(i1, j).r
	var c := depth_img.get_pixel(i, j1).r
	var e := depth_img.get_pixel(i1, j1).r
	return lerpf(lerpf(a, b, fu), lerpf(c, e, fu), fv)

func slope_at(x: float, z: float) -> float:
	var hx := height_fast(x + 2.0, z) - height_fast(x - 2.0, z)
	var hz := height_fast(x, z + 2.0) - height_fast(x, z - 2.0)
	return Vector2(hx, hz).length() / 4.0

func build() -> void:
	if map_id == "":
		load_choice()
	_build_depth()
	_build_map()
	if _dk:
		_build_lagoon()
		_build_mesh_dk()
		return
	if _hk:
		_build_reef_hk()
		_build_mesh_dk()
		_build_far_hk()
		return
	_needle_cap = 2.5
	_build_mesh()
	_build_cliffs()
	_needle_cap = INF

func _build_depth() -> void:
	# r = hauteur du fond, g = distance à la côte lissée, b = présence des vagues de bord,
	# a = cap de la normale à la côte (vers la terre)
	depth_img = Image.create(DEPTH_W, DEPTH_H, false, Image.FORMAT_RGBAF)
	for j in DEPTH_H:
		var z := lerpf(Z0, Z1, float(j) / float(DEPTH_H - 1))
		for i in DEPTH_W:
			var x := lerpf(X0, X1, float(i) / float(DEPTH_W - 1))
			var co := coast_raw(x, z)
			depth_img.set_pixel(i, j, Color(height(x, z), co.x, co.z, co.y))
	depth_tex = ImageTexture.create_from_image(depth_img)

func _build_map() -> void:
	map_img = Image.create(DEPTH_W, DEPTH_H, false, Image.FORMAT_RGB8)
	for j in DEPTH_H:
		for i in DEPTH_W:
			var h := depth_img.get_pixel(i, j).r
			var c: Color
			if _dk:
				map_img.set_pixel(i, j, _map_col_dk(i, j, h))
				continue
			if _hk:
				map_img.set_pixel(i, j, _map_col_hk(i, j, h))
				continue
			if h < 0.0:
				var t := clampf(-h / 22.0, 0.0, 1.0)
				c = Color(0.36, 0.62, 0.66).lerp(Color(0.08, 0.2, 0.3), sqrt(t))
			elif h < 3.0:
				c = Color(0.86, 0.8, 0.66)
			else:
				var gx := 0.0
				if i > 0 and i < DEPTH_W - 1:
					gx = absf(depth_img.get_pixel(i + 1, j).r - depth_img.get_pixel(i - 1, j).r)
				var gz := 0.0
				if j > 0 and j < DEPTH_H - 1:
					gz = absf(depth_img.get_pixel(i, j + 1).r - depth_img.get_pixel(i, j - 1).r)
				var steep := clampf((gx + gz) / 12.0, 0.0, 1.0)
				c = Color(0.34, 0.42, 0.24).lerp(Color(0.5, 0.46, 0.43), steep)
				c = c.darkened(clampf(h / 120.0, 0.0, 0.25))
			map_img.set_pixel(i, j, c)
	map_tex = ImageTexture.create_from_image(map_img)

## Pas du maillage de Frénétrat sur la baie (m).
const FR_STEP := 7.0

func _axis(t: float, lo: float, mid: float, hi: float) -> float:
	var f := 0.3 * t + 0.7 * t * t * t
	return mid + (f * (mid - lo) if t < 0.0 else f * (hi - mid))

func _build_mesh() -> void:
	# pas de 7 m sur la baie et l'île, large au loin (~140k triangles comme avant)
	var xs := _axis_dk(X0, X1, -1050.0, 1050.0, FR_STEP, 70.0)
	var zs := _axis_dk(Z0, Z1, -1160.0, 300.0, FR_STEP, 70.0)
	var nx := xs.size()
	var nz := zs.size()
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = height(xs[i], zs[j])
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var x := xs[i]
			var z := zs[j]
			verts[k] = Vector3(x, hs[k], z)
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, nx - 1)
			var jd := maxi(j - 1, 0)
			var ju := mini(j + 1, nz - 1)
			var dx := (hs[j * nx + ir] - hs[j * nx + il]) / maxf(xs[ir] - xs[il], 0.01)
			var dz := (hs[ju * nx + i] - hs[jd * nx + i]) / maxf(zs[ju] - zs[jd], 0.01)
			norms[k] = Vector3(-dx, 1.0, -dz).normalized()
			var rocky := maxf(1.0 - FR.beach_k(x), FR.isle_rock(x, z))
			if z < shore_z(x) - 120.0:
				rocky = FR.isle_rock(x, z)
			for r: Vector4 in ROCKS:
				if Vector2(x - r.x, z - r.y).length() < r.z * 1.1:
					rocky = 1.0
			for rf: Vector4 in REEFS:
				if Vector2(x - rf.x, z - rf.y).length() < rf.z * 1.05:
					rocky = 1.0
			cols[k] = Color(rocky, noise2.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5, 0.0)
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# diagonale qui suit la pente (falaises de l'île sans dents de scie)
			if absf(hs[a] - hs[d]) < absf(hs[b] - hs[c]):
				idx.append_array([a, b, d, a, d, c])
			else:
				idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/terrain.gdshader")
	mesh.surface_set_material(0, material)
	mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = mesh
	# perf : le terrain (~140k triangles) ne projette pas d'ombre (il serait redessiné dans chaque cascade)
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)
	_load_textures()

## Relief de la paroi : distance (m) dont elle avance vers la mer devant le profil de base.
## Gros blocs, joints verticaux, corniches tous les ~5 m, surplombs en haut, pied rentrant, ravines.
func _wall_out(x: float, y: float, top: float) -> float:
	var yy := clampf(y / maxf(top, 1.0), 0.0, 1.0)
	var o := 1.7 + 1.7 * (noise3.get_noise_2d(x, y * 1.6) + 0.5)
	o += 1.0 * noise3.get_noise_2d(x * 5.0 + 300.0, y * 0.9)
	o += 0.45 * noise3.get_noise_2d(x * 7.0 - 90.0, y * 7.0)
	# corniches irrégulières : pas et force variables, absentes sur une partie de la côte
	var period := 3.6 + 3.2 * (noise3.get_noise_1d(x * 0.15 + 50.0) * 0.5 + 0.5)
	var lt := fposmod(y / period + 0.9 * noise3.get_noise_2d(x * 0.8 + 11.0, y * 0.3), 1.0)
	var ledge_k := smoothstep(-0.15, 0.35, noise3.get_noise_1d(x * 0.25 + 333.0))
	o += 1.4 * ledge_k * smoothstep(0.5, 0.95, lt)
	o += 4.0 * smoothstep(0.55, 0.92, yy) * maxf(0.0, noise3.get_noise_1d(x * 0.5 + 77.0) * 2.2)
	o -= 1.0 * (1.0 - smoothstep(-1.0, 3.0, y))
	o -= 3.5 * gully(x)
	return maxf(o, 0.5)

## Paroi 3D : pour chaque colonne (tous les 2 m), profil vrai de la falaise, raidi d'un facteur
## variable, repoussé vers la mer par `_wall_out`, puis chapeau d'herbe qui rejoint la lande.
func _build_cliffs() -> void:
	var cols := int((WALL_X1 - WALL_X0) / WALL_DX) + 1
	var rows := WALL_ROWS + CAP_F.size()
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var prof := PackedFloat32Array()
	prof.resize(PROF_N)
	cliff_foot.clear()
	# colonnes gardées (hors plages) ; une bande de paroi par suite de colonnes contiguës
	var runs: Array = []
	var cur := PackedFloat32Array()
	for ci in cols:
		var x := WALL_X0 + ci * WALL_DX
		if FR.beach_k(x) < 0.9:
			cur.append(x)
		elif cur.size() > 0:
			runs.append(cur)
			cur = PackedFloat32Array()
	if cur.size() > 1:
		runs.append(cur)
	var run_base := PackedInt32Array()
	var run_n := PackedInt32Array()
	for xs: PackedFloat32Array in runs:
		if xs.size() < 2:
			continue
		var base := verts.size()
		run_base.append(base)
		run_n.append(xs.size())
		for ci in xs.size():
			var x := xs[ci]
			var taper := wall_taper(x)
			var sz := shore_z(x)
			var ds := (shore_z(x + 1.0) - shore_z(x - 1.0)) * 0.5
			var sea := Vector3(ds, 0.0, -1.0).normalized()
			var run := -100.0
			for k in PROF_N:
				run = maxf(run, _height(x, sz + PROF_D0 + k, 0.0))
				prof[k] = run
			var k_top := PROF_N - 2
			for k in range(20, PROF_N - 1):
				if prof[k + 1] - prof[k] < 0.3:
					k_top = k
					break
			var top := prof[k_top]
			var d_top := PROF_D0 + k_top
			var d_foot := _prof_d(prof, 1.0)
			# sous le pied, la paroi plonge à la verticale dans le platier (pas de dalle à plat)
			var d_base := _prof_d(prof, 0.5) - 1.0
			# raideur variable : parois presque verticales ou pentes cassées
			var kc := 0.3 + 0.45 * (noise3.get_noise_1d(x * 0.35 + 900.0) * 0.5 + 0.5)
			var y0 := -2.5
			var last := Vector3.ZERO
			for j in WALL_ROWS:
				var y := lerpf(y0, top, float(j) / float(WALL_ROWS - 1))
				var d := maxf(_prof_d(prof, y), d_base)
				if y > 1.0:
					d = d_foot + (d - d_foot) * kc
				var o := _wall_out(x, y, top) * taper + 0.4
				var p := Vector3(x, y, sz + d) + sea * o
				verts.append(p)
				last = p
				var fringe := smoothstep(0.9, 1.0, float(j) / float(WALL_ROWS - 1)) * (0.5 + 0.5 * noise2.get_noise_1d(x * 3.0))
				colors.append(Color(1.0, noise2.get_noise_2d(x * 3.0, y * 3.0) * 0.5 + 0.5, fringe, 1.0))
			# chapeau : de l'arête de la paroi jusqu'à la lande, au-dessus du relief reculé
			var d_edge := last.z - sz
			for f: float in CAP_F:
				var d := lerpf(d_edge, d_top + 10.5, f)
				var z := sz + d
				var y := maxf(height(x, z) + 0.12, lerpf(top + 0.05, height(x, z) + 0.12, f * f))
				verts.append(Vector3(x, y, z))
				colors.append(Color(1.0, 0.5, 1.0, 1.0))
			if ci % 3 == 0 and taper > 0.5:
				cliff_foot.append(verts[verts.size() - rows + 3])
		for ci in xs.size() - 1:
			for j in rows - 1:
				var a := base + ci * rows + j
				var b := a + rows
				var c := a + 1
				var d := b + 1
				idx.append_array([a, b, c, b, d, c])
	# normales par différences centrées sur la grille de chaque bande
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	for r in run_base.size():
		var s0 := run_base[r]
		var rc := run_n[r]
		for v in range(s0, s0 + rc * rows):
			@warning_ignore("integer_division")
			var ci := (v - s0) / rows
			var j := (v - s0) % rows
			var il := s0 + maxi(ci - 1, 0) * rows + j
			var ir := s0 + mini(ci + 1, rc - 1) * rows + j
			var jd := s0 + ci * rows + maxi(j - 1, 0)
			var ju := s0 + ci * rows + mini(j + 1, rows - 1)
			var n := (verts[ju] - verts[jd]).cross(verts[ir] - verts[il])
			norms[v] = n.normalized() if n.length_squared() > 1e-10 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, material)
	cliff_mesh = MeshInstance3D.new()
	cliff_mesh.name = "Cliffs"
	cliff_mesh.mesh = mesh
	cliff_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cliff_mesh)

## Distance d où le profil (croissant) atteint la hauteur y.
func _prof_d(prof: PackedFloat32Array, y: float) -> float:
	if y <= prof[0]:
		return PROF_D0
	for k in PROF_N - 1:
		if prof[k + 1] >= y:
			var t := (y - prof[k]) / maxf(prof[k + 1] - prof[k], 1e-4)
			return PROF_D0 + k + t
	return PROF_D0 + PROF_N - 1

## Textures PBR facultatives (assets/textures/<nom>/*_Color.jpg ...), recolorées dans le shader.
func _load_textures() -> void:
	for slot in ["sand", "wet", "rock", "cliff", "weed", "soil", "gravel"]:
		var p := load_pbr(slot)
		if p.has("albedo"):
			material.set_shader_parameter("tex_" + slot, p["albedo"])
			material.set_shader_parameter("use_" + slot, true)
		if p.has("normal"):
			material.set_shader_parameter("nrm_" + slot, p["normal"])

static var _pbr_cache := {}

## Jeu de textures PBR d'un emplacement (assets/textures/<slot>) : albedo, normal, roughness.
## Vide si le dossier manque : les shaders retombent alors sur les couleurs procédurales.
static func load_pbr(slot: String) -> Dictionary:
	if _pbr_cache.has(slot):
		return _pbr_cache[slot]
	var out := {}
	var dir := ProjectSettings.globalize_path("res://assets/textures/" + slot)
	if DirAccess.dir_exists_absolute(dir):
		var keys := {"albedo": ["_Color", "albedo", "diff"], "normal": ["_NormalGL", "nor_gl"], "rough": ["_Roughness", "rough"]}
		for k in keys:
			var f := _find(dir, keys[k])
			if f == "":
				continue
			var img := Image.load_from_file(f)
			if img == null:
				continue
			img.generate_mipmaps()
			out[k] = ImageTexture.create_from_image(img)
	_pbr_cache[slot] = out
	return out

static func _find(dir: String, keys: Array) -> String:
	for f in DirAccess.get_files_at(dir):
		var low := f.to_lower()
		if not (low.ends_with(".jpg") or low.ends_with(".png") or low.ends_with(".jpeg")):
			continue
		for k in keys:
			if f.find(k) >= 0:
				return dir.path_join(f)
	return ""

# --- Dakala -----------------------------------------------------------------------

## Lagon pour la mer : r = lagon (ni houle ni vagues de bord), g = clarté de l'eau.
var lagoon_img: Image
var lagoon_tex: ImageTexture
## Hookoka : distance signée à la crête du récif et passes, pour l'écume de la barre (ocean.gdshader)
var reef_tex: ImageTexture

func _build_reef_hk() -> void:
	var img := Image.create(DEPTH_W, DEPTH_H, false, Image.FORMAT_RGH)
	for i in DEPTH_W:
		var x := lerpf(X0, X1, float(i) / float(DEPTH_W - 1))
		var rz := HK.reef_z(x)
		var g := 1.0 - HK.gap_k(x)
		g *= 1.0 - smoothstep(1500.0, 1800.0, absf(x))
		for j in DEPTH_H:
			var z := lerpf(Z0, Z1, float(j) / float(DEPTH_H - 1))
			var d := clampf(z - rz, -100.0, 400.0)
			img.set_pixel(i, j, Color(d, g, 0.0))
	reef_tex = ImageTexture.create_from_image(img)

func _build_lagoon() -> void:
	lagoon_img = Image.create(DEPTH_W, DEPTH_H, false, Image.FORMAT_RG8)
	for j in DEPTH_H:
		var z := lerpf(Z0, Z1, float(j) / float(DEPTH_H - 1))
		for i in DEPTH_W:
			var x := lerpf(X0, X1, float(i) / float(DEPTH_W - 1))
			var m: Vector2 = DK.lagoon_mask(x, z)
			lagoon_img.set_pixel(i, j, Color(m.x, m.y, 0.0))
	lagoon_tex = ImageTexture.create_from_image(lagoon_img)

## Part de lagon au point (0 au large, 1 dans le lagon) ; toujours 0 sur Frénétrat.
func lagoon_at(x: float, z: float) -> float:
	if lagoon_img == null:
		return 0.0
	var u := (x - X0) / (X1 - X0) * float(DEPTH_W - 1)
	var v := (z - Z0) / (Z1 - Z0) * float(DEPTH_H - 1)
	if u < 0.0 or v < 0.0 or u > DEPTH_W - 1 or v > DEPTH_H - 1:
		return 0.0
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var i1 := mini(i + 1, DEPTH_W - 1)
	var j1 := mini(j + 1, DEPTH_H - 1)
	return lerpf(lerpf(lagoon_img.get_pixel(i, j).r, lagoon_img.get_pixel(i1, j).r, fu),
		lerpf(lagoon_img.get_pixel(i, j1).r, lagoon_img.get_pixel(i1, j1).r, fu), fv)

## Couleurs de la carte (prévisions) : mer bleue, lagon turquoise, sable, mesas ocre.
func _map_col_dk(i: int, j: int, h: float) -> Color:
	var x := lerpf(X0, X1, float(i) / float(DEPTH_W - 1))
	var z := lerpf(Z0, Z1, float(j) / float(DEPTH_H - 1))
	if h < 0.0:
		var lg: float = DK.lagoon_mask(x, z).x
		var t := clampf(-h / 22.0, 0.0, 1.0)
		var sea := Color(0.2, 0.52, 0.66).lerp(Color(0.04, 0.17, 0.34), sqrt(t))
		var lag := Color(0.42, 0.78, 0.74).lerp(Color(0.22, 0.62, 0.66), clampf(-h / 7.0, 0.0, 1.0))
		var c := sea.lerp(lag, lg)
		return c.lerp(Color(0.33, 0.45, 0.3), DK.green(x, z) * 0.55 * (1.0 - clampf(-h / 2.0, 0.0, 1.0)))
	var gx := 0.0
	if i > 0 and i < DEPTH_W - 1:
		gx = absf(depth_img.get_pixel(i + 1, j).r - depth_img.get_pixel(i - 1, j).r)
	var gz := 0.0
	if j > 0 and j < DEPTH_H - 1:
		gz = absf(depth_img.get_pixel(i, j + 1).r - depth_img.get_pixel(i, j - 1).r)
	var steep := clampf((gx + gz) / 10.0, 0.0, 1.0)
	var c2 := Color(0.86, 0.78, 0.64).lerp(Color(0.72, 0.6, 0.47), clampf(h / 60.0, 0.0, 1.0))
	c2 = c2.lerp(Color(0.6, 0.46, 0.36), steep * 0.8)
	c2 = c2.lerp(Color(0.95, 0.93, 0.88), DK.dune_k(x, z))
	return c2.lerp(Color(0.45, 0.5, 0.33), DK.green(x, z) * 0.6)

## Couleurs de la carte de Hookoka : mer bleu profond, récif turquoise, plage dorée, herbe.
func _map_col_hk(i: int, j: int, h: float) -> Color:
	var x := lerpf(X0, X1, float(i) / float(DEPTH_W - 1))
	var z := lerpf(Z0, Z1, float(j) / float(DEPTH_H - 1))
	if h < 0.0:
		var t := clampf(-h / 25.0, 0.0, 1.0)
		var c := Color(0.25, 0.62, 0.7).lerp(Color(0.03, 0.14, 0.36), sqrt(t))
		return c.lerp(Color(0.12, 0.2, 0.22), HK.rock_k(x, z) * 0.35 * (1.0 - t))
	var c2 := Color(0.86, 0.74, 0.5).lerp(Color(0.3, 0.42, 0.2), HK.grass_k(x, z))
	return c2.lerp(Color(0.16, 0.15, 0.14), HK.rock_k(x, z) * 0.7)

## Montagne lointaine de Hookoka : maillage grossier à part, sans brouillard de profondeur
## (sinon elle disparaîtrait dans la brume) ; le shader la bleuit lui-même avec la distance.
func _build_far_hk() -> void:
	var step := 80.0
	var x0 := HK.FAR_C.x - 4600.0
	var x1 := HK.FAR_C.x + 3600.0
	var z0 := HK.FAR_C.y - 4400.0
	var z1 := HK.FAR_C.y + 4200.0
	var nx := int((x1 - x0) / step) + 1
	var nz := int((z1 - z0) / step) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = HK.far_height(x0 + i * step, z0 + j * step)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			verts[k] = Vector3(x0 + i * step, hs[k], z0 + j * step)
			var dx := hs[j * nx + mini(i + 1, nx - 1)] - hs[j * nx + maxi(i - 1, 0)]
			var dz := hs[mini(j + 1, nz - 1) * nx + i] - hs[maxi(j - 1, 0) * nx + i]
			norms[k] = Vector3(-dx, 2.0 * step, -dz).normalized()
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# rien sous l'eau
			if maxf(maxf(hs[a], hs[b]), maxf(hs[c], hs[d])) < -2.0:
				continue
			if absf(hs[a] - hs[d]) < absf(hs[b] - hs[c]):
				idx.append_array([a, b, d, a, d, c])
			else:
				idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/far_mountain.gdshader")
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)

## Axe du maillage de Dakala : pas fin au centre (lagon, dune, mesas proches), large au loin.
const DK_STEP := 6.0

static func _axis_dk(a0: float, a1: float, c0: float, c1: float, step_in: float, step_out: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var v := a0
	while v < a1:
		out.append(v)
		var inside := v >= c0 and v < c1
		var st := step_in if inside else step_out
		if not inside and v < c0 and v + st > c0:
			st = c0 - v
		v += maxf(st, 1.0)
	out.append(a1)
	return out

func _build_mesh_dk() -> void:
	var t0 := Time.get_ticks_msec()
	var xs := _axis_dk(-3400.0, 3400.0, -1500.0, 1500.0, DK_STEP, 90.0)
	var zs := PackedFloat32Array()
	# au nord, fond marin vu à travers l'eau : pas plus lâche
	for z in _axis_dk(-1700.0, 3300.0, -1080.0, 900.0, DK_STEP, 90.0):
		if z < -1080.0 and zs.size() > 0 and z - zs[zs.size() - 1] < 30.0:
			continue
		zs.append(z)
	var nx := xs.size()
	var nz := zs.size()
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = height(xs[i], zs[j])
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var x := xs[i]
			var z := zs[j]
			verts[k] = Vector3(x, hs[k], z)
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, nx - 1)
			var jd := maxi(j - 1, 0)
			var ju := mini(j + 1, nz - 1)
			var dx := (hs[j * nx + ir] - hs[j * nx + il]) / maxf(xs[ir] - xs[il], 0.01)
			var dz := (hs[ju * nx + i] - hs[jd * nx + i]) / maxf(zs[ju] - zs[jd], 0.01)
			norms[k] = Vector3(-dx, 1.0, -dz).normalized()
			# r = mesa (roche en strates), g = bruit, b = vert (algues, végétation), a = dune blanche
			# roche seulement au-dessus du sable (évite le calcul sur le lagon et la mer)
			if _hk:
				# Hookoka : r = roche volcanique, g = bruit, b = herbe, a = sable doré
				cols[k] = Color(HK.rock_k(x, z), noise2.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5, HK.grass_k(x, z), HK.sand_k(x, z))
				continue
			var mk := DK.mesa_k(x, z) if hs[k] > 1.5 else 0.0
			cols[k] = Color(mk, noise2.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5, DK.green(x, z), DK.dune_k(x, z))
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# diagonale qui suit la pente (la plus petite différence de hauteur) : les parois
			# et les arêtes ne sont plus découpées en dents de scie par la grille
			if absf(hs[a] - hs[d]) < absf(hs[b] - hs[c]):
				idx.append_array([a, b, d, a, d, c])
			else:
				idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	@warning_ignore("integer_division")
	print("dakala mesh ", nx, "x", nz, " = ", idx.size() / 3, " tris, ", Time.get_ticks_msec() - t0, " ms")
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/terrain_hookoka.gdshader" if _hk else "res://shaders/terrain_dakala.gdshader")
	mesh.surface_set_material(0, material)
	mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = mesh
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)
	_load_textures()
