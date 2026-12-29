extends Control
## Fin de course (RACE) : écran de victoire + cinématique automatique.
##
## À l'arrivée du joueur :
##  - les FINS de la course sont versés (place, record) et chaque gain s'affiche en « +X » bleu
##    sous le solde, puis monte se fondre dans le total qui défile ;
##  - grand écran de résultat : position en très gros, temps, record, parcours ;
##  - le joueur est repris par un pilote automatique (AiPilot, les mêmes commandes que le clavier :
##    toute la physique et les manœuvres restent celles de windsurfer.gd) qui enchaîne planing,
##    jibe, planing, jibe... ;
##  - la caméra passe en plans de cinéma (bandes noires, passage au ras de l'eau, travelling,
##    drone, face avant au téléobjectif, vue du ciel) ;
##  - tout passe au ralenti (SLOW) et la musique de l'accueil part sur son premier temps (sfx.gd) ;
##  - au bout de BUTTONS_AT secondes : deux boutons, MENU PRINCIPAL et RECOMMENCER.
## Créé par main._build (preload, pas de class_name). main appelle on_finished() quand la course
## passe en "finished", pre_tick(dt) avant player.tick, camera_tick(dt) à la place de camera.follow,
## et stop() en sortant du mode (menu, relance).

const Wallet = preload("res://scripts/core/wallet.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")

const BUTTONS_AT := 8.0           # apparition des deux boutons (s)
const SHOT_S := 3.6               # durée d'un plan (temps réel)
const LEG_S := 1.8                # bord au planing avant le jibe (temps de jeu : ~7 s réelles au ralenti, jibe compris)
## Ralenti de la cinématique (remi 13 déc.) : Engine.time_scale, installé en SLOW_IN s.
const SLOW := 0.45
const SLOW_IN := 0.8
const BAR_K := 0.085              # hauteur des bandes noires (part de l'écran)
const GAIN_AT := 1.25             # premier « +X » (s)
const GAIN_GAP := 1.15            # écart entre deux gains
const GAIN_FLY := 0.75            # le « +X » attend puis monte vers le total
const GAIN_MERGE := 1.05          # fusion avec le total
const BLUE := Color(0.08, 0.47, 1.0)
const WHITE := Color(1.0, 0.99, 0.97)
const WHITE_DIM := Color(1.0, 0.99, 0.97, 0.72)
const SHADE := Color(0.0, 0.03, 0.08, 0.62)
## Barème des FINS d'une course (avec IA : selon la place ; seul : arrivée).
const FINS_PLACE := [1000, 700, 500]
const FINS_OTHER := 400            # 4e : 400, puis -50 par place, mini 150
const FINS_SOLO := 400
const TOUR_AT := 1.6                # classement du tournoi à l'écran (s)
const TOUR_W := 430.0
const TOUR_ROWS := 8               # lignes affichées ; au-delà, la dernière est celle du joueur
const FINS_RECORD := 300           # record perso battu sur ce parcours

var main: Node = null
var active := false
var cam_on := false                # la caméra de cinéma remplace camera.follow
var t := 0.0
var _done_race := false            # cette arrivée a déjà été traitée

# résultat
var rank := 1
var field := 1
var time_s := 0.0
var record := false
var fmt_name := ""
var gains: Array = []              # [{label, n}]
var fins_before := 0
var fins_after := 0
var _bank := 0.0                   # solde affiché (défile après chaque fusion)
var _merged := 0                   # nombre de gains déjà fondus dans le total
var _coin_flash := 0.0

# pilote automatique
var _pilot: Object = null
var _prev_ai: Object = null
var _leg_t := 0.0
var _last_side := 0.0
var _turning := false
var _regoal_t := 0.0

# caméra
var _shot := -1
var _shot_t := 0.0
var _shot_i := 0
var _cam_p := Vector3.ZERO
var _look_p := Vector3.ZERO
var _anchor := Vector3.ZERO        # point fixe des plans statiques
var _orbit_a := 0.0
var _prev_cam_mode := 0
var _snap := true
var _prev_state := -1
## Plans enchaînés ; "group" (les IA en paquet au téléobjectif) et "rival" (travelling sur l'IA
## la plus proche) sont sautés s'il n'y a pas d'IA assez près.
const SHOTS := ["passby", "group", "front", "orbit", "rival", "track", "group", "behind", "aerial", "rival"]
const GROUP_RANGE := 420.0         # IA prises dans les plans de groupe (m autour du joueur)
var _grp: Array = []               # indices des IA filmées (crowd.riders)
var _grp_side := Vector3.RIGHT
var _grp_d := 40.0
var _streaks_vis := true

# boutons
var _btn_rects: Array = [Rect2(), Rect2()]
var _hover := -1
var _focus := 1                    # 0 MENU PRINCIPAL, 1 RECOMMENCER (bleu, par défaut)
var _s := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	PadUi.scope(self, 5)
	visible = false


