class_name Wind
extends RefCounted
## Champ de vent : vent moyen des réglages, risées et molles qui avancent avec le vent
## (la même texture sert au shader de la mer pour dessiner les risées), légère bascule de
## direction dans les risées, et dévente sous les reliefs au vent (falaise, caps).

const TILE := 900.0          # taille en mètres d'un motif de risées
const RES := 128

var img: Image
var tex: ImageTexture
var terrain: Terrain
var t := 0.0

func _init() -> void:
	var n := FastNoiseLite.new()
	n.seed = 4242
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 3
	n.fractal_gain = 0.45
	var raw := n.get_seamless_image(RES, RES, false, false, 0.15, true)
	img = Image.create(RES, RES, false, Image.FORMAT_RF)
	for y in RES:
		for x in RES:
			var v := raw.get_pixel(x, y).r
			# contraste : plaques franches de risée, zones de molle
			v = smoothstep(0.28, 0.78, v)
			img.set_pixel(x, y, Color(v, 0, 0))
	tex = ImageTexture.create_from_image(img)

## Décalage du motif : les risées avancent à la vitesse du vent.
func offset() -> Vector2:
	return Settings.wind_to_dir() * Settings.wind_ms() * 0.85 * t

func gust01(x: float, z: float) -> float:
	var p := (Vector2(x, z) - offset()) / TILE
	var u := fposmod(p.x, 1.0) * RES
	var v := fposmod(p.y, 1.0) * RES
	var i := int(u) % RES
	var j := int(v) % RES
	var i1 := (i + 1) % RES
	var j1 := (j + 1) % RES
	var fu := u - floorf(u)
	var fv := v - floorf(v)
	var a := img.get_pixel(i, j).r
	var b := img.get_pixel(i1, j).r
	var c := img.get_pixel(i, j1).r
	var d := img.get_pixel(i1, j1).r
	return lerpf(lerpf(a, b, fu), lerpf(c, d, fu), fv)

## Facteur de vent local par rapport au vent moyen (molle < 1 < risée).
func gust_factor(x: float, z: float) -> float:
	return _gust_k(gust01(x, z))

## Risée pleine, molle adoucie : le vent baisse un peu dans une molle (au plus ~12 %),
## mais ne tombe jamais au point de s'arrêter (remi : les trous de vent sont pénibles).
static func _gust_k(g: float) -> float:
	var d := g * 2.0 - 1.0
	if d < 0.0:
		d *= 0.45
	return 1.0 + Settings.gust_pct / 100.0 * d

func shelter(x: float, z: float, dir: Vector2) -> float:
	if terrain == null:
		return 1.0
	var s := 0.0
	for dist: float in [35.0, 80.0, 160.0, 280.0]:
		var p := Vector2(x, z) - dir * dist
		var h := terrain.height_fast(p.x, p.y)
		if h > 1.0:
			s = maxf(s, clampf(h / dist * 2.6, 0.0, 0.3))
	return 1.0 - s

## Vitesse du vent (m/s) au point, direction vers laquelle il souffle.
func at(x: float, z: float) -> Vector2:
	var g := gust01(x, z)
	var dir := Settings.wind_to_dir().rotated((g - 0.5) * 0.22)
	var speed := Settings.wind_ms() * _gust_k(g)
	return dir * speed * shelter(x, z, dir)
