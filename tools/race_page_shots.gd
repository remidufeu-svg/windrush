extends "res://tools/card_shots_list.gd"
## Photos de la page de réglage d'une course (assets/ui/race_sky/<sport>_<vent>_<moment>.jpg) : le même passage de
## bouée, à chaque vent et à chaque heure. Un cadre par sport ; la mer change avec le vent, la lumière avec l'heure.
##   godot --path . --resolution 640x480 --fixed-fps 30 res://tools/card_shots.tscn -- liste=res://tools/race_page_shots.gd [windsurf] [v=6] [h=4] [sortie=/dossier]
## puis : python3 tools/race_page_grade.py <dossier>

const VENTS := [3, 4, 5, 6]                  # Weather.LEVELS proposés sur la page
const HEURES := [0, 1, 2, 3, 4, 5]           # SkyEnv.MOMENTS
const CADRE := Vector2i(1440, 1080)
## Côté du soleil dans l'image, en degrés à droite du centre ; bas sur l'eau au lever et au coucher.
const SOLEIL := {0: 115.0, 1: 40.0, 2: -100.0, 3: 140.0, 4: -27.0, 5: 150.0}
## Pose corrigée : soleil dans l'image ou tout près (sinon le ciel est brûlé), et heure bleue plus sombre.
const POSE := {1: 0.84, 4: 0.72, 5: 0.8}
## Nuages par vent, plus légers que dans le jeu : de la couleur, et quatre ciels bien différents.
const NUAGES := {3: 0.1, 4: 0.2, 5: 0.36, 6: 0.66}

func noms() -> Array:
	return ["windsurf", "windfoil", "wingfoil"]

func windsurf(b) -> void:
	await _serie(b, "windsurf", 13.0, _race_gear(), 9.6, 1.3, 39.0)

func windfoil(b) -> void:
	await _serie(b, "windfoil", 12.0, [{"style": "foil", "seed": 3}, {"style": "foil", "seed": 8}, {"style": "foil", "seed": 21}], 9.6, 1.3, 39.0)

func wingfoil(b) -> void:
	await _serie(b, "wingfoil", 11.0, [{"wing": true, "seed": 4}, {"wing": true, "seed": 9}, {"wing": true, "seed": 17}], 9.0, 1.3, 34.0)

func _choix(cle: String, tous: Array) -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(cle):
			return Array(a.substr(cle.length()).split(",")).map(func(x) -> int: return int(x))
	return tous

func _serie(b, sport: String, v: float, gears: Array, d: float, up: float, fov: float) -> void:
	const ANG := 40.0
	for lv: int in _choix("v=", VENTS):
		var l: Dictionary = Weather.LEVELS[lv]
		b.size = CADRE
		b.scene(sport, float(l.kts), float(l.swell) * 0.8, 0.15, 15.0, -1.0, {"chop": 1.0 if sport == "windsurf" else 0.8})
		var p: Vector2 = b.devant(PHARE_DAMIER, N, ANG, 185.0)
		var a := _pack(b, p - N * v * 95.0 / 30.0, N, v, gears, _rank(ANG, N, [Vector2(5.2, 9), Vector2(-8.0, 26)]))
		b.cadre(a[0], ANG, d, up, 0.16, 0.13, fov, -2.0, 1.9)      # le bas reste libre pour le texte de la page
		_dof(b, 16.0, 60.0, 0.03)
		await b.sim(71)
		await b.sim(24, true)
		# la scène est figée : seuls le ciel et la lumière changent d'une heure à l'autre
		var vue := -(N * cos(deg_to_rad(ANG)) + _side(N) * sin(deg_to_rad(ANG)))
		for h: int in _choix("h=", HEURES):
			var q := vue.rotated(deg_to_rad(float(SOLEIL[h])))
			var mo: Dictionary = SkyEnv.MOMENTS[h].duplicate()
			mo["az"] = fposmod(180.0 - rad_to_deg(atan2(q.x, -q.y)), 360.0)
			mo["exp"] = float(mo.exp) * float(POSE.get(h, 1.0))
			b.main.sky._apply_mo(mo)
			b.main.sky.apply_weather(float(NUAGES[lv]), float(l.dark) * 0.8, 0.0)
			await b.shoot("%s_%d_%d" % [sport, lv, h], 1.0, 4)