# --- API ----------------------------------------------------------------------------------

## Course finie (appelé à chaque image tant que race.phase == "finished") : démarre une fois.
func on_finished() -> void:
	if _done_race or main == null:
		return
	_done_race = true
	_compute_result()
	active = true
	cam_on = true
	t = 0.0
	_merged = 0
	_coin_flash = 0.0
	_hover = -1
	_focus = 1
	_shot = -1
	_shot_i = 0
	_snap = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main.hud != null:
		main.hud.visible = false
	var cam = main.camera
	if cam != null:
		_prev_cam_mode = int(cam.mode)
		cam.mode = 0
		# traînées de vent de la caméra de jeu : figées sinon (camera.follow ne tourne plus)
		if "streaks" in cam and cam.streaks != null:
			_streaks_vis = cam.streaks.visible
			cam.streaks.emitting = false
			cam.streaks.visible = false
	var pl = main.player
	if pl != null and pl.rider != null and "hide_head" in pl.rider:
		pl.rider.hide_head = false
	_start_pilot()


## Sortie du mode (menu, relance de la course, autre mode) : tout revient au joueur.
func stop() -> void:
	_done_race = false
	if not active:
		return
	active = false
	cam_on = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Engine.time_scale = 1.0
	var pl = main.player if main != null else null
	if pl != null:
		pl.ai = _prev_ai
	_pilot = null
	var cam = main.camera if main != null else null
	if cam != null:
		cam.mode = _prev_cam_mode
		if "streaks" in cam and cam.streaks != null:
			cam.streaks.visible = _streaks_vis
		if cam.has_method("reset") and pl != null:
			cam.reset()
	var hud = main.hud if main != null else null
	if hud != null and "_fins_shown" in hud:
		hud._fins_shown = float(Wallet.get_balance())


## Avant player.tick : le pilote « appuie » sur les commandes.
func pre_tick(dt: float) -> void:
	if not active or _pilot == null:
		return
	_drive(dt)
	var nat = main.race.nature
	if nat != null and not nat.groups.is_empty():   # tournoi : pas dans les rochers
		var pl = main.player
		_pilot.set_goal(nat.detour(Vector2(pl.pos.x, pl.pos.z), _pilot.goal, 1.0))
	_pilot.update(dt)


# --- Résultat et FINS --------------------------------------------------------------------

func _compute_result() -> void:
	var race = main.race
	time_s = float(race.elapsed)
	fmt_name = race.format_name()
	var best := float(race.best_s)
	rank = 1
	field = 1
	var crowd = main.crowd
	var solo := true
	if crowd != null and str(crowd.mode) == "race":
		var r: Dictionary = crowd.player_rank()
		if not r.is_empty():
			rank = int(r.get("rank", 1))
			field = int(r.get("field", 1))
			solo = field <= 1
	# record : race._finish a déjà rangé le temps ; on ne compte que s'il y avait un temps avant
	record = best > 0.0 and absf(best - time_s) < 0.05 and _had_record
	gains.clear()
	if solo:
		gains.append({"label": _L("ARRIVÉE"), "n": FINS_SOLO})
	else:
		var n: int = int(FINS_PLACE[rank - 1]) if rank <= FINS_PLACE.size() else maxi(150, FINS_OTHER - 50 * (rank - 4))
		var lbl := ("%s PLACE" % _ordinal(rank)) if _is_en() else ("%d%s PLACE" % [rank, "RE" if rank == 1 else "E"])
		gains.append({"label": lbl, "n": n})
	if record:
		gains.append({"label": _L("RECORD PERSO"), "n": FINS_RECORD})
	if main.tour.active:
		main.tour.record(crowd.race_ranking())
		if main.tour.last() and main.tour.prize() > 0:
			gains.append({"label": _L("PRIME DU TOURNOI"), "n": main.tour.prize()})
	fins_before = Wallet.get_balance()
	var tot := 0
	for g: Dictionary in gains:
		tot += int(g.n)
	Wallet.add(tot)
	fins_after = Wallet.get_balance()
	_bank = float(fins_before)


## Le record « battu » ne compte que si un temps existait avant cette arrivée (race._finish
## écrase best_s à l'arrivée) : on le relève à chaque image pendant la course.
var _had_record := false

