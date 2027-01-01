class_name SkyEnv
extends Node3D
const CLOUD_DRIFT_K := 0.00004   # vitesse des nuages par m/s de vent (avant : 0.0004)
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
const TEX_CARTE := preload("res://assets/textures/sky/carte_nuages.png")   # tools/carte_nuages.py
const SH_SKY_HQ := preload("res://shaders/sky_hq.gdshader")
const CloudShadow := preload("res://scripts/world/cloud_shadow.gd")
const ReliefLight := preload("res://scripts/world/relief_light.gd")
const Contrails := preload("res://scripts/world/contrails.gd")
## Réglages de couleur et de lumière PAR MAP (scripts/world/map_look.gd) : neutres par défaut
const MapLook := preload("res://scripts/world/map_look.gd")
var _look: Dictionary = MapLook.DEFAULT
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
	sky_mat.set_shader_parameter("cloud_noise", TEX_CARTE)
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
	env.volumetric_fog_length = 220.0   # réglable : Settings.q.volfog_dist (apply_settings)
	env.volumetric_fog_anisotropy = 0.6
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.4
	world_env = WorldEnvironment.new()
	world_env.environment = env
	cam_attr = CameraAttributesPractical.new()
	cam_attr.auto_exposure_scale = AE_LUM
	cam_attr.auto_exposure_speed = 0.4   # 22 déc. : plus lent, l'exposition ne pompe plus quand on tourne vers le soleil
	# sensibilités en « ISO » : luminance bornée = sensibilité x 12,5 / 100 / exposure_sensitivity (100)
	cam_attr.auto_exposure_min_sensitivity = AE_LUM / AE_RANGE * 800.0
	cam_attr.auto_exposure_max_sensitivity = AE_LUM * AE_RANGE * 800.0
	cam_attr.auto_exposure_enabled = false
	world_env.camera_attributes = cam_attr
	add_child(world_env)
	# ombres des nuages sur la mer et la terre + hauteur de la couche selon la météo
	add_child(CloudShadow.new(self))
	# ombres longues des falaises, des arbres et des maisons
	add_child(ReliefLight.new(self))
	add_child(Contrails.new(self))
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
	{"name": "Lever du soleil", "el": 4.0, "az": 100.0, "sun": Color(1.0, 0.68, 0.38), "e": 0.95,
		"zen": Color(0.18, 0.34, 0.62), "hor": Color(0.96, 0.76, 0.5), "glow": Color(0.95, 0.5, 0.12),
		"cl": Color(1.0, 0.8, 0.5), "cs": Color(0.36, 0.33, 0.32), "amb": 0.62, "exp": 1.12},
	{"name": "Matin", "el": 20.0, "az": 125.0, "sun": Color(1.0, 0.88, 0.74), "e": 0.95,
		"zen": Color(0.3, 0.46, 0.7), "hor": Color(0.76, 0.8, 0.84), "glow": Color(0.25, 0.14, 0.06),
		"cl": Color(1.0, 0.95, 0.9), "cs": Color(0.5, 0.54, 0.64), "amb": 0.9, "exp": 1.02},
	{"name": "Midi", "el": 58.0, "az": 185.0, "sun": Color(1.0, 0.97, 0.93), "e": 1.08,
		"zen": Color(0.24, 0.44, 0.72), "hor": Color(0.7, 0.78, 0.84), "glow": Color(0, 0, 0),
		"cl": Color(1.0, 1.0, 0.98), "cs": Color(0.55, 0.6, 0.68), "amb": 1.05, "exp": 0.96},
	{"name": "Coucher du soleil", "el": 4.5, "az": 250.0, "sun": Color(1.0, 0.7, 0.3), "e": 1.05,
		"zen": Color(0.12, 0.32, 0.66), "hor": Color(0.98, 0.72, 0.34), "glow": Color(1.0, 0.52, 0.06),
		"cl": Color(1.0, 0.78, 0.38), "cs": Color(0.36, 0.31, 0.28), "amb": 0.6, "exp": 1.12},
	{"name": "Heure bleue", "el": -3.0, "az": 262.0, "sun": Color(0.95, 0.5, 0.35), "e": 0.18,
		"zen": Color(0.09, 0.14, 0.3), "hor": Color(0.46, 0.46, 0.54), "glow": Color(0.55, 0.28, 0.12),
		"cl": Color(0.95, 0.62, 0.45), "cs": Color(0.2, 0.2, 0.28), "amb": 0.5, "exp": 1.45},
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
			_saved_mo = _mo_joueur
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

