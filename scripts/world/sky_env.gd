class_name SkyEnv
extends Node3D
## Soleil d'après-midi breton, ciel et brume, réglages d'environnement (tous désactivables).

var env: Environment
var world_env: WorldEnvironment
## Exposition automatique (photoréalisme, 16 déc.) : l'oeil s'adapte un peu (contre-jour,
## tempête, heure bleue). Plage volontairement étroite : la luminance moyenne mesurée est
## bornée à AE_LUM x [1/AE_RANGE, AE_RANGE], donc l'image ne dérive jamais de plus de ±AE_RANGE.
## AE_LUM = luminance moyenne d'une scène « normale » (étalonnée sur des rendus du conteneur).
var cam_attr: CameraAttributesPractical
const AE_LUM := 0.32
const AE_RANGE := 1.25
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial

const SH_SKY := preload("res://shaders/sky.gdshader")
const SH_SKY_HQ := preload("res://shaders/sky_hq.gdshader")
const CloudShadow := preload("res://scripts/world/cloud_shadow.gd")
var _hq := false

## Bruit 3D périodique pour les nuages (forme ou érosion). Généré une fois au chargement.
static func _noise3d(size: int, kind: int, seed_: int, freq: float, octaves: int) -> NoiseTexture3D:
	var n := FastNoiseLite.new()
	n.noise_type = kind as FastNoiseLite.NoiseType
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	if kind == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
	var t := NoiseTexture3D.new()
	t.width = size
	t.height = size
	t.depth = size
	t.seamless = true
	t.normalize = true
	if kind == FastNoiseLite.TYPE_CELLULAR:
		t.invert = true   # boules (1 au centre des cellules) plutôt que creux
	t.noise = n
	return t

func build() -> void:
	sun = DirectionalLight3D.new()
	# soleil au sud-ouest, 36° au-dessus de l'horizon : contre-jour quand on regarde la plage
	sun.rotation_degrees = Vector3(-27.0, 215.0, 0.0)
	# ciel de traîne breton : soleil voilé, lumière froide
	sun.light_color = Color(0.94, 0.95, 0.96)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	# 2 cascades : la 1re (12 m autour de la caméra, atlas 4096) donne une ombre nette au
	# planchiste et à son matériel ; la 2e couvre le décor proche. Le terrain ne projette
	# plus d'ombre (perf), donc un grand atlas coûte peu.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_split_1 = 0.2
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.light_angular_distance = 0.6
	add_child(sun)

	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SH_SKY
	_hq = false
	sky_mat.set_shader_parameter("cloud_shape", _noise3d(64, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 7, 1.0 / 18.0, 4))
	sky_mat.set_shader_parameter("cloud_detail", _noise3d(32, FastNoiseLite.TYPE_CELLULAR, 11, 1.0 / 7.0, 2))
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.008
	n.fractal_octaves = 5
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = n
	sky_mat.set_shader_parameter("cloud_noise", nt)
	sky_mat.set_shader_parameter("zenith", Color(0.33, 0.42, 0.52))
	sky_mat.set_shader_parameter("horizon", Color(0.64, 0.68, 0.71))
	sky_mat.set_shader_parameter("below", Color(0.3, 0.35, 0.38))
	sky_mat.set_shader_parameter("cloud_lit", Color(0.84, 0.86, 0.88))
	sky_mat.set_shader_parameter("cloud_shade", Color(0.36, 0.4, 0.45))
	sky_mat.set_shader_parameter("cover", 0.74)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_sky_res = sky

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	# halo doux : seulement les niveaux larges (pas de petit halo dur autour des hautes
	# lumières), seuil haut et montée progressive -> la lumière bave, elle ne « crame » pas
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.35
	env.glow_hdr_scale = 1.4
	env.glow_hdr_luminance_cap = 4.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7:
		env.set_glow_level(i, [0.0, 0.0, 0.5, 0.8, 1.0, 0.7, 0.0][i])
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.6, 0.65, 0.68)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.15
	env.fog_density = 1.0
	env.fog_depth_begin = 220.0
	env.fog_depth_end = 2400.0
	env.fog_depth_curve = 1.6
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.2
	env.volumetric_fog_density = 0.0025
	env.volumetric_fog_albedo = Color(0.85, 0.9, 0.95)
	env.volumetric_fog_length = 220.0
	env.volumetric_fog_anisotropy = 0.6
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.4
	world_env = WorldEnvironment.new()
	world_env.environment = env
	cam_attr = CameraAttributesPractical.new()
	cam_attr.auto_exposure_scale = AE_LUM
	cam_attr.auto_exposure_speed = 0.9
	# sensibilités en « ISO » : luminance bornée = sensibilité x 12,5 / 100 / exposure_sensitivity (100)
	cam_attr.auto_exposure_min_sensitivity = AE_LUM / AE_RANGE * 800.0
	cam_attr.auto_exposure_max_sensitivity = AE_LUM * AE_RANGE * 800.0
	cam_attr.auto_exposure_enabled = false
	world_env.camera_attributes = cam_attr
	add_child(world_env)
	# ombres des nuages sur la mer et la terre + hauteur de la couche selon la météo
	add_child(CloudShadow.new(self))
	apply_settings()
	set_moment(int(Settings.get("moment")) if Settings.get("moment") != null else 0)

