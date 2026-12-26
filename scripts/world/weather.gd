class_name Weather
extends Node3D
## Météo par niveaux, de la pétole à la tempête (échelle de Beaufort, mots de planchiste).
## Chaque niveau fixe le vent, les rafales, la houle, la couverture nuageuse, la lumière et la pluie.
## En « évolutive », le temps suit des règles simples de météo bretonne :
## - le niveau dérive lentement d'un cran autour de celui choisi (toutes les 3 à 6 min) ;
## - à partir du temps moyen, des grains passent : le ciel se ferme et s'assombrit, le vent forcit
##   d'un tiers avec des rafales plus fortes, la pluie tombe, puis tout se dégage derrière ;
## - plus il y a de vent, plus le ciel est couvert, sombre et bouché, plus la mer est formée.
## Effets : pluie autour de la caméra, gouttes sur l'objectif (LensRain), filets de vent.

const LEVELS := [
	{"name": "Pétole", "bf": "0-1", "kts": 3.0, "gust": 35.0, "swell": 0.3, "cover": 0.1, "dark": 0.0, "rain": 0.0},
	{"name": "Temps calme", "bf": "2", "kts": 6.0, "gust": 34.0, "swell": 0.4, "cover": 0.2, "dark": 0.0, "rain": 0.0},
	{"name": "Petit temps", "bf": "3", "kts": 9.5, "gust": 33.0, "swell": 0.6, "cover": 0.25, "dark": 0.0, "rain": 0.0},
	{"name": "Temps moyen", "bf": "4", "kts": 13.5, "gust": 30.0, "swell": 0.8, "cover": 0.32, "dark": 0.04, "rain": 0.0},
	{"name": "Brise", "bf": "5", "kts": 18.0, "gust": 25.0, "swell": 1.1, "cover": 0.42, "dark": 0.1, "rain": 0.0},
	{"name": "Forte brise", "bf": "6", "kts": 24.0, "gust": 28.0, "swell": 1.6, "cover": 0.55, "dark": 0.25, "rain": 0.0},
	{"name": "Grand frais", "bf": "7", "kts": 30.0, "gust": 30.0, "swell": 2.2, "cover": 0.75, "dark": 0.5, "rain": 0.3},
	{"name": "Coup de vent", "bf": "8-9", "kts": 38.0, "gust": 32.0, "swell": 3.0, "cover": 0.92, "dark": 0.75, "rain": 0.55},
	{"name": "Tempête", "bf": "10+", "kts": 50.0, "gust": 35.0, "swell": 4.2, "cover": 1.0, "dark": 0.9, "rain": 0.85},
]

## Part du ciel couverte (0..1) -> couverture des shaders (cover). Points relevés sur des rendus :
## sous 0 plus un seul nuage, 0,4 = un quart du ciel, 0,7 = trois quarts, 0,9 = couvert.
const COVER_PTS := [[0.0, -0.9], [0.05, 0.12], [0.1, 0.22], [0.25, 0.38], [0.5, 0.58], [0.75, 0.7], [1.0, 0.92]]