## Ambiance imposée par un mode de jeu (Disciplines.ENV, clé « ambiance ») ; vide : la lumière du joueur.
## mo : clés de MOMENTS remplacées (soleil, ciel, nuages) ; zen / hor / below / cl / cs : couleurs que
## prend le ciel quand il se charge ; brume : couleur de la brume, brume_k : sa part ; amb : lumière du
## ciel sur les objets ; charge : part gardée du look de gros temps (0..1) ; sat : saturation.
var ambiance: Dictionary = {}
var _amb_tod := -1.0
var _mo_joueur: Dictionary = MOMENTS[0]

func set_ambiance(a: Dictionary) -> void:
	if a.is_empty() and ambiance.is_empty():
		return
	ambiance = a
	_amb_tod = _saved_tod if menu_mood else _tod
	_set_mo_now(_mo_joueur)

## Hors de l'accueil, et tant que le joueur n'a pas choisi une autre heure (mode photo).
func _amb_on() -> bool:
	return not ambiance.is_empty() and not menu_mood and is_equal_approx(_tod, _amb_tod)

func _set_mo_now(m: Dictionary) -> void:
	_mo_joueur = m
	mo = m
	if _amb_on():
		mo = m.duplicate()
		mo.merge(ambiance.get("mo", {}), true)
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

## Posés par Weather : beau temps 0..1 (le vent fort ne charge plus le ciel), et quantité de
## nuages choisie par le joueur (jamais relevée par le vent).
var fair := 0.0
var nuages_fixes := false
## Hauteur (m) des nuages bas donnée par la météo et la map, posée par CloudShadow (menu : « Auto »).
var base_auto := 480.0
## Applique tout de suite la hauteur des nuages (réglage changé, jeu en pause dans le menu).
func refresh_layer() -> void:
	var cs := get_node_or_null("CloudShadow")
	if cs != null:
		cs._apply_layer(false)
## Couche choisie par le joueur : opacités des nappes hautes (cirrus, altocumulus, voile),
## lues par CloudShadow ; couche_type pilote les nuages bas (uniform cloud_type), 0 = auto.
var couche_type := 0
var couche_haut := Vector3.ZERO
var couche_on := false

func _storm_look() -> float:
	return Settings.storm_look() * (1.0 - fair) * (float(ambiance.get("charge", 1.0)) if _amb_on() else 1.0)

