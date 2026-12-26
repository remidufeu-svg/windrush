extends "res://tools/card_shots_list.gd"
## Photos de la première rangée du SURF SHOP (assets/ui/shop/action/<id>.webp) : chaque article en action, en jeu.
##   godot --path . --resolution 640x480 --fixed-fps 30 res://tools/card_shots.tscn -- liste=res://tools/shop_shots_list.gd [ids] [sortie=/dossier]
## puis tools/card_grade.py <dossier> assets/ui/shop/action webp.
## Le sujet est au centre, matériel entier (_centre) : la grande carte montre toute l'image, les petites le carré du milieu.

const ARTICLES := ["board_rocket", "board_slalom", "board_bernard", "board_wave", "board_foil", "wboard_skywing",
	"sail_freeride", "sail_slalom", "sail_race", "sail_foil", "sail_wave", "foil_babou", "foil_speed",
	"wfoil_skywing", "wfoil_speed", "wing_shotsail", "wing_pro"]
const CARTE := Vector2i(1680, 800)
const PLEIN := 0.72                      # part de la hauteur de l'image prise par le matériel
const LARGE := 0.42                      # part de la largeur, au plus : il tient dans le carré des petites cartes
const MONTE := 0.1                       # centre du matériel au-dessus du milieu (le bas de la carte est assombri)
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

## Contour du matériel émergé vu de la caméra, en tangentes : Rect2 (x à droite, y en haut).
func _contour(b, a: Dictionary) -> Rect2:
	var inv: Transform3D = b.cam.global_transform.affine_inverse()
	var eau: float = b.sea(b.pos(a))
	var r := Rect2()
	var vide := true
	for m: MeshInstance3D in a.w.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.mesh == null or m.skin != null or m.get_aabb().size.length() > 9.0:
			continue
		var f := m.mesh.get_faces()
		for i in range(0, f.size(), maxi(f.size() / 1500, 1)):
			var p := m.global_transform * f[i]
			if p.y < eau or p.distance_to(b.pos(a)) > 8.0:
				continue
			var q := inv * p
			var t := Vector2(q.x, q.y) / -q.z
			r = Rect2(t, Vector2.ZERO) if vide else r.expand(t)
			vide = false
	return r

## Vise et zoome pour que le matériel soit au centre de l'image, entier, sans bouger la caméra.
func _centre(b, a: Dictionary, plein: float) -> void:
	b._place()
	var v: Array = b.view.call()
	for i in 4:
		var r := _contour(b, a)
		var th := maxf(r.size.y / plein, r.size.x / LARGE * float(b.size.y) / float(b.size.x)) * 0.5
		var c := r.get_center()
		v[0] = b.cam.global_position
		v[1] = v[0] + b.cam.global_basis * Vector3(c.x, c.y - MONTE * th, -1.0) * 100.0
		v[2] = rad_to_deg(atan(th)) * 2.0
		b.view = func() -> Array: return v
		b._place()
	print("  centre ", _contour(b, a), " champ ", v[2])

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
	_centre(b, a, float(opt.get("plein", PLEIN)))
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
	_centre(b, a, float(opt.get("plein", PLEIN)))
	await b.shoot(id)

# --- Les plans : de loin, au téléobjectif (remi 26 déc.), jamais deux fois le même angle ni la même action --------
# cadre : [angle, recul, hauteur, place x, place y, champ, inclinaison, hauteur visée] ; place et champ finaux : _centre

func board_rocket(b) -> void:      # d'une falaise, trois quarts avant
	_mat(b, "rocket", "slalom", 6.4)
	await _file(b, "board_rocket", "windsurf", Vector2(520.0, -880.0), N, 13.0,
		[38.0, 22.0, 10.0, 0.0, 0.1, 10.5, -4.0, 0.9])

func board_slalom(b) -> void:      # du ciel, à la verticale, le sillage derrière
	_mat(b, "slalom", "rafale", 7.0)
	await _file(b, "board_slalom", "windsurf", Vector2(300.0, -900.0), N, 18.0,
		[-60.0, 9.0, 24.0, 0.0, 0.02, 15.0, 0.0, 0.6])

func board_bernard(b) -> void:     # de face, au ras de l'eau, il fonce sur l'objectif
	_mat(b, "bernard", "race", 7.0)
	await _file(b, "board_bernard", "windsurf", b.devant(PHARE_DAMIER, S, 8.0, 260.0), S, 19.0,
		[14.0, 32.0, 1.8, 0.0, 0.16, 8.0, 3.0, 1.3], {"chop": 1.1, "soleil": 75.0})

func board_wave(b) -> void:        # décollage, la carène vers l'objectif
	_mat(b, "wave", "wave", 4.7)
	await _saute(b, "board_wave", "windsurf", Vector2(-1564.0, 230.0), 13.0, [-35.0, 24.0, 1.2, 0.0, 0.15, 12.5, -5.0, 0.8], {"vy": 3.5})

func board_foil(b) -> void:        # trois quarts arrière, d'en haut
	_mat(b, "foil", "foil", 6.0)
	await _file(b, "board_foil", "windfoil", Vector2(1190.0, -544.0), S, 13.0,
		[150.0, 20.0, 9.0, 0.0, -0.05, 13.0, 4.0, 1.0])

