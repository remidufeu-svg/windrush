class_name AiCrowd
extends Node3D
## Les autres planchistes du plan d'eau (10 à 12 IA). Chacun est un vrai Windsurfer (même script
## que le joueur : physique, manœuvres, figures, modèle 3D) piloté par un AiPilot.
##
## Mode libre : deux bouées orange (une au bord, une au large). Les IA font le circuit entre les
## deux, puis certaines partent faire autre chose : vagues, sauts et figures, runs de vitesse,
## balade, ou viennent frôler le joueur pour se la péter. Leurs figures réussies près de la caméra
## s'affichent avec la touche à utiliser : un tutoriel « vu sur l'eau ».
## Course : adversaires facile / moyen / difficile qui suivent le parcours avec plus ou moins de
## précision (cap, départ, bouées mal prises) ; classement du joueur dans le HUD.
## Perfs : niveaux de détail selon la distance à la caméra (pose et voile recalculées moins
## souvent, sans gerbes ni ombres au loin, modèle du rider caché au-delà de ~450 m).

const NAMES := ["Malo", "Inès", "Yann", "Lou", "Tiago", "Nora", "Kilian", "Maëlys", "Erwan",
	"Jade", "Sacha", "Léna", "Titouan", "Romy", "Gaël", "Anouk"]
const ORANGE := Color(1.0, 0.4, 0.04)
const MAX_AI := 12
const CIRCUIT_LEN := 430.0
const RIDER_RANGE := 120.0     # au-delà, le rider n'est plus dessiné (planche et voile seules)
var _dt_avg := 0.016
var _late := false
const VIS_NEAR := 6.0          # en dessous, toile et corps d'une IA recalculés à chaque image
const FULL_RANGE := 110.0      # au-delà (ou hors écran), déplacement simplifié seulement
const Trails := preload("res://scripts/world/rider_trails.gd")
const GEAR_RANGE := 900.0

var main: Node
var mode := ""                 # "" | "free" | "race" | "speed"
var level := 2                 # course : 1 facile, 2 moyen, 3 difficile
var riders: Array = []         # Windsurfer
var pilots: Array = []         # AiPilot
var mem: Array = []            # état de tâche par IA (Dictionary)
var _tier: Array = []
var _rng := RandomNumberGenerator.new()
var _built := 0
var _active := 0

# Bretagne : spots par sport aux coins de la map (ai_spots.gd), null ailleurs
var spots: RefCounted = null

## Vide la troupe : les riders du spot quitté ne sont plus ni calculés ni dessinés.
func spot_clear() -> void:
	_active = 0
	for w: Windsurfer in riders:
		w.visible = false
	for b in _buoys:
		b.node.visible = false
	trails.clear(main.ocean if main != null else null)

func spot_marks(a: Vector2, b: Vector2, show: bool) -> void:
	mark_a = a
	mark_b = b
	_buoys[0].pos = a
	_buoys[1].pos = b
	for q in _buoys:
		q.off = Vector2.ZERO
		q.vel = Vector2.ZERO
		q.node.visible = show
	_update_buoys(0.0, true)

## Le rider i arrive sur le spot avec le matériel de son sport ; il compte à partir de maintenant.
func spot_rider(i: int, sport: String, at: Vector2, used: Dictionary) -> void:
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	p.style = sport if sport in ["wave", "speed", "jump"] else "free"
	p.skill = clampf(_rng.randfn(0.66, 0.16), 0.3, 0.97)
	p.aggr = clampf(_rng.randfn(0.45, 0.25), 0.0, 1.0)
	p.lazy = 0.0
	p.brake = false
	p.configure()
	p.jibe_only = sport != "wave"
	if str(w.get_meta("sport", "")) != sport or absf(float(w.get_meta("sport_kts", 0.0)) - Settings.wind_kts) > 4.0:
		if sport == "wing":
			w.set_wing(true)
			w.wing_ctl.call("ai_palette", _rng)
			_tier[i] = -1
		else:
			_equip(i, AiGear.choose(_rng, Settings.wind_kts, sport, p.skill, used))
		w.set_meta("sport", sport)
		w.set_meta("sport_kts", Settings.wind_kts)
	mem[i] = {"task": "circuit", "to_b": i % 2 == 0, "lane": _rng.randf_range(-45.0, 45.0), "laps": 0, "t": 0.0,
		"wp": Vector2.ZERO, "out": true, "stuck": 0.0}
	_active = maxi(_active, i + 1)
	_spawn(i, _wet_point(at), (mark_b if i % 2 == 0 else mark_a) - at)
	if sport == "wing":
		_to_kin(i)
		_kin_v[i] = 6.0
	_next_task(i)
	if str(mem[i].task) == "circuit":
		p.set_goal(_circuit_goal(i))

# mode libre
var mark_a := Vector2.ZERO     # bouée du bord
var mark_b := Vector2.ZERO     # bouée du large
var _buoys: Array = []
var _buoy_mesh: ArrayMesh
var _buoy_mat: Material
var _buzz_cd := 6.0
var _show_cd := 5.0            # délai avant la prochaine IA qui vient jiber autour du joueur
var _free_t := 0.0             # horloge du mode libre (s de jeu)
var _pair_cd := {}
var _pass_cd: Array = []
var _far_acc: Array = []
var _kin: Array = []           # true : déplacement simplifié (loin ou hors écran)
var _kin_dirty: Array = []
var _kin_pen: Array = []       # pénalité de vitesse après un changement de bord (s)
var _ocs_used := false
var dbg_full := -1             # banc de test seulement
var _kin_bord: Array = []      # s passées sur le bord courant (cinématique)
var _kin_pose: Array = []      # s restantes de pose animée (voile, rider) après un changement de bord
var _kin_ptwa: Array = []      # twa à la dernière pose
var _kin_vacc: Array = []      # temps cumulé depuis la dernière pose animée (pose espacée de loin)
var _kin_cd: Array = []        # sonde de fond / anti-va-et-vient
var _kin_v: Array = []
var _kin_turn: Array = []      # slalom : sens de rotation imposé (passe par le vent arrière), 0 = libre
var _rb: Array = []            # course : bonus/malus de vitesse façon jeu d'arcade (élastique)
var _rb_t: Array = []          # course : élastique visé (le vrai _rb y va doucement, sans à-coups)
var _shadow: Array = []        # course : perte de vitesse dans le dévent d'un autre planchiste (0..0,09)
var _pl_shadow := 0.0          # idem pour le joueur
var _pl_shadow_by := -1        # IA qui dévente le joueur
var _pl_cover := 0.0           # inverse : dévent que le joueur fait peser sur l'IA la plus touchée
var _pl_cover_by := -1         # cette IA
var _kin_err: Array = []       # cinématique : s restantes de manœuvre ratée (vitesse très réduite)
var _kin_fall: Array = []      # cinématique : s restantes à l'eau (chute hors écran)
var _err_cd: Array = []        # délai avant la prochaine erreur tirée au sort
# finition (16 déc., remi : IA trop mécaniques) : cap qui flotte, virages progressifs, gîte
var _kin_yr: Array = []        # cinématique : vitesse de rotation (rad/s), avec accélération bornée
var _kin_man: Array = []       # cinématique : 0 rien, 1 virement, 2 empannage en cours
var _kin_wan: Array = []       # cinématique : écart de cap qui flotte (rad), lissé
var _kin_wan_t: Array = []     # cible de cet écart
var _kin_wan_cd: Array = []    # délai avant la prochaine cible
var _kin_aul: Array = []       # cinématique : s restantes d'auloffée (lofe dans une rafale, petite faute)
var _kin_drop: Array = []      # cinématique : s restantes de décrochage (perd le planing)
var _kin_esc: Array = []       # cinématique : s restantes à fuir la terre ou un haut-fond
var _kin_esc_y: Array = []     # cap de fuite (rad)
var _kin_roll: Array = []      # gîte affichée (rad), lissée
var _kin_pitch: Array = []     # tangage affiché (rad), lissé
var _kin_live: Array = []      # cinématique : délai avant de changer d'allure (s)
var _kin_ext: Array = []       # cinématique : temps de pose ajouté pour que les mains arrivent
var _kin_gust: Array = []      # cinématique : déjà dans la rafale
var _kin_pu: Array = []        # cinématique : coups de pompe restants dans la série
var _kin_pu_t: Array = []      # cinématique : s avant le prochain coup ou la prochaine série
var _ge_cd: Array = []         # gestes : s avant le prochain
var _ge_last := {}             # gestes : heure du dernier de chaque sorte, tous riders confondus
var _kin_pl: Array = []        # cinématique : planait à la dernière pose
var _rb_cd := 0.0
var _duel_cd := 6.0            # course : délai avant la prochaine IA qui vient chercher le joueur
var trails := Trails.new()   # traînées peintes par la mer (même forme que le sillage du joueur)

# course
var race_order: Array = []     # indices d'IA arrivées, dans l'ordre
var _race_t := 0.0

func setup(p_main: Node) -> void:
	main = p_main
	_rng.randomize()
	_buoy_mesh = Race.inflatable_mesh(0.75, 0.8)
	_buoy_mat = Props._paint(ORANGE, 0.16, 0.18, 7.0, 0.0)
	for k in 2:
		var root := Node3D.new()
		root.top_level = true
		var mi := MeshInstance3D.new()
		mi.mesh = _buoy_mesh
		mi.position.y = 0.8
		mi.material_override = _buoy_mat
		mi.set_instance_shader_parameter("y_off", 0.8)
		root.add_child(mi)
		root.visible = false
		add_child(root)
		_buoys.append({"node": root, "pos": Vector2.ZERO, "up": Vector3.UP, "spin": randf() * TAU,
			"off": Vector2.ZERO, "vel": Vector2.ZERO})
	visible = false

## Crée les planchistes (une fois, pendant le chargement : ~0,1 s chacun).
func build(n: int) -> void:
	n = clampi(n, 0, MAX_AI)
	while _built < n:
		var i := _built
		var p := AiPilot.new()
		var w := Windsurfer.new()
		w.ai = p
		w.name = "IA_%d" % i
		var g := AiGear.choose(_rng, Settings.wind_kts, "free", 0.6, {})
		w.gear_over = g
		add_child(w)
		w.setup(main)
		p.setup(w, main, _rng.randi())
		p.nick = NAMES[i % NAMES.size()]
		w.died.connect(_on_died.bind(i))
		w.visible = false
		riders.append(w)
		pilots.append(p)
		mem.append({})
		_pass_cd.append(0.0)
		_far_acc.append(0.0)
		_tier.append(-1)
		_kin.append(false)
		_kin_dirty.append(false)
		_kin_pen.append(0.0)
		_kin_pose.append(0.0)
		_kin_bord.append(0.0)
		_kin_ptwa.append(0.0)
		_kin_vacc.append(0.0)
		_kin_cd.append(0.0)
		_kin_v.append(0.0)
		_kin_turn.append(0.0)
		_rb.append(0.0)
		_rb_t.append(0.0)
		_shadow.append(0.0)
		_kin_err.append(0.0)
		_kin_fall.append(0.0)
		_err_cd.append(30.0)
		_kin_yr.append(0.0)
		_kin_man.append(0)
		_kin_wan.append(0.0)
		_kin_wan_t.append(0.0)
		_kin_wan_cd.append(0.0)
		_kin_aul.append(0.0)
		_kin_drop.append(0.0)
		_kin_roll.append(0.0)
		_kin_esc.append(0.0)
		_kin_esc_y.append(0.0)
		_kin_pitch.append(0.0)
		_kin_live.append(_rng.randf_range(1.0, 10.0))
		_kin_gust.append(false)
		_kin_ext.append(0.0)
		_kin_pl.append(false)
		_kin_pu.append(0)
		_kin_pu_t.append(_rng.randf_range(0.5, 4.0))
		_ge_cd.append(_rng.randf_range(3.0, 22.0))
		# deux sur trois portent une montre, presque toujours à gauche : ils ne la regardent donc que sur un bord
		if not w.is_wing() and w.rider is MeshyRider and _rng.randf() < 0.67:
			(w.rider as MeshyRider).set_watch("Left" if _rng.randf() < 0.8 else "Right")
		_sail_material(w, {})
		_built += 1

func _collect(n: Node, out: Array) -> void:
	if n is GeometryInstance3D and not (n is GPUParticles3D):
		out.append(n)
	for c in n.get_children():
		_collect(c, out)

## Partie multijoueur simulée (net_game.gd) : les IA jouent les joueurs fictifs du lobby, une par fiche
## {name, look} (pseudos dessinés par name_tags.gd). Liste vide : IA ordinaires, sans pseudo.
var cast: Array = []
func set_cast(list: Array) -> void:
	if list.is_empty() and cast.is_empty():
		return
	cast = list
	build(cast.size())
	for i in riders.size():
		var w: Windsurfer = riders[i]
		if i < cast.size():
			pilots[i].nick = str(cast[i].name)
			if w.rider.has_method("set_look"):
				w.rider.set_look(cast[i].look)
		else:
			pilots[i].nick = NAMES[i % NAMES.size()]

## Progression d'une IA en course, comme celle envoyée par un vrai joueur (net_game._progress) :
## x = bord en cours + part parcourue, y = temps d'arrivée ou -1.
func net_progress(i: int) -> Vector2:
	if mode != "race" or i >= _active:
		return Vector2(0.0, -1.0)
	var race: Race = main.race
	var fin := float(mem[i].fin)
	if fin >= 0.0:
		return Vector2(race.headings.size() + 1, fin)
	var leg := int(mem[i].leg)
	if leg <= 0 or race.phase == "prep":
		return Vector2(0.0, -1.0)
	var ln := maxf(float(race.leg_lens[leg - 1]), 50.0) if leg - 1 < race.leg_lens.size() else 250.0
	var d := Vector2(riders[i].pos.x, riders[i].pos.z).distance_to(_race_target(i))
	return Vector2(leg + clampf(1.0 - d / ln, 0.0, 0.99), -1.0)

func count_wanted() -> int:
	if not cast.is_empty():
		return mini(cast.size(), MAX_AI)
	return clampi(int(Settings.q.get("ai_n", 5)), 0, MAX_AI)

# --- Démarrage / arrêt --------------------------------------------------------------------

func stop() -> void:
	mode = ""
	spots = null
	_active = 0
	visible = false
	for w: Windsurfer in riders:
		w.visible = false
	for b in _buoys:
		b.node.visible = false
	race_order.clear()
	trails.clear(main.ocean if main != null else null)
	for i in _rb.size():
		_rb[i] = 0.0
		_rb_t[i] = 0.0
		_shadow[i] = 0.0
		_kin_err[i] = 0.0
		_kin_fall[i] = 0.0
	_pl_shadow = 0.0
	_pl_shadow_by = -1
	_pl_cover = 0.0
	_pl_cover_by = -1

func start_free() -> void:
	stop()
	if cast.is_empty() and not bool(Settings.q.get("ai_free", true)):
		return
	var n := count_wanted()
	build(n)
	if n == 0:
		return
	mode = "free"
	if Terrain.is_bretagne():
		visible = true
		spots = preload("res://scripts/ai/ai_spots.gd").new(self)
		return
	_active = n
	visible = true
	_place_free_marks()
	var used := {}
	# un profil de chaque d'abord (vitesse, sauts, vagues, balade), puis on complète
	var styles := ["speed", "jump", "wave", "free"]
	var extra := ["jump", "speed", "free", "jump", "wave", "speed", "jump", "free"]
	extra.shuffle()
	styles.append_array(extra)
	var head := styles.slice(0, n)
	head.shuffle()
	styles = head
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = styles[i % styles.size()]
		p.skill = clampf(_rng.randfn(0.62, 0.18), 0.2, 0.97)
		if p.style == "jump":
			p.skill = clampf(p.skill + 0.12, 0.35, 0.98)
		p.aggr = clampf(_rng.randfn(0.45, 0.25), 0.0, 1.0)
		p.lazy = 0.0
		p.brake = false
		p.configure()
		# slalom entre les 2 bouées : empannages seulement, jamais de virement (remi)
		p.jibe_only = true
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, p.style, p.skill, used))
		var ab := mark_b - mark_a
		var t := _rng.randf_range(0.1, 0.9)
		var lane := _rng.randf_range(-70.0, 70.0)
		var perp := Vector2(-ab.y, ab.x).normalized()
		var sp := mark_a + ab * t + perp * lane
		sp = _wet_point(sp)
		var to_b := _rng.randf() < 0.5
		mem[i] = {"task": "circuit", "to_b": to_b, "lane": lane, "laps": 0, "t": 0.0,
			"wp": Vector2.ZERO, "out": true, "stuck": 0.0}
		var dir := (mark_b if to_b else mark_a) - sp
		_spawn(i, sp, dir)
		pilots[i].set_goal(_circuit_goal(i))