var main: Node
var level := 4
var _offset := 0                  # dérive autour du niveau choisi (évolutive)
var min_level := 0  # plancher de la dérive (FREE aléatoire : 4 = 18 nds, remi 17h21)
var _next_drift := 240.0
var _custom := {}                 # vent / rafales / houle réglés à la main (carte des prévisions)
var grain_t := -1.0               # temps écoulé dans le grain en cours (-1 : pas de grain)
var grain_len := 90.0
var grain_k := 0.0                # 0..1 : force du grain
var ciel_mode := {}               # ciel imposé par un mode (cover, dark, rain), vide : celui de la météo
var ciel_tire := -1               # ciel tiré pour la course (comme Settings.ciel), -1 : aucun ; celui du joueur passe avant
var tenue := false                # course : même temps du début à la fin, ni dérive ni grain
var storm := 0.0                  # 0..1 : tempête forcée (grosse houle) : ciel bas, pluie, rafales
var cur := {"kts": 18.0, "gust": 25.0, "swell": 1.1, "cover": 0.42, "dark": 0.1, "rain": 0.0}
var wet := 0.0                    # eau sur l'objectif (pluie + gerbes)
var _wet_burst := 0.0
var _push_t := 0.0
var _sky_sent := Vector3(-1, -1, -1)
var _sk_sent := -1.0
var _pushed := {"kts": -1.0, "gust": -1.0, "swell": -1.0}
var _rng := RandomNumberGenerator.new()
var rain: GPUParticles3D
var trails: GPUParticles3D         # filets de vent
var trails_low: GPUParticles3D     # les mêmes au ras de l'eau, près de la caméra
var lens: LensRain                 # gouttes sur l'objectif
var _rain_mat: ShaderMaterial
var _trail_mat: ShaderMaterial
var _cam_p := Vector3.INF
var _cam_v := Vector3.ZERO
var _curtain := Vector2.ZERO

func setup(p_main: Node) -> void:
	main = p_main
	_rng.randomize()
	level = clampi(int(Settings.meteo), 0, LEVELS.size() - 1)
	_adopt_settings_if_custom()
	var t := _target()
	for k in cur:
		cur[k] = t[k]
	_build_rain()
	_build_trails()
	lens = LensRain.new()
	add_child(lens)
	_push(true)

## Nom affiché : « Brise », « Forte brise · grain »…
func label() -> String:
	var n: String = LEVELS[_lvl()].name
	if grain_k > 0.3:
		n += " · grain"
	return n

func _lvl() -> int:
	# la dérive ne change plus de niveau (ciel, houle) : elle module le vent de ±8 % (_target)
	return clampi(level, 0, LEVELS.size() - 1)

## Niveau choisi dans le menu : on y va tout de suite.
func set_level(l: int) -> void:
	ciel_tire = -1
	tenue = false
	min_level = 0
	level = clampi(l, 0, LEVELS.size() - 1)
	_offset = 0
	_custom = {}
	grain_t = -1.0
	grain_k = 0.0
	var t := _target()
	for k in cur:
		cur[k] = t[k]
	_push(true)

## Applique tout de suite le ciel et la météo cibles (réglage « ciel » ou niveau changé dans les
## réglages, Ciné Studio) : sans ça, couverture / ciel sombre / pluie rejoignaient la cible avec
## les constantes de temps du lissage (8 à 45 s), par à-coups.
func snap() -> void:
	var t := _target()
	for k in cur:
		cur[k] = t[k]
	_push(true)
	if main != null and main.sky != null:
		main.sky.boost_radiance(2.0)

## Vent réglé à la main (prévisions) : on garde ces chiffres et on prend l'aspect du niveau le plus proche.
func adopt_manual() -> void:
	if _is_ours():
		return
	_custom = {"kts": Settings.wind_kts, "gust": Settings.gust_pct, "swell": Settings.swell_m}
	level = _nearest(Settings.wind_kts)
	_offset = 0
	Settings.meteo = level
	for k in _custom:
		cur[k] = _custom[k]
	_pushed = {"kts": Settings.wind_kts, "gust": Settings.gust_pct, "swell": Settings.swell_m}

func _is_ours() -> bool:
	return is_equal_approx(Settings.wind_kts, _pushed.kts) and is_equal_approx(Settings.gust_pct, _pushed.gust) and is_equal_approx(Settings.swell_m, _pushed.swell)

func _adopt_settings_if_custom() -> void:
	var L: Dictionary = LEVELS[level]
	if absf(Settings.wind_kts - L.kts) > 0.5 or absf(Settings.swell_m - L.swell) > 0.05 or absf(Settings.gust_pct - L.gust) > 0.5:
		_custom = {"kts": Settings.wind_kts, "gust": Settings.gust_pct, "swell": Settings.swell_m}

