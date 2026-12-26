extends "res://tools/card_shots_list.gd"
## Photos de la première rangée du SURF SHOP (assets/ui/shop/action/<id>.webp) : chaque article en action, en jeu.
##   godot --path . --resolution 640x480 --fixed-fps 30 res://tools/card_shots.tscn -- liste=res://tools/shop_shots_list.gd [ids] [sortie=/dossier]
## puis tools/card_grade.py <dossier> assets/ui/shop/action webp.
## L'article est aux deux tiers droits (ox = 0,37) : la grande carte montre toute l'image et écrit à gauche, les petites
## ne gardent que le carré autour de lui.

const ARTICLES := ["board_rocket", "board_slalom", "board_bernard", "board_wave", "board_foil", "wboard_skywing",
	"sail_freeride", "sail_slalom", "sail_race", "sail_foil", "sail_wave", "foil_babou", "foil_speed",
	"wfoil_skywing", "wfoil_speed", "wing_shotsail", "wing_pro"]
const CARTE := Vector2i(1680, 800)
const OX := 0.37
const SailDesignS := preload("res://scripts/player/sail_design.gd")
const Fiche := preload("res://scripts/ui/shop_popup.gd")

func noms() -> Array:
	return ARTICLES

func _prepare(b) -> void:
	b.size = CARTE
	Settings.set_value("wind_from_deg", 300.0)      # devant() en a besoin avant scene()

## Matériel du joueur, livrées d'origine.
func _mat(b, board: String, sail: String, m2 := 0.0) -> void:
	_prepare(b)
	Settings.set_value("board_model", board)
	Settings.set_value("board_l", 0.0)
	Settings.set_value("sail_model", sail)
	if m2 > 0.0:
		Settings.set_value("sail_m2", m2)

## Voile aux couleurs de sa fiche dans la boutique, pas à celles du joueur.
func _toile(a: Dictionary) -> void:
	if a.w.is_wing():
		return
	for id: String in Fiche.INFO:
		var f: Dictionary = Fiche.INFO[id]
		if str(f.get("sail_model", "")) == Settings.sail_model:
			a.w.rig.set_design(SailDesignS.preset(int(f.preset)), false)

## Soleil derrière la caméra, à 40 degrés de son axe : couleurs franches, relief gardé.
func _soleil(d: Vector2, ang: float, ecart := 40.0) -> Vector2:
	var c := d * cos(deg_to_rad(ang)) + _side(d) * sin(deg_to_rad(ang))
	return c.rotated(deg_to_rad(ecart))

## Navigation à plat : p = lieu, d = cap, v = vitesse, puis le cadre (voir cadre dans card_shots.gd).
func _file(b, id: String, sport: String, p: Vector2, d: Vector2, v: float, cam: Array, opt := {}) -> void:
	b.scene(sport, float(opt.get("kts", 18.0)), float(opt.get("houle", 0.5)), 0.14, 15.0, -1.0,
		{"sol": _soleil(d, cam[0], float(opt.get("soleil", 40.0))), "el": 32.0, "chop": float(opt.get("chop", 0.8))})
	var a = b.actor(-1, p, d, v)
	_toile(a)
	a.vol = float(opt.get("vol", 0.62))
	b.cadre(a, cam[0], cam[1], cam[2], cam[3], cam[4], cam[5], cam[6], cam[7])
	_dof(b, float(opt.get("net", 5.0)), 14.0, 0.05)
	await b.sim(60)
	await b.sim(20, true)
	await b.shoot(id)

## Saut sur la vague : vy = vitesse verticale au déclenchement (0 = au sommet).
func _saute(b, id: String, sport: String, p: Vector2, v: float, cam: Array, opt := {}) -> void:
	b.scene(sport, 24.0, 3.2, 0.05, 15.0, -1.0,
		{"sol": _soleil(N, cam[0], float(opt.get("soleil", 40.0))), "el": 32.0, "shore": true, "chop": 1.3, "surf": 4.0, "t": 83.0})
	var a = b.actor(-1, p, N, v)
	_toile(a)
	b.cadre(a, cam[0], cam[1], cam[2], cam[3], cam[4], cam[5], cam[6], cam[7])
	_dof(b, 6.0, 25.0, 0.05)
	await b.sim(40)
	await _jump(b, a, float(opt.get("vy", 0.8)))
	await b.shoot(id)

# --- Planches : le pont vers la caméra -----------------------------------------------------------

func board_rocket(b) -> void:
	_mat(b, "rocket", "slalom", 6.4)
	await _file(b, "board_rocket", "windsurf", b.devant(PHARE_CARRE, N, 25.0, 260.0), N, 12.0,
		[25.0, 4.0, 1.9, OX - 0.05, 0.3, 42.0, -6.0, 0.6])

func board_slalom(b) -> void:
	_mat(b, "slalom", "rafale", 7.0)
	await _file(b, "board_slalom", "windsurf", b.devant(PHARE_ROUGE, N, -35.0, 200.0), N, 16.0,
		[-35.0, 4.0, 1.7, OX - 0.04, 0.3, 42.0, 7.0, 0.6])