func _process(delta: float) -> void:
	if not active:
		# mémorise s'il existait un record pendant la course (race._finish l'écrase à l'arrivée)
		if main != null and main.mode == "race" and main.race != null and str(main.race.phase) != "finished":
			_had_record = float(main.race.best_s) > 0.0
		return
	var paused: bool = main.paused
	visible = not paused
	if paused:
		Engine.time_scale = 1.0   # menus de pause à vitesse normale
		return
	if main.hud != null and main.hud.visible:
		main.hud.visible = false
	if cam_on and main.get("post_mat") != null:
		main.post_mat.set_shader_parameter("speed01", 0.0)
	# temps réel : le ralenti ne rallonge ni l'écran ni l'arrivée des boutons
	delta /= maxf(Engine.time_scale, 0.05)
	t += delta
	# ralenti (la séquence de chute de main pilote elle-même time_scale)
	if float(main.get("_respawn_t")) < 0.0:
		Engine.time_scale = lerpf(1.0, SLOW, smoothstep(0.0, SLOW_IN, t))
	_coin_flash = maxf(_coin_flash - delta * 2.2, 0.0)
	# fusions des « +X » : le total défile à chaque fusion
	var target := fins_before
	for i in gains.size():
		var g0 := GAIN_AT + GAIN_GAP * float(i)
		if t >= g0 + GAIN_MERGE:
			target += int(gains[i].n)
			if i >= _merged:
				_merged = i + 1
				_coin_flash = 1.0
				UiSfx.play("confirm")
	_bank = move_toward(_bank, float(target), maxf(absf(float(target) - _bank) * 4.0, 120.0) * delta)
	var show_btn := t >= BUTTONS_AT
	mouse_filter = Control.MOUSE_FILTER_STOP if show_btn else Control.MOUSE_FILTER_IGNORE
	queue_redraw()


# --- Pilote automatique : planing, jibe, planing, jibe ------------------------------------

func _start_pilot() -> void:
	var pl = main.player
	_prev_ai = pl.ai
	var p := AiPilot.new()
	p.setup(pl, main, randi())
	p.skill = 1.0
	p.style = "race"
	p.configure()
	p.jibe_only = true
	p.lay_p = 0.0
	p.jump_rate = 0.0
	p.pump_p = 0.9
	_pilot = p
	pl.ai = p
	_leg_t = 0.0
	_last_side = pl.side
	_turning = false
	_set_leg_goal(false)


## But du bord : loin devant au largue sur le bord courant ; flip = sur l'autre bord (jibe).
func _set_leg_goal(flip: bool) -> void:
	var pl = main.player
	var s: float = pl.side * (-1.0 if flip else 1.0)
	var dir: Vector2 = _pilot._dir_of_twa(s * deg_to_rad(118.0))
	_pilot.set_goal(Vector2(pl.pos.x, pl.pos.z) + dir * 500.0)


func _drive(dt: float) -> void:
	var pl = main.player
	if pl.side != _last_side:
		# jibe passé : nouveau bord
		_last_side = pl.side
		_leg_t = 0.0
		_turning = false
		_set_leg_goal(false)
		return
	if pl.state == Windsurfer.S.SAILING:
		_leg_t += dt
	if not _turning and _leg_t > LEG_S and (pl.planing > 0.5 or _leg_t > LEG_S * 1.8):
		_turning = true
		_pilot._man_cd = 0.0   # pas d'attente entre deux manœuvres pendant la cinématique
		_set_leg_goal(true)
	elif not _turning:
		# but recalé régulièrement pour rester au largue (le vent tourne un peu)
		_regoal_t += dt
		if _regoal_t > 2.0:
			_regoal_t = 0.0
			_set_leg_goal(false)


# --- Caméra de cinéma ----------------------------------------------------------------------