func _nearest(kts: float) -> int:
	var best := 0
	for i in LEVELS.size():
		if absf(LEVELS[i].kts - kts) < absf(LEVELS[best].kts - kts):
			best = i
	return best

## Couches au choix du joueur (Réglages > Conditions). type : nuages bas (0 auto, 1 cumulus,
## 2 stratus, -1 aucun) ; haut : nappes hautes (cirrus, altocumulus, voile) ; pct : quantité de
## départ (-1 = celle du ciel choisi) ; dark : assombrissement à 100 % sans nuages bas.
const COUCHES := [
	{"name": "Auto", "type": 0, "haut": Vector3.ZERO, "pct": -1.0, "dark": 0.0},
	{"name": "Cumulus", "type": 1, "haut": Vector3.ZERO, "pct": -1.0, "dark": 0.0},
	{"name": "Cumulus et cirrus", "type": 1, "haut": Vector3(1, 0, 0), "pct": -1.0, "dark": 0.0},
	{"name": "Cirrus", "type": -1, "haut": Vector3(1, 0, 0), "pct": 50.0, "dark": 0.0},
	{"name": "Ciel pommelé", "type": -1, "haut": Vector3(0, 1, 0), "pct": 60.0, "dark": 0.1},
	{"name": "Voile d'altitude", "type": -1, "haut": Vector3(0, 0, 1), "pct": 60.0, "dark": 0.2},
	{"name": "Couche grise", "type": 2, "haut": Vector3.ZERO, "pct": 90.0, "dark": 0.0},
]

## Couche en cours (Auto pendant la tempête forcée du STORM CHALLENGE).
func _couche() -> Dictionary:
	return COUCHES[clampi(int(Settings.couche), 0, COUCHES.size() - 1) if storm <= 0.0 else 0]

## Opacités des nappes hautes de la couche choisie, selon la quantité.
func _couche_haut() -> Vector3:
	var u := nuages_pct() * 0.01
	return (_couche().haut as Vector3) * (lerpf(0.35, 1.0, clampf(u / 0.6, 0.0, 1.0)) * smoothstep(0.0, 0.05, u))

static func cover_from_part(u: float) -> float:
	for i in range(1, COVER_PTS.size()):
		if u <= COVER_PTS[i][0]:
			return remap(u, COVER_PTS[i - 1][0], COVER_PTS[i][0], COVER_PTS[i - 1][1], COVER_PTS[i][1])
	return COVER_PTS[-1][1]

static func part_from_cover(c: float) -> float:
	for i in range(1, COVER_PTS.size()):
		if c <= COVER_PTS[i][1]:
			return maxf(remap(c, COVER_PTS[i - 1][1], COVER_PTS[i][1], COVER_PTS[i - 1][0], COVER_PTS[i][0]), 0.0)
	return 1.0

## Quantité de nuages en % : celle du joueur, sinon celle que donne le ciel choisi (hors grain).
func nuages_pct() -> float:
	if Settings.nuages >= 0.0:
		return Settings.nuages
	if float(_couche().pct) >= 0.0:
		return float(_couche().pct)
	return 100.0 * part_from_cover(_sky_base(LEVELS[_lvl()], 0.0).x)

## Quantité de nuages imposée par le joueur ou par la couche choisie (la tempête forcée du STORM CHALLENGE passe outre).
func _nuages_fixes() -> bool:
	return storm <= 0.0 and (Settings.nuages >= 0.0 or float(_couche().pct) >= 0.0)

## Ciel choisi par le joueur, sinon celui tiré pour la course.
func _ciel() -> int:
	return ciel_tire if ciel_tire >= 0 and int(Settings.ciel) == 0 else int(Settings.ciel)