func apply_weather(cover: float, p_dark: float, rain: float) -> void:
	_last_w = Vector3(cover, p_dark, rain)
	_look = MapLook.of(Terrain.map_id)
	if menu_mood:
		# accueil : ciel dégagé, quelques cumulus, pas de pluie
		cover = float(menu_dbg.get("cover", minf(cover, MENU_COVER)))
		p_dark = float(menu_dbg.get("dark", minf(p_dark, 0.04)))
		rain = float(menu_dbg.get("rain", 0.0))
	# 23 déc. : intensité de gros temps continue (15 -> 35 nds) : le ciel se charge même sans palier de météo
	var sk := 0.0 if menu_mood else _storm_look()
	if sk > 0.0 and not nuages_fixes:
		cover = maxf(cover, 0.95 * sk)
		p_dark = maxf(p_dark, 0.6 * sk)
	dark = p_dark
	# même par tempête le ciel reste lisible : on n'assombrit qu'aux trois quarts
	var d := p_dark * 0.72
	sky_mat.set_shader_parameter("cover", cover)
	sky_mat.set_shader_parameter("cloud_type", 0.0 if menu_mood else float(couche_type))
	# gros temps : mêmes gris qu'avant, assombris aux heures basses
	var lowk := clampf(float(mo.amb), 0.4, 1.0)
	var am: Dictionary = ambiance if _amb_on() else {}
	# gros temps (16 déc., photoréalisme) : comme sur une vraie photo de tempête, le ciel reste
	# plus clair que la mer à l'horizon (brume lumineuse), le zénith seul est plombé
	var zen: Color = mo.zen
	if not menu_mood:
		zen = zen.lerp(_bluer(zen), fair)   # beau temps : bleu plus franc
	var lk_: Dictionary = _look
	sky_mat.set_shader_parameter("zenith", zen.lerp((am.get("zen", Color(0.23, 0.25, 0.28)) as Color) * lowk, d) * (lk_.zen_mul as Color))
	var hor: Color = (mo.hor as Color) * (lk_.hor_mul as Color)
	if not menu_mood:
		# beau temps, soleil haut : horizon bleu clair et non gris (lever et coucher inchangés)
		hor = hor.lerp(_bluer(_bluer(hor)) * 1.04, fair * smoothstep(10.0, 24.0, float(mo.el)))
	var hz := hor.lerp((am.get("hor", Color(0.5, 0.52, 0.54)) as Color) * lowk, d)
	sky_mat.set_shader_parameter("horizon", hz)
	sky_mat.set_shader_parameter("clear_blue", 0.0 if menu_mood else fair * (1.0 - d))
	sky_mat.set_shader_parameter("below", (hor * Color(0.47, 0.54, 0.57)).lerp((am.get("below", Color(0.27, 0.29, 0.3)) as Color) * lowk, d))
	var cl: Color = mo.cl
	var cs: Color = mo.cs
	sky_mat.set_shader_parameter("cloud_lit", cl.lerp((am.get("cl", Color(0.5, 0.52, 0.55)) as Color) * lowk, d) * (lk_.cloud_lit_mul as Color))
	sky_mat.set_shader_parameter("cloud_shade", cs.lerp((am.get("cs", Color(0.19, 0.2, 0.22)) as Color) * lowk, d) * (lk_.cloud_shade_mul as Color))
	var gl: Color = mo.glow
	sky_mat.set_shader_parameter("sun_glow", gl * clampf(1.0 - d * 1.1, 0.0, 1.0) * float(lk_.sun_glow_k) * (1.0 - murk))
	sky_mat.set_shader_parameter("sun_vis", clampf(1.0 - d * 1.25, 0.0, 1.0) * (1.0 - murk))   # STORM : pas de disque de soleil
	sky_mat.set_shader_parameter("rain", rain)
	sky_mat.set_shader_parameter("storm_k", murk)   # STORM : plafond sculpté et lambeaux de nuages
	sky_mat.set_shader_parameter("cloud_speed", CLOUD_DRIFT_K * minf(Settings.wind_ms(), 20.0) * (1.0 + 0.3 * sk))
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
		# 1er janv. : 270 m perdait les lames suivantes dans le gris, 750 m était trop clair pour remi
		env.fog_depth_begin = lerpf(env.fog_depth_begin, 6.0, murk)
		env.fog_depth_end = lerpf(env.fog_depth_end, 580.0, murk)
		env.fog_depth_curve = lerpf(env.fog_depth_curve, 0.85, murk)
		env.fog_light_color = hz.lerp(Color(0.45, 0.47, 0.48) * lowk, murk * 0.4)
	# brume propre à la map (MapLook : porz_gwenn = perspective aérienne bleue, dakala = voile de poussière)
	if murk <= 0.0:
		var ft: float = float(lk_.fog_tint_k)
		if ft > 0.0:
			var tc: Color = lk_.fog_tint
			if bool(lk_.fog_tint_low):
				tc = tc * lowk
			env.fog_light_color = env.fog_light_color.lerp(tc, ft * clear)
		if float(lk_.fog_begin_max) >= 0.0:
			env.fog_depth_begin = minf(env.fog_depth_begin, float(lk_.fog_begin_max))
		if float(lk_.fog_end_max) >= 0.0:
			env.fog_depth_end = minf(env.fog_depth_end, float(lk_.fog_end_max))
		if float(lk_.fog_curve) >= 0.0:
			# fog_curve_set : valeur fixée (Dakala) ; sinon plafond (Port Gwen)
			if bool(lk_.fog_curve_set):
				env.fog_depth_curve = float(lk_.fog_curve)
			else:
				env.fog_depth_curve = minf(env.fog_depth_curve, float(lk_.fog_curve))
	if sk > 0.0:
		# brume d'eau dans l'air : visibilité réduite au loin (-35 % à 35 nds), brume plus grise
		env.fog_depth_begin *= lerpf(1.0, 0.6, sk)
		env.fog_depth_end *= lerpf(1.0, 0.65, sk)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.5, 0.53, 0.55) * lowk, 0.25 * sk)
	if am.has("brume"):
		env.fog_light_color = env.fog_light_color.lerp(am.brume, float(am.get("brume_k", 1.0)))
	env.fog_aerial_perspective = float(lk_.fog_aerial) if murk <= 0.0 else 0.5
	if float(lk_.vol_density) >= 0.0:
		env.volumetric_fog_density = float(lk_.vol_density)
	env.fog_sun_scatter = lerpf(0.0, 0.25, clear)
	_glow_base = lerpf(0.25, 0.38, clear)
	if menu_mood and not menu_dbg.is_empty():
		_glow_base *= float(menu_dbg.get("glow_k", 1.0))
	env.glow_intensity = _glow_base * float(Looks.cur().glow)