func camera_tick(dt: float) -> void:
	var cam = main.camera
	var pl = main.player
	if cam == null or pl == null:
		return
	dt /= maxf(Engine.time_scale, 0.05)   # plans et lissages en temps réel
	_shot_t += dt
	var st := int(pl.state)
	var jibe_now := st == Windsurfer.S.JIBE and _prev_state != Windsurfer.S.JIBE
	_prev_state = st
	var on_ai: bool = _shot >= 0 and (SHOTS[_shot] == "group" or SHOTS[_shot] == "rival")
	if _shot < 0 or _shot_t > SHOT_S or (jibe_now and _shot_t > (2.4 if on_ai else 1.2) and SHOTS[_shot] != "orbit" and SHOTS[_shot] != "aerial"):
		_next_shot(jibe_now)
	elif on_ai and _grp_valid().is_empty():
		_next_shot(false)
	var P: Vector3 = pl.pos
	var yaw: float = pl.yaw
	var F := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var R := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wt: Vector2 = Settings.wind_to_dir()
	var W := R * (1.0 if R.dot(Vector3(-wt.x, 0.0, -wt.y)) >= 0.0 else -1.0)   # côté au vent (on voit le rider)
	var up := Vector3.UP
	var want_p := _cam_p
	var want_l := P + up * 1.2
	var fov := 50.0
	var follow_k := 5.0
	match SHOTS[_shot]:
		"passby":
			# caméra posée au ras de l'eau, le planchiste passe devant elle
			want_p = _anchor
			want_l = P + up * 1.1 + F * 0.6
			fov = 40.0
			follow_k = 0.0
		"front":
			want_p = P + F * 10.0 + W * 2.8 + up * 1.0
			want_l = P + up * 1.35
			fov = 32.0
		"orbit":
			_orbit_a += dt * 0.32
			var dirv := (R * cos(_orbit_a) + F * sin(_orbit_a))
			want_p = P + dirv * 15.0 + up * 6.5
			want_l = P + up * 1.0
			fov = 52.0
			follow_k = 6.0
		"track":
			want_p = P + W * 7.5 + F * 1.8 + up * 1.2
			want_l = P + F * 1.2 + up * 1.15
			fov = 46.0
		"behind":
			want_p = P - F * 9.5 + W * 3.0 + up * 2.3
			want_l = P + F * 7.0 + up * 0.9
			fov = 58.0
		"aerial":
			want_p = P - F * 5.0 + W * 3.0 + up * 24.0
			want_l = P + F * 5.0
			fov = 54.0
			follow_k = 3.0
		"group":
			# le paquet des IA vu de côté au téléobjectif, caméra qui suit doucement le groupe
			var g := _grp_valid()
			if not g.is_empty():
				var c := Vector3.ZERO
				for w in g:
					c += w.pos
				c /= float(g.size())
				var spread := 0.0
				for w in g:
					spread = maxf(spread, Vector2(w.pos.x - c.x, w.pos.z - c.z).length())
				want_p = c + _grp_side * _grp_d + up * 2.4
				want_l = c + up * 1.8
				fov = clampf(rad_to_deg(2.0 * atan((spread + 7.0) / _grp_d)), 24.0, 48.0)
				follow_k = 1.6
		"rival":
			# travelling sur l'IA la plus proche
			var g2 := _grp_valid()
			if not g2.is_empty():
				var w0 = g2[0]
				var P2: Vector3 = w0.pos
				var F2 := Vector3(-sin(w0.yaw), 0.0, -cos(w0.yaw))
				var R2 := Vector3(cos(w0.yaw), 0.0, -sin(w0.yaw))
				var W2 := R2 * (1.0 if R2.dot(Vector3(-wt.x, 0.0, -wt.y)) >= 0.0 else -1.0)
				want_p = P2 + W2 * 8.0 + F2 * 3.0 + up * 1.4
				want_l = P2 + F2 * 1.0 + up * 1.2
				fov = 44.0
	# jamais sous l'eau ni dans le relief
	want_p.y = maxf(want_p.y, _floor_at(want_p) + 0.6)
	if _snap or follow_k <= 0.0:
		_cam_p = want_p
	else:
		_cam_p = _cam_p.lerp(want_p, 1.0 - exp(-follow_k * dt))
	_look_p = want_l if _snap else _look_p.lerp(want_l, 1.0 - exp(-9.0 * dt))
	_snap = false
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-8.0 * dt)) if _shot_t > 0.05 else fov
	var d := _look_p - _cam_p
	if d.length() < 0.05:
		return
	var b := Basis.looking_at(d.normalized(), Vector3.UP)
	cam.global_transform = Transform3D(b, _cam_p)


func _next_shot(jibe_now: bool) -> void:
	var pl = main.player
	_shot_t = 0.0
	_snap = true
	if jibe_now:
		_shot = SHOTS.find("orbit")
	else:
		for k in SHOTS.size():
			_shot = _shot_i % SHOTS.size()
			_shot_i += 1
			if SHOTS[_shot] == "group" or SHOTS[_shot] == "rival":
				if _pick_group(SHOTS[_shot] == "rival"):
					break
			else:
				break
	if SHOTS[_shot] == "passby":
		var yaw: float = pl.yaw
		var F := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var R := Vector3(cos(yaw), 0.0, -sin(yaw))
		var wt: Vector2 = Settings.wind_to_dir()
		var W := R * (1.0 if R.dot(Vector3(-wt.x, 0.0, -wt.y)) >= 0.0 else -1.0)
		var lead: float = clampf(pl.vh.length() * 1.7, 6.0, 26.0)
		_anchor = pl.pos + F * lead + W * 6.5 + Vector3.UP * 0.9
	if SHOTS[_shot] == "orbit":
		_orbit_a = randf() * TAU