func start_race(lvl: int) -> void:
	_ocs_used = false
	stop()
	level = clampi(lvl, 0, 3)
	if level == 0:
		return
	var n := count_wanted()
	if n == 0 and main.tour.active:   # un tournoi a toujours des adversaires
		n = 5
	build(n)
	if n == 0:
		return
	mode = "race"
	_active = n
	visible = true
	race_order.clear()
	_race_t = 0.0
	var race: Race = main.race
	var h0: Vector2 = race.headings[0]
	var perp := Vector2(-h0.y, h0.x)
	var used := {}
	# remi (13 déc.) : chaque niveau plus dur, « difficile » vraiment difficile
	# remi (14 déc.) : trop fortes, on n'a pas l'impression de se battre -> niveaux resserrés
	# (la polaire recalée et l'élastique font le reste : on reste au contact du paquet)
	var mu: float = [0.0, 0.42, 0.64, 0.84][level]
	_duel_cd = _rng.randf_range(4.0, 8.0)
	# remi : le paquet c'est bien, mais il faut un outsider ou deux. Une échappée (n'attend pas
	# le joueur, un peu plus rapide) et une à la traîne (ne revient pas au contact), pas toujours.
	var roles: Array = []
	roles.resize(n)
	roles.fill("")
	if n >= 4 and level >= 1:
		var order := range(n)
		order.shuffle()
		if _rng.randf() < 0.75:
			roles[order[0]] = "escape"
		if _rng.randf() < 0.6:
			roles[order[1]] = "drop"
	# places sur la ligne : une ou deux IA juste à côté du joueur (on part au contact),
	# les autres réparties sur la largeur
	var pl: Windsurfer = main.player
	var pl_lat := clampf((Vector2(pl.pos.x, pl.pos.z) - race.start_c).dot(perp), -Race.LINE_HALF * 0.8, Race.LINE_HALF * 0.8)
	var slots: Array = []
	var n_near := mini(n, 1 if level == 1 else 2)
	var near_s := 1.0 if _rng.randf() < 0.5 else -1.0
	for k in n_near:
		var s_k := near_s if k == 0 else -near_s
		slots.append(clampf(pl_lat + s_k * _rng.randf_range(6.0, 10.0), -Race.LINE_HALF * 0.95, Race.LINE_HALF * 0.95))
	var tries := 0
	while slots.size() < n and tries < 400:
		tries += 1
		var la := _rng.randf_range(-0.9, 0.9) * Race.LINE_HALF
		if absf(la - pl_lat) < 5.0:
			continue
		var ok := true
		for o in slots:
			if absf(la - float(o)) < 7.0:
				ok = false
				break
		if ok:
			slots.append(la)
	while slots.size() < n:
		slots.append(_rng.randf_range(-0.9, 0.9) * Race.LINE_HALF)
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = "race"
		p.skill = clampf(_rng.randfn(mu, 0.07), 0.15, 0.98)
		p.aggr = clampf(_rng.randfn(0.5, 0.25), 0.0, 1.0)
		p.lazy = 0.4
		p.brake = false
		p.configure()
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, "foil" if race.format == "foil" else "race", p.skill, used))
		var lat: float = slots[i]
		# attente loin derrière la ligne (le joueur est à race.spawn_back ~150 m) : assez loin pour
		# se lancer et arriver lancé ; les voisines du joueur attendent à sa hauteur
		var v_run := _polar(absf(p._twa_of(h0)), p)
		var hover := clampf(v_run * _rng.randf_range(6.0, 9.0) + 12.0, 45.0, race.spawn_back * 0.8)
		if i < n_near:
			hover = race.spawn_back * _rng.randf_range(0.82, 0.92)
		# couloir d'approche : droit vers la ligne si ça se navigue, sinon au près serré (régate
		# classique) ou au grand largue, du bord où elle attend : un seul bord, sans virer
		var hs0 := 1.0 if _rng.randf() < 0.5 else -1.0
		var tw_h := p._twa_of(h0)
		var s_h := signf(p._twa_of(perp * hs0))
		var app := h0
		if absf(tw_h) < p.twa_up + deg_to_rad(6.0) or absf(tw_h) > p.twa_dn - deg_to_rad(5.0):
			app = p._dir_of_twa(s_h * clampf(absf(tw_h), p.twa_up + deg_to_rad(6.0), p.twa_dn - deg_to_rad(5.0)))
		# jamais plus loin que ce qu'elle peut couvrir lancée pendant la procédure (au près on
		# avance moins vite et en biais : l'attente se rapproche)
		var path := minf(hover / maxf(app.dot(h0), 0.4), _polar(absf(p._twa_of(app)), p) * (Race.PREP_S - 6.0) + 10.0)
		var slot := race.start_c + perp * lat - app * path
		var sp: Vector2 = _wet_point(slot)
		# où elle compte être au coup de canon (m derrière la ligne) : 1 à 8 m, les bons plus près ;
		# environ une fois sur 20, elle se trompe et part trop tôt (départ volé, retour derrière)
		var off := lerpf(3.0, 9.0, pow(_rng.randf(), lerpf(0.8, 1.8, p.skill)))
		if level == 1:
			off = lerpf(4.0, 14.0, _rng.randf())
		# au plus un départ volé voulu par course (remi : 3-4 par course, c'était trop)
		if _rng.randf() < 0.035 and not _ocs_used:
			_ocs_used = true
			off = -_rng.randf_range(2.0, 7.0)
		mem[i] = {"leg": 0, "lat": lat, "off": off, "go": false, "gun": false, "ocs": false, "fin": -1.0,
			# erreur d'estimation de sa propre vitesse (temps de lancement plus ou moins bien jugé)
			"perr": clampf(_rng.randfn(1.0, lerpf(0.05, 0.015, p.skill)), 0.9, 1.1),
			"hover": hover, "hs": hs0, "slot": sp, "app": app,
			"prev_side": -1.0, "aim": Vector2.ZERO, "aim_k": -1, "miss": false, "wide": false, "stuck": 0.0,
			"duel": "", "duel_cd": _rng.randf_range(5.0, 20.0), "role": roles[i] if i < roles.size() else "",
			# place visée par l'élastique : avance sur le joueur (m, < 0 = derrière lui), chacune
			# la sienne pour former un paquet étalé autour de lui (facile : surtout derrière)
			"tgt": _race_tgt(roles[i] if i < roles.size() else ""), "counter": 0}
		_rb[i] = 0.0
		_rb_t[i] = 0.0
		_shadow[i] = 0.0
		_kin_err[i] = 0.0
		_kin_fall[i] = 0.0
		_err_cd[i] = _rng.randf_range(25.0, 60.0)
		# en attente : voile choquée, en travers de la ligne (on la longe, sans s'en approcher)
		p.jibe_only = race.format != "classic"
		var hs: float = mem[i].hs
		var tw0 := p._twa_of(perp * hs)
		var tw1 := signf(tw0 if absf(tw0) > 0.01 else 1.0) * clampf(absf(tw0), p.twa_up + deg_to_rad(8.0), p.twa_dn)
		_spawn(i, sp, p._dir_of_twa(tw1))

## Avance visée sur le joueur (m) selon le niveau et le rôle : le paquet se forme autour de lui.
func _race_tgt(role: String) -> float:
	if role == "escape":
		return 60.0
	if role == "drop":
		return -70.0
	var mean: float = [0.0, -22.0, -6.0, 8.0][level]
	return clampf(mean + _rng.randfn(0.0, 22.0), -50.0, 50.0)

func _equip(i: int, g: Dictionary) -> void:
	var w: Windsurfer = riders[i]
	w.set_meta("sport", "")
	if w.is_wing():
		w.set_wing(false)
	w.gear_over = g
	w.apply_gear()
	pilots[i].over = float(g.get("over", 0.0))
	# couleurs : décor de voile propre à l'IA, teinte multipliée sur le pont
	_sail_material(w, g)
	var hull_mi := w.board.get_node_or_null("Hull") as MeshInstance3D if w.board else null
	if hull_mi and hull_mi.mesh and hull_mi.mesh.get_surface_count() > 0:
		var m0 := hull_mi.mesh.surface_get_material(0)
		if m0 is BaseMaterial3D:
			var dm := (m0 as BaseMaterial3D).duplicate() as BaseMaterial3D
			dm.albedo_color = g.get("deck_tint", Color.WHITE)
			hull_mi.set_surface_override_material(0, dm)
	_tier[i] = -1

## Voile d'IA : shader léger (sail_ai.gdshader, sans copie d'écran) et décor procédural
## propre à l'IA (AiGear : "sail_design", tiré par SailDesign.random_ai). Elle ne suit plus le
## décor CUSTOM du joueur.
func _sail_material(w: Windsurfer, g: Dictionary) -> void:
	var rig = w.rig
	if rig == null or rig._mat_sail == null:
		return
	rig.use_lite_shader()
	var d = g.get("sail_design")
	if d is Dictionary:
		rig.set_design(d, false)
	else:
		rig.follow_player = false

func _spawn(i: int, p: Vector2, dir: Vector2) -> void:
	var w: Windsurfer = riders[i]
	var y := atan2(-dir.x, -dir.y)
	w.respawn({"pos": Vector3(p.x, 0.0, p.y), "yaw": y})
	_kin_clear_fall(w)
	w.visible = true
	w.ai_loose = 0.7 if mode == "race" or mode == "speed" else 1.0
	w.ai_mood_new()
	w.ai_mood_step(0.0, true)
	trails.reset(i)
	_kin[i] = false
	_tier[i] = -1
	# départ lancé quand il y a du vent : pas douze planchistes plantés à l'arrêt
	if Settings.wind_kts >= 12.0 and mode == "free":
		w.dbg_plane()
		w.vf = maxf(w.plane_on + 1.5, 6.0)
		w.vh = Vector3(-sin(y), 0, -cos(y)) * w.vf
	w.score = 0

# --- Déplacement simplifié (IA loin ou hors écran) -----------------------------------------

## Vitesse de croisière selon l'angle au vent (m/s), sans physique : une polaire grossière.
## Polaire cinématique (m/s), recalée le 14 déc. sur la physique complète (tools/polar_test.tscn :
## planchiste piloté par AiPilot, 9 allures x 6 vents). Avant, une formule vent x coefficient
## allait 1,3 à 2,5 fois plus vite que la vraie physique au près, au grand largue et dès 13 nds :
## les IA hors écran (toutes sauf les 2 plus proches) semaient le joueur sans qu'il les voie.
## Planing (vent de référence ~21 nds) : nœuds par TWA ; en dessous de 12-18 nds, mode archimédien.
const POLAR_TWA := [35.0, 45.0, 55.0, 62.0, 75.0, 90.0, 110.0, 130.0, 145.0, 160.0, 180.0]
const POLAR_PLAN := [4.0, 13.0, 15.5, 16.5, 18.5, 21.0, 24.0, 25.0, 20.0, 14.0, 10.0]
const POLAR_DISP := [0.15, 0.36, 0.45, 0.5, 0.5, 0.5, 0.47, 0.42, 0.38, 0.35, 0.3]

static func _polar_lookup(tbl: Array, a: float) -> float:
	if a <= POLAR_TWA[0]:
		return tbl[0]
	for k in range(1, POLAR_TWA.size()):
		if a <= POLAR_TWA[k]:
			var u := (a - float(POLAR_TWA[k - 1])) / (float(POLAR_TWA[k]) - float(POLAR_TWA[k - 1]))
			return lerpf(float(tbl[k - 1]), float(tbl[k]), u)
	return tbl[tbl.size() - 1]

## Polaire du windfoil (Foil Race, 16 déc.) : nœuds par TWA, mesurée en physique complète
## (banc _fpolar : AiPilot skill 0,7, voile race 0,9 x conseillée) à 13,5 / 18 / 24 nds
## (aile 1750, 1750, 1450). Vole dès 45-50°, pointe à 110°, décroche au grand largue.
const POLAR_FOIL_KTS := [13.5, 18.0, 24.0]
const POLAR_FOIL := [
	[3.0, 9.9, 17.5, 20.4, 21.8, 23.3, 24.0, 18.3, 11.2, 6.7, 5.5],
	[9.0, 16.8, 20.0, 21.3, 23.6, 25.6, 26.6, 18.4, 13.4, 12.0, 9.5],
	[11.0, 19.3, 21.7, 22.5, 25.9, 27.8, 29.3, 20.7, 21.0, 16.0, 12.5],
]

func _polar_foil(a: float, kts: float) -> float:
	var t0 := _polar_lookup(POLAR_FOIL[0], a)
	var t1 := _polar_lookup(POLAR_FOIL[1], a)
	var t2 := _polar_lookup(POLAR_FOIL[2], a)
	if kts <= 13.5:
		# sous 13,5 nds le foil ne décolle presque plus : vitesse de coque
		return lerpf(minf(t0, _polar_lookup(POLAR_DISP, a) * kts), t0, smoothstep(10.0, 13.5, kts))
	if kts <= 18.0:
		return lerpf(t0, t1, (kts - 13.5) / 4.5)
	return lerpf(t1, t2, clampf((kts - 18.0) / 6.0, 0.0, 1.3))

func _polar(twa_abs: float, p: AiPilot) -> float:
	var a := rad_to_deg(twa_abs)
	var kts := Settings.wind_kts
	if p.w != null and p.w.foil:
		return clampf(_polar_foil(a, kts) / 1.944 * lerpf(0.88, 1.02, p.skill), 1.2, 17.0)
	var plan := _polar_lookup(POLAR_PLAN, a) * clampf(1.0 + 0.012 * (kts - 21.0), 0.85, 1.2)
	var disp := _polar_lookup(POLAR_DISP, a) * kts
	var v_kts := lerpf(disp, maxf(plan, disp), smoothstep(12.0, 18.0, kts))
	return clampf(v_kts / 1.944 * lerpf(0.88, 1.02, p.skill), 1.2, 17.0)

func _to_kin(i: int) -> void:
	var w: Windsurfer = riders[i]
	_kin[i] = true
	_kin_v[i] = w.vh.length()
	_kin_pen[i] = 0.0
	_kin_turn[i] = 0.0
	_kin_yr[i] = clampf(w.yaw_rate, -1.0, 1.0)
	_kin_man[i] = 0
	_kin_aul[i] = 0.0
	_kin_drop[i] = 0.0
	if w.state != Windsurfer.S.SAILING:
		w.state = Windsurfer.S.SAILING
	w.vy = 0.0
	w.pitch = 0.0
	_kin_clear_fall(w)
	_kin_dirty[i] = true     # repose planche, voile et rider (sinon pose figée en l'air ou en manœuvre)
	w.lod = 2
	if _tier[i] != 2:
		_set_tier(i, 2)

## Bascule en cinématique : efface tout l'état visuel d'une chute ou d'une manœuvre en cours.
## remi (12 déc.) : riders IA « en vol » à côté de leur planche (fly_off d'une catapulte figé)
## et voiles du mauvais côté (flip_anim d'un empannage figé = voile dessinée sur l'ancien bord).
func _kin_clear_fall(w: Windsurfer) -> void:
	w.flip_anim = 0.0
	w.fly_off = Vector3.ZERO
	w.fly_v = Vector3.ZERO
	w._fly_landed = true
	w._sink = 0.0
	w._loop_k = 0.0
	w._fall_fading = false
	w._flat_k = 0.0
	w._tumble_reset()
	w._rig_tilt = 0.2
	w.air_spin = 0.0
	w.fall_t = 0.0
	if w.rider:
		w.rider.transform = Transform3D.IDENTITY
		if w.rider.has_method("snap_pose"):
			w.rider.snap_pose()

## Réglage de voile approximatif en cinématique (le calcul aéro de _step n'y tourne pas) :
## vent apparent ramené vers l'avant par la vitesse, wishbone bordé en conséquence.
func _kin_sail(w: Windsurfer, p: AiPilot) -> void:
	var vk := clampf(w.vf / 12.0, 0.0, 1.0)
	w.awa = w.twa * lerpf(1.0, 0.5, vk)
	w.sheet = 0.3 if p.brake else 0.85
	w.sheet_angle = clampf(absf(w.awa) - 0.3, 0.12, 1.75)
	w.hooked = w.planing > 0.5
	w.flip_anim = 0.0

## Hauteur de vol d'une IA en foil en cinématique (m) : 0 sur la coque.
static func _kin_foil_h(w: Windsurfer) -> float:
	return smoothstep(0.0, 1.0, w.foil_fly) * 0.5 if w.foil else 0.0

func _to_full(i: int) -> void:
	var w: Windsurfer = riders[i]
	_kin[i] = false
	_tier[i] = -1
	var v: float = _kin_v[i]
	var fwd := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	w.state = Windsurfer.S.SAILING
	if v > w.plane_on:
		w.dbg_plane()
	w.vf = v
	w.vh = fwd * v
	w.yaw_rate = float(_kin_yr[i])
	w.visible = true
	if w.rider.has_method("snap_pose"):
		w.rider.snap_pose()

const KIN_DRY := -0.45        # m : fond à partir duquel une IA simplifiée n'avance plus

## IA simplifiées : terre ou haut-fond juste devant (la sonde du choix de bord ne regarde que la route vers
## la bouée, et les deux bords peuvent finir au sec). Choisit le cap le plus dégagé ; vrai tant qu'on le suit.
func _kin_land(i: int, dt: float) -> bool:
	var w: Windsurfer = riders[i]
	var terr = main.terrain
	_kin_esc[i] = maxf(float(_kin_esc[i]) - dt, 0.0)
	var v := float(_kin_v[i])
	var ah := maxf(9.0, v * 1.5)
	var dir := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	if terr.height_fast(w.pos.x + dir.x * ah, w.pos.z + dir.z * ah) < -1.0 \
			and terr.height_fast(w.pos.x + dir.x * ah * 0.5, w.pos.z + dir.z * ah * 0.5) < -1.0:
		return float(_kin_esc[i]) > 0.0
	if float(_kin_esc[i]) > 1.2:
		return true      # déjà en train de tourner
	var from: float = pilots[i]._from_yaw()
	var best := -1e9
	for k in 16:
		var y := w.yaw + TAU * float(k) / 16.0
		var deep := 0.0
		for d: float in [8.0, 18.0, 32.0, 50.0]:
			deep += clampf(-terr.height_fast(w.pos.x - sin(y) * d, w.pos.z - cos(y) * d), -2.0, 3.0)
		var sc := deep - 0.8 * absf(wrapf(y - w.yaw, -PI, PI))
		if absf(wrapf(y - from, -PI, PI)) < deg_to_rad(42.0):
			sc -= 4.0      # face au vent : seulement s'il n'y a rien d'autre
		if sc > best:
			best = sc
			_kin_esc_y[i] = y
	_kin_esc[i] = 2.2
	return true