func board_bernard(b) -> void:
	_mat(b, "bernard", "race", 7.0)
	await _file(b, "board_bernard", "windsurf", b.devant(PHARE_DAMIER, N, 8.0, 230.0), N, 17.0,
		[6.0, 4.1, 1.8, OX - 0.06, 0.24, 42.0, -3.0, 0.6])

func board_wave(b) -> void:
	_mat(b, "wave", "wave", 4.7)
	await _file(b, "board_wave", "windsurf", Vector2(-1600.0, 330.0), S, 12.0,
		[-28.0, 3.7, 1.9, OX, 0.3, 42.0, -8.0, 0.6], {"houle": 1.4, "chop": 1.2, "kts": 24.0})

func board_foil(b) -> void:
	_mat(b, "foil", "foil", 6.0)
	await _file(b, "board_foil", "windfoil", Vector2(1190.0, -544.0), S, 12.0,
		[30.0, 4.2, 2.5, OX, 0.22, 42.0, -5.0, 0.9])

func wboard_skywing(b) -> void:
	_prepare(b)
	Settings.set_value("wing_board_l", 105.0)
	Settings.set_value("wing_m2", 5.0)
	await _file(b, "wboard_skywing", "wingfoil", Vector2(1000.0, 640.0), N, 10.0,
		[20.0, 3.7, 2.4, OX - 0.04, 0.4, 42.0, 5.0, 0.8])

# --- Voiles : la toile entière, face au soleil ------------------------------------------------------

func sail_freeride(b) -> void:
	_mat(b, "rocket", "slalom", 6.4)
	await _file(b, "sail_freeride", "windsurf", Vector2(1000.0, 560.0), N, 12.0,
		[-75.0, 6.6, 1.2, OX, 0.22, 42.0, 5.0, 2.3])

func sail_slalom(b) -> void:
	_mat(b, "slalom", "rafale", 7.8)
	await _file(b, "sail_slalom", "windsurf", b.devant(PHARE_ROUGE, S, 62.0, 220.0), S, 15.0,
		[62.0, 7.0, 0.7, OX + 0.03, 0.1, 42.0, 6.0, 2.3])

func sail_race(b) -> void:
	_mat(b, "bernard", "race", 7.8)
	await _file(b, "sail_race", "windsurf", b.devant(PHARE_CARRE, S, 130.0, 260.0), S, 17.0,
		[130.0, 8.2, 1.6, OX, 0.1, 42.0, 6.0, 2.3])

func sail_foil(b) -> void:
	_mat(b, "foil", "foil", 6.0)
	await _file(b, "sail_foil", "windfoil", b.devant(PHARE_DAMIER, S, 75.0, 230.0), S, 13.0,
		[75.0, 7.2, 0.7, OX, 0.1, 42.0, 4.0, 2.2])

func sail_wave(b) -> void:
	_mat(b, "wave", "wave", 5.3)
	await _saute(b, "sail_wave", "windsurf", Vector2(-1572.0, 246.0), 13.0, [120.0, 6.6, 1.2, OX - 0.08, 0.4, 42.0, 6.0, 1.8])

# --- Foils : le vol, l'aile hors de l'eau ------------------------------------------------------------

func foil_babou(b) -> void:
	_mat(b, "foil", "foil", 6.0)
	Settings.set_value("foil_cm2", 1750.0)
	await _saute(b, "foil_babou", "windfoil", Vector2(-1572.0, 246.0), 13.0, [70.0, 4.9, 0.8, OX - 0.1, 0.05, 42.0, 5.0, 0.0])

func foil_speed(b) -> void:
	_mat(b, "foil", "foil", 5.0)
	Settings.set_value("foil_cm2", 1250.0)
	await _saute(b, "foil_speed", "windfoil", Vector2(-1564.0, 230.0), 13.0, [130.0, 5.0, 0.8, OX, 0.12, 42.0, -5.0, -0.2])

func wfoil_skywing(b) -> void:
	_prepare(b)
	Settings.set_value("wing_foil_cm2", 1900.0)
	Settings.set_value("wing_m2", 5.0)
	await _saute(b, "wfoil_skywing", "wingfoil", Vector2(-1564.0, 230.0), 12.0, [60.0, 4.0, 0.8, OX, 0.1, 42.0, 5.0, -0.2])

func wfoil_speed(b) -> void:
	_prepare(b)
	Settings.set_value("wing_foil_cm2", 1100.0)
	Settings.set_value("wing_m2", 4.0)
	await _saute(b, "wfoil_speed", "wingfoil", Vector2(-1564.0, 230.0), 12.0, [105.0, 3.6, 0.8, OX, -0.1, 42.0, -6.0, -0.3])

# --- Wings --------------------------------------------------------------------------------------------

func wing_shotsail(b) -> void:
	_prepare(b)
	Settings.set_value("wing_m2", 5.0)
	await _file(b, "wing_shotsail", "wingfoil", b.devant(PHARE_DAMIER, N, 40.0, 200.0), N, 11.0,
		[40.0, 5.7, 0.5, OX - 0.04, 0.12, 42.0, 4.0, 1.7])

func wing_pro(b) -> void:
	_prepare(b)
	Settings.set_value("wing_m2", 7.0)
	await _file(b, "wing_pro", "wingfoil", Vector2(900.0, 560.0), S, 11.0,
		[75.0, 6.8, 0.5, OX, 0.12, 42.0, -5.0, 1.8])