## 0..1 : beau temps, le vent fort ne charge plus le ciel, la brume ni la lumière (SkyEnv.fair).
func _fair() -> float:
	if storm > 0.0:
		return 0.0
	if _nuages_fixes():
		var u := nuages_pct() * 0.01
		if int(_couche().type) < 0:
			return 1.0 - 4.0 * float(_couche().dark) * u   # nappes hautes : le soleil reste là
		return 1.0 - smoothstep(0.4, 0.8, u)
	match _ciel():
		0: return 1.0 - smoothstep(0.3, 0.55, float(cur.cover))
		1: return 1.0
	return 0.0

## Ciel visé (couverture, assombrissement, pluie) pour le niveau L et une force de grain gk.
func _sky_target(L: Dictionary, gk: float) -> Vector3:
	if not ciel_mode.is_empty():
		return Vector3(ciel_mode.cover, ciel_mode.dark, ciel_mode.rain)
	var s := _sky_base(L, gk)
	if not _nuages_fixes():
		return s
	var u := clampf(nuages_pct() * 0.01, 0.0, 1.0)
	if int(_couche().type) < 0:
		return Vector3(cover_from_part(0.0), float(_couche().dark) * u, 0.0)
	# la lumière et la pluie suivent : ciel dégagé = plein soleil et pas de pluie, ciel plein = gris
	return Vector3(cover_from_part(u),
		clampf(s.y, 0.45 * smoothstep(0.6, 1.0, u), smoothstep(0.35, 0.9, u)),
		s.z * smoothstep(0.5, 0.85, u))

## Même chose avant le choix du joueur (couche et quantité) : ciel et niveau de vent seulement.
func _sky_base(L: Dictionary, gk: float) -> Vector3:
	var g := maxf(gk, storm)
	var cover: float = lerpf(L.cover, 1.0, g)
	var dark: float = lerpf(L.dark, maxf(L.dark, 0.72) + 0.12, g)
	var rn: float = maxf(L.rain, 0.85 * smoothstep(0.35, 0.8, g))
	if storm > 0.0:
		return Vector3(cover, dark, rn)
	# ciel choisi dans les réglages : il remplace celui du niveau de vent (les grains restent,
	# sauf par beau temps : ils n'apportent que du vent et quelques cumulus)
	match _ciel():
		1:
			cover = lerpf(0.2, 0.36, gk)
			dark = 0.0
			rn = 0.0
		2:
			cover = lerpf(0.58, 1.0, gk * 0.6)
			dark = lerpf(0.15, 0.6, gk * 0.6)
			rn = 0.6 * smoothstep(0.35, 0.8, gk)
		3:
			cover = lerpf(0.95, 1.0, gk * 0.6)
			dark = 0.6
			rn = maxf(0.35, 0.6 * smoothstep(0.35, 0.8, gk))
		_:
			if Terrain.is_hookoka():
				# Hookoka : alizé sous ciel bleu, cumulus blancs ; la mer est grosse mais il fait beau
				cover = lerpf(0.25, 0.7, gk)
				dark = lerpf(0.0, 0.25, gk)
				rn = 0.0
			elif Terrain.is_dakala():
				# Dakala : alizé du désert, grand soleil même à 30 nds ; ciel voilé seulement sous un grain
				cover = lerpf(0.12, 0.75, gk)
				dark = lerpf(0.0, 0.35, gk)
				rn = 0.0
	return Vector3(cover, dark, rn)

func _target() -> Dictionary:
	var L: Dictionary = LEVELS[_lvl()]
	var base_kts: float = _custom.get("kts", L.kts)
	var base_gust: float = _custom.get("gust", L.gust)
	var base_swell: float = _custom.get("swell", L.swell)
	# dérive lente : ±8 % autour du vent choisi (avant : un niveau de Beaufort entier, 18 -> 24 nds)
	var off := _offset if (_offset > 0 or level > min_level) else 0
	base_kts *= 1.0 + 0.08 * float(off)
	var g := maxf(grain_k, storm)
	var sk := _sky_target(L, grain_k)
	return {
		"kts": base_kts * (1.0 + 0.15 * g),     # grain : +15 % (avant +35 %)
		"gust": minf(base_gust + 6.0 * g, 35.0),
		"swell": base_swell,
		"cover": sk.x,
		"dark": sk.y,
		"rain": sk.z,
	}