func _kin_step(i: int, dt: float) -> void:
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	if w.true_wind.length() < 0.1:
		var wd := Settings.wind_to_dir() * Settings.wind_ms()
		w.true_wind = Vector3(wd.x, 0.0, wd.y)
	var pp := Vector2(w.pos.x, w.pos.z)
	var s := w.side
	var beta := p._twa_of(p.goal - pp) if p.has_goal else s * deg_to_rad(100.0)
	var ab := absf(beta)
	var want := beta
	var flip := false
	_kin_cd[i] = float(_kin_cd[i]) - dt
	_kin_bord[i] = float(_kin_bord[i]) + dt
	var man := int(_kin_man[i])
	if ab < p.twa_up:
		want = s * p.twa_up
		# au près : bords jusqu'à peu avant la layline, comme la physique complète (AiPilot._decide,
		# marge tack_margin propre à chaque IA et retirée à chaque virement) ; avant, elle virait dès
		# que la bouée passait de l'autre côté de l'axe du vent : petits bords de 7 s en zigzag
		flip = float(_kin_bord[i]) > 6.0 and beta * s < -(p.twa_up - p.tack_margin)
	elif ab > p.twa_dn:
		want = s * p.twa_dn
		# vent arrière : empannage près de la layline de l'autre bord (pas à chaque degré)
		flip = beta * s < 0.0 and ab < p.twa_dn + deg_to_rad(12.0) + p.tack_margin * 0.5
	elif beta * s < 0.0:
		flip = true
	# fond ou bord de carte devant : on change de bord (sonde toutes les 0,5 s)
	if not flip and float(_kin_cd[i]) <= 0.0:
		_kin_cd[i] = 0.5
		if not p._safe_dir(p._dir_of_twa(s * absf(want)), 45.0):
			flip = true
	if flip and man == 0 and float(_kin_pen[i]) <= 0.0:
		var upwind := ab < deg_to_rad(90.0) and not p.jibe_only
		# slalom : on tourne par le vent arrière (empannage), jamais face au vent
		_kin_turn[i] = s if p.jibe_only else 0.0
		# contournement de bouée : sens du virage imposé (empannage = par le vent arrière)
		if p.force_man == "jibe":
			_kin_turn[i] = s
			upwind = false
		elif p.force_man == "tack":
			_kin_turn[i] = -s
			upwind = true
		s = -s
		w.side = s
		man = 1 if upwind else 2
		_kin_man[i] = man
		_kin_aul[i] = 0.0
		_kin_wan[i] = 0.0
		p.tack_margin = deg_to_rad(_rng.randf_range(4.0, 22.0))
		# manœuvre ratée de temps en temps (plus souvent chez les débutants) : elle repart lentement
		if mode == "race" and _rng.randf() < lerpf(0.3, 0.05, p.skill) * _lvl_err():
			_kin_err[i] = _rng.randf_range(2.5, 5.0)
		_kin_dirty[i] = true
		_kin_bord[i] = 0.0
		_kin_pose[i] = 2.6       # la voile change de côté pendant le virage, puis se règle sur le nouveau bord
		_kin_cd[i] = 2.0
	want = s * absf(want)
	# cap qui flotte (pas de ligne tirée à la règle) : écart lent tiré au hasard, plus large chez les
	# débutants, + petite houle de cap au rythme des vagues ; auloffée = lofe franchement 1-2 s
	var dev := 0.0
	if man == 0:
		_kin_wan_cd[i] = float(_kin_wan_cd[i]) - dt
		if float(_kin_wan_cd[i]) <= 0.0:
			_kin_wan_cd[i] = _rng.randf_range(2.5, 7.0)
			_kin_wan_t[i] = _rng.randfn(0.0, p.noise_amp * 0.9 + deg_to_rad(1.0))
		_kin_wan[i] = lerpf(float(_kin_wan[i]), float(_kin_wan_t[i]), 1.0 - exp(-0.45 * dt))
		dev = float(_kin_wan[i]) + deg_to_rad(1.3) * sin(main.time_s * (1.1 + 0.07 * i) + i * 1.7)
		if float(_kin_aul[i]) > 0.0:
			_kin_aul[i] = float(_kin_aul[i]) - dt
			dev -= deg_to_rad(24.0) * sin(clampf(float(_kin_aul[i]) / 1.6, 0.0, 1.0) * PI)
	var a_w := clampf(absf(want) + dev, p.twa_up * 0.9, deg_to_rad(168.0))
	var yt := p._from_yaw() + s * a_w
	if _kin_land(i, dt):
		yt = float(_kin_esc_y[i])
		_kin_turn[i] = 0.0
	var err := wrapf(yt - w.yaw, -PI, PI)
	var kt := float(_kin_turn[i])
	if kt != 0.0:
		if absf(err) < 0.2:
			_kin_turn[i] = 0.0
		elif signf(err) != kt:
			err += kt * TAU
	# rotation progressive : vitesse de rotation bornée et accélération bornée, freinage à
	# l'approche du cap (pas de pivot à vitesse constante ni d'arrêt sec). Empannage = grand arc
	# dont le rayon dépend du niveau (vitesse gardée, comme la physique du jibe), virement = pivot.
	var rmax := 0.42
	var racc := 0.7
	if man == 1:
		rmax = 1.25
		racc = 1.6
	elif man == 2:
		# même rayon que la physique du jibe (Windsurfer._jibe_steer, JK_CARVE) : accélération
		# latérale ~5 m/s², appui plus serré chez les débutantes ; lent = pivot
		var cj := lerpf(0.3, 0.0, p.skill)
		var vj := float(_kin_v[i])
		rmax = clampf(5.2 * (0.95 + 0.7 * cj) / maxf(vj, 5.0), 0.3, 1.0) if vj > 5.0 else 0.75
		racc = 1.0
	if float(_kin_esc[i]) > 0.0:
		rmax = 1.4
		racc = 2.2
	var r_t := signf(err) * minf(rmax, sqrt(2.0 * racc * absf(err)))
	_kin_yr[i] = move_toward(float(_kin_yr[i]), r_t, racc * 1.6 * dt)
	w.yaw += float(_kin_yr[i]) * dt
	if man != 0 and (absf(err) < 0.1 or float(_kin_bord[i]) > 9.0):
		_kin_man[i] = 0
		man = 0
		_kin_pen[i] = 0.8          # petit délai avant une autre manœuvre
	_kin_pen[i] = maxf(float(_kin_pen[i]) - dt, 0.0)
	w.twa = wrapf(w.yaw - p._from_yaw(), -PI, PI)
	if mode == "race" or mode == "free":
		_kin_errors(i, dt)
	var mk := 1.0
	if man == 1:
		mk = 0.35            # virement : la planche s'arrête presque, puis relance
	elif man == 2:
		# empannage en grand arc : vitesse gardée si ça planait (mieux chez les bonnes)
		mk = lerpf(0.86, 0.97, p.skill) if float(_kin_v[i]) > 5.0 else 0.6
	if float(_kin_aul[i]) > 0.0:
		mk *= 0.75
	if float(_kin_drop[i]) > 0.0:
		_kin_drop[i] = float(_kin_drop[i]) - dt
		mk *= 0.55           # décroché : repart en archimède quelques secondes
	var vt := _polar(absf(w.twa), p) * mk * (1.0 + float(_rb[i]) - float(_shadow[i]))
	# rafales visibles : la même aide que pour le joueur (vent + poussée), ~+12 % au cœur
	vt *= 1.0 + 0.12 * main.wind.patch01(w.pos.x, w.pos.z)
	if float(_kin_err[i]) > 0.0:
		vt *= 0.3
	if float(_kin_fall[i]) > 0.0:
		vt = 0.0
	if float(_kin_esc[i]) > 0.0 and absf(err) > 0.5:
		vt = minf(vt, 3.0)          # demi-tour devant la terre : elle ralentit pour tourner court
	if p.brake:
		vt = minf(vt, 1.3)          # voile choquée (attente du départ, on cède le passage)
	elif p.lazy > 0.0:
		vt *= lerpf(1.0, 0.55, p.lazy)
	var acc := START_ACC if mode == "race" else 0.9
	_kin_v[i] = move_toward(float(_kin_v[i]), vt, dt * (acc if vt > float(_kin_v[i]) else (5.0 if float(_kin_fall[i]) > 0.0 else 2.5)))
	var fwd := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	w.vf = _kin_v[i]
	w.vh = fwd * w.vf
	var nx := w.pos + w.vh * dt
	var gnd: float = main.terrain.height_fast(nx.x, nx.z)
	if gnd > KIN_DRY and gnd > main.terrain.height_fast(w.pos.x, w.pos.z):
		_kin_v[i] = minf(float(_kin_v[i]), 1.0)      # jamais sur la terre : sur place le temps de tourner
	else:
		w.pos = nx
	if w.foil:
		# windfoil en cinématique : en vol au-dessus de la vitesse de décollage (avec un peu
		# d'hystérésis), planche ~0,5 m au-dessus de l'eau, coupe du foil à la surface
		var v_to := w._foil_v_to()
		var fly_t := 1.0 if w.vf > v_to * (1.0 if w.foil_fly > 0.5 else 1.08) else 0.0
		w.foil_fly = move_toward(w.foil_fly, fly_t, dt * 1.5)
		w.planing = w.foil_fly
	else:
		w.planing = 1.0 if w.vf > w.plane_on else 0.0
	w.pos.y = w.water_h + _kin_foil_h(w)

## Rafales visibles (fil rafales, 14 déc.) : de temps en temps, une IA repère une plaque sombre
## pas trop loin de sa route et s'y dirige, comme un régatier qui lit le plan d'eau. Pas parfait :
## les bonnes regardent plus loin et plus souvent, les débutantes en ratent beaucoup, et aucune
## ne fait un grand détour (au plus ~35° de sa route) ni ne s'en occupe près d'une bouée.
func _gust_seek(_i: int, m: Dictionary, p: AiPilot, pp: Vector2, mk: Vector2, dt: float) -> void:
	# slalom (empannages seulement) et vent arrière : pas de chasse aux rafales, un écart de cap y
	# déclenche des empannages en série
	if p.jibe_only or absf(p._twa_of(p.goal - pp)) > deg_to_rad(140.0) \
			or not main.wind.has_method("nearest_patch") or str(m.get("duel", "")) != "" or m.get("back", false):
		m.gust = Vector2.INF
		return
	if pp.distance_to(mk) < 70.0:
		m.gust = Vector2.INF
		return
	m.gust_cd = float(m.get("gust_cd", _rng.randf_range(2.0, 8.0))) - dt
	var gc: Vector2 = m.get("gust", Vector2.INF)
	if float(m.gust_cd) <= 0.0:
		m.gust_cd = _rng.randf_range(lerpf(9.0, 3.0, p.skill), lerpf(16.0, 7.0, p.skill))
		gc = Vector2.INF
		# regarde le plan d'eau... ou pas
		if _rng.randf() < lerpf(0.3, 0.85, p.skill):
			var np: Dictionary = main.wind.nearest_patch(pp.x, pp.y, lerpf(70.0, 160.0, p.skill))
			if not np.is_empty() and float(np.d) > 0.0:
				gc = np.c
		m.gust = gc
	if gc == Vector2.INF:
		return
	if main.wind.patch01(pp.x, pp.y) > 0.35:
		m.gust = Vector2.INF          # dedans : on reprend la route (la plaque descend avec nous)
		return
	var to_goal := p.goal - pp
	var to_gust := gc - pp
	if to_goal.length() < 1.0 or to_gust.length() < 1.0:
		return
	var ang := absf(to_goal.angle_to(to_gust))
	if ang > deg_to_rad(35.0):
		m.gust = Vector2.INF
		return
	# cap entre la route et la rafale (pas droit dessus : on ne sacrifie pas tout)
	var dir := (to_goal.normalized() * 0.45 + to_gust.normalized() * 0.55).normalized()
	p.set_goal(pp + dir * 120.0)

## Erreurs crédibles en cinématique (course) : chute de temps en temps (hors écran ou loin),
## plus fréquente chez les débutants et dans le vent fort ; le joueur est prévenu si c'est un
## adversaire direct.
func _kin_errors(i: int, dt: float) -> void:
	_kin_err[i] = maxf(float(_kin_err[i]) - dt, 0.0)
	_kin_fall[i] = maxf(float(_kin_fall[i]) - dt, 0.0)
	_err_cd[i] = float(_err_cd[i]) - dt
	if float(_err_cd[i]) > 0.0 or float(_kin_aul[i]) > 0.0 or float(_kin_drop[i]) > 0.0:
		return
	if mode == "race" and main.race.phase != "racing":
		return
	_err_cd[i] = _rng.randf_range(20.0, 50.0) * (1.6 if mode == "free" else 1.0)
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	var pl: Windsurfer = main.player
	var d := w.pos.distance_to(pl.pos)
	var lv := _lvl_err() if mode == "race" else 1.0
	var pk := lerpf(0.45, 0.06, p.skill) * lv * (0.6 + 0.8 * smoothstep(14.0, 30.0, Settings.wind_kts))
	if w.visible and d < 160.0 or mode == "free":
		# en vue (pas de chute en cinématique, elle se verrait) : petites fautes visibles qui
		# cassent la ligne droite. Auloffée dans la surpuissance, décrochage du planing dans les molles.
		if _rng.randf() >= minf(pk * 1.6 + 0.08, 0.7) or int(_kin_man[i]) != 0:
			return
		if w.vf > w.plane_on and Settings.wind_kts < 17.0 and _rng.randf() < 0.55:
			_kin_drop[i] = _rng.randf_range(2.5, 5.0)
		elif absf(w.twa) > deg_to_rad(65.0):
			_kin_aul[i] = 1.6
		return
	if _rng.randf() >= pk:
		return
	_kin_fall[i] = _rng.randf_range(5.0, 9.0)

## Fréquence des erreurs selon le niveau (facile : plus d'erreurs ; difficile : rares).
func _lvl_err() -> float:
	return [1.0, 1.5, 1.0, 0.55][level]

## Point d'eau profonde le plus proche (évite d'apparaître sur un haut-fond).
func _wet_point(p: Vector2) -> Vector2:
	var t = main.terrain
	if t.depth_at(p.x, p.y) > 4.0:
		return p
	for r in range(1, 30):
		for k in 12:
			var a := TAU * k / 12.0
			var q := p + Vector2(cos(a), sin(a)) * r * 15.0
			if t.depth_at(q.x, q.y) > 4.0:
				return q
	return p

# --- Bouées du mode libre -------------------------------------------------------------------

## A : devant la plage, par ~4 m de fond ; B : au large, à ~430 m, sur un bord de travers
## (aller et retour au reaching, sans tirer de bords).
func _place_free_marks() -> void:
	var t = main.terrain
	var spawn: Dictionary = main.free_spawn()
	var sp: Vector3 = spawn.get("pos", Vector3(-96, 0, -95))
	var ax := sp.x + 40.0
	mark_a = _depth_point(ax, 4.5)
	var wd: Vector2 = Settings.wind_to_dir()
	var from := -wd
	var best := Vector2(mark_a.x, mark_a.y - CIRCUIT_LEN)
	var best_s := -1e9
	for k in 72:
		var a := TAU * k / 72.0
		var u := Vector2(sin(a), -cos(a))
		var twa := absf(rad_to_deg(u.angle_to(from)))
		if twa < 62.0 or twa > 125.0:
			continue
		var b := mark_a + u * CIRCUIT_LEN
		var ok := true
		for s in range(1, 9):
			var q := mark_a + u * CIRCUIT_LEN * s / 8.0
			if t.depth_at(q.x, q.y) < 5.0 or not Terrain.ai_box().grow(200.0).has_point(q):
				ok = false
				break
		if not ok:
			continue
		var score := -u.y * 2.0 - absf(twa - 95.0) / 40.0
		if score > best_s:
			best_s = score
			best = b
	mark_b = best
	_buoys[0].pos = mark_a
	_buoys[1].pos = mark_b
	for b in _buoys:
		b.off = Vector2.ZERO
		b.vel = Vector2.ZERO
		b.node.visible = true
	_update_buoys(0.0, true)

## Point face à la plage (abscisse x) où le fond atteint `depth` m.
func _depth_point(x: float, depth: float) -> Vector2:
	var t = main.terrain
	var z: float = t.shore_z(x) - 10.0
	for k in 400:
		if t.depth_at(x, z) >= depth:
			return Vector2(x, z)
		z -= 5.0
	return Vector2(x, z)

func _update_buoys(dt: float, snap: bool) -> void:
	var waves = main.waves
	var t: float = main.time_s
	var k := 1.0 if snap else clampf(dt * 4.0, 0.0, 1.0)
	for b in _buoys:
		if not b.node.visible:
			continue
		if not snap and dt > 0.0:
			var vel: Vector2 = b.vel
			var off: Vector2 = b.off
			vel += (-off * 2.5 - vel * 1.6) * dt
			off += vel * dt
			b.vel = vel
			b.off = off
		var bp: Vector2 = b.pos + b.off
		var s: Vector4 = waves.sample(bp.x, bp.y, t)
		var up := Vector3(-s.y, 1.0, -s.z).normalized()
		var cur: Vector3 = b.up
		cur = cur.lerp(up, k).normalized()
		b.up = cur
		var bs := Basis(Quaternion(Vector3.UP, cur)) * Basis(Vector3.UP, b.spin)
		b.node.transform = Transform3D(bs, Vector3(bp.x, s.x - 0.42, bp.y))

func free_marks() -> Array:
	if mode != "free":
		return []
	return [Vector3(mark_a.x, 0.0, mark_a.y), Vector3(mark_b.x, 0.0, mark_b.y)]

# --- Boucle --------------------------------------------------------------------------------

var us_step := 0
var us_vis := 0
var last_us := 0              # coût du dernier tick (µs), pour les tests et le journal de perfs