## Même teinte, plus saturée, sans changer la luminance (l'exposition ne bouge pas).
static func _bluer(c: Color) -> Color:
	var l := c.get_luminance()
	return Color(maxf(l + (c.r - l) * 1.5, 0.0), maxf(l + (c.g - l) * 1.5, 0.0), l + (c.b - l) * 1.5)

var _clear := 1.0
## Halo de base selon la météo, avant le multiplicateur du style d'image.
var _glow_base := 0.35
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
	# gros temps : la couche est trop épaisse, le soleil ne perce plus (percées gardées par temps variable)
	brk *= 1.0 - smoothstep(0.35, 0.7, dark)
	_break = brk
	var lit := clampf(clear + brk * 0.75, 0.0, 1.0)
	var lk_: Dictionary = _look
	# ciel couvert : peu de soleil direct, la lumière vient surtout du ciel (ambiance plus bas)
	sun.light_energy = lerpf(0.25, 1.7, pow(lit, 1.5)) * float(mo.e) * float(lk_.sun_k)
	var sc: Color = mo.sun
	sun.light_color = (Color(0.82, 0.86, 0.92) * sc.lerp(Color(1, 1, 1), 0.5)).lerp(sc, lit) * (lk_.sun_mul as Color)
	# ciel couvert : pas de traînée de soleil brûlée sur l'eau ni sur la voile
	sun.light_specular = lit * (1.0 - 0.97 * murk)
	sun.shadow_opacity = lerpf(0.25, 1.0, lit)
	# percée : disque du soleil moins voilé -> ombres plus nettes
	sun.light_angular_distance = lerpf(4.0, 0.6, lit)
	# soleil sous l'horizon (heure bleue) : pas d'ombres portées
	sun.shadow_enabled = Settings.get_q("shadows") and float(mo.el) > 0.5
	# l'ambiance monte quand le ciel se couvre (lumière diffuse) ; par beau temps c'est le contraste
	# soleil / ombre qui donne du relief
	env.ambient_light_energy = lerpf(2.0, 0.92, lit) * float(mo.amb) * float(lk_.amb_k)
	# Godot ignore ambient_light_energy et ambient_light_color quand sky_contribution vaut 1 :
	# on descend sous 1 par temps couvert, sinon l'ambiance ne compense pas la baisse du soleil
	env.ambient_light_sky_contribution = lerpf(0.3, 1.0, lit)
	env.ambient_light_color = Color(0.74, 0.78, 0.83)
	if _amb_on():
		env.ambient_light_color = ambiance.get("amb", env.ambient_light_color)
	# 26 déc. (tour photo) : soleil bas et ciel dégagé, le zénith bleu était la seule lumière des ombres ;
	# sable, rochers et herbe viraient au violet. On y mêle une lumière neutre (pas à l'accueil ni à l'heure bleue).
	var bas := 0.0 if menu_mood else smoothstep(-2.0, 2.0, float(mo.el)) * (1.0 - smoothstep(6.0, 20.0, float(mo.el))) * lit
	env.ambient_light_sky_contribution = lerpf(env.ambient_light_sky_contribution, 0.35, bas)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.66, 0.62, 0.6), bas)
	# style d'image du joueur (Looks) : tonemap, exposition, étalonnage et halo, sans passe en plus
	var lk: Dictionary = Looks.cur()
	env.tonemap_mode = int(lk.tm)
	env.tonemap_white = float(lk.tw)
	env.tonemap_exposure = lerpf(1.22, 1.0, lit) * float(mo.exp) * float(lk.exp) * float(lk_.exp_k)
	env.glow_intensity = _glow_base * float(lk.glow) * float(lk_.glow_k)
	env.adjustment_enabled = true
	# réglages d'image du joueur (Réglages > Graphismes > Image) : multiplient l'étalonnage météo,
	# ils ne le remplacent pas (actifs même en mode « sans effets »)
	env.adjustment_brightness = clampf(float(Settings.q.get("img_brightness", 1.0)), 0.5, 1.6) * float(lk.e_b) * float(lk_.bright)
	env.adjustment_contrast = lerpf(0.98, 1.06, clear) * clampf(float(Settings.q.get("img_contrast", 1.0)), 0.5, 1.6) * float(lk.e_c) * float(lk_.contrast)
	# gros temps : couleurs posées (voiles moins criardes), pas de sursaturation
	env.adjustment_saturation = lerpf(0.98, 1.02, clear) * clampf(float(Settings.q.get("img_saturation", 1.0)), 0.0, 1.8) * float(lk.e_s) * float(lk_.sat)
	# 23 déc. gros temps : lumière plus grise (jusqu'à -12 % de saturation à 35 nds)
	# 25 déc. (remi : trop contrasté et trop sombre) : plus de contraste ajouté, post.gdshader en met déjà
	if _amb_on():
		env.adjustment_saturation *= float(ambiance.get("sat", 1.0))
	var stk := _storm_look()
	if stk > 0.0:
		env.adjustment_saturation *= 1.0 - 0.12 * stk
		sun.light_color = sun.light_color.lerp(Color(0.84, 0.87, 0.92) * sun.light_color.v, 0.3 * stk)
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
	env.volumetric_fog_length = clampf(float(Settings.q.get("volfog_dist", 220.0)), 20.0, 220.0)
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
	# 22 dec. (remi : "les nuages vont beaucoup trop vite") : /10, vent plafonne a 20 m/s.
	# Derive = 0,53 x vent (10 m/s de vent -> ~5 m/s de nuage). Reglage : CLOUD_DRIFT_K en haut du fichier.
	# 23 déc. : un peu plus vite par gros temps (+30 % à 35 nds) en plus du vent
	sky_mat.set_shader_parameter("cloud_speed", CLOUD_DRIFT_K * minf(Settings.wind_ms(), 20.0) * (1.0 + 0.3 * Settings.storm_look()))
	_apply_light()