## IA à filmer : rival = la plus proche du joueur ; group = jusqu'à 4 IA autour de la plus
## proche. Faux s'il n'y en a aucune à portée.
func _pick_group(rival: bool) -> bool:
	_grp.clear()
	var cr = main.get("crowd")
	if cr == null or str(cr.mode) == "" or main.player == null:
		return false
	var n: int = mini(int(cr._active), cr.riders.size())
	var pp: Vector3 = main.player.pos
	var best := -1
	var bd := GROUP_RANGE
	for i in n:
		var w = cr.riders[i]
		if w == null or not is_instance_valid(w):
			continue
		var d: float = w.pos.distance_to(pp)
		if d < bd:
			bd = d
			best = i
	if best < 0:
		return false
	_grp.append(best)
	var c0: Vector3 = cr.riders[best].pos
	if not rival:
		# les IA proches de celle-là : le paquet
		var near: Array = []
		for i in n:
			if i == best:
				continue
			var w = cr.riders[i]
			if w == null or not is_instance_valid(w):
				continue
			var d: float = w.pos.distance_to(c0)
			if d < 28.0:
				near.append([d, i])
		near.sort_custom(func(a, b): return a[0] < b[0])
		for e in near.slice(0, 3):
			_grp.append(int(e[1]))
		# côté de la caméra : perpendiculaire au cap moyen, du côté au vent (on voit les riders)
		var hd := Vector3.ZERO
		for i in _grp:
			var w = cr.riders[i]
			hd += Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
		if hd.length() < 0.1:
			hd = Vector3(0, 0, -1)
		hd = hd.normalized()
		var side := Vector3(-hd.z, 0.0, hd.x)
		var wt: Vector2 = Settings.wind_to_dir()
		if side.dot(Vector3(-wt.x, 0.0, -wt.y)) < 0.0:
			side = -side
		# un peu de trois-quarts avant pour voir le paquet arriver
		_grp_side = (side + hd * 0.55).normalized()
		var spread := 0.0
		for i in _grp:
			spread = maxf(spread, cr.riders[i].pos.distance_to(c0))
		_grp_d = clampf((spread + 7.0) * 2.8, 24.0, 80.0)
	return true


func _grp_valid() -> Array:
	var out: Array = []
	var cr = main.get("crowd")
	if cr == null:
		return out
	for i in _grp:
		if i < cr.riders.size():
			var w = cr.riders[i]
			if w != null and is_instance_valid(w):
				out.append(w)
	return out


func _floor_at(p: Vector3) -> float:
	var h := 0.0
	if main.waves != null:
		h = main.waves.sample(p.x, p.z, main.time_s).x
	if main.terrain != null and main.terrain.has_method("height_fast"):
		h = maxf(h, float(main.terrain.height_fast(p.x, p.z)))
	return h


# --- Boutons ---------------------------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	if not active or t < BUTTONS_AT:
		return
	if e is InputEventMouseMotion:
		var h := _btn_at((e as InputEventMouseMotion).position)
		if h != _hover:
			_hover = h
			if h >= 0:
				_focus = h
				UiSfx.play("hover")
	elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var c := _btn_at((e as InputEventMouseButton).position)
		if c >= 0:
			accept_event()
			_choose(c)


func _unhandled_input(e: InputEvent) -> void:
	if not active or t < BUTTONS_AT or main.paused:
		return
	if e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right") or e.is_action_pressed("ui_focus_next"):
		_focus = 1 - _focus
		UiSfx.play("hover")
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_choose(_focus)


# --- Manette (pad_ui.gd) ---

func pad_active() -> bool:
	return active and t >= BUTTONS_AT and not main.paused


func pad_focus_rect() -> Rect2:
	return get_global_transform() * (_btn_rects[_focus] as Rect2)


func pad_shape(g: float) -> PackedVector2Array:
	var r := pad_focus_rect().grow(g)
	var k := r.size.y * 0.32
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x - k, r.end.y)])


func pad_hints() -> Array:
	return []


func _btn_at(p: Vector2) -> int:
	for i in 2:
		if (_btn_rects[i] as Rect2).has_point(p):
			return i
	return -1


func _choose(i: int) -> void:
	UiSfx.play("click")
	Engine.time_scale = 1.0
	active = false     # plus d'entrées ; stop() fait le reste pendant la transition
	if i == 0:
		ScreenTransition.run(func() -> void:
			stop_forced()
			main._to_menu_now()
			# MENU PRINCIPAL : l'accueil, pas la page d'où l'on a lancé la course
			if main.menu != null and main.menu.has_method("_show_now"):
				main.menu._show_now(GameMenu.Page.MAIN))
	else:
		ScreenTransition.run(func() -> void:
			stop_forced()
			main._restart_now())


func stop_forced() -> void:
	active = true
	stop()


# --- Dessin ------------------------------------------------------------------------------------

func _p(v: float) -> float:
	return v * _s


func _fs(v: float) -> int:
	return maxi(9, roundi(v * _s * 1.2))