func tick(dt: float) -> void:
	if spots != null and mode == "free":
		spots.tick(dt)
	if mode == "" or _active == 0:
		last_us = 0
		return
	var t0 := Time.get_ticks_usec()
	# cadence sous 45 images/s : les IA au-delà de 12 m sont encore un peu espacées
	_dt_avg = lerpf(_dt_avg, minf(dt, 0.1), 0.05)
	_late = _dt_avg > (0.0200 if _late else 0.0222)
	var cam: Camera3D = main.camera
	var cp := cam.global_position
	var _cf := -cam.global_transform.basis.z
	# écran partagé : la vue du joueur 2 compte aussi (distance la plus courte, visible dans
	# l'une ou l'autre vue) ; avant, une IA près du J2 mais hors de la vue du J1 disparaissait
	var cam2: Camera3D = null
	if main.split != null and main.split.active and main.split.rig2 != null:
		cam2 = main.split.rig2
	var cp2 := cam2.global_position if cam2 != null else cp
	if mode == "free":
		_update_buoys(dt, false)
		_buzz_cd -= dt
		if _buzz_cd <= 0.0:
			_buzz_cd = _rng.randf_range(10.0, 25.0)
			_maybe_buzz()
		_free_t += dt
		_show_cd -= dt
		if _show_cd <= 0.0:
			_show_cd = _rng.randf_range(4.0, 9.0)
			_maybe_show()
	elif mode == "speed":
		_speed_watch_player()
	else:
		_race_t += dt
		_rb_cd -= dt
		_duel_cd -= dt
		if _rb_cd <= 0.0:
			_rb_cd = 0.5
			_rubber_band()
			_maybe_duel()
	# les deux IA les plus proches seulement peuvent avoir la physique complète
	var vis_used := false       # une IA proche a déjà recalculé sa toile et son corps sur cette image
	var near_a := -1
	var near_b := -1
	var da := 1e9
	var db := 1e9
	for i in _active:
		var dd: float = minf(riders[i].pos.distance_squared_to(cp), riders[i].pos.distance_squared_to(cp2))
		if mode == "free" and str(mem[i].get("task", "")) == "show":
			dd *= 0.2      # frime autour du joueur : physique complète en priorité (jibes animés)
		if dd < da:
			near_b = near_a
			db = da
			near_a = i
			da = dd
		elif dd < db:
			near_b = i
			db = dd
	for i in _active:
		var w: Windsurfer = riders[i]
		var p: AiPilot = pilots[i]
		p.brake = false
		PerfLog.b()
		if mode == "free":
			_free_task(i, dt)
		elif mode == "speed":
			_speed_task(i, dt)
		else:
			_race_task(i, dt)
		if not (mode == "race" and _race_duel(i, dt)):
			_avoid_player(i)
		if mode == "race" and not main.race.nature.groups.is_empty():
			p.set_goal(main.race.nature.detour(Vector2(w.pos.x, w.pos.z), p.goal, p.skill))
		if mode == "race" and main.race.phase == "prep":
			_line_guard(i)
		PerfLog.e("ia_taches")
		PerfLog.b()
		var d := minf(w.pos.distance_to(cp), w.pos.distance_to(cp2))
		var on_screen := cam.is_position_in_frustum(w.pos + Vector3.UP * 2.0) or cam.is_position_in_frustum(w.pos + Vector3.UP * 5.5)
		if cam2 != null and not on_screen:
			on_screen = cam2.is_position_in_frustum(w.pos + Vector3.UP * 2.0) or cam2.is_position_in_frustum(w.pos + Vector3.UP * 5.5)
		# physique complète : proche et à l'écran (ou tout près, pour les frôlements et collisions)
		var want_full := (i == near_a or i == near_b) and ((d < FULL_RANGE and on_screen) or d < 30.0)
		if dbg_full >= 0:
			want_full = dbg_full == 1     # banc : tout en physique (1) ou tout en cinématique (0)
		if w.is_wing():
			want_full = false    # wing : cinématique et pose de wing_mode.gd seulement
		if want_full != (not _kin[i]):
			if want_full:
				_to_full(i)
			elif w.state == Windsurfer.S.SAILING or not on_screen or d > FULL_RANGE * 1.5:
				_to_kin(i)
		PerfLog.e("ia_vue")
		var t1 := Time.get_ticks_usec()
		if not _kin[i]:
			var tier := 0 if d < 40.0 else 1
			w.lod = tier
			# perfs (14 déc.) : toile et corps recalculés à chaque image seulement tout près (la planche et le
			# gréement bougent toujours à chaque image, seule la forme de la toile et la pose attendent)
			# 26 déc. (PC de remi : les deux IA proches prenaient 10 ms par image sur 22) : hors écran, 1 image
			# sur 8 ; à l'écran, chaque image sous VIS_NEAR seulement, et jamais les deux IA sur la même image
			if on_screen:
				w.vis_every = 1 if d < VIS_NEAR else (2 if d < 25.0 else (3 if d < 45.0 else 4))
				if _late and d > 12.0:
					w.vis_every += 1
			else:
				w.vis_every = 8
			if w.vis_every > 1 and w.vis_due():
				if vis_used:
					w.vis_every += 1
				vis_used = true
			elif w.vis_every == 1:
				vis_used = true
			w.rig.uh_near = on_screen and d < 16.0
			if tier != _tier[i]:
				_set_tier(i, tier)
			if not w.visible:
				w.visible = true
			p.update(dt)
			w.ai_mood_step(dt)
			_gesture_tick(i, d, dt, true)
			# deux sous-pas seulement si l'image est vraiment longue (avant : dès 55 images/s, donc
			# toujours sur un PC à 30-50 images/s, ce qui doublait la physique des IA proches)
			var ns := 2 if (tier == 0 and dt > 1.0 / 38.0) else 1
			for k in ns:
				PerfLog.b()
				w._step(dt / ns)
				PerfLog.e("ia_physique")
			var rbs := float(_rb[i]) - float(_shadow[i])
			if rbs != 0.0 and w.state == Windsurfer.S.SAILING and w.vf > 2.0:
				w.vf *= 1.0 + rbs * dt * 1.6
				w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * w.vf + Vector3(0.0, w.vh.y, 0.0)
			var t2 := Time.get_ticks_usec()
			PerfLog.b()
			w._update_visuals(dt)
			PerfLog.e("ia_visuel")
			us_step += t2 - t1
			us_vis += Time.get_ticks_usec() - t2
		else:
			# déplacement seul ; rien n'est dessiné hors écran
			PerfLog.b()
			_kin_step(i, dt)
			PerfLog.e("ia_kin")
			var t2 := Time.get_ticks_usec()
			var vis := on_screen and d < GEAR_RANGE
			if w.visible != vis:
				w.visible = vis
			if vis:
				if _tier[i] != 2:
					_set_tier(i, 2)
				# posée sur l'eau : hauteur de la vague sous la planche (1 image sur 3, sinon elle flotte)
				# wing proche : à chaque image, le foil décalé d'une image sur 3 se voyait en petites marches
				if (Engine.get_process_frames() + i) % 3 == 0 or (w.is_wing() and d < 60.0):
					var ws: Vector4 = main.waves.sample(w.pos.x, w.pos.z, main.time_s)
					w.water_h = ws.x
					w._last_ws = ws
					w.pos.y = w.water_h + _kin_foil_h(w)
					if w.foil:
						w._update_fin()
				w.global_position = w.pos
				# planche qui suit la vague (tangage) et gîte dans les courbes (avant : posée à plat,
				# raide comme un jouet) ; valeurs lissées, vague lue 1 image sur 3 comme la hauteur
				var lw: Vector4 = w._last_ws
				var slope := lw.y * -sin(w.yaw) + lw.z * -cos(w.yaw)
				var p_t := clampf(atan(slope) * 0.8, -0.18, 0.18)
				# chacune sa gîte, qui respire lentement : elle bouge à chaque image sans recalculer la pose
				var hl := deg_to_rad(1.2 + 2.2 * sin(i * 2.4) + 1.5 * sin(main.time_s * (0.5 + 0.06 * i) + i * 2.1))
				var r_t := clampf(float(_kin_yr[i]) * w.vf * 0.05 - w.side * hl, -0.4, 0.4)
				var sk := 1.0 - exp(-6.0 * dt)
				_kin_pitch[i] = lerpf(float(_kin_pitch[i]), p_t, sk)
				_kin_roll[i] = lerpf(float(_kin_roll[i]), r_t, sk)
				# wing : tangage et gîte sont portés par la planche dans wing_mode.gd ; les remettre ici
				# faisait alterner deux orientations d'une image à l'autre (les wings vibraient)
				if w.is_wing():
					w.rotation = Vector3(0.0, w.yaw, 0.0)
				else:
					w.rotation = Vector3(float(_kin_pitch[i]), w.yaw, float(_kin_roll[i]))
				# pose de la voile et du rider : animée pendant ~1-2,6 s après un changement de bord
				# ou un gros changement d'allure, puis figée (avant : UNE image à dt 0,016 ; les
				# lissages n'avançaient que de 20 %, la voile restait sur l'ancien bord)
				if absf(wrapf(w.twa - float(_kin_ptwa[i]), -PI, PI)) > 0.3:
					_kin_pose[i] = maxf(float(_kin_pose[i]), 1.0)
				# départ ou fin de planing : le corps change de posture (avant, il gardait la précédente)
				if not w.is_wing() and bool(_kin_pl[i]) != (w.planing > 0.5):
					_kin_pl[i] = w.planing > 0.5
					_kin_pose[i] = maxf(float(_kin_pose[i]), 2.0)
				var living := _kin_living(i, d, dt)
				# perf (remi 14 déc.) : la pose animée n'est calculée qu'une image sur 2-4 selon la
				# distance (2 à 8), avec le temps cumulé : une pose complète coûte autant que celle du joueur
				_kin_vacc[i] = float(_kin_vacc[i]) + dt
				# wing toute proche : à chaque image, sinon la hauteur saute de 1 à 2 cm une image sur deux
				var k_every := (1 if w.is_wing() and d < 25.0 else 2) if d < 40.0 else (3 if d < 100.0 else (5 if d < 200.0 else 8))
				var busy_g := _kin_pump(i, d, dt)
				busy_g = _gesture_tick(i, d, dt, false) or busy_g
				if busy_g:
					_kin_pose[i] = maxf(float(_kin_pose[i]), 0.3)     # pose calculée tant que le geste dure
				elif living:
					k_every += 1
				var k_now: bool = _kin_dirty[i] or (Engine.get_process_frames() + i) % k_every == 0
				if w.is_wing() and k_now and d < 260.0:
					w.wing_ctl.call("ai_visuals", minf(float(_kin_vacc[i]), 0.2), float(_kin_yr[i]))
					_kin_dirty[i] = false
					_kin_pose[i] = 0.0
				if (_kin_dirty[i] or float(_kin_pose[i]) > 0.0) and k_now:
					_kin_sail(w, p)
					w.ai_mood_step(minf(float(_kin_vacc[i]), 0.1))
					w.lod = 2
					# la voile passe de l'autre côté quand la planche franchit le lit du vent
					# (pas dès la décision de changer de bord, planche encore sur l'ancien cap)
					var s_real := w.side
					if absf(w.twa) > 0.15 and absf(w.twa) < PI - 0.15:
						w.side = 1.0 if w.twa >= 0.0 else -1.0
					if _kin_dirty[i]:
						_kin_dirty[i] = false
						_kin_pose[i] = maxf(float(_kin_pose[i]), 1.0)
						w._rig_snap = true     # voile posée d'un coup du bon côté
					w.vis_every = 1
					w.rig.uh_near = false
					w._update_visuals(minf(float(_kin_vacc[i]), 0.1))
					w.rotation = Vector3(float(_kin_pitch[i]), w.yaw, float(_kin_roll[i]))
					w.side = s_real
					_kin_ptwa[i] = w.twa
				if k_now:
					_kin_vacc[i] = 0.0
				# pas de gel avec les mains loin du wishbone : une seconde de plus au maximum
				if float(_kin_pose[i]) > 0.0:
					_kin_pose[i] = float(_kin_pose[i]) - dt
					if float(_kin_pose[i]) <= 0.0:
						var re: Variant = w.rider.get("reach_error")
						if not w.is_wing() and d < RIDER_RANGE and re is float and float(re) > 0.02 and float(_kin_ext[i]) < 1.0:
							_kin_ext[i] = float(_kin_ext[i]) + dt
							_kin_pose[i] = 0.001
						else:
							_kin_ext[i] = 0.0
							_kin_pose[i] = 0.0
			us_step += t2 - t1
			us_vis += Time.get_ticks_usec() - t2
		PerfLog.b()
		trails.track(i, w, main.time_s)
		_stuck_check(i, dt)
		PerfLog.e("ia_trainee")
	if mode == "race":
		_player_shadow(dt)
	PerfLog.b()
	trails.send(riders, _active, cp, main.time_s, main.ocean)
	PerfLog.e("ia_trail_build")
	PerfLog.b()
	_collisions(dt)
	PerfLog.e("ia_collisions")
	last_us = Time.get_ticks_usec() - t0

func _set_tier(i: int, tier: int) -> void:
	_tier[i] = tier
	var w: Windsurfer = riders[i]
	var rg: Array = []
	var gg: Array = []
	_collect(w.rider, rg)
	for c in w.hull.get_children():
		if c != w.rider:
			_collect(c, gg)
	# ombres : seulement l'IA la plus proche (planche et voile), jamais le rider
	var shadow_rider := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow_gear := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tier == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for gi in rg:
		gi.cast_shadow = shadow_rider
		gi.visibility_range_end = RIDER_RANGE
		gi.visibility_range_end_margin = 30.0
	for gi in gg:
		gi.cast_shadow = shadow_gear
		gi.visibility_range_end = GEAR_RANGE
		gi.visibility_range_end_margin = 60.0

func _stuck_check(i: int, dt: float) -> void:
	var w: Windsurfer = riders[i]
	var m: Dictionary = mem[i]
	if w.vh.length() < 1.0 and w.state != Windsurfer.S.AIR:
		m.stuck = float(m.get("stuck", 0.0)) + dt
	else:
		m.stuck = 0.0
	if float(m.stuck) > 45.0:
		m.stuck = 0.0
		_respawn_ai(i)

func _respawn_ai(i: int) -> void:
	var p := mark_a.lerp(mark_b, _rng.randf_range(0.2, 0.8)) if mode == "free" else Vector2(riders[i].pos.x, riders[i].pos.z)
	if mode == "speed":
		var sr: SpeedRun = main.disc.speed
		p = sr.a - sr.dir * (SpeedRun.RUN_IN + 40.0) + Vector2(-sr.dir.y, sr.dir.x) * float(mem[i].get("lane", 15.0))
		mem[i].phase = "climb"
	if mode == "race":
		var race: Race = main.race
		var tgt := _race_target(i)
		p = p.lerp(tgt, 0.3)
		if race.phase == "prep":
			p = race.start_c - race.headings[0] * race.spawn_back * 0.8
	p = _wet_point(p)
	var dir := Vector2(-Settings.wind_to_dir().y, Settings.wind_to_dir().x)
	if mode == "speed":
		dir = main.disc.speed.dir
	_spawn(i, p, dir)

func _on_died(_reason: String, i: int) -> void:
	var w: Windsurfer = riders[i]
	pilots[i].crashes += 1
	if w._safe_hist.size() > 0 and not _reason.begins_with("Trop longtemps") and not _reason.begins_with("Perdu"):
		w.recover()
	else:
		_respawn_ai(i)

## Petits gestes (1er janv., remi) : regarder derrière, sa montre, régler son harnais, effleurer l'eau d'une
## main. Chacun son délai (10 à 32 s), jamais deux fois le même geste à moins de 9 s d'écart dans le groupe, et
## la main dans l'eau seulement à l'aise. Une manœuvre, un pompage ou une rafale ramène la main. Vrai tant qu'un geste dure.
func _gesture_tick(i: int, d: float, dt: float, full: bool) -> bool:
	var w: Windsurfer = riders[i]
	if w.is_wing() or not (w.rider is MeshyRider):
		return false
	var r := w.rider as MeshyRider
	var p: AiPilot = pilots[i]
	var calm: bool = w.state == Windsurfer.S.SAILING and w.pump_anim <= 0.0 and w.flip_anim <= 0.0 and not p.busy() and not p.brake \
			and (int(_kin_man[i]) == 0 if not full else w.force_ratio < 1.3 and p._pu_n <= 0)
	if r.gesture_name() != "":
		# les deux mains restent au wishbone pour regarder derrière : il peut pomper en même temps
		if (w.state != Windsurfer.S.SAILING or p.busy()) if r.gesture_name() in MeshyRider.GEST_HOLD else (not calm or w.planing < 0.35):
			r.gesture_stop()
		if full:
			w.ai_hand_drip(dt)
		return true
	_ge_cd[i] = float(_ge_cd[i]) - dt
	if float(_ge_cd[i]) > 0.0 or not calm or d > 90.0 or w.vf < 2.0:
		return false
	# un seul adversaire simplifié calcule sa pose à la fois (même limite que les changements d'allure)
	if not full and (_live_i >= 0 and _live_i != i and _kin[_live_i] and riders[_live_i].visible and float(_kin_pose[_live_i]) > 0.0):
		return false
	_ge_cd[i] = _rng.randf_range(0.8, 2.5)
	var race_on: bool = mode == "speed" or (mode == "race" and main.race.phase == "racing")
	var in_h: bool = w.planing > 0.9 and w.hooked and w.foil_fly < 0.5      # le harnais tient la voile : une main peut lâcher
	var w_k := {"derriere": 1.0, "voile": 1.2, "etire": 0.0 if race_on else 0.8}
	var fw := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	var alone := true
	for j in _active + 1:
		var q: Windsurfer = riders[j] if j < _active else main.player
		if j == i or not q.visible:
			continue
		var rel := q.pos - w.pos
		if rel.length() < 14.0:
			alone = false
		if rel.length() < 45.0 and rel.dot(fw) < -4.0:
			w_k["derriere"] = 2.2      # quelqu'un le suit
	if in_h:
		w_k["visage"] = 0.5 if race_on else 1.1
		if not alone and not race_on and mode != "race":
			w_k["signe"] = 1.2
		w_k["harnais"] = 0.5 if race_on else 1.0
		if r.watch_sd == r._back_sd() and not race_on:
			w_k["montre"] = 1.2
		var sl: Vector4 = w._last_ws
		if alone and not race_on and mode != "race" and p.skill > 0.45 and p.nerve < 0.75 and Settings.wind_kts < 27.0 \
				and absf(sl.y) + absf(sl.z) < 0.16 and w.vf > 6.0 and absf(w.twa) > deg_to_rad(70.0) and absf(w.twa) < deg_to_rad(125.0) \
				and w.planing > 0.97 and not p._hazard and (not full or (w.force_ratio > 0.45 and w.force_ratio < 1.05 and absf(w.roll) < 0.2)):
			w_k["eau"] = 1.6
	var sum := 0.0
	for k: String in w_k.keys():
		if main.time_s - float(_ge_last.get(k, -99.0)) < 9.0:
			w_k.erase(k)
		else:
			sum += float(w_k[k])
	var x := _rng.randf() * sum
	for k: String in w_k:
		x -= float(w_k[k])
		if x <= 0.0:
			if r.gesture(k, _rng.randf_range(0.92, 1.18)):
				_ge_last[k] = main.time_s
				_ge_cd[i] = _rng.randf_range(8.0, 24.0) * (1.6 if _late else 1.0)
				if not full:
					_live_i = i
				return true
			break
	return false