## Lumière et ciel selon la météo : cover 0..1 (nuages), dark 0..1 (ciel bas et sombre), rain 0..1.
## Beau temps : soleil franc et chaud, ombres nettes, ciel bleu pâle et cumulus blancs.
## Gros temps : soleil caché, lumière plate et froide, ciel ardoise, horizon bouché par la pluie.
## Moments de la journée (Settings.moment), indépendants de la map : position du soleil,
## couleur de la lumière, teintes du ciel et des nuages. 0 = après-midi (réglage historique).
## el/az : hauteur et azimut du soleil (degrés) ; sun : couleur ; e : énergie relative ;
## zen/hor : zénith et horizon par beau temps ; glow : lueur de l'horizon côté soleil ;
## cl/cs : nuages éclairés / ombre ; amb : lumière d'ambiance ; exp : exposition.
const MOMENTS := [
	{"name": "Après-midi", "el": 27.0, "az": 215.0, "sun": Color(1.0, 0.92, 0.8), "e": 1.0,
		"zen": Color(0.3, 0.47, 0.68), "hor": Color(0.72, 0.78, 0.82), "glow": Color(0, 0, 0),
		"cl": Color(1.0, 0.98, 0.95), "cs": Color(0.52, 0.57, 0.65), "amb": 1.0, "exp": 1.0},
	{"name": "Lever du soleil", "el": 4.0, "az": 100.0, "sun": Color(1.0, 0.6, 0.36), "e": 0.95,
		"zen": Color(0.24, 0.33, 0.52), "hor": Color(0.92, 0.7, 0.6), "glow": Color(0.9, 0.42, 0.22),
		"cl": Color(1.0, 0.72, 0.6), "cs": Color(0.36, 0.35, 0.46), "amb": 0.62, "exp": 1.12},
	{"name": "Matin", "el": 20.0, "az": 125.0, "sun": Color(1.0, 0.88, 0.74), "e": 0.95,
		"zen": Color(0.3, 0.46, 0.7), "hor": Color(0.76, 0.8, 0.84), "glow": Color(0.25, 0.14, 0.06),
		"cl": Color(1.0, 0.95, 0.9), "cs": Color(0.5, 0.54, 0.64), "amb": 0.9, "exp": 1.02},
	{"name": "Midi", "el": 58.0, "az": 185.0, "sun": Color(1.0, 0.97, 0.93), "e": 1.08,
		"zen": Color(0.24, 0.44, 0.72), "hor": Color(0.7, 0.78, 0.84), "glow": Color(0, 0, 0),
		"cl": Color(1.0, 1.0, 0.98), "cs": Color(0.55, 0.6, 0.68), "amb": 1.05, "exp": 0.96},
	{"name": "Coucher du soleil", "el": 4.5, "az": 250.0, "sun": Color(1.0, 0.52, 0.26), "e": 1.05,
		"zen": Color(0.2, 0.3, 0.52), "hor": Color(0.95, 0.66, 0.48), "glow": Color(1.0, 0.42, 0.16),
		"cl": Color(1.0, 0.7, 0.55), "cs": Color(0.42, 0.32, 0.4), "amb": 0.6, "exp": 1.12},
	{"name": "Heure bleue", "el": -3.0, "az": 262.0, "sun": Color(0.95, 0.45, 0.4), "e": 0.18,
		"zen": Color(0.09, 0.14, 0.3), "hor": Color(0.48, 0.44, 0.56), "glow": Color(0.55, 0.24, 0.16),
		"cl": Color(0.95, 0.55, 0.55), "cs": Color(0.2, 0.2, 0.3), "amb": 0.5, "exp": 1.45},
]
var mo: Dictionary = MOMENTS[0]