func _t(pos: Vector2, text: String, sz: float, color: Color = WHITE, align: int = -1, ttl: bool = false, spacing: int = 0) -> float:
	var f: Font = UITheme.font_title(spacing) if ttl else UITheme.font_hud(spacing)
	text = tr(text).to_upper()
	var fs := _fs(sz)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := pos.x
	if align == 0:
		x -= w * 0.5
	elif align > 0:
		x -= w
	var sh := maxf(1.0, _p(2.0 if sz >= 30.0 else 1.2))
	draw_string(f, Vector2(x + sh * 0.5, pos.y + sh), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0.02, 0.06, 0.45 * color.a))
	draw_string_outline(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(1, roundi(_p(1.5))), Color(0, 0.02, 0.06, 0.28 * color.a))
	draw_string(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	return w


func _tw(text: String, sz: float, ttl: bool = false) -> float:
	var f: Font = UITheme.font_title() if ttl else UITheme.font_hud()
	return f.get_string_size(tr(text).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(sz)).x


## Parallélogramme (angles vifs, penché comme les vignettes du menu).
func _para(r: Rect2, col: Color, sk: float = -1.0) -> void:
	var k := (r.size.y * 0.32) if sk < 0.0 else sk
	draw_colored_polygon(PackedVector2Array([
		r.position + Vector2(k, 0), r.position + Vector2(r.size.x, 0),
		r.position + Vector2(r.size.x - k, r.size.y), r.position + Vector2(0, r.size.y)]), col)


func _para_grad(r: Rect2, a: Color, b: Color) -> void:
	var k := r.size.y * 0.32
	draw_polygon(PackedVector2Array([
		r.position + Vector2(k, 0), r.position + Vector2(r.size.x, 0),
		r.position + Vector2(r.size.x - k, r.size.y), r.position + Vector2(0, r.size.y)]),
		PackedColorArray([a, b, b, a]))


static func _ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _draw() -> void:
	if not active and t < BUTTONS_AT:
		return
	_s = UITheme.ui_scale(self)
	var vp := size
	# bandes noires de cinéma
	var bk := _ease_out(t / 0.7)
	var bh := vp.y * BAR_K * bk
	draw_rect(Rect2(0, 0, vp.x, bh), Color(0, 0, 0, 1))
	draw_rect(Rect2(0, vp.y - bh, vp.x, bh), Color(0, 0, 0, 1))
	_draw_result(vp)
	if main.tour.active and main.tour.recorded:
		_draw_tour(vp)
	if t >= BUTTONS_AT:
		_draw_buttons(vp)


## Bloc résultat : en-tête, position, filet, colonnes TEMPS / FINS. Tout est dessiné dans un
## repère local (unités _p) puis placé et réduit d'un seul transform : grand au milieu à gauche,
## puis replié en bas à gauche pour laisser la place aux images.
const BLOCK_W := 470.0
const BLOCK_H := 290.0
var _xf := Transform2D.IDENTITY

func _block_xf(vp: Vector2) -> Transform2D:
	var fold := smoothstep(5.2, 6.2, t)
	var sc := lerpf(1.0, 0.72, fold)
	var x0 := vp.x * 0.075
	var y_full := vp.y * 0.5 - _p(BLOCK_H * 0.52)
	var y_fold := vp.y * (1.0 - BAR_K) - _p(26) - _p(BLOCK_H) * sc
	return Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(x0, lerpf(y_full, y_fold, fold)))


## Transform local supplémentaire (pop, gains) dans le repère du bloc.
func _local(pos: Vector2, k: float = 1.0) -> void:
	draw_set_transform_matrix(_xf * Transform2D(0.0, Vector2(k, k), 0.0, pos))