## Pompage des adversaires simplifiés : mêmes séries que les autres (AiPilot.nerve), pour partir au planing. Le
## geste est celui du joueur (Windsurfer.pump_anim). Deux à la fois au plus, chacun demande le calcul de sa pose.
func _kin_pump(i: int, d: float, dt: float) -> bool:
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	w.pump_anim = maxf(w.pump_anim - dt * Windsurfer.PUMP_RATE, 0.0)
	_kin_pu_t[i] = float(_kin_pu_t[i]) - dt
	var twa := absf(w.twa)
	var can: bool = not w.is_wing() and w.planing < 0.5 and w.vf > 1.5 and not p.brake and p.lazy < 0.5 and int(_kin_man[i]) == 0 \
			and twa > deg_to_rad(65.0) and twa < deg_to_rad(145.0) and float(_kin_fall[i]) <= 0.0 and float(_kin_err[i]) <= 0.0 and d < 90.0
	if not can:
		_kin_pu[i] = 0
		return w.pump_anim > 0.0
	if float(_kin_pu_t[i]) <= 0.0:
		if int(_kin_pu[i]) <= 0:
			var n := 0
			for j in _active:
				if j != i and _kin[j] and int(_kin_pu[j]) > 0:
					n += 1
			if n >= (1 if _late else 2):
				return false
			_kin_pu[i] = _rng.randi_range(2, 3) + roundi(p.nerve * 5.0 * _rng.randf_range(0.5, 1.2))
		w.pump_anim = 1.0
		_kin_v[i] = float(_kin_v[i]) + 0.12
		_kin_pu[i] = int(_kin_pu[i]) - 1
		_kin_pu_t[i] = p.pump_gap() if int(_kin_pu[i]) > 0 else p.pump_rest()
	return w.pump_anim > 0.0 or int(_kin_pu[i]) > 0

## IA simplifiée : sa pose est figée hors manœuvre (chaque calcul coûte autant que celui du joueur). Toutes
## les 7 à 15 s, ou peu après l'entrée dans une rafale, elle change d'allure pendant 1,4 s ; une seule à la fois,
## deux fois moins souvent si le jeu passe sous 45 images/s. Vrai pendant ce changement.
func _kin_living(i: int, d: float, dt: float) -> bool:
	var w: Windsurfer = riders[i]
	if w.is_wing():
		return false
	_kin_live[i] = float(_kin_live[i]) - dt
	var in_gust: bool = main.wind.patch01(w.pos.x, w.pos.z) > 0.35
	if in_gust and not _kin_gust[i]:
		_kin_live[i] = minf(float(_kin_live[i]), _rng.randf_range(0.2, 1.5))
	_kin_gust[i] = in_gust
	if _live_i == i:
		if float(_kin_pose[i]) > 0.0:
			return int(_kin_man[i]) == 0
		_live_i = -1
	if float(_kin_live[i]) > 0.0 or d > RIDER_RANGE or float(_kin_pose[i]) > 0.0:
		return false
	if _live_i >= 0 and _kin[_live_i] and riders[_live_i].visible and float(_kin_pose[_live_i]) > 0.0:
		return false
	_live_i = i
	_kin_live[i] = _rng.randf_range(7.0, 15.0) * (2.0 if _late else 1.0)
	_kin_pose[i] = 1.4
	w.ai_mood_new(0 if in_gust else -1)
	return true

var _live_i := -1

# --- Mode libre : tâches ---------------------------------------------------------------------

func _circuit_goal(i: int) -> Vector2:
	var m: Dictionary = mem[i]
	var ab := mark_b - mark_a
	var perp := Vector2(-ab.y, ab.x).normalized()
	var tgt := mark_b if m.to_b else mark_a
	if m.has("end"):
		return m.end
	# on vise un peu au-delà de la bouée, dans son couloir : le virage se fait autour
	return tgt + perp * float(m.lane) * 0.35 + ab.normalized() * (25.0 if m.to_b else -25.0)

## Nouveau bord du mode libre. Avant, toutes allaient d'une bouée à l'autre, donc sur deux caps parallèles. Un
## bord sur trois tourne encore la bouée ; sinon elle va où elle veut de ce côté du plan d'eau, plus près ou
## plus loin, sur l'allure (62 à 128 degrés du vent) la plus différente de celles des autres.
func _new_leg(i: int) -> void:
	var m: Dictionary = mem[i]
	m.erase("end")
	if _rng.randf() < 0.33:
		return
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	var pp := Vector2(w.pos.x, w.pos.z)
	var ab := mark_b - mark_a
	var perp := ab.orthogonal().normalized()
	var ctr: Vector2 = spots.spot().get("c", pp) if spots != null else pp
	var rad := float(spots.spot().get("r", 1e9)) * 0.9 if spots != null else 1e9
	var best := -1e9
	for k in 10:
		var q := (mark_b if m.to_b else mark_a) + ab * _rng.randf_range(-0.25, 0.12) * (1.0 if m.to_b else -1.0) \
				+ perp * _rng.randf_range(-0.4, 0.4) * ab.length()
		var dq := q - pp
		if dq.length() < 90.0 or q.distance_to(ctr) > rad or main.terrain.depth_at(q.x, q.y) < 5.0 or not p._safe_dir(dq.normalized(), dq.length()):
			continue
		var tw := absf(rad_to_deg(p._twa_of(dq)))
		if tw < 62.0 or tw > 128.0:
			continue
		var sc := _rng.randf() * 0.15
		var near := 0.6
		for j in _active:
			if j != i and riders[j].visible:
				near = minf(near, absf(wrapf(atan2(-dq.x, -dq.y) - riders[j].yaw, -PI, PI)))
		sc += near
		if sc > best:
			best = sc
			m.end = q

func _free_task(i: int, dt: float) -> void:
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	m.t = float(m.t) + dt
	var pp := Vector2(w.pos.x, w.pos.z)
	if spots != null and str(m.task) != "circuit" and pp.distance_to(spots.spot().get("c", pp)) > float(spots.spot().get("r", 1e9)):
		_next_task(i, "wave" if spots.is_wave() else "circuit")   # sorti de la zone : il rentre
	match str(m.task):
		"circuit":
			var g := _circuit_goal(i)
			p.set_goal(g)
			var buoy := mark_b if m.to_b else mark_a
			if (not m.has("end") and pp.distance_to(buoy) < 45.0) or pp.distance_to(g) < 30.0:
				m.to_b = not m.to_b
				m.laps = int(m.laps) + 1
				_new_leg(i)
				if int(m.laps) >= 2 and _rng.randf() < 0.5:
					_next_task(i)
		"wave":
			# va-et-vient dans les vagues de bord : sortie face aux vagues (sauts), retour en surfant
			if float(m.t) < 0.05 or pp.distance_to(m.wp) < 30.0:
				m.out = not m.out
				var x: float = mark_a.x + _rng.randf_range(-220.0, 220.0)
				m.wp = spots.wave_point(m.out) if spots != null else _depth_point(x, 11.0 if m.out else 4.5)
			p.set_goal(m.wp)
			p.jump_rate = 0.85 if m.out else 0.15
			if float(m.t) > 150.0:
				_next_task(i)
		"explore", "speedrun":
			p.set_goal(m.wp)
			if pp.distance_to(m.wp) < 40.0 or float(m.t) > 120.0:
				_next_task(i, "circuit")
		"show":
			_show_task(i, dt)
		"buzz":
			var pl: Windsurfer = main.player
			var pv := Vector2(pl.vh.x, pl.vh.z)
			var side := Vector2(-pv.y, pv.x).normalized() * 6.0 * float(m.get("bs", 1.0))
			var tgt := Vector2(pl.pos.x, pl.pos.z) + pv * 1.2 + side
			p.set_goal(tgt)
			var d: float = pp.distance_to(Vector2(pl.pos.x, pl.pos.z))
			if float(m.t) > 25.0 or d > 300.0 or pl.state == Windsurfer.S.FALL or pl.state == Windsurfer.S.WATER:
				_next_task(i, "circuit")

func _next_task(i: int, force := "") -> void:
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	p.configure()
	if mode == "free":
		_rb[i] = 0.0
	var task := force
	if task == "":
		var r := _rng.randf()
		match p.style:
			"wave":
				task = "wave" if r < 0.75 else "circuit"
			"speed":
				task = "speedrun" if r < 0.35 else "circuit"
			"jump":
				task = "circuit" if r < 0.5 else ("explore" if r < 0.8 else "wave")
			_:
				task = "explore" if r < 0.4 else ("wave" if r < 0.55 else "circuit")
	if spots != null:   # spot : on reste autour des bouées, ou dans la zone de vague
		if spots.is_wave():
			task = task if task in ["show", "buzz"] else "wave"
		elif not task in ["show", "buzz"]:
			task = "circuit"
	m.task = task
	m.t = 0.0
	m.laps = 0
	if not m.has("calm"):      # en balade, certains naviguent voile un peu choquée, moins vite
		m.calm = _rng.randf_range(0.0, 0.28) if p.style in ["free", "wave"] else _rng.randf_range(0.0, 0.1)
	p.lazy = 0.0 if task in ["show", "buzz", "speedrun"] else float(m.calm)
	var pp := Vector2(riders[i].pos.x, riders[i].pos.z)
	match task:
		"explore":
			m.wp = _random_water(pp, 250.0, 550.0)
		"speedrun":
			# long bord de travers, le plus loin possible
			var from := -Settings.wind_to_dir()
			var s := 1.0 if _rng.randf() < 0.5 else -1.0
			var u := from.rotated(s * deg_to_rad(_rng.randf_range(100.0, 120.0)))
			m.wp = _clip_water(pp, u, 650.0)
		"wave":
			m.out = false
			m.wp = spots.wave_point(false) if spots != null else _depth_point(mark_a.x + _rng.randf_range(-200.0, 200.0), 11.0)
		"circuit":
			var ab := mark_b - mark_a
			m.to_b = (pp - mark_a).dot(ab) < ab.length_squared() * 0.5
			_new_leg(i)
			p.set_goal(_circuit_goal(i))
		"show":
			# la 2e IA tourne plus large et plus loin devant : les deux ne se croisent pas
			var others := 0
			for k in _active:
				if k != i and str(mem[k].get("task", "")) == "show":
					others += 1
			m.ph = "go"
			m.s = 1.0
			m.n = 0
			m.leg = 0.0
			m.max = _rng.randi_range(3, 6)
			m.hw = _rng.randf_range(14.0, 20.0) + others * 9.0
			m.lead = _rng.randf_range(1.0, 1.6) + others * 1.2
			m.show_at = _clock()

func _random_water(c: Vector2, rmin: float, rmax: float) -> Vector2:
	var t = main.terrain
	for k in 30:
		var a := _rng.randf() * TAU
		var q := c + Vector2(cos(a), sin(a)) * _rng.randf_range(rmin, rmax)
		var bx := Terrain.ai_box()
		q.x = clampf(q.x, bx.position.x, bx.end.x)
		q.y = clampf(q.y, bx.position.y, bx.end.y)
		if t.depth_at(q.x, q.y) > 6.0:
			return q
	return mark_b

func _clip_water(c: Vector2, u: Vector2, ln: float) -> Vector2:
	var t = main.terrain
	var last := c
	for k in range(1, 27):
		var q := c + u * ln * k / 26.0
		if t.depth_at(q.x, q.y) < 6.0 or not Terrain.ai_box().grow(200.0).has_point(q):
			break
		last = q
	return last if last.distance_to(c) > 120.0 else mark_b

## Frimeur : un bon planchiste vient frôler le joueur quand il plane.
func _maybe_buzz() -> void:
	var pl: Windsurfer = main.player
	if pl.state != Windsurfer.S.SAILING or pl.planing < 0.4:
		return
	var best := -1
	var bd := 220.0
	for i in _active:
		var p: AiPilot = pilots[i]
		if p.style == "speed" or p.skill < 0.5 or str(mem[i].task) == "buzz" or str(mem[i].task) == "show":
			continue
		var d: float = riders[i].pos.distance_to(pl.pos)
		if d < bd and riders[i].state == Windsurfer.S.SAILING:
			bd = d
			best = i
	if best >= 0 and _rng.randf() < 0.6:
		_next_task(best, "buzz")
		mem[best].bs = 1.0 if _rng.randf() < 0.5 else -1.0

func _clock() -> float:
	return _free_t

## Délire de planchiste : des IA viennent souvent enchaîner des jibes autour du joueur.
## Une (deux s'il y a du monde) à la fois, la plus proche disponible.
func _maybe_show() -> void:
	var pl: Windsurfer = main.player
	if pl == null:
		return
	var cap := 1 if _active <= 3 else 2
	var cur := 0
	for i in _active:
		if str(mem[i].get("task", "")) == "show":
			cur += 1
	if cur >= cap:
		return
	var best := -1
	var bd := 500.0
	for i in _active:
		var t := str(mem[i].get("task", ""))
		if t == "show" or t == "buzz" or pilots[i].skill < 0.3:
			continue
		# chacun son tour : pas la même IA deux fois de suite
		if _clock() - float(mem[i].get("show_at", -1e9)) < 50.0:
			continue
		if riders[i].state != Windsurfer.S.SAILING:
			continue
		var d: float = riders[i].pos.distance_to(pl.pos)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		_next_task(best, "show")

## Jibes autour du joueur : l'IA tire des bords de travers de part et d'autre d'un point devant
## lui (dans le champ de la caméra), un peu sous le vent de sa route, et jibe à chaque bout.
## Physique complète (vrais jibes animés) dès qu'elle est proche et à l'écran.
func _show_task(i: int, dt: float) -> void:
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	var pl: Windsurfer = main.player
	var pp := Vector2(w.pos.x, w.pos.z)
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var d := pp.distance_to(plp)
	# le joueur à l'eau (chute, waterstart) : elles continuent de tourner autour de lui
	if d > 450.0 or float(m.t) > 90.0 or (m.ph == "go" and float(m.t) > 45.0):
		_next_task(i, "circuit")
		return
	var pv := Vector2(pl.vh.x, pl.vh.z)
	var fwd := pv.normalized() if pv.length() > 1.5 else Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var wd := Settings.wind_to_dir().normalized()
	var c := Vector2(-wd.y, wd.x)               # axe en travers du vent : bords de travers, jibes aux bouts
	var hw := float(m.hw)
	var base := plp + pv * float(m.lead) + fwd * 13.0 + wd * 6.0
	# elle suit le rythme du joueur (élastique arcade, seulement en retard)
	_rb[i] = 0.18 * clampf((d - 30.0) / 90.0, 0.0, 1.0)
	if str(m.ph) == "go":
		p.set_goal(base)
		if pp.distance_to(base) < hw + 30.0:
			m.ph = "loop"
			# elle file vers le bout opposé à celui où elle arrive
			m.s = -1.0 if (pp - base).dot(c) > 0.0 else 1.0
			m.leg = 0.0
		return
	if pp.distance_to(base) > hw + 60.0:
		m.ph = "go"            # décrochée (le joueur a filé) : elle revient d'abord à sa hauteur
		return
	m.leg = float(m.leg) + dt
	p.set_goal(base + c * float(m.s) * hw)
	if w.state != Windsurfer.S.SAILING or p.busy():
		return
	var x := (pp - base).dot(c) * float(m.s)    # avancée vers le bout visé
	if float(m.leg) > 2.5 and (x > hw * 0.55 or (float(m.leg) > 9.0 and x > -hw * 0.3)):
		if int(m.n) >= int(m.max):
			_next_task(i, "circuit")
			return
		m.s = -float(m.s)
		m.leg = 0.0
		m.n = int(m.n) + 1
		p.set_goal(base + c * float(m.s) * hw)
		p.jibe_now()

# --- Course -------------------------------------------------------------------------------------

## Manœuvre qu'impose le contournement d'une bouée : virage de h_in vers h_out du côté de la
## bouée (sgn = Race.mark_side). S'il passe par le vent arrière : empannage ; par le vent
## debout : virement ; sinon aucun changement de bord.
func _round_man(h_in: Vector2, h_out: Vector2, sgn: float) -> String:
	var a0 := atan2(h_in.y, h_in.x)
	var arc := fposmod(sgn * (atan2(h_out.y, h_out.x) - a0), TAU)
	if arc < 0.05:
		arc = TAU if h_in.dot(h_out) < 0.0 else 0.0
	var dw := Settings.wind_to_dir()
	var rd := fposmod(sgn * (atan2(dw.y, dw.x) - a0), TAU)
	var ru := fposmod(sgn * (atan2(-dw.y, -dw.x) - a0), TAU)
	# vent pile au début ou à la fin du virage (bouée au vent, porte) : rien à imposer
	var near_end := func(r: float) -> bool: return r < 0.3 or absf(r - arc) < 0.3 or r > TAU - 0.3
	if near_end.call(rd) or near_end.call(ru):
		return ""
	if rd < arc and (ru >= arc or rd < ru):
		return "jibe"
	if ru < arc:
		return "tack"
	return ""

