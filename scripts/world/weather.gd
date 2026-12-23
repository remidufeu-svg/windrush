class_name Weather
extends Node3D
## Météo par niveaux, de la pétole à la tempête (échelle de Beaufort, mots de planchiste).
## Chaque niveau fixe le vent, les rafales, la houle, la couverture nuageuse, la lumière et la pluie.
## En « évolutive », le temps suit des règles simples de météo bretonne :
## - le niveau dérive lentement d'un cran autour de celui choisi (toutes les 3 à 6 min) ;
## - à partir du temps moyen, des grains passent : le ciel se ferme et s'assombrit, le vent forcit
##   d'un tiers avec des rafales plus fortes, la pluie tombe, puis tout se dégage derrière ;
## - plus il y a de vent, plus le ciel est couvert, sombre et bouché, plus la mer est formée.
## Effets : pluie autour de la caméra, gouttes sur l'objectif, embruns arrachés aux crêtes.

const LEVELS := [
	{"name": "Pétole", "bf": "0-1", "kts": 3.0, "gust": 35.0, "swell": 0.3, "cover": 0.3, "dark": 0.0, "rain": 0.0},
	{"name": "Temps calme", "bf": "2", "kts": 6.0, "gust": 34.0, "swell": 0.4, "cover": 0.42, "dark": 0.04, "rain": 0.0},
	{"name": "Petit temps", "bf": "3", "kts": 9.5, "gust": 33.0, "swell": 0.6, "cover": 0.52, "dark": 0.1, "rain": 0.0},
	{"name": "Temps moyen", "bf": "4", "kts": 13.5, "gust": 30.0, "swell": 0.8, "cover": 0.62, "dark": 0.2, "rain": 0.0},
	{"name": "Brise", "bf": "5", "kts": 18.0, "gust": 25.0, "swell": 1.1, "cover": 0.72, "dark": 0.3, "rain": 0.0},
	{"name": "Forte brise", "bf": "6", "kts": 24.0, "gust": 28.0, "swell": 1.6, "cover": 0.82, "dark": 0.45, "rain": 0.12},
	{"name": "Grand frais", "bf": "7", "kts": 30.0, "gust": 30.0, "swell": 2.2, "cover": 0.9, "dark": 0.6, "rain": 0.3},
	{"name": "Coup de vent", "bf": "8-9", "kts": 38.0, "gust": 32.0, "swell": 3.0, "cover": 0.96, "dark": 0.75, "rain": 0.55},
	{"name": "Tempête", "bf": "10+", "kts": 50.0, "gust": 35.0, "swell": 4.2, "cover": 1.0, "dark": 0.9, "rain": 0.85},
]

var main: Node
var level := 4
var _offset := 0                  # dérive autour du niveau choisi (évolutive)
var min_level := 0  # plancher de la dérive (FREE aléatoire : 4 = 18 nds, remi 17h21)
var _next_drift := 240.0
var _custom := {}                 # vent / rafales / houle réglés à la main (carte des prévisions)
var grain_t := -1.0               # temps écoulé dans le grain en cours (-1 : pas de grain)
var grain_len := 90.0
var grain_k := 0.0                # 0..1 : force du grain
var storm := 0.0                  # 0..1 : tempête forcée (grosse houle) : ciel bas, pluie, rafales
var cur := {"kts": 18.0, "gust": 25.0, "swell": 1.1, "cover": 0.72, "dark": 0.3, "rain": 0.0}
var wet := 0.0                    # eau sur l'objectif (pluie + gerbes)
var _wet_burst := 0.0
var _push_t := 0.0
var _sky_sent := Vector3(-1, -1, -1)
var _sk_sent := -1.0
var _pushed := {"kts": -1.0, "gust": -1.0, "swell": -1.0}
var _rng := RandomNumberGenerator.new()
var rain: GPUParticles3D
var spume: GPUParticles3D

func setup(p_main: Node) -> void:
	main = p_main
	_rng.randomize()
	level = clampi(int(Settings.meteo), 0, LEVELS.size() - 1)
	_adopt_settings_if_custom()
	var t := _target()
	for k in cur:
		cur[k] = t[k]
	_build_rain()
	_build_spume()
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