func _draw_result(vp: Vector2) -> void:
	var a_in := _ease_out((t - 0.1) / 0.5)
	if a_in <= 0.0:
		return
	var fold := smoothstep(5.2, 6.2, t)
	# voile sombre en dégradé à gauche pendant le grand écran (lisible sur une mer claire)
	var va := 0.5 * a_in * (1.0 - fold)
	if va > 0.01:
		var top := vp.y * BAR_K
		var bot := vp.y * (1.0 - BAR_K)
		var xr := vp.x * 0.62
		draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(xr, top), Vector2(xr, bot), Vector2(0, bot)]),
			PackedColorArray([Color(0, 0.02, 0.06, va), Color(0, 0.02, 0.06, 0.0), Color(0, 0.02, 0.06, 0.0), Color(0, 0.02, 0.06, va)]))
	_xf = _block_xf(vp)
	_local(Vector2.ZERO)
	var slide := (1.0 - a_in) * -_p(40)
	# en-tête : barre bleue + ARRIVÉE + parcours
	var bar_h := _p(22)
	draw_rect(Rect2(Vector2(slide, 0), Vector2(_p(5), bar_h)), Color(BLUE, a_in))
	var hw := _t(Vector2(slide + _p(16), _p(18)), _L("ARRIVÉE"), 17, Color(WHITE, a_in), -1, true, 3)
	_t(Vector2(slide + _p(16) + hw + _p(14), _p(18)), fmt_name + "  ·  " + Terrain.map_name(), 14, Color(WHITE_DIM, WHITE_DIM.a * a_in), -1, false, 1)
	# position : grand chiffre, suffixe en haut, « SUR N » en bas
	var ar := _ease_out((t - 0.3) / 0.4)
	if ar > 0.0:
		var pop := 1.0 + 0.12 * (1.0 - _ease_out((t - 0.3) / 0.3))
		var base := Vector2(0, _p(158))
		_local(base, pop)
		var nw := _t(Vector2.ZERO, str(rank), 128, Color(WHITE, ar), -1, true)
		_t(Vector2(nw + _p(8), -_p(73)), _suffix(rank), 40, Color(WHITE, ar), -1, true)
		if field > 1:
			_t(Vector2(nw + _p(10), 0.0), _L("SUR") + " " + str(field), 19, Color(WHITE_DIM, WHITE_DIM.a * ar), -1, true, 2)
		_local(Vector2.ZERO)
	# filet
	var al := _ease_out((t - 0.55) / 0.5)
	if al > 0.0:
		draw_rect(Rect2(Vector2(0, _p(182)), Vector2(_p(BLOCK_W) * al, maxf(1.0, _p(1.5)))), Color(WHITE, 0.35 * al))
	# colonnes TEMPS / FINS
	var ac := _ease_out((t - 0.75) / 0.4)
	if ac <= 0.0:
		return
	var ly := _p(210)
	var vy := _p(250)
	var col2 := _p(235)
	_t(Vector2(0, ly), _L("TEMPS"), 13, Color(WHITE_DIM, WHITE_DIM.a * ac), -1, false, 2)
	var m := int(time_s / 60.0)
	var tt := ("%d:%04.1f" % [m, time_s - m * 60.0]).replace(".", ",")
	_t(Vector2(0, vy), tt, 32, Color(WHITE, ac), -1, true)
	if record:
		var ak := _ease_out((t - 1.0) / 0.35)
		var lab := _L("RECORD PERSO")
		var rr := Rect2(Vector2(0, vy + _p(12)), Vector2(_tw(lab, 12, true) + _p(26), _p(21)))
		_para(rr, Color(BLUE, ak))
		_t(Vector2(rr.position.x + _p(12), rr.position.y + _p(15.5)), lab, 12, Color(WHITE, ak), -1, true, 2)
	_t(Vector2(col2, ly), "FINS", 13, Color(WHITE_DIM, WHITE_DIM.a * ac), -1, false, 2)
	_draw_fins_col(Vector2(col2, vy), ac)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Solde FINS de la colonne de droite ; chaque gain apparaît en « +X » bleu dessous puis monte
## se fondre dans le total.
func _draw_fins_col(o: Vector2, a: float) -> void:
	var nsz := 32.0
	var r := _p(12.0) * (1.0 + 0.2 * _coin_flash)
	Hud.fin_coin(self, o + Vector2(r, -_p(11)), r, _coin_flash)
	var nx := o.x + r * 2.0 + _p(10)
	var ncol := WHITE.lerp(BLUE.lightened(0.35), _coin_flash * 0.8)
	var nw := _t(Vector2(nx, o.y), _thousands(roundi(_bank)), nsz, Color(ncol, a), -1, true)
	for i in gains.size():
		var g0 := GAIN_AT + GAIN_GAP * float(i)
		var lt := t - g0
		if lt < 0.0 or lt > GAIN_MERGE:
			continue
		var g: Dictionary = gains[i]
		var k_in := _ease_out(lt / 0.18)
		var fly := clampf((lt - GAIN_FLY) / (GAIN_MERGE - GAIN_FLY), 0.0, 1.0)
		var fe := fly * fly
		var gy := lerpf(o.y + _p(34), o.y - _p(6), fe)
		var gsc := (0.7 + 0.3 * k_in + 0.1 * sin(k_in * PI)) * lerpf(1.0, 0.6, fe)
		var ga := k_in * (1.0 - smoothstep(0.6, 1.0, fly))
		var gx := lerpf(nx, nx + nw * 0.4, fe)
		_local(Vector2(gx, gy), gsc)
		var pw := _t(Vector2.ZERO, "+" + _thousands(int(g.n)), 24, Color(BLUE.lightened(0.25), ga), -1, true)
		_t(Vector2(pw + _p(10), 0.0), str(g.label), 12, Color(WHITE_DIM, WHITE_DIM.a * ga * (1.0 - fe)), -1, false, 1)
	_local(Vector2.ZERO)