## Gerbe dans la figure : l'objectif se couvre d'eau.
func splash_wet(a: float) -> void:
	_wet_burst = maxf(_wet_burst, a)

func tick(dt: float, cam: Camera3D) -> void:
	# --- règles d'évolution ---
	if Settings.meteo_auto and not tenue:
		_next_drift -= dt
		if _next_drift <= 0.0:
			_next_drift = _rng.randf_range(180.0, 360.0)
			_offset = clampi(_offset + _rng.randi_range(-1, 1), -1, 1)
		var L: Dictionary = LEVELS[_lvl()]
		if grain_t < 0.0 and L.kts >= 11.0:
			# un grain toutes les 4 min environ, plus souvent sous un ciel chargé
			if _rng.randf() < dt / 240.0 * (0.4 + L.cover):
				grain_t = 0.0
				grain_len = _rng.randf_range(70.0, 140.0)
	elif _offset != 0:
		_offset = 0
	if grain_t >= 0.0:
		grain_t += dt
		var u := grain_t / grain_len
		# front net à l'arrivée, traîne plus longue derrière
		grain_k = smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.65, 1.0, u))
		if u >= 1.0:
			grain_t = -1.0
			grain_k = 0.0
	# --- lissage : le vent tourne vite, le ciel plus lentement, la houle très lentement ---
	var t := _target()
	var taus := {"kts": 6.0, "gust": 6.0, "swell": 45.0, "cover": 14.0, "dark": 12.0, "rain": 8.0}
	for k in cur:
		cur[k] = lerpf(cur[k], t[k], 1.0 - exp(-dt / float(taus[k])))
	_wet_burst = maxf(_wet_burst - dt * 0.2, 0.0)   # 23 déc. : ~5 s (avant 0,35)
	wet = clampf(maxf(cur.rain * 0.9, _wet_burst), 0.0, 1.0)
	# 23 déc. : embruns qui arrivent sur l'objectif au-delà de ~28 nds, par vagues lentes (pas permanent)
	var swk := Settings.storm_fx()
	if swk > 0.4 and Settings.get_q("weather_fx") != false:
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.00045) * sin(float(Time.get_ticks_msec()) * 0.00113 + 1.7)
		wet = maxf(wet, 0.26 * smoothstep(0.4, 1.0, swk) * clampf(pulse + 0.15, 0.0, 1.0))
	_push_t -= dt
	if _push_t <= 0.0:
		_push_t = 0.25
		_push(false)
	else:
		_push_sky(false)
	_follow(cam, dt)

## Envoie les valeurs au vent, à la mer, au ciel et à la lumière.
func _push(force: bool) -> void:
	Settings.wind_kts = cur.kts
	Settings.gust_pct = cur.gust
	Settings.swell_m = cur.swell
	var moved: bool = absf(cur.kts - _pushed.kts) > 0.05 or absf(cur.swell - _pushed.swell) > 0.005 or absf(cur.gust - _pushed.gust) > 0.1
	_pushed = {"kts": cur.kts, "gust": cur.gust, "swell": cur.swell}
	if main == null:
		return
	if main.ocean:
		# 23 déc. : look de tempête continu (eau grise, moutons) : jusqu à 0,25 à 35 nds (réf. remi : eau vert-bleu texturée, pas noire), sans interrupteur
		main.ocean.mat.set_shader_parameter("storm", maxf(storm, 0.25 * Settings.storm_look()))
		main.ocean.mat.set_shader_parameter("gust_boost", Settings.storm_fx())
	if (force or moved) and main.waves:
		main.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
		main.ocean.update_waves()
	_push_sky(force)