## Trajectoire d'une bouée d'empannage (remi 17 déc. : elles empannaient 30-50 m trop loin derrière la
## bouée, passaient à 8-16 m, et se faisaient gratter dans les virages). Racing line : arc de cercle
## tangent aux deux bords, dont le sommet (apex) passe à c mètres de la bouée, bouée à l'intérieur du
## virage ; on arrive donc large, on entame le virage AVANT la bouée et on repart large de l'autre côté.
## Rayon = celui du jibe de la physique (accélération latérale ~5,7 m/s2). Vide si le virage est trop
## ouvert ou trop fermé pour un arc simple (alors l'ancien guidage s'applique).
func _arc_plan(p: AiPilot, mk: Vector2, h_in: Vector2, h_out: Vector2, sgn: float) -> Dictionary:
	if sgn == 0.0:
		return {}
	var a_in := atan2(h_in.y, h_in.x)
	var dlt := fposmod(sgn * (atan2(h_out.y, h_out.x) - a_in), TAU)
	if dlt < 0.6 or dlt > 3.7:
		return {}
	var v_est := _polar(deg_to_rad(125.0), p) * 0.92
	var rad := clampf(v_est * v_est / (5.2 * 1.1), 16.0, 38.0)
	# distance du sommet à la bouée : les bonnes frôlent, les débutantes passent plus large ; de
	# temps en temps une grosse faute (elle se fait déborder)
	var c := lerpf(7.0, 2.2, p.skill) + absf(_rng.randfn(0.0, lerpf(4.0, 0.7, p.skill)))
	if _rng.randf() < lerpf(0.12, 0.01, p.skill):
		c += _rng.randf_range(6.0, 12.0)
	c = clampf(c, 2.0, 22.0)
	var th_m := a_in + sgn * dlt * 0.5
	var r_m := Vector2(-sin(th_m), cos(th_m))
	var cen := mk + r_m * sgn * (rad - c)
	return {"C": cen, "R": rad, "sgn": sgn, "a_in": a_in, "dlt": dlt, "h_out": h_out, "h_in": h_in}

## But d'une IA sur son arc : entrée tout droit, puis point de l'arc quelques mètres devant (poursuite).
func _arc_goal(arc: Dictionary, pp: Vector2, v: float, skill: float = 0.5) -> Vector2:
	var cen: Vector2 = arc.C
	var rad: float = arc.R
	var sg: float = arc.sgn
	var a_in: float = arc.a_in
	var dlt: float = arc.dlt
	var look := clampf(v * lerpf(1.3, 0.95, skill), 10.0, 28.0)
	var pt := func(th: float) -> Vector2:
		return cen - Vector2(-sin(th), cos(th)) * sg * rad
	var e_pt: Vector2 = pt.call(a_in)
	var rel := pp - cen
	var th_p := atan2(rel.y, rel.x) + sg * PI * 0.5
	var phi := sg * wrapf(th_p - a_in, -PI, PI)
	var dist_e := pp.distance_to(e_pt)
	# pas encore sur l'arc : on vise l'entrée (un peu en avant pour ne pas la manquer)
	if phi < 0.05 and (dist_e > look * 1.4 or rel.length() > rad * 1.5):
		return e_pt + (arc.h_in as Vector2) * look * 0.5
	if phi >= dlt:
		return (pt.call(a_in + sg * dlt) as Vector2) + (arc.h_out as Vector2) * look
	var phi_g := phi + look / rad
	if phi_g >= dlt:
		return (pt.call(a_in + sg * dlt) as Vector2) + (arc.h_out as Vector2) * (phi_g - dlt) * rad
	return pt.call(a_in + sg * phi_g)

func _race_target(i: int) -> Vector2:
	var race: Race = main.race
	var m: Dictionary = mem[i]
	var leg := int(m.leg)
	var n := race.headings.size()
	if leg <= 0:
		return race.start_c
	if leg >= n:
		return race.finish_c
	return race.gybe_marks[leg - 1]

const START_ACC := 1.5         # m/s² : accélération d'un lancement (modèle du chrono de départ, = _kin_step en course)

## Temps (s) pour parcourir ln mètres en partant de v0 et en accélérant (acc) jusqu'à vt.
static func _t_run(ln: float, v0: float, vt: float, acc: float) -> float:
	if ln <= 0.0:
		return 0.0
	var a := minf(v0, vt)
	var t_acc := (vt - a) / acc
	var d_acc := (a + vt) * 0.5 * t_acc
	if d_acc >= ln:
		return (-a + sqrt(a * a + 2.0 * acc * ln)) / acc
	return t_acc + (ln - d_acc) / vt

## Procédure de départ d'une IA : attente lente loin derrière la ligne, puis lancement calculé
## pour couper la ligne à pleine vitesse au coup de canon, m.off mètres derrière (1 à 8 m).
## Boucle fermée : le temps de lancement est réestimé à chaque image depuis la vitesse réelle ;
## en avance, elle choque un instant ; à l'heure, pleine puissance jusqu'à la ligne.
func _start_prep(i: int, m: Dictionary, p: AiPilot, w: Windsurfer, pp: Vector2, side0: float, h0: Vector2, perp0: Vector2) -> void:
	var race: Race = main.race
	var cd := race.countdown
	var off := float(m.off)
	var tgt := race.start_c + perp0 * float(m.lat) - h0 * off
	var dv := tgt - pp
	var dl := dv.length()
	var dir := dv / maxf(dl, 0.01)
	# cap navigable vers le point (au près on serre le vent : la ligne approche moins vite)
	var tw := p._twa_of(dir)
	var sailable := absf(tw) >= p.twa_up and absf(tw) <= p.twa_dn
	var app: Vector2 = m.app
	var twc := tw if sailable else p._twa_of(app)
	var hd := dir if sailable else app
	var vmg := maxf(hd.dot(dir), 0.35)
	var vt := _polar(absf(twc), p) * float(m.perr)
	var v := Vector2(w.vh.x, w.vh.z)
	var spd := v.length()
	var along := maxf(v.dot(hd), 0.0)
	# lofer/abattre vers la ligne depuis l'attente en travers : ~1 s
	var turn := lerpf(0.8, 0.0, clampf(along / maxf(spd, 0.5), 0.0, 1.0)) if spd > 0.5 else 0.8
	var t_need := _t_run(dl / vmg, along, vt, START_ACC) + turn
	m.t_need = t_need
	if not m.go and t_need >= cd - 0.2:
		m.go = true
	_rb[i] = 0.0
	if m.go:
		p.lazy = 0.0
		# cap à travers le point visé, sans s'y arrêter : la ligne se coupe lancé
		p.set_goal(tgt + hd * 150.0)
		# en avance : on choque un instant ; en retard : elle force un peu (pompe, cap serré)
		if t_need < cd - 0.15 and cd > 1.5:
			p.brake = true
		elif t_need > cd + 0.3:
			_rb[i] = 0.1
		# elle couperait la ligne avant le top à cette vitesse : on choque (sauf départ volé voulu)
		var v_line := v.dot(h0)
		# (marge de 0,8 s : le PC de remi tourne à 45 FPS, la physique complète freine avec retard)
		if off > 0.0 and cd > 0.1 and v_line > 0.5 and (-side0 - 0.4) / v_line < cd + 0.8:
			p.brake = true
		# déjà sur la ligne avant le top : on la longe voile choquée
		if off > 0.0 and side0 > -0.6 and cd > 0.3:
			p.brake = true
			p.set_goal(pp + perp0 * float(m.hs) * 60.0 - h0 * 8.0)
		return
	# attente à sa place : voile choquée, en longeant la ligne, sans s'en approcher
	p.lazy = 0.9
	p.brake = true
	var slot: Vector2 = m.slot
	var lat_off := (pp - slot).dot(perp0)
	# va-et-vient le long de la ligne, mais plus de changement de bord à l'approche du lancement
	if absf(lat_off) > 12.0 and cd > t_need + 4.0 and app.is_equal_approx(h0):
		m.hs = -signf(lat_off)
	var back := 25.0 if (pp - slot).dot(h0) > 10.0 else 0.0
	p.set_goal(slot + perp0 * float(m.hs) * 40.0 - h0 * back)

## Dernier mot avant le top, après l'évitement du joueur et les collisions de cap : remi voyait
## 3-4 IA par course franchir la ligne trop tôt (l'évitement du joueur posé près de la ligne
## leur redonnait un cap vers l'avant, et en physique complète la voile choquée freine mal).
## Sauf départ volé voulu (off < 0) : si elle couperait la ligne avant le top, on choque ;
## si même en choquant elle ne s'arrête pas à temps, elle abat le long de la ligne.
func _line_guard(i: int) -> void:
	var m: Dictionary = mem[i]
	if float(m.get("off", 1.0)) < 0.0 or int(m.get("leg", 0)) != 0:
		return
	var race: Race = main.race
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	var cd := race.countdown
	if cd < 0.05:
		return
	var h0: Vector2 = race.headings[0]
	var perp0 := Vector2(-h0.y, h0.x)
	var pp := Vector2(w.pos.x, w.pos.z)
	var rel := pp - race.start_c
	if absf(rel.dot(perp0)) > Race.LINE_HALF * 1.6:
		return
	var gap := -rel.dot(h0) - 0.6          # distance restante avant la ligne (avant de la planche)
	var vl := Vector2(w.vh.x, w.vh.z).dot(h0)
	if vl < 0.3:
		return
	if gap < vl * cd:
		p.brake = true
		p.lazy = 0.0
	var dec := 2.5 if _kin[i] else 1.1      # freinage voile choquée (m/s²)
	# distance parcourue jusqu'au top même en choquant tout de suite
	var d_brake := vl * vl / (2.0 * dec) if vl < dec * cd else vl * cd - 0.5 * dec * cd * cd
	if gap < d_brake + 1.0:
		p.brake = true
		var hs := float(m.get("hs", 1.0))
		if hs == 0.0:
			hs = 1.0
		p.set_goal(pp + perp0 * hs * 60.0 - h0 * 10.0)

func _race_task(i: int, dt: float) -> void:
	var race: Race = main.race
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	var pp := Vector2(w.pos.x, w.pos.z)
	var n := race.headings.size()
	var h0: Vector2 = race.headings[0]
	var perp0 := Vector2(-h0.y, h0.x)
	var side0 := (pp - race.start_c).dot(h0)
	var lat0 := (pp - race.start_c).dot(perp0)
	p.brake = false
	p.force_man = ""
	if float(m.fin) >= 0.0:
		# arrivé : on se dégage tranquillement sous le vent de la ligne
		p.lazy = 0.8
		p.set_goal(race.finish_c + race._t * 220.0 + perp0 * float(m.lat) * 3.0)
		return
	var leg := int(m.leg)
	if leg == 0:
		var dline := race.start_c + perp0 * float(m.lat)
		if race.phase == "prep":
			_start_prep(i, m, p, w, pp, side0, h0, perp0)
			m.prev_side = side0
			return
		if race.phase != "prep" and not m.gun:
			m.gun = true
			m.go = true
			# départ volé : au coup de canon, encore au-delà de la ligne -> on revient
			if side0 >= 0.0 and absf(lat0) < Race.LINE_HALF * 1.5:
				m.ocs = true
		if m.ocs:
			p.lazy = 0.3
			p.set_goal(race.start_c - h0 * 40.0 + perp0 * float(m.lat))
			if side0 < -5.0:
				m.ocs = false
			m.prev_side = side0
			return
		p.lazy = 0.0
		p.set_goal(dline + h0 * 60.0)
		# ligne coupée après le canon (tolérant sur le travers : pas de demi-tour pour 10 m)
		if race.phase != "prep" and side0 >= 0.0 and absf(lat0) <= Race.LINE_HALF * 2.0:
			m.leg = 1
			m.aim_k = -1
		m.prev_side = side0
		return
	p.lazy = 0.0
	if leg >= n:
		var hl: Vector2 = race.headings[n - 1]
		var pl := Vector2(-hl.y, hl.x)
		var sf := (pp - race.finish_c).dot(hl)
		var lf := (pp - race.finish_c).dot(pl)
		p.set_goal(race.finish_c + pl * float(m.lat) * 0.6 + hl * 40.0)
		if sf >= 0.0 and absf(lf) <= Race.LINE_HALF * 2.0:
			m.fin = race.elapsed
			race_order.append(i)
		m.prev_side = sf
		return
	# bouées : même règle que le joueur (Race.track_mark, un suivi par IA) : dépasser la bouée
	# en la laissant du bon côté (Race.mark_side), puis franchir la ligne de sortie dans le sens
	# du bord suivant, toujours du bon côté ; porte franchie entre les deux bouées en descendant.
	var k := leg - 1
	var mk: Vector2 = race.gybe_marks[k]
	var kind := race._kind(k)
	var h_in: Vector2 = race.headings[k]
	var h_out: Vector2 = race.headings[k + 1] if k + 1 < n else -h_in
	var rel := pp - mk
	if int(m.aim_k) != k:
		m.aim_k = k
		m.trk = Race.new_tracker()
		m.back = false
		m.apex_ok = false
		# rayon de passage : serré pour les bons, large et irrégulier pour les débutants
		m.rr = clampf(lerpf(16.0, 5.0, p.skill) + _rng.randfn(0.0, lerpf(4.0, 0.7, p.skill)), 4.0, 24.0)
		m.lat_g = clampf(_rng.randfn(0.0, lerpf(8.0, 3.0, p.skill)), -Race.GATE_HALF + 4.0, Race.GATE_HALF - 4.0)
		m.man = "" if kind == "gate" else _round_man(h_in, h_out, float(race.mark_side(k)))
		m.man_side = 0.0
		# bouée d'empannage : trajectoire en arc (large à l'entrée, apex à quelques mètres de la bouée)
		m.arc = _arc_plan(p, mk, h_in, h_out, float(race.mark_side(k))) if (kind == "gybe" and str(m.man) == "jibe") else {}
	var trk: Dictionary = m.trk
	var done := race.track_mark(trk, k, pp)
	var rr: float = m.rr
	if kind == "gate":
		var gl := Vector2(-race._t.y, race._t.x)
		var sd := rel.dot(race._t)
		var g_aim: Vector2 = mk + gl * float(m.lat_g)
		# on vise le point choisi dans la porte, puis on la traverse en descendant
		if sd > 30.0:
			p.set_goal(g_aim - race._t * 20.0)   # passée à côté : on remonte la reprendre
		else:
			p.set_goal(g_aim + race._t * (60.0 if sd > -25.0 else 0.0))
	else:
		var sgn := float(race.mark_side(k))
		var r_in := Vector2(-h_in.y, h_in.x)
		var r_out := Vector2(-h_out.y, h_out.x)
		var a := rel.dot(h_in)
		var bo := rel.dot(h_out)
		var stg := int(trk.get("stage", 0))
		# remi : des IA tournaient en rond à côté des bouées. En slalom elles n'empannaient que
		# dans un sens ; quand le contournement imposé tourne par le vent debout (figure en 8),
		# l'empannage les ramenait du mauvais côté, demi-tour, et ainsi de suite.
		# une seule fois par bouée : dès qu'elle a changé de bord, plus rien d'imposé
		if str(m.get("man", "")) != "" and (stg == 1 or m.back or rel.length() < 45.0):
			if float(m.get("man_side", 0.0)) == 0.0:
				m.man_side = w.side
			if w.side == float(m.man_side):
				p.force_man = str(m.man)
		# ligne dépassée sans validation (mauvais côté, ou trop loin) : on revient avant elle,
		# du bon côté, et on la refranchit
		if not m.back and ((stg == 0 and a > 6.0) or (stg == 1 and bo > 6.0)):
			m.back = true
		if m.back:
			if stg == 0:
				p.set_goal(mk - h_in * 22.0 - r_in * sgn * rr)
				if a < -12.0:
					m.back = false
			else:
				p.set_goal(mk - h_out * 22.0 - r_out * sgn * rr)
				if bo < -12.0:
					m.back = false
		elif not (m.arc as Dictionary).is_empty():
			p.set_goal(_arc_goal(m.arc, pp, float(w.vf), p.skill))
			if rel.length() < 90.0 and (float(m.get("man_side", 0.0)) == 0.0 or w.side == float(m.get("man_side", 0.0))):
				p.force_man = "jibe"
		elif stg == 0:
			# approche : passer la bouée du bon côté, un peu au-delà de son travers
			p.set_goal(mk - r_in * sgn * rr + h_in * 10.0)
		else:
			# virage serré (épingle) : d'abord le point extérieur de la courbe, puis la sortie,
			# bouée toujours du même côté (une vraie courbe autour d'elle, pas un aller-retour)
			var apex := mk + (h_in - h_out).normalized() * rr if h_in.dot(h_out) < -0.3 else Vector2.INF
			# (12 déc. : la condition « bo < -rr*0,4 » sautait l'apex à la bouée au vent ; elle
			# revenait par l'intérieur, ligne de sortie coupée du mauvais côté, demi-tour sans fin)
			var far_side := rel.dot(-r_out * sgn) > rr * 0.25
			if apex != Vector2.INF and not m.get("apex_ok", false) and pp.distance_to(apex) > 7.0 and not far_side:
				p.set_goal(apex)
			else:
				m.apex_ok = true
				p.set_goal(mk - r_out * sgn * rr + h_out * 35.0)
	_gust_seek(i, m, p, pp, mk, dt)
	if done:
		m.leg = leg + 1
		m.aim_k = -1
		if leg + 1 >= n:
			var hl2: Vector2 = race.headings[n - 1]
			m.prev_side = (pp - race.finish_c).dot(hl2)

## Élastique façon jeu de course arcade : si le joueur mène, les IA derrière lui accélèrent
## un peu et viennent le titiller ; s'il est dernier, celles qui sont loin devant lèvent un
## peu le pied. Discret, et dosé par le niveau (facile : attend plus ; difficile : colle plus).
# --- Vitesse à plusieurs : couloir de 500 m (SpeedRun) ---------------------------------------