func _target() -> Dictionary:
	var L: Dictionary = LEVELS[_lvl()]
	var base_kts: float = _custom.get("kts", L.kts)
	var base_gust: float = _custom.get("gust", L.gust)
	var base_swell: float = _custom.get("swell", L.swell)
	# dérive lente : ±8 % autour du vent choisi (avant : un niveau de Beaufort entier, 18 -> 24 nds)
	var off := _offset if (_offset > 0 or level > min_level) else 0
	base_kts *= 1.0 + 0.08 * float(off)
	var g := maxf(grain_k, storm)
	var cover: float = lerpf(L.cover, 1.0, g)
	var dark: float = lerpf(L.dark, maxf(L.dark, 0.72) + 0.12, g)
	var rn: float = maxf(L.rain, 0.85 * smoothstep(0.35, 0.8, g))
	# ciel choisi dans les réglages : il remplace celui du niveau de vent (les grains restent)
	var ciel := int(Settings.get("ciel")) if Settings.get("ciel") != null else 0
	if ciel > 0 and storm <= 0.0:
		var sk: Array = [[0.0, 0.0, 0.0], [0.28, 0.0, 0.0], [0.66, 0.22, 0.0], [0.95, 0.6, 0.35]][ciel]
		cover = lerpf(sk[0], 1.0, grain_k * 0.6)
		dark = lerpf(sk[1], maxf(sk[1], 0.6), grain_k * 0.6)
		rn = maxf(sk[2], 0.6 * smoothstep(0.35, 0.8, grain_k)) if ciel > 1 else 0.0
	elif ciel == 0 and storm <= 0.0 and Terrain.is_hookoka():
		# Hookoka : alizé sous ciel bleu, cumulus blancs ; la mer est grosse mais il fait beau
		cover = lerpf(0.32, 0.7, grain_k)
		dark = lerpf(0.0, 0.25, grain_k)
		rn = 0.0
	elif ciel == 0 and storm <= 0.0 and Terrain.is_dakala():
		# Dakala : alizé du désert, grand soleil même à 30 nds ; ciel voilé seulement sous un grain
		cover = lerpf(0.2, 0.75, grain_k)
		dark = lerpf(0.0, 0.35, grain_k)
		rn = 0.0
	return {
		"kts": base_kts * (1.0 + 0.15 * g),     # grain : +15 % (avant +35 %)
		"gust": minf(base_gust + 6.0 * g, 35.0),
		"swell": base_swell,
		"cover": cover,
		"dark": dark,
		"rain": rn,
	}

## Gerbe dans la figure : l'objectif se couvre d'eau.
func splash_wet(a: float) -> void:
	_wet_burst = maxf(_wet_burst, a)

func tick(dt: float, cam: Camera3D) -> void:
	# --- règles d'évolution ---
	if Settings.meteo_auto:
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
	_follow(cam)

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
		main.sky.apply_weather(cur.cover, cur.dark, cur.rain)
		if main.ocean:
			main.ocean.mat.set_shader_parameter("rain", cur.rain)

func _cross_ribbon(w: float, l: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var a := Vector3(w, 0, 0) if k == 0 else Vector3(0, 0, w)
		var v := [-a + Vector3(0, -l * 0.5, 0), a + Vector3(0, -l * 0.5, 0), a + Vector3(0, l * 0.5, 0), -a + Vector3(0, l * 0.5, 0)]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(v[i])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.6, Color(1, 1, 1, 1))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 32
	m.albedo_texture = gt
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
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

## Pluie : filets fins alignés sur leur vitesse (inclinés par le vent), autour de la caméra.
func _build_rain() -> void:
	rain = GPUParticles3D.new()
	rain.amount = 7000
	rain.lifetime = 1.3
	rain.local_coords = false
	rain.draw_pass_1 = _cross_ribbon(0.0035, 0.55, Color(0.78, 0.82, 0.86, 0.2))
	rain.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 40, 80))
	rain.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22.0, 1.0, 22.0)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 9.0
	pm.initial_velocity_max = 11.5
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	pm.color_ramp = _fade_ramp()
	rain.process_material = pm
	add_child(rain)

## Embruns arrachés aux crêtes : traînées blanches au ras de l'eau, qui filent avec le vent.
func _build_spume() -> void:
	spume = GPUParticles3D.new()
	spume.amount = 700
	spume.lifetime = 1.3
	spume.local_coords = false
	spume.draw_pass_1 = _cross_ribbon(0.012, 0.45, Color(0.9, 0.93, 0.95, 0.3))
	spume.visibility_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 20, 120))
	spume.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(35.0, 0.4, 35.0)
	pm.spread = 8.0
	pm.gravity = Vector3(0, -1.2, 0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	pm.color_ramp = _fade_ramp()
	spume.process_material = pm
	add_child(spume)

func _follow(cam: Camera3D) -> void:
	if cam == null:
		return
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var w := Settings.wind_to_dir() * Settings.wind_ms()
	var fx: bool = Settings.get_q("weather_fx") != false
	# pluie : tombe à ~10 m/s, poussée par le vent
	var r_on: bool = fx and cur.rain > 0.02
	rain.emitting = r_on
	if r_on:
		rain.amount_ratio = clampf(cur.rain, 0.05, 1.0)
		rain.global_position = cam.global_position + fwd * 9.0 + Vector3(-w.x, 11.0, -w.y) * 0.9 + Vector3(0, 0, 0)
		var rpm := rain.process_material as ParticleProcessMaterial
		rpm.direction = Vector3(w.x * 0.08, -1.0, w.y * 0.08).normalized()
	# embruns : quelques-uns dès 12 nœuds, beaucoup dans la tempête ; ils filent à la
	# vitesse du vent (avant : à peine la moitié, ils paraissaient lents)
	var k := smoothstep(12.0, 40.0, cur.kts)
	var s_on: bool = fx and k > 0.02
	spume.emitting = s_on
	if s_on:
		spume.amount_ratio = clampf(k, 0.05, 1.0)
		var wy: float = main.waves.sample(cam.global_position.x, cam.global_position.z, main.time_s).x if main and main.waves else 0.0
		spume.global_position = Vector3(cam.global_position.x, wy + 0.5, cam.global_position.z) + fwd * 14.0
		var spm := spume.process_material as ParticleProcessMaterial
		var wn := Vector3(w.x, 0.0, w.y).normalized()
		spm.direction = (wn + Vector3(0, 0.12, 0)).normalized()
		spm.initial_velocity_min = Settings.wind_ms() * 0.95
		spm.initial_velocity_max = Settings.wind_ms() * 1.35