## Ciel seulement. Appelé à chaque image pendant une transition (seuil fin) : avant, un pas
## de 0,02 tous les 0,25 s faisait évoluer les nuages par à-coups.
func _push_sky(force: bool) -> void:
	if main == null or main.sky == null:
		return
	var sk_now := Settings.storm_look()
	var sky_moved: bool = absf(cur.cover - _sky_sent.x) > 0.003 or absf(cur.dark - _sky_sent.y) > 0.003 or absf(cur.rain - _sky_sent.z) > 0.003 or absf(sk_now - _sk_sent) > 0.004
	if force or sky_moved:
		_sky_sent = Vector3(cur.cover, cur.dark, cur.rain)
		_sk_sent = sk_now
		main.sky.fair = _fair()
		main.sky.nuages_fixes = _nuages_fixes()
		var co := _couche()
		main.sky.couche_on = co != COUCHES[0]
		main.sky.couche_type = maxi(int(co.type), 0)
		main.sky.couche_haut = _couche_haut()
		main.sky.apply_weather(cur.cover, cur.dark, cur.rain)
		if main.ocean:
			main.ocean.mat.set_shader_parameter("rain", cur.rain)

## Ruban plat découpé en n tronçons : UV.x en travers, UV.y le long. Le shader fait la forme.
func _ribbon(n: int, mat: ShaderMaterial) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var y0 := float(i) / n
		var y1 := float(i + 1) / n
		for uv: Vector2 in [Vector2(0, y0), Vector2(1, y0), Vector2(1, y1), Vector2(0, y0), Vector2(1, y1), Vector2(0, y1)]:
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x - 0.5, uv.y - 0.5, 0.0))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh

func _fade_ramp() -> GradientTexture1D:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.12, Color(1, 1, 1, 1))
	fade.add_point(0.85, Color(1, 1, 1, 1))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	return ft

## Pluie : filets fins autour de la caméra (shaders/rain.gdshader).
func _build_rain() -> void:
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = load("res://shaders/rain.gdshader")
	rain = GPUParticles3D.new()
	rain.amount = 4500
	rain.lifetime = 1.3
	rain.local_coords = false
	rain.draw_pass_1 = _ribbon(1, _rain_mat)
	rain.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 40, 80))
	rain.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22.0, 1.0, 22.0)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 2.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	pm.color_ramp = _fade_ramp()
	rain.process_material = pm
	add_child(rain)

## Filets de vent : quelques longs rubans qui filent dans le sens et à la vitesse du vent
## (shaders/wind_trail.gdshader). Ils remplacent les tirets blancs d'embruns.
func _build_trails() -> void:
	_trail_mat = ShaderMaterial.new()
	_trail_mat.shader = load("res://shaders/wind_trail.gdshader")
	# de l'eau à 21 m de haut, puis un second lot tout près de l'eau : sans lui, le bas de l'écran
	# (l'eau à moins de 12 m de la caméra) restait vide (remi, 26 déc.)
	trails = _trail_batch(130, Vector3(24.0, 10.5, 24.0))
	trails_low = _trail_batch(56, Vector3(9.0, 1.1, 6.0))

func _trail_batch(amount: int, box: Vector3) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = amount
	g.lifetime = 0.8
	g.randomness = 0.6
	g.local_coords = false
	g.draw_pass_1 = _ribbon(24, _trail_mat)
	g.visibility_aabb = AABB(Vector3(-90, -25, -90), Vector3(180, 50, 180))
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.spread = 1.5
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	g.process_material = pm
	add_child(g)
	return g