func wboard_skywing(b) -> void:    # de profil, un peu au-dessus
	_prepare(b)
	Settings.set_value("wing_board_l", 105.0)
	Settings.set_value("wing_m2", 5.0)
	await _file(b, "wboard_skywing", "wingfoil", Vector2(1000.0, 640.0), S, 11.0,
		[80.0, 22.0, 6.0, 0.0, 0.1, 11.0, -3.0, 1.0])

func sail_freeride(b) -> void:     # sous le vent, petit devant le phare
	_mat(b, "rocket", "slalom", 6.4)
	await _file(b, "sail_freeride", "windsurf", b.devant(PHARE_CARRE, N, -85.0, 330.0), N, 12.0,
		[-85.0, 60.0, 2.0, 0.0, 0.05, 7.4, 0.0, 2.3], {"net": 60.0, "plein": 0.43})

func sail_slalom(b) -> void:       # sous le vent arrière, il s'éloigne
	_mat(b, "slalom", "rafale", 7.8)
	await _file(b, "sail_slalom", "windsurf", Vector2(60.0, -480.0), N, 18.0,
		[-118.0, 30.0, 1.6, 0.0, 0.12, 12.5, -5.0, 2.3], {"chop": 1.1})

func sail_race(b) -> void:         # trois quarts avant, à contre-jour
	_mat(b, "bernard", "race", 7.8)
	await _file(b, "sail_race", "windsurf", b.devant(PHARE_ROUGE, S, 35.0, 300.0), S, 19.0,
		[35.0, 42.0, 1.2, 0.0, 0.1, 9.0, 4.0, 2.3], {"soleil": 125.0, "chop": 1.1, "plein": 0.6})

func sail_foil(b) -> void:         # saut sous le vent, la toile entière devant le ciel
	_mat(b, "foil", "foil", 6.0)
	await _saute(b, "sail_foil", "windfoil", Vector2(-1572.0, 246.0), 13.0, [-75.0, 30.0, 3.5, 0.0, 0.12, 12.5, -4.0, 1.5], {"vy": 3.0})

func sail_wave(b) -> void:         # grand saut vu de loin, toute la vague dessous
	_mat(b, "wave", "wave", 5.3)
	await _saute(b, "sail_wave", "windsurf", Vector2(-1572.0, 246.0), 14.0, [-80.0, 34.0, 1.2, 0.0, 0.25, 11.5, 5.0, 1.5], {"vy": 4.0})

func foil_babou(b) -> void:        # saut de profil, au vent
	_mat(b, "foil", "foil", 6.0)
	Settings.set_value("foil_cm2", 1750.0)
	await _saute(b, "foil_babou", "windfoil", Vector2(-1572.0, 246.0), 13.0, [90.0, 26.0, 1.0, 0.0, 0.2, 13.0, 4.0, 0.5], {"vy": 2.5})

func foil_speed(b) -> void:        # vol haut, de face, au ras de l'eau : le mât et l'aile sortent
	_mat(b, "foil", "foil", 5.0)
	Settings.set_value("foil_cm2", 1250.0)
	await _file(b, "foil_speed", "windfoil", b.devant(PHARE_DAMIER, S, 25.0, 300.0), S, 15.0,
		[25.0, 30.0, 0.7, 0.0, 0.0, 8.5, -4.0, 0.9], {"vol": 1.02, "houle": 0.3, "plein": 0.62})

func wfoil_skywing(b) -> void:     # saut vu de derrière
	_prepare(b)
	Settings.set_value("wing_foil_cm2", 1900.0)
	Settings.set_value("wing_m2", 5.0)
	await _saute(b, "wfoil_skywing", "wingfoil", Vector2(-1564.0, 230.0), 12.0, [150.0, 24.0, 1.0, 0.0, -0.25, 13.5, -5.0, 0.3], {"vy": 2.0})

func wfoil_speed(b) -> void:       # vol haut, de profil, au ras de l'eau
	_prepare(b)
	Settings.set_value("wing_foil_cm2", 1100.0)
	Settings.set_value("wing_m2", 4.0)
	await _file(b, "wfoil_speed", "wingfoil", b.devant(PHARE_CARRE, S, 100.0, 300.0), S, 13.0,
		[100.0, 32.0, 0.6, 0.0, 0.0, 8.5, 3.0, 1.0], {"vol": 1.02, "houle": 0.3, "plein": 0.62})

func wing_shotsail(b) -> void:     # de face, petit devant le phare
	_prepare(b)
	Settings.set_value("wing_m2", 5.0)
	await _file(b, "wing_shotsail", "wingfoil", b.devant(PHARE_DAMIER, S, 50.0, 330.0), S, 11.0,
		[50.0, 55.0, 2.0, 0.0, 0.0, 7.5, 0.0, 1.8], {"net": 60.0, "plein": 0.52})

func wing_pro(b) -> void:          # sous le vent, d'en haut : toute la surface
	_prepare(b)
	Settings.set_value("wing_m2", 7.0)
	await _file(b, "wing_pro", "wingfoil", Vector2(900.0, 560.0), N, 11.0,
		[-50.0, 18.0, 14.0, 0.0, 0.1, 14.0, -6.0, 1.6])