## Accueil (remi 17 déc. : "toujours aussi triste, mets de la couleur, soleil en contre-jour") :
## soleil bas, doré, face à la caméra (donc derrière le planchiste), ciel bleu, quelques cumulus.
## set_menu_mood(true, az) pose l'ambiance ; false rend exactement le moment d'avant.
const MENU_COVER := 0.32
const MENU_MO := {"name": "Accueil", "el": 5.5, "az": 0.0, "sun": Color(1.0, 0.86, 0.68), "e": 1.5,
	"zen": Color(0.1, 0.26, 0.62), "hor": Color(0.5, 0.7, 0.9), "glow": Color(0.6, 0.32, 0.08),
	"cl": Color(1.0, 0.94, 0.86), "cs": Color(0.46, 0.52, 0.68), "amb": 1.05, "exp": 1.0}
var menu_mood := false
var _saved_mo: Dictionary = {}
var _saved_tod := 16.0
## Retouches de l'accueil par le debug (scripts/ui/home_debug.gd), seulement les clés modifiées :
## tod (heure, absent = ciel de l'accueil), az / el (soleil, degrés), cover, dark, rain (météo),
## sun_k, amb_k, exp_k, bright_k, contrast_k, sat_k, glow_k (multiplicateurs de lumière et d'image).
var menu_dbg: Dictionary = {}

## Pose les retouches de l'accueil et réapplique le ciel (sans effet hors de l'accueil).
func set_menu_debug(d: Dictionary) -> void:
	menu_dbg = d
	if not menu_mood:
		return
	var m: Dictionary
	if d.has("tod"):
		m = mo_at(float(d["tod"]))
	else:
		m = MENU_MO.duplicate()
	if d.has("az"):
		m["az"] = float(d["az"])
	if d.has("el"):
		m["el"] = float(d["el"])
	_set_mo_now(m)