func _follow(cam: Camera3D, dt: float) -> void:
	if cam == null:
		return
	var cp := cam.global_position
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var w := Settings.wind_to_dir() * Settings.wind_ms()
	# pas d'effets de temps derrière les pages (accueil, choix du matériel)
	var in_game: bool = main == null or not (str(main.get("mode")) in ["menu", "setup"])
	var fx: bool = Settings.get_q("weather_fx") != false and in_game
	# vitesse de la caméra lissée ; un saut (changement de vue, replacement) ne compte pas
	if _cam_p != Vector3.INF and dt > 0.0:
		var v := (cp - _cam_p) / dt
		if v.length() < 40.0:
			_cam_v = _cam_v.lerp(v, 1.0 - exp(-8.0 * dt))
	_cam_p = cp
	# pluie poussée par le vent
	var r_on: bool = fx and cur.rain > 0.02
	rain.emitting = r_on
	rain.visible = in_game
	if r_on:
		rain.amount_ratio = clampf(cur.rain, 0.05, 1.0)
		# chute à 9 m/s quel que soit le vent, qui l'incline seulement. Avant, la vitesse totale était
		# fixe : par gros temps la pluie ne descendait plus qu'à 4 m/s et restait dans le ciel.
		var tilt := Vector3(w.x, 0.0, w.y) * 0.05
		var rv := Vector3(0.0, -9.0, 0.0) + tilt * 9.0
		rain.global_position = cp + fwd * 9.0 + Vector3(0.0, 8.5, 0.0) - tilt * 7.0
		var rpm := rain.process_material as ParticleProcessMaterial
		rpm.direction = rv.normalized()
		rpm.initial_velocity_min = rv.length() * 0.92
		rpm.initial_velocity_max = rv.length() * 1.12
		_rain_mat.set_shader_parameter("fall_speed", rv.length())
		_curtain += w * dt
		_rain_mat.set_shader_parameter("wind_off", _curtain)
		_rain_mat.set_shader_parameter("cam_vel", _cam_v)
	# filets de vent : rares dès 12 nœuds, plus nombreux, plus longs et plus rapides quand ça
	# forcit ; la rafale là où l'on est se voit. Réglage « Traits de vent » (speed_wind).
	var ms := Settings.wind_ms()
	if main and main.get("wind") != null:
		ms = lerpf(ms, main.wind.at(cp.x, cp.z).length(), 0.7)
	var k := smoothstep(5.0, 19.0, ms)
	var kl := float(Settings.q.get("speed_wind", 1.0))
	var s_on: bool = fx and k > 0.02 and kl > 0.01 and Settings.get_q("speed_lines") != false
	for g: GPUParticles3D in [trails, trails_low]:
		g.emitting = s_on
		g.visible = in_game
	if s_on:
		var wy: float = main.waves.sample(cp.x, cp.z, main.time_s).x if main and main.waves else 0.0
		var wn := Vector3(w.x, 0.0, w.y).normalized()
		# plus vite que le vent réel, et d'autant plus qu'il forcit : à 20 m de la caméra, la vitesse
		# exacte paraît molle (remi, 26 déc.). Environ 18 m/s à 20 nds, 31 à 27 nds, 60 à 45 nds.
		var v := ms * (1.4 + 1.2 * k)
		# nés au vent du champ de vision, ils le traversent
		var up := Vector3(cp.x, wy, cp.z) - wn * v * 0.4
		trails.global_position = up + fwd * 20.0 + Vector3(0.0, 10.7, 0.0)
		trails_low.global_position = up + fwd * 8.0 + Vector3(0.0, 1.3, 0.0)
		for g: GPUParticles3D in [trails, trails_low]:
			g.amount_ratio = 0.35 + 0.65 * k
			var tpm := g.process_material as ParticleProcessMaterial
			tpm.direction = wn
			tpm.initial_velocity_min = v * 0.88
			tpm.initial_velocity_max = v * 1.12
		_trail_mat.set_shader_parameter("trail_len", 3.5 + 5.0 * k)
		_trail_mat.set_shader_parameter("color", Color(0.74, 0.80, 0.85, clampf((0.20 + 0.06 * k) * kl, 0.0, 0.5)))