## Vitesse : n IA (count_wanted) dans le couloir de main.disc.speed, niveau lvl (0 = aucune IA).
## Chacune descend le couloir au largue, est chronométrée comme le joueur (porte de départ ->
## porte d'arrivée, sans sortir du couloir), remonte au vent par l'extérieur et enchaîne les runs.
## Classement par meilleure moyenne : speed_ranking().
func start_speed(lvl: int) -> void:
	stop()
	level = clampi(lvl, 0, 3)
	if level == 0:
		return
	var sr: SpeedRun = main.disc.speed if main.get("disc") != null else null
	if sr == null:
		return
	var n := count_wanted()
	build(n)
	if n == 0:
		return
	mode = "speed"
	_active = n
	visible = true
	_spd_pl_best = 0.0
	_spd_pl_runs = 0
	_spd_pl_seen = sr.runs
	var used := {}
	var mu: float = [0.0, 0.34, 0.6, 0.86][level]
	var nrm := Vector2(-sr.dir.y, sr.dir.x)
	# couloirs fixes de part et d'autre de l'axe (le joueur part au centre), départs étalés
	var lanes := [-20.0, 20.0, -11.0, 11.0, -26.0, 26.0, -16.0, 16.0, -6.0, 6.0, -29.0, 29.0]
	for i in n:
		var p: AiPilot = pilots[i]
		p.style = "speed"
		p.skill = clampf(_rng.randfn(mu, 0.07), 0.15, 0.98)
		p.aggr = clampf(_rng.randfn(0.45, 0.25), 0.0, 1.0)
		p.lazy = 0.0
		p.brake = false
		p.configure()
		p.jibe_only = false
		_equip(i, AiGear.choose(_rng, Settings.wind_kts, "speed", p.skill, used))
		var lane: float = lanes[i % lanes.size()] + _rng.randf_range(-2.0, 2.0)
		# file de 180 m au plus : en Bretagne, la digue du port est derrière
		var back := SpeedRun.RUN_IN + 50.0 + minf(45.0, 180.0 / n) * float(i)
		var sp := _wet_point(sr.a - sr.dir * back + nrm * lane)
		mem[i] = {"phase": "climb", "lane": lane, "rs": signf(lane), "t": 0.0, "peak": 0.0,
			"prev_u": -1e9, "best": 0.0, "last": 0.0, "runs": 0, "stuck": 0.0}
		_spawn(i, sp, sr.dir)
		var w: Windsurfer = riders[i]
		w.dbg_plane()
		w.vf = maxf(w.plane_on + 1.5, 7.0)
		w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * w.vf
		mem[i].phase = "run"
		p.set_goal(sr.a + sr.dir * (SpeedRun.LENGTH + 90.0) + nrm * lane)

var _spd_pl_best := 0.0
var _spd_pl_runs := 0
var _spd_pl_seen := 0

func _speed_watch_player() -> void:
	var sr: SpeedRun = main.disc.speed
	if sr.runs != _spd_pl_seen:
		_spd_pl_seen = sr.runs
		_spd_pl_runs += 1
		_spd_pl_best = maxf(_spd_pl_best, sr.last_avg)

func _speed_task(i: int, dt: float) -> void:
	var sr: SpeedRun = main.disc.speed
	var m: Dictionary = mem[i]
	var p: AiPilot = pilots[i]
	var w: Windsurfer = riders[i]
	var nrm := Vector2(-sr.dir.y, sr.dir.x)
	var l := sr.local(w.pos)
	var u := l.x
	var lane := float(m.lane)
	var rs := float(m.rs)
	var spd := w.vh.length()
	var down := w.state == Windsurfer.S.FALL or w.state == Windsurfer.S.WATER or w.state == Windsurfer.S.WATERSTART
	p.lazy = 0.0
	match str(m.phase):
		"run":
			# à fond dans son couloir jusqu'après la porte d'arrivée
			p.set_goal(sr.a + sr.dir * (SpeedRun.LENGTH + 90.0) + nrm * lane)
			var pu := float(m.prev_u)
			if pu < 0.0 and u >= 0.0 and pu > -60.0 and absf(l.y) <= SpeedRun.HALF_W:
				m.t = -u / maxf(spd, 0.5)
				m.peak = spd
				m.timing = true
			elif bool(m.get("timing", false)):
				m.t = float(m.t) + dt
				m.peak = maxf(float(m.peak), spd)
				if down or absf(l.y) > SpeedRun.HALF_W:
					m.timing = false
				elif u >= SpeedRun.LENGTH:
					var tt := maxf(float(m.t) - (u - SpeedRun.LENGTH) / maxf(spd, 0.5), 0.1)
					m.last = SpeedRun.LENGTH / tt * SpeedRun.MS_TO_KTS
					m.best = maxf(float(m.best), float(m.last))
					m.runs = int(m.runs) + 1
					m.timing = false
			if u > SpeedRun.LENGTH + 40.0:
				# arrivée : comme le joueur, retour direct en haut de la zone d'élan, lancé
				m.timing = false
				_speed_tp(i)
		"out":
			# on sort du couloir de son côté avant de remonter (pas à contre-sens dans le couloir)
			var g := sr.a + sr.dir * (SpeedRun.LENGTH + 60.0) + nrm * rs * (SpeedRun.HALF_W + 22.0)
			p.set_goal(g)
			if absf(l.y) > SpeedRun.HALF_W + 12.0 or Vector2(w.pos.x, w.pos.z).distance_to(g) < 18.0:
				m.phase = "climb"
		"climb":
			# remontée au vent par l'extérieur, jusqu'au-dessus de la zone d'élan
			var top := sr.a - sr.dir * (SpeedRun.RUN_IN + 30.0) + nrm * rs * (SpeedRun.HALF_W + 22.0)
			p.set_goal(top)
			if u < -SpeedRun.RUN_IN or Vector2(w.pos.x, w.pos.z).distance_to(top) < 25.0:
				m.phase = "turn"
		"turn":
			# on revient dans son couloir, cap sur l'élan, puis run
			var entry := sr.a - sr.dir * (SpeedRun.RUN_IN * 0.5) + nrm * lane
			p.set_goal(entry)
			var hd := Vector2(-sin(w.yaw), -cos(w.yaw))
			if hd.dot(sr.dir) > 0.8 and absf(l.y - lane) < 10.0:
				m.phase = "run"
			elif u > -20.0:
				m.phase = "run"
	m.prev_u = u

## Replace l'IA en haut de la zone d'élan, dans son couloir, lancée : jamais sur le joueur
## ni sur une autre IA (on recule tant que la place est prise).
func _speed_tp(i: int) -> void:
	var sr: SpeedRun = main.disc.speed
	var m: Dictionary = mem[i]
	var w: Windsurfer = riders[i]
	var nrm := Vector2(-sr.dir.y, sr.dir.x)
	var v := w.vh.length()
	var back := SpeedRun.RUN_IN + _rng.randf_range(10.0, 50.0)
	var pl := Vector2(main.player.pos.x, main.player.pos.z)
	var sp := sr.a - sr.dir * back + nrm * float(m.lane)
	for k in 8:
		var free := sp.distance_to(pl) > 25.0
		for j in _active:
			if j != i and sp.distance_to(Vector2(riders[j].pos.x, riders[j].pos.z)) < 15.0:
				free = false
		if free:
			break
		sp -= sr.dir * 25.0
	_spawn(i, _wet_point(sp), sr.dir)
	w.dbg_plane()
	w.vf = maxf(v * 0.85, w.plane_on + 1.5)
	w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * w.vf
	m.phase = "run"
	m.prev_u = -1e9
	pilots[i].set_goal(sr.a + sr.dir * (SpeedRun.LENGTH + 90.0) + nrm * float(m.lane))

## Classement de la vitesse : meilleure moyenne de la session (nds), joueur compris.
## [{name, avg, runs, me}] trié du plus rapide au plus lent (0 run = en bas).
func speed_ranking() -> Array:
	if mode != "speed":
		return []
	var out: Array = [{"name": "VOUS", "avg": _spd_pl_best, "runs": _spd_pl_runs, "me": true}]
	for i in _active:
		out.append({"name": pilots[i].nick, "avg": float(mem[i].best), "runs": int(mem[i].runs), "me": false})
	out.sort_custom(func(x, y): return float(x.avg) > float(y.avg))
	return out

## {rank, field} du joueur à la vitesse (meilleure moyenne).
func speed_rank() -> Dictionary:
	var r := speed_ranking()
	for k in r.size():
		if bool(r[k].me):
			return {"rank": k + 1, "field": r.size()}
	return {}

func _rubber_band() -> void:
	var race: Race = main.race
	if race.phase != "racing" and race.phase != "ocs":
		for i in _active:
			_rb[i] = 0.0
			_rb_t[i] = 0.0
			_shadow[i] = 0.0
		_pl_shadow = 0.0
		_pl_cover = 0.0
		_pl_shadow_by = -1
		_pl_cover_by = -1
		return
	var pl: Windsurfer = main.player
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var n := race.headings.size()
	var pl_tgt: Vector2 = race.start_c if race.leg <= 0 else (race.finish_c if race.leg >= n else race.gybe_marks[race.leg - 1])
	var pl_prog := float(race.leg) * 400.0 - plp.distance_to(pl_tgt)
	# remi (14 déc.) : trop fortes, on n'a pas l'impression de se battre. L'élastique ne sert plus
	# à coller au joueur coûte que coûte : chaque IA vise sa place dans un paquet étalé autour de
	# lui (m.tgt), avec une zone morte où seule la navigation compte (on peut la doubler et elle
	# ne remonte pas d'un coup), un surplus faible quand elle est au contact, et presque rien au
	# dernier bord (l'arrivée se joue à la régulière).
	var fast_max: float = [0.0, 0.05, 0.07, 0.09][level]
	var slow_max: float = [0.0, 0.2, 0.15, 0.1][level]
	var base: float = [0.0, -0.04, 0.0, 0.03][level]
	var last := race.leg >= n - 1
	for i in _active:
		var m: Dictionary = mem[i]
		if float(m.fin) >= 0.0:
			_rb_t[i] = 0.0
			continue
		var w: Windsurfer = riders[i]
		var pr := float(int(m.leg)) * 400.0 - Vector2(w.pos.x, w.pos.z).distance_to(_race_target(i))
		var lead := pr - pl_prog          # > 0 : l'IA est devant le joueur
		var err := float(m.get("tgt", 0.0)) - lead
		var dead := 14.0 if last else 9.0
		var want := 0.0
		if absf(err) > dead:
			want = signf(err) * (absf(err) - dead) / 60.0
		var sm := slow_max
		if lead > 120.0:
			# joueur largué (chute, bouée manquée) : le paquet l'attend franchement, sinon la course est finie
			sm = lerpf(slow_max, 0.35, smoothstep(120.0, 300.0, lead))
		var fm := fast_max
		if absf(lead) < 25.0:
			fm = minf(fm, 0.03)            # au contact : c'est la navigation qui décide
		if last:
			fm = minf(fm, 0.03)
			want = maxf(want, -0.09)
		_rb_t[i] = base + clampf(want, -sm, fm)
	for i in _active:
		# sans à-coups : l'élastique bouge d'au plus 0,03 par demi-seconde
		_rb[i] = move_toward(float(_rb[i]), float(_rb_t[i]), 0.03 if absf(float(_rb_t[i])) < 0.2 else 0.06)
	_shadows()

## Dévent : derrière et sous le vent d'un planchiste, le vent est perturbé (jusqu'à 16 % de
## vitesse en moins à 8-10 m, rien au-delà de 45 m, cône qui s'élargit). Vaut pour tous : une IA
## qui passe au vent du joueur le ralentit, le joueur couvre une IA de la même façon. Toutes les 0,5 s.
## Le HUD lit shadow_hud() pour l'indicateur.
const SHADOW_LEN := 45.0
const SHADOW_MAX := 0.16
const SHADOW_DRAG := 2.2         # perte de vitesse du joueur : k * dt * SHADOW_DRAG

func _shadow_k(src: Vector3, dst: Vector3, wdir: Vector2) -> float:
	var rel := Vector2(dst.x - src.x, dst.z - src.z)
	var d := rel.dot(wdir)
	if d < 2.0 or d > SHADOW_LEN:
		return 0.0
	var lat := absf(rel.dot(Vector2(-wdir.y, wdir.x)))
	var hw := 3.0 + d * 0.26
	if lat > hw:
		return 0.0
	return SHADOW_MAX * (1.0 - smoothstep(8.0, SHADOW_LEN, d)) * (1.0 - lat / hw)

func _shadows() -> void:
	var wdir := Settings.wind_to_dir()
	var pl: Windsurfer = main.player
	var pl_ok := pl.state == Windsurfer.S.SAILING
	var best := 0.0
	var by := -1
	var cov := 0.0
	var cov_by := -1
	for i in _active:
		var w: Windsurfer = riders[i]
		var sh := 0.0
		if w.state == Windsurfer.S.SAILING and float(mem[i].fin) < 0.0:
			if pl_ok:
				var kc := _shadow_k(pl.pos, w.pos, wdir)
				sh = kc
				if kc > cov:
					cov = kc
					cov_by = i
			for j in _active:
				if j != i and float(_kin_fall[j]) <= 0.0:
					sh = maxf(sh, _shadow_k(riders[j].pos, w.pos, wdir))
			if pl_ok and float(_kin_fall[i]) <= 0.0:
				var k := _shadow_k(w.pos, pl.pos, wdir)
				if k > best:
					best = k
					by = i
		_shadow[i] = sh
	_pl_shadow = best
	_pl_shadow_by = by if best > 0.02 else -1
	_pl_cover = cov
	_pl_cover_by = cov_by if cov > 0.02 else -1

## Pour le HUD : {} si personne n'est concerné. "k" 0..1 = force du dévent subi par le joueur,
## "by" = pseudo de celui qui dévente, "dir" = direction (x, z) vers lui (toujours vers le vent) ;
## "give_k" / "give_to" = le joueur dévente cette IA (affiché seulement si le joueur n'est pas touché).
func shadow_hud() -> Dictionary:
	var d := {}
	if _pl_shadow_by >= 0 and _pl_shadow_by < pilots.size():
		var pl: Windsurfer = main.player
		var o: Vector3 = riders[_pl_shadow_by].pos - pl.pos
		d["k"] = clampf(_pl_shadow / SHADOW_MAX, 0.0, 1.0)
		d["by"] = pilots[_pl_shadow_by].nick
		d["dir"] = Vector2(o.x, o.z).normalized()
	if _pl_cover_by >= 0 and _pl_cover_by < pilots.size():
		d["give_k"] = clampf(_pl_cover / SHADOW_MAX, 0.0, 1.0)
		d["give_to"] = pilots[_pl_cover_by].nick
	return d

## Applique le dévent au joueur (même effet que l'élastique des IA, en négatif).
func _player_shadow(dt: float) -> void:
	var pl: Windsurfer = main.player
	if _pl_shadow <= 0.0 or pl.state != Windsurfer.S.SAILING or pl.vf < 2.0:
		return
	pl.vf *= 1.0 - _pl_shadow * dt * SHADOW_DRAG
	pl.vh = Vector3(-sin(pl.yaw), 0.0, -cos(pl.yaw)) * pl.vf + Vector3(0.0, pl.vh.y, 0.0)

# --- Duels avec le joueur : elles viennent le chercher ------------------------------------------

## Toutes les 0,5 s : de temps en temps, une IA proche du joueur (même bord de parcours, loin
## des bouées) vient le chercher : par derrière elle remonte, le frôle et se rabat devant lui
## (queue de poisson) ; devant, elle se met sur sa route et le laisse revenir au contact.
func _maybe_duel() -> void:
	var race: Race = main.race
	if level == 0 or race.phase != "racing" or race.leg < 1 or _duel_cd > 0.0:
		return
	var pl: Windsurfer = main.player
	if pl.state != Windsurfer.S.SAILING or pl.vh.length() < 3.0:
		return
	var plp := Vector2(pl.pos.x, pl.pos.z)
	if race.leg < race.headings.size() and plp.distance_to(race.gybe_marks[race.leg - 1]) < 50.0:
		return
	var max_n: int = [0, 1, 2, 2][level]
	var busy := 0
	for i in _active:
		if str(mem[i].get("duel", "")) != "":
			busy += 1
	if busy >= max_n:
		return
	var pf := Vector2(pl.vh.x, pl.vh.z).normalized()
	var pr := Vector2(-pf.y, pf.x)
	var best := -1
	var best_d := 1e9
	for i in _active:
		var m: Dictionary = mem[i]
		var w: Windsurfer = riders[i]
		m.duel_cd = float(m.get("duel_cd", 0.0)) - 0.5
		if level == 1 and pilots[i].aggr < 0.4:
			continue
		if str(m.get("duel", "")) != "" or float(m.duel_cd) > 0.0 or float(m.fin) >= 0.0:
			continue
		if int(m.leg) != race.leg or w.state != Windsurfer.S.SAILING or m.get("back", false):
			continue
		var pp := Vector2(w.pos.x, w.pos.z)
		if pp.distance_to(_race_target(i)) < 55.0:
			continue
		var rel := pp - plp
		var d := rel.length()
		var al := rel.dot(pf)
		if d > 70.0 or d < 5.0 or al > 35.0:
			continue
		# les agressives y vont plus souvent ; on préfère celles qui arrivent de derrière (frôlement
		# puis queue de poisson) à celles qui attendent devant
		var dd := d / lerpf(0.6, 1.4, pilots[i].aggr) * (1.0 if al < 3.0 else 2.5)
		if dd < best_d:
			best_d = dd
			best = i
	if best < 0:
		return
	var mb: Dictionary = mem[best]
	var wb: Windsurfer = riders[best]
	var relb := Vector2(wb.pos.x, wb.pos.z) - plp
	mb.duel = "chase" if relb.dot(pf) < 3.0 else "block"
	# défense : devant, elle couvre le joueur (se place au vent, il est dans son dévent) ;
	# plus souvent quand il revient sur elle, et chez les agressives
	if mb.duel == "block":
		var closing := Vector2(pl.vh.x, pl.vh.z).length() - Vector2(wb.vh.x, wb.vh.z).length()
		var pk: float = 0.35 + 0.3 * pilots[best].aggr + (0.25 if closing > 0.5 else 0.0)
		if _rng.randf() > pk:
			mb.duel = ""
			mb.duel_cd = _rng.randf_range(4.0, 8.0)
			return
	mb.duel_t = 0.0
	mb.counter = 0
	# côté du frôlement : celui où elle est déjà (pas de traversée de sa trajectoire par derrière) ;
	# si elle est dans son sillage, elle passe au vent (elle lui prend son vent en le doublant)
	var up := -Settings.wind_to_dir()
	var wside := signf(up.dot(pr)) if absf(up.dot(pr)) > 0.15 else (1.0 if _rng.randf() < 0.5 else -1.0)
	mb.dside = signf(relb.dot(pr)) if absf(relb.dot(pr)) > 4.0 else wside
	mb.duel_cd = _rng.randf_range(18.0, 35.0)
	_duel_cd = _rng.randf_range(4.0, 7.0) * [1.0, 2.0, 1.0, 0.7][level]