## Tournoi : classement général à droite (points de la manche, total) et lieu de la manche suivante.
func _draw_tour(vp: Vector2) -> void:
	var a := _ease_out((t - TOUR_AT) / 0.45)
	if a <= 0.0:
		return
	var tour = main.tour
	var order: Array = tour.ranking()
	var rh := _p(34)
	var w := _p(TOUR_W)
	var x := vp.x * 0.925 - w + (1.0 - a) * _p(40)
	var y := vp.y * BAR_K + _p(34)
	var n := mini(order.size(), TOUR_ROWS)
	var hh := _p(64)
	var bg := Rect2(Vector2(x - _p(22), y), Vector2(w + _p(44), hh + rh * float(n) + _p(58)))
	draw_rect(bg, Color(SHADE, 0.72 * a))
	draw_rect(Rect2(bg.position, Vector2(bg.size.x, _p(4))), Color(BLUE, a))
	_t(Vector2(x, y + _p(38)), "CLASSEMENT FINAL" if tour.last() else "CLASSEMENT", 22, Color(WHITE, a), -1, true, 2)
	_t(Vector2(x + w, y + _p(37)), tour.label(), 14, Color(WHITE_DIM, WHITE_DIM.a * a), 1, false, 1)
	var me := order.find(-1)
	for k in n:
		var i := me if k == n - 1 and me >= n else k
		var id := int(order[i])
		var ry := y + hh + rh * float(k)
		if id == -1:
			_para(Rect2(Vector2(x - _p(12), ry), Vector2(w + _p(24), rh - _p(3))), Color(BLUE, 0.85 * a))
		var by := ry + _p(22)
		_t(Vector2(x + _p(26), by), str(i + 1), 18, Color(WHITE, a), 1, true)
		_t(Vector2(x + _p(46), by), "TOI" if id == -1 else str(main.crowd.pilots[id].nick), 17, Color(WHITE, a), -1, id == -1, 1)
		if tour.gained.has(id):
			_t(Vector2(x + w - _p(72), by), "+%d" % int(tour.gained[id]), 14, Color(WHITE_DIM, WHITE_DIM.a * a), 1)
		_t(Vector2(x + w, by), str(tour.points[id]), 20, Color(WHITE, a), 1, true)
	var foot: String
	if tour.last():
		foot = "Tu gagnes le tournoi" if me == 0 else "%s gagne le tournoi" % main.crowd.pilots[int(order[0])].nick
	else:
		foot = tr("Manche suivante") + " : " + tr(str(tour.venues[tour.heat + 1][0]))
	_t(Vector2(x, y + hh + rh * float(n) + _p(32)), foot, 15, Color(WHITE, a), -1, false, 1)


func _draw_buttons(vp: Vector2) -> void:
	var k := _ease_out((t - BUTTONS_AT) / 0.45)
	var bw := _p(300)
	var bh := _p(58)
	var gap := _p(26)
	var y := vp.y * (1.0 - BAR_K) - bh - _p(26) + (1.0 - k) * _p(40)
	var xr := vp.x - vp.x * 0.075
	var labels := ["Menu principal", "Recommencer"]
	if main.tour.active:
		labels[1] = "Nouveau tournoi" if main.tour.last() else "Manche suivante"
	for i in 2:
		var x := xr - bw * float(2 - i) - gap * float(1 - i)
		var r := Rect2(Vector2(x, y), Vector2(bw, bh))
		_btn_rects[i] = r
		var on := _focus == i
		var a := k
		if i == 1:
			var c0 := Color(0.08, 0.47, 1.0, 0.95 * a)
			var c1 := Color(0.16, 0.56, 1.0, 0.95 * a) if on else Color(0.05, 0.36, 0.86, 0.9 * a)
			_para_grad(r, c0, c1)
		else:
			var g0 := Color(0.12, 0.15, 0.2, (0.78 if on else 0.6) * a)
			var g1 := Color(0.22, 0.26, 0.32, (0.78 if on else 0.5) * a)
			_para_grad(r, g0, g1)
		if on:
			# filet blanc sous le bouton choisi
			var sk := bh * 0.32
			draw_line(r.position + Vector2(-sk * 0.1, bh + _p(5)), r.position + Vector2(bw - sk, bh + _p(5)), Color(WHITE, a), maxf(2.0, _p(3)))
		_t(r.position + Vector2(bw * 0.5, bh * 0.66), labels[i], 22, Color(WHITE, a), 0, true, 2)


# --- Textes ------------------------------------------------------------------------------------

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Libellés de l'écran (anglais local, sans toucher lang_en.gd).
const _EN := {"ARRIVÉE": "FINISH", "RECORD PERSO": "PERSONAL BEST", "TEMPS": "TIME", "SUR": "OF", "PRIME DU TOURNOI": "TOURNAMENT BONUS"}

static func _L(fr: String) -> String:
	return str(_EN.get(fr, fr)) if _is_en() else fr


static func _is_en() -> bool:
	return TranslationServer.get_locale().begins_with("en")


static func _suffix(n: int) -> String:
	if _is_en():
		if n % 100 < 11 or n % 100 > 13:
			match n % 10:
				1: return "ST"
				2: return "ND"
				3: return "RD"
		return "TH"
	return "ER" if n == 1 else "E"


static func _ordinal(n: int) -> String:
	return str(n) + _suffix(n)