## Moment de la journée à l'heure h (même courbe que set_time_of_day), sans l'appliquer.
func mo_at(h: float) -> Dictionary:
	h = clampf(h, 5.5, 21.5)
	var k := 0
	while k < DAY.size() - 2 and h > float(DAY[k + 1][0]):
		k += 1
	var h0: float = DAY[k][0]
	var h1: float = DAY[k + 1][0]
	var a: Dictionary = MOMENTS[DAY[k][1]].duplicate()
	var b: Dictionary = MOMENTS[DAY[k + 1][1]]
	if k == 0:
		a["az"] = 85.0
	var t := clampf((h - h0) / maxf(h1 - h0, 0.01), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var m := {}
	for key in a:
		if key == "name":
			m[key] = a[key] if t < 0.5 else b[key]
		elif a[key] is Color:
			m[key] = (a[key] as Color).lerp(b[key], t)
		else:
			m[key] = lerpf(float(a[key]), float(b[key]), t)
	return m

## az_deg : azimut du soleil (comme rotation_degrees.y du soleil) ; el_deg : hauteur au-dessus de l'horizon.
func set_menu_mood(on: bool, az_deg := 0.0, el_deg := 5.5) -> void:
	if on:
		if not menu_mood:
			_saved_mo = mo
			_saved_tod = _tod
		menu_mood = true
		var m := MENU_MO.duplicate()
		m["az"] = az_deg
		m["el"] = el_deg
		mo = m
		_set_mo_now(m)
	elif menu_mood:
		menu_mood = false
		menu_dbg = {}
		_tod = _saved_tod
		_set_mo_now(_saved_mo)

## Heure de chaque moment de MOMENTS (pour l'heure continue du mode photo).
const MOMENT_H := [16.0, 6.5, 9.0, 13.0, 20.0, 21.5]
## Courbe de la journée : heure -> indice dans MOMENTS (5,5 h = heure bleue du matin).
const DAY := [[5.5, 5], [6.5, 1], [9.0, 2], [13.0, 3], [16.0, 0], [20.0, 4], [21.5, 5]]
var _tod := 16.0

## Change le moment de la journée (indice dans MOMENTS) : soleil, ciel, nuages, lumière.
func set_moment(i: int) -> void:
	i = clampi(i, 0, MOMENTS.size() - 1)
	_tod = MOMENT_H[i]
	_apply_mo(MOMENTS[i])

## Heure continue (5,5 à 21,5 h), appliquée d'un coup sans transition : soleil, couleur,
## ciel, nuages, brume, lumière (et la mer à l'image suivante, via Ocean.update_rig_reflect).
## Avant 6,5 h, heure bleue du matin (soleil à l'est sous l'horizon).
func set_time_of_day(h: float) -> void:
	h = clampf(h, 5.5, 21.5)
	_tod = h
	var k := 0
	while k < DAY.size() - 2 and h > float(DAY[k + 1][0]):
		k += 1
	var h0: float = DAY[k][0]
	var h1: float = DAY[k + 1][0]
	var a: Dictionary = MOMENTS[DAY[k][1]].duplicate()
	var b: Dictionary = MOMENTS[DAY[k + 1][1]]
	if k == 0:
		a["az"] = 85.0   # heure bleue du matin : soleil à l'est
	var t := clampf((h - h0) / maxf(h1 - h0, 0.01), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var m := {}
	for key in a:
		if key == "name":
			m[key] = a[key] if t < 0.5 else b[key]
		elif a[key] is Color:
			m[key] = (a[key] as Color).lerp(b[key], t)
		else:
			m[key] = lerpf(float(a[key]), float(b[key]), t)
	_apply_mo(m)

func get_time_of_day() -> float:
	return _tod

func _apply_mo(m: Dictionary) -> void:
	if menu_mood:
		# pendant l'accueil le moment choisi est seulement mémorisé (rendu en quittant l'accueil)
		_saved_mo = m
		_saved_tod = _tod
		return
	_set_mo_now(m)

func _set_mo_now(m: Dictionary) -> void:
	mo = m
	if sun != null:
		sun.rotation_degrees = Vector3(-float(mo.el), float(mo.az), 0.0)
	apply_weather(_last_w.x, _last_w.y, _last_w.z)
	boost_radiance(1.5)

var _sky_res: Sky
var _rt_left := 0.0

## Reflets et lumière d'ambiance du ciel : le mode INCRÉMENTAL les met à jour par morceaux, sur
## plusieurs secondes (la mer gardait l'ancien ciel). Après un changement d'heure ou de météo
## on passe en temps réel quelques secondes, puis on revient.
func boost_radiance(secs: float) -> void:
	if _sky_res == null:
		return
	_rt_left = maxf(_rt_left, secs)
	_sky_res.process_mode = Sky.PROCESS_MODE_REALTIME

var dark := 0.3
var mist := 0.0   # brume en plus (STORM CHALLENGE) : 0..1, rapproche fortement le brouillard
var _last_w := Vector3(0.5, 0.3, 0.0)
## STORM : brouillard très épais par-dessus mist (0..1).
var murk := 0.0
func set_murk(m: float) -> void:
	murk = m
	apply_weather(_last_w.x, _last_w.y, _last_w.z)

func set_mist(m: float) -> void:
	mist = m
	apply_weather(_last_w.x, _last_w.y, _last_w.z)

func apply_weather(cover: float, p_dark: float, rain: float) -> void:
	_last_w = Vector3(cover, p_dark, rain)
	if menu_mood:
		# accueil : ciel dégagé, quelques cumulus, pas de pluie
		cover = float(menu_dbg.get("cover", minf(cover, MENU_COVER)))
		p_dark = float(menu_dbg.get("dark", minf(p_dark, 0.04)))
		rain = float(menu_dbg.get("rain", 0.0))
	dark = p_dark
	# même par tempête le ciel reste lisible : on n'assombrit qu'aux trois quarts
	var d := p_dark * 0.72
	sky_mat.set_shader_parameter("cover", cover)
	# gros temps : mêmes gris qu'avant, assombris aux heures basses
	var lowk := clampf(float(mo.amb), 0.4, 1.0)
	# gros temps (16 déc., photoréalisme) : comme sur une vraie photo de tempête, le ciel reste
	# plus clair que la mer à l'horizon (brume lumineuse), le zénith seul est plombé
	var zen: Color = mo.zen
	sky_mat.set_shader_parameter("zenith", zen.lerp(Color(0.23, 0.25, 0.28) * lowk, d))
	var hor: Color = mo.hor
	var hz := hor.lerp(Color(0.5, 0.52, 0.54) * lowk, d)
	sky_mat.set_shader_parameter("horizon", hz)
	sky_mat.set_shader_parameter("below", (hor * Color(0.47, 0.54, 0.57)).lerp(Color(0.27, 0.29, 0.3) * lowk, d))
	var cl: Color = mo.cl
	var cs: Color = mo.cs
	sky_mat.set_shader_parameter("cloud_lit", cl.lerp(Color(0.5, 0.52, 0.55) * lowk, d))
	sky_mat.set_shader_parameter("cloud_shade", cs.lerp(Color(0.19, 0.2, 0.22) * lowk, d))
	var gl: Color = mo.glow
	sky_mat.set_shader_parameter("sun_glow", gl * clampf(1.0 - d * 1.1, 0.0, 1.0))
	sky_mat.set_shader_parameter("sun_vis", clampf(1.0 - d * 1.25, 0.0, 1.0))
	sky_mat.set_shader_parameter("rain", rain)
	var clear := clampf(1.0 - d * 1.25, 0.0, 1.0)
	_clear = clear
	_apply_light()
	env.fog_light_color = hz
	# perspective aérienne un peu plus présente par beau temps (la côte lointaine pâlit)
	env.fog_depth_begin = lerpf(lerpf(170.0, 25.0, rain), 8.0, mist)
	env.fog_depth_end = lerpf(lerpf(lerpf(3200.0, 1500.0, d), 420.0, rain), 230.0, mist)
	env.fog_depth_curve = lerpf(1.6, 0.9, mist)
	if murk > 0.0:
		# STORM : brouillard de pluie et d'embruns, on ne voit plus la côte au loin
		env.fog_depth_begin = lerpf(env.fog_depth_begin, 12.0, murk)
		env.fog_depth_end = lerpf(env.fog_depth_end, 420.0, murk)
		env.fog_depth_curve = lerpf(env.fog_depth_curve, 1.0, murk)
		env.fog_light_color = hz.lerp(Color(0.45, 0.47, 0.48) * lowk, murk * 0.4)
	if Terrain.is_porz() and murk <= 0.0:
		# Porz Gwenn : perspective aérienne, les îles lointaines bleuissent et pâlissent
		env.fog_light_color = env.fog_light_color.lerp(Color(0.6, 0.7, 0.82), 0.4 * clear)
		env.fog_depth_begin = minf(env.fog_depth_begin, 140.0)
		env.fog_depth_end = minf(env.fog_depth_end, 3000.0)
		env.fog_depth_curve = minf(env.fog_depth_curve, 1.3)
		env.fog_aerial_perspective = 0.6
	elif Terrain.is_dakala() and murk <= 0.0:
		# Dakala (19 déc., remi : le lointain était bizarre) : voile de poussière chaud qui
		# monte progressivement, au lieu d'un brouillard de ciel et d'un volume qui s'arrête net
		env.fog_light_color = env.fog_light_color.lerp(Color(0.78, 0.72, 0.62) * lowk, 0.35 * clear)
		env.fog_depth_begin = minf(env.fog_depth_begin, 120.0)
		env.fog_depth_end = minf(env.fog_depth_end, 4200.0)
		env.fog_depth_curve = 1.25
		env.fog_aerial_perspective = 0.55
	else:
		env.fog_aerial_perspective = 0.5
	if Terrain.is_dakala():
		env.volumetric_fog_density = 0.0006   # le volume (220 m) dessinait une frontière visible au loin
	env.fog_sun_scatter = lerpf(0.0, 0.25, clear)
	env.glow_intensity = lerpf(0.25, 0.38, clear)
	if menu_mood and not menu_dbg.is_empty():
		env.glow_intensity *= float(menu_dbg.get("glow_k", 1.0))

var _clear := 1.0
var _light_t := 0.0
## Force de la percée de soleil en cours (0..1), lue par la mer et le post.
var _break := 0.0
func sun_break() -> float:
	return _break

func _process(delta: float) -> void:
	if _rt_left > 0.0:
		_rt_left -= delta
		if _rt_left <= 0.0 and _sky_res != null:
			_sky_res.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	# lumière seulement (pas de recalcul du ciel) : percées lentes par temps couvert
	if _clear < 0.98:
		_light_t += delta
		_apply_light()

func _apply_light() -> void:
	if sun == null or env == null:
		return
	var clear := _clear
	var tt := _light_t
	# percées : par temps couvert, le soleil perce de temps en temps (lumière plus franche,
	# reflets sur l'eau, ombres) ; jamais une lumière totalement plate
	# 16 déc. : percées plus franches (le soleil « troue » vraiment la couche : lumière plus
	# forte, plus chaude, ombres nettes) et un peu plus fréquentes
	var brk := smoothstep(0.3, 0.8, 0.5 + 0.5 * sin(tt * 0.045) * sin(tt * 0.029 + 1.3)) * (1.0 - clear)
	if not Settings.fx():
		brk = 0.0   # sans effets : pas de percées de soleil
	_break = brk
	var lit := clampf(clear + brk * 0.75, 0.0, 1.0)
	sun.light_energy = lerpf(0.95, 1.7, pow(lit, 0.8)) * float(mo.e)
	var sc: Color = mo.sun
	sun.light_color = (Color(0.82, 0.86, 0.92) * sc.lerp(Color(1, 1, 1), 0.5)).lerp(sc, lit)
	sun.shadow_opacity = lerpf(0.6, 1.0, lit)
	# percée : disque du soleil moins voilé -> ombres plus nettes
	sun.light_angular_distance = lerpf(1.4, 0.6, lit)
	# soleil sous l'horizon (heure bleue) : pas d'ombres portées
	sun.shadow_enabled = Settings.get_q("shadows") and float(mo.el) > 0.5
	# moins de lumière d'ambiance : c'est le contraste soleil / ombre qui donne du relief
	env.ambient_light_energy = lerpf(0.72, 0.92, lit) * float(mo.amb)
	env.tonemap_exposure = lerpf(1.22, 1.0, lit) * float(mo.exp)
	env.adjustment_enabled = true
	# réglages d'image du joueur (Réglages > Graphismes > Image) : multiplient l'étalonnage météo,
	# ils ne le remplacent pas (actifs même en mode « sans effets »)
	env.adjustment_brightness = clampf(float(Settings.q.get("img_brightness", 1.0)), 0.5, 1.6)
	env.adjustment_contrast = lerpf(1.14, 1.06, clear) * clampf(float(Settings.q.get("img_contrast", 1.0)), 0.5, 1.6)
	# gros temps : couleurs posées (voiles moins criardes), pas de sursaturation
	env.adjustment_saturation = lerpf(0.98, 1.02, clear) * clampf(float(Settings.q.get("img_saturation", 1.0)), 0.0, 1.8)
	if menu_mood and not menu_dbg.is_empty():
		# debug de l'accueil : multiplicateurs par-dessus l'étalonnage
		sun.light_energy *= float(menu_dbg.get("sun_k", 1.0))
		env.ambient_light_energy *= float(menu_dbg.get("amb_k", 1.0))
		env.tonemap_exposure *= float(menu_dbg.get("exp_k", 1.0))
		env.adjustment_brightness *= float(menu_dbg.get("bright_k", 1.0))
		env.adjustment_contrast *= float(menu_dbg.get("contrast_k", 1.0))
		env.adjustment_saturation *= float(menu_dbg.get("sat_k", 1.0))

func sun_dir() -> Vector3:
	return -sun.global_transform.basis.z

func apply_settings() -> void:
	if sun != null and env != null:
		_apply_light()   # reprend luminosité / contraste / saturation du joueur
	sun.shadow_enabled = Settings.get_q("shadows") and float(mo.el) > 0.5
	env.fog_enabled = Settings.get_q("fog")
	env.volumetric_fog_enabled = Settings.get_q("volumetric_fog")
	env.ssao_enabled = Settings.get_q("ssao")
	env.glow_enabled = Settings.get_q("glow")
	if cam_attr != null:
		cam_attr.auto_exposure_enabled = bool(Settings.qv("auto_exposure", true))
	sky_mat.set_shader_parameter("clouds_on", 1.0 if Settings.get_q("clouds") else 0.0)
	# nuages haute qualité : passe à mi-résolution et plus de pas (sinon quart de résolution)
	var hq: bool = Settings.qv("clouds_hq", false)
	if hq != _hq:
		_hq = hq
		var keep := {}
		for u in sky_mat.shader.get_shader_uniform_list():
			keep[u.name] = sky_mat.get_shader_parameter(u.name)
		sky_mat.shader = SH_SKY_HQ if hq else SH_SKY
		for k in keep:
			sky_mat.set_shader_parameter(k, keep[k])
	sky_mat.set_shader_parameter("cloud_steps", 80 if hq else 64)
	sky_mat.set_shader_parameter("wind_dir", Settings.wind_to_dir())
	sky_mat.set_shader_parameter("cloud_speed", 0.0004 * Settings.wind_ms())
	_apply_light()