## Duel en cours : remplace le but de navigation de l'IA (appelé après _race_task).
## Renvoie true tant que le duel dure (l'IA ne cède alors plus le passage au joueur).
func _race_duel(i: int, dt: float) -> bool:
	var m: Dictionary = mem[i]
	var st := str(m.get("duel", ""))
	if st == "":
		return false
	var race: Race = main.race
	var pl: Windsurfer = main.player
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	var pp := Vector2(w.pos.x, w.pos.z)
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var plv := Vector2(pl.vh.x, pl.vh.z)
	var pf := plv.normalized() if plv.length() > 2.0 else Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var pr := Vector2(-pf.y, pf.x)
	var rel := pp - plp
	var al := rel.dot(pf)
	var lt := rel.dot(pr)
	m.duel_t = float(m.duel_t) + dt
	var ds := float(m.dside)
	var stop: bool = float(m.duel_t) > 20.0 or rel.length() > 95.0 or float(m.fin) >= 0.0 \
		or int(m.leg) != race.leg or race.phase != "racing" or m.get("back", false) \
		or pp.distance_to(_race_target(i)) < 35.0 \
		or (pl.state != Windsurfer.S.SAILING and pl.state != Windsurfer.S.AIR)
	if stop or w.state != Windsurfer.S.SAILING:
		m.duel = ""
		return false
	# remi (14 déc.) : trop fortes -> surplus modeste : de loin elle revient, au contact elle
	# ne passe que si le joueur navigue moins bien (avant : jusqu'à +30 %, un vrai turbo)
	var boost: float = [0.0, 0.03, 0.05, 0.07][level] + 0.06 * clampf((rel.length() - 12.0) / 40.0, 0.0, 1.0)
	match st:
		"chase":
			# elle remonte le joueur et vient le frôler, à 3 m de son flanc
			p.lazy = 0.0
			p.set_goal(plp + plv * 0.8 + pf * 10.0 + pr * ds * 3.2)
			_rb[i] = maxf(float(_rb[i]), boost)
			if al > 5.0:
				m.duel = "cut"
		"cut":
			# passée devant : elle se rabat sur sa route (queue de poisson)
			p.set_goal(plp + plv * 1.0 + pf * 16.0 - pr * ds * 9.0)
			_rb[i] = maxf(float(_rb[i]), boost * 0.4)
			if lt * ds < -1.5:
				m.duel = ""
			elif al < -2.0:
				m.duel = "chase"      # le joueur a relancé : elle recommence
		"block":
			# devant lui : elle le couvre, au vent de sa route (il navigue dans son dévent) ; elle
			# ne lève plus le pied (avant : -6 % pour le laisser revenir, il passait sans lutter)
			var up := -Settings.wind_to_dir()
			p.set_goal(plp + pf * (maxf(al, 6.0) + 35.0) + up * 6.0 + pr * lt * 0.1)
			_rb[i] = minf(float(_rb[i]), 0.02)
			if al < 1.0:
				# il l'a passée : une agressive retente sa chance une fois (contre-attaque)
				if int(m.get("counter", 0)) == 0 and p.aggr > 0.45 and level >= 2 and float(m.duel_t) < 16.0:
					m.counter = 1
					m.duel = "chase"
					m.duel_t = 6.0
					m.dside = signf(up.dot(pr)) if absf(up.dot(pr)) > 0.15 else float(m.dside)
				else:
					m.duel = ""
	return str(m.duel) != ""

## Croisement avec le joueur, selon la position et le caractère de l'IA :
## - le joueur devant elle, ou plus près de la bouée (priorité à l'intérieur) : elle cède,
##   choque et passe derrière lui (le joueur sent qu'il l'a bloquée) ;
## - elle devant : une agressive garde son cap et force le passage, une prudente s'écarte.
func _avoid_player(i: int) -> void:
	var w: Windsurfer = riders[i]
	var p: AiPilot = pilots[i]
	var pl: Windsurfer = main.player
	if pl == null or w.state != Windsurfer.S.SAILING:
		return
	if mode == "free" and str(mem[i].get("task", "")) == "buzz":
		return
	var pp := Vector2(w.pos.x, w.pos.z)
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var rel := plp - pp
	var d := rel.length()
	if d > 30.0 or d < 0.1:
		return
	var f := Vector2(-sin(w.yaw), -cos(w.yaw))
	var r := Vector2(-f.y, f.x)
	var vrel := Vector2(w.vh.x, w.vh.z) - Vector2(pl.vh.x, pl.vh.z)
	var closing := vrel.dot(rel / d)
	if closing < 0.3:
		return
	# temps et distance du plus proche passage si chacun garde son cap
	var t_cpa := clampf(rel.dot(vrel) / maxf(vrel.length_squared(), 0.01), 0.0, 6.0)
	var miss := (rel - vrel * t_cpa).length()
	# en course, les agressives passent au ras (2 m) au lieu de s'écarter de loin
	var keep := lerpf(5.0, 2.2, p.aggr) if mode == "race" else 6.0
	if miss > keep:
		return
	var pl_prio := rel.dot(f) > 4.0          # le joueur est devant elle
	if mode == "race" and int(mem[i].get("leg", 0)) >= 1:
		var tg := _race_target(i)
		if tg.distance_to(pp) < 70.0 and tg.distance_to(plp) < tg.distance_to(pp) - 3.0:
			pl_prio = true                   # le joueur arrive le premier à la bouée
	if pl_prio:
		# on cède : on passe derrière lui (les prudentes choquent, les agressives le frôlent)
		var pf := Vector2(-sin(pl.yaw), -cos(pl.yaw))
		if mode == "race" and p.aggr > 0.55:
			p.set_goal(plp - pf * 6.0 + (plp - pp).normalized() * 2.0)
		else:
			p.brake = true
			p.set_goal(plp - pf * 14.0 + (plp - pp).normalized() * 4.0)
	elif p.aggr < 0.55:
		var away := -signf(rel.dot(r)) if absf(rel.dot(r)) > 0.5 else 1.0
		p.set_goal(pp + f * 30.0 + r * away * 22.0)
	# sinon : agressive et devant, elle garde son cap et force le passage

## Choc entre deux planchistes : échange d'impulsion le long de la normale de contact
## (restitution faible), rotation selon le point d'impact ; chacun part de son côté.
## Celui qui percute (sa vitesse porte vers l'autre) est en tort : il tombe si le choc est
## fort ; celui qui est percuté est seulement secoué (jamais de chute).
func _hard_hit(wa: Windsurfer, wb: Windsurfer, nrm: Vector2, contact: Vector2, rel: float) -> void:
	var va := Vector2(wa.vh.x, wa.vh.z)
	var vb := Vector2(wb.vh.x, wb.vh.z)
	var into := (va - vb).dot(nrm)        # < 0 : on se rapproche (nrm va de b vers a)
	if into >= 0.0:
		return
	var ma: float = wa.mass
	var mb: float = wb.mass
	var e := 0.35
	var j := -(1.0 + e) * into / (1.0 / ma + 1.0 / mb)
	var va2 := va + nrm * (j / ma)
	var vb2 := vb - nrm * (j / mb)
	# en tort : celui dont la vitesse porte le plus vers l'autre
	var a_in := va.dot(-nrm)
	var b_in := vb.dot(nrm)
	var striker: Windsurfer = wa if a_in >= b_in else wb
	var falls := rel >= HIT_REL
	for pair in [[wa, va2, nrm * j, ma], [wb, vb2, -nrm * j, mb]]:
		var w: Windsurfer = pair[0]
		var v2: Vector2 = pair[1]
		var imp: Vector2 = pair[2]
		var m: float = pair[3]
		var down := falls and w == striker
		var killed: bool = w.ai == null and falls and w._lethal(rel, "Collision frontale")
		if killed:
			pass
		elif down:
			w.hit_obstacle("Vous l'avez percuté" if w.ai == null else "Collision")
		else:
			# percuté (ou choc moyen) : secoué, déporté, ralenti, mais debout
			w._vib(0.6, 0.9, 0.3)
			if w.ai == null and main.get("camera") != null:
				main.camera.impulse(clampf(rel / 8.0, 0.3, 1.0))
		var f := Vector2(-sin(w.yaw), -cos(w.yaw))
		var rr := contact - Vector2(w.pos.x, w.pos.z)
		# moment de l'impulsion autour du centre de la planche (inertie ~ m * 0,7 m²)
		var torque := rr.x * imp.y - rr.y * imp.x
		w.yaw_rate += clampf(-torque / (m * 0.7), -3.5, 3.5) * (1.0 if down else 0.4)
		if down:
			w.vf = v2.dot(f)
			w.vh = Vector3(v2.x, 0.0, v2.y)
			# le rider est projeté dans le sens de sa nouvelle vitesse
			var vk := Vector3(v2.x, 0.0, v2.y)
			w._crash_kick(vk + Vector3(0.0, 1.2 + v2.length() * 0.12, 0.0), Vector3.UP.cross(vk.normalized()) * minf(v2.length() * 0.45, 5.0))
		else:
			# reste sur sa planche : on garde la vitesse dans l'axe (amputée) et la poussée latérale
			w.vf = maxf(v2.dot(f), w.vf * 0.6)
			w.vh = Vector3(v2.x, w.vh.y, v2.y)

## Progression comparable entre concurrents (plus grand = devant).
func _progress(leg: int, pp: Vector2, tgt: Vector2) -> float:
	return float(leg) * 100000.0 - pp.distance_to(tgt)

## {rank, field} du joueur en course (classement en temps réel).
func player_rank() -> Dictionary:
	if mode != "race":
		return {}
	var race: Race = main.race
	var pl: Windsurfer = main.player
	var field := _active + 1
	var ahead := 0
	if race.phase == "finished":
		var my_t := race.elapsed
		for i in race_order:
			if float(mem[i].fin) <= my_t:
				ahead += 1
		return {"rank": ahead + 1, "field": field}
	ahead = race_order.size()
	var pp := Vector2(pl.pos.x, pl.pos.z)
	var my := _progress(race.leg, pp, race._target_point())
	for i in _active:
		if float(mem[i].fin) >= 0.0:
			continue
		var w: Windsurfer = riders[i]
		var q := Vector2(w.pos.x, w.pos.z)
		if _progress(int(mem[i].leg), q, _race_target(i)) > my:
			ahead += 1
	return {"rank": ahead + 1, "field": field}

## Classement de la course au moment présent : indices d'IA, -1 pour le joueur. Les arrivés d'abord,
## par temps, puis les autres selon leur avance sur le parcours.
func race_ranking() -> Array:
	var race: Race = main.race
	var rows: Array = []        # [arrivé, temps ou -avance, indice]
	var pl := Vector2(main.player.pos.x, main.player.pos.z)
	rows.append([race.phase == "finished", race.elapsed if race.phase == "finished" else -_progress(race.leg, pl, race._target_point()), -1])
	for i in (_active if mode == "race" else 0):
		var fin := float(mem[i].fin)
		var q := Vector2(riders[i].pos.x, riders[i].pos.z)
		rows.append([fin >= 0.0, fin if fin >= 0.0 else -_progress(int(mem[i].leg), q, _race_target(i)), i])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1] if a[0] == b[0] else a[0])
	return rows.map(func(r: Array) -> int: return r[2])

# --- Collisions ---------------------------------------------------------------------------------

const BOARD_HALF := 1.15
const HIT_MED := 3.5          # m/s : au-dessus, vrai choc physique (rebond, rotation) sans chute
const HIT_REL := 8.0          # m/s de vitesse de rapprochement : au-dessus (gros choc), on tombe tous les deux ; sinon on se pousse

func _seg_dist(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> Array:
	# distance minimale entre deux segments 2D (approchée par échantillonnage des extrémités)
	var best := 1e9
	var pa := a0
	var pb := b0
	for s in [[a0, b0, b1], [a1, b0, b1]]:
		var q := Geometry2D.get_closest_point_to_segment(s[0], s[1], s[2])
		var d: float = (s[0] as Vector2).distance_to(q)
		if d < best:
			best = d
			pa = s[0]
			pb = q
	for s in [[b0, a0, a1], [b1, a0, a1]]:
		var q := Geometry2D.get_closest_point_to_segment(s[0], s[1], s[2])
		var d: float = (s[0] as Vector2).distance_to(q)
		if d < best:
			best = d
			pa = q
			pb = s[0]
	return [best, pa, pb]

func _collisions(dt: float) -> void:
	for k in _pair_cd.keys():
		_pair_cd[k] = float(_pair_cd[k]) - dt
		if float(_pair_cd[k]) <= 0.0:
			_pair_cd.erase(k)
	var all: Array = riders.slice(0, _active)
	var pl: Windsurfer = main.player
	all.append(pl)
	var np := all.size()
	var segs: Array = []
	for w: Windsurfer in all:
		var c := Vector2(w.pos.x, w.pos.z)
		var f := Vector2(-sin(w.yaw), -cos(w.yaw))
		segs.append([c + f * BOARD_HALF, c - f * BOARD_HALF, c])
	for a in np:
		var wa: Windsurfer = all[a]
		for b in range(a + 1, np):
			var wb: Windsurfer = all[b]
			var ca: Vector2 = segs[a][2]
			var cb: Vector2 = segs[b][2]
			var dc := ca.distance_to(cb)
			if dc > 6.0:
				continue
			if b < _active and _kin[a] and _kin[b]:
				continue
			if absf(wa.pos.y - wb.pos.y) > 1.3:
				continue
			var is_pl := b == np - 1
			if is_pl:
				_close_pass(a, dc)
			var r := _seg_dist(segs[a][0], segs[a][1], segs[b][0], segs[b][1])
			var d: float = r[0]
			# planche + gréement : ~0,9 m d'encombrement latéral (pieds, wishbone)
			if d > 0.9:
				continue
			var nrm: Vector2 = (r[1] as Vector2) - (r[2] as Vector2)
			nrm = nrm.normalized() if nrm.length() > 1e-3 else (ca - cb).normalized()
			var va := Vector2(wa.vh.x, wa.vh.z)
			var vb := Vector2(wb.vh.x, wb.vh.z)
			# vitesse d'impact : seulement la composante qui rapproche (deux planches côte à côte
			# qui se frôlent à la même vitesse ne se font pas tomber)
			var rel := maxf(-(va - vb).dot(nrm), 0.0)
			var key := "%d_%d" % [a, b]
			var fallen_a := wa.state == Windsurfer.S.FALL or wa.state == Windsurfer.S.WATER
			var fallen_b := wb.state == Windsurfer.S.FALL or wb.state == Windsurfer.S.WATER
			if rel > HIT_MED and not _pair_cd.has(key) and not (fallen_a or fallen_b):
				_pair_cd[key] = 2.0
				_hard_hit(wa, wb, nrm, ((r[1] as Vector2) + (r[2] as Vector2)) * 0.5, rel)
				continue
			# contact lent : pas de chute, on se repousse, on ralentit (le plus rapide surtout)
			# et l'autre passe
			var damp := exp(-2.2 * dt)
			if is_pl and not _pair_cd.has(key + "v"):
				_pair_cd[key + "v"] = 0.5
				wb._vib(0.35, 0.5, 0.15)
			if wa.vf > wb.vf:
				wa.vf *= damp
			else:
				wb.vf *= damp
			var push := (0.9 - d) * 0.5
			wa.pos.x += nrm.x * push
			wa.pos.z += nrm.y * push
			wb.pos.x -= nrm.x * push
			wb.pos.z -= nrm.y * push
			var into := (va - vb).dot(nrm)
			if into < 0.0:
				va -= nrm * into * 0.5
				vb += nrm * into * 0.5
				wa.vh = Vector3(va.x, wa.vh.y, va.y)
				wb.vh = Vector3(vb.x, wb.vh.y, vb.y)
	# bouées du mode libre : tout le monde peut les percuter
	if mode == "free":
		for w: Windsurfer in all:
			for bo in _buoys:
				var c: Vector2 = bo.pos + bo.off
				var q := Vector2(w.pos.x, w.pos.z)
				var f := Vector2(-sin(w.yaw), -cos(w.yaw))
				var cl := Geometry2D.get_closest_point_to_segment(c, q + f * 1.1, q - f * 1.0)
				var dd := c.distance_to(cl)
				if dd < 1.0 and w.pos.y < bo.node.position.y + 1.8:
					var nn := (cl - c).normalized() if dd > 1e-3 else -f
					var sp := w.vh.length()
					w.pos.x += nn.x * (1.0 - dd)
					w.pos.z += nn.y * (1.0 - dd)
					bo.vel = bo.vel - nn * clampf(sp * 0.35, 0.3, 3.0)
					# mêmes seuils que BuoyHit : chute seulement sur choc de face rapide, sans catapulte
					var v2 := Vector2(w.vh.x, w.vh.z)
					var into := v2.dot(nn)
					if -into >= BuoyHit.FALL_CLOSING and -into >= sp * BuoyHit.FRONTAL:
						w.hit_obstacle("Bouée percutée !", "normal")
					elif into < 0.0:
						v2 -= nn * into
						v2 *= BuoyHit.SCRAPE_KEEP
						w.vh = Vector3(v2.x, w.vh.y, v2.y)
						w.vf *= BuoyHit.SCRAPE_KEEP

## Passage serré entre le joueur et une IA (sans contact) : frime récompensée.
func _close_pass(a: int, dc: float) -> void:
	if dc > 4.0 or dc < 1.2 or _pass_cd[a] > Time.get_ticks_msec() / 1000.0:
		return
	var wa: Windsurfer = riders[a]
	var pl: Windsurfer = main.player
	if pl.state != Windsurfer.S.SAILING and pl.state != Windsurfer.S.AIR:
		return
	var rel := (Vector2(wa.vh.x, wa.vh.z) - Vector2(pl.vh.x, pl.vh.z)).length()
	if rel < 5.0:
		return
	_pass_cd[a] = Time.get_ticks_msec() / 1000.0 + 8.0
	if mode == "free" and str(mem[a].get("task", "")) == "buzz":
		_next_task(a, "circuit")
	elif pl.vh.length() > wa.vh.length():
		pl._award(150, "FRÔLÉ !", "trick", true)
