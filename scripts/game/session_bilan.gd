extends CanvasLayer
## Bilan de fin de session (remi 18 déc.) : animation "juicy" des FINS gagnés, le solde monte sous les yeux.
## Une session = depuis _enter_game (begin) jusqu'au retour au menu ou à la fin d'une manche
## (vitesse, vague, freestyle). Les FINS et l'XP gagnés sont lus sur Wallet et RiderLevel : rien à
## brancher dans les autres scripts, tout ce qui passe par Wallet.add compte.
##
## Séquence (temps réel, le ralenti du jeu ne la rallonge pas) : même style que l'écran de mort (end_style.gd),
##   jeu flouté derrière, titre et mode à gauche, pièce FINS et "+N" qui compte avec un tic par palier, pièces
##   qui retombent dans le SOLDE (il monte à chaque pièce), puis barre de niveau qui se remplit (montée de
##   niveau : "NIVEAU X !" et ses FINS). Une touche ou un clic termine l'animation, une seconde ferme.
## Fin de manche (non bloquant) : on navigue encore, seule la gauche de l'écran est assombrie, et ça se ferme seul.
## Sans class_name : const SessionBilan := preload("res://scripts/game/session_bilan.gd").

const Wallet := preload("res://scripts/core/wallet.gd")
const RiderLevel := preload("res://scripts/core/rider_level.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const Hud := preload("res://scripts/ui/hud.gd")
const FinCoin3D := preload("res://scripts/ui/fin_coin_3d.gd")   # la pièce qui tourne de l'accueil

const EndStyle := preload("res://scripts/ui/end_style.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")

const T_IN := 0.45            # voile + bandeau
const T_COUNT_AT := 0.55      # début du compte des FINS
const T_COUNT := 1.9          # durée du compte
const T_XP_GAP := 0.35        # pause entre FINS et XP
const T_XP := 1.5             # remplissage de la barre (par niveau franchi : réparti)
const T_XP_MAX := 4.5         # plafond de la phase XP
const T_HOLD := 0.5           # arrêt avant "CONTINUER"
const AUTO_CLOSE := 3.0       # fermeture seule (manche non bloquante : 2,6 s de lecture)
const COIN_MAX := 46
const BLUE := ShopStyle.BLUE
const CYAN := Color(0.36, 0.7, 1.0)
const WHITE := EndStyle.WHITE
const GREEN := EndStyle.GREEN

signal closed

var active := false
var _blocking := true
var _on_done: Callable = Callable()
var _title := ""
var _t := 0.0
var _end_t := 0.0             # fin de l'animation (le bouton CONTINUER apparaît)
var _closing := 0.0           # > 0 : fondu de sortie
var _ctl: Control

# instantané de début de session
var _b0 := 0                  # solde au départ
var _xp0 := 0
var _lv0 := 1

# résultat
var _gain := 0                # FINS gagnés (peut inclure les FINS de niveau)
var _lvl_fins := 0            # dont FINS de niveaux
var _xp_gain := 0
var _lv1 := 1
var _xp_path: Array = []      # segments de barre : [{from, to, lvl_up, level}]
var _seg_t: Array = []        # début de chaque segment (s)

# pièces : {p, v, t, life, tgt (cible solde), size, spin}
var _coins: Array = []
var _spawned := 0.0
var _landed := 0.0            # FINS crédités au solde par les pièces arrivées
var _ticks := 0
var _end_snd := false
var _pulse := 0.0             # rebond de la puce solde
var _flash := 0.0             # éclair de montée de niveau
var _stamp_t := -1.0          # "NIVEAU X" frappé
var _stamp_lv := 0
var _lvl_done := 0
var _skip := false
var _rng := RandomNumberGenerator.new()
var _chip_c := Vector2.ZERO   # point d'arrivée des pièces (début du chiffre du solde)
var _veil: ColorRect          # jeu flouté et grisé (bloquant)
var _shade: ColorRect         # gauche assombrie seulement (fin de manche, on navigue encore)
var _coin3d: Control = null   # pièce FINS
var _btn: EndStyle.Btn


func _ready() -> void:
	layer = 18                 # au-dessus du jeu, sous le cadre de la manette (19) et la transition (20)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_veil = EndStyle.make_veil()
	_shade = EndStyle.make_veil(0.88, 0.0, 0.0, 0.0)
	add_child(_veil)
	add_child(_shade)
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)
	_btn = EndStyle.Btn.new()
	_btn.label = "CONTINUER"
	_btn.main_btn = true
	_btn.visible = false
	_ctl.add_child(_btn)       # dessin et sélection : _unhandled_input ferme sur n'importe quelle touche
	visible = false
	PadUi.scope(self, 50)
	_rng.randomize()


# --- Manette (pad_ui.gd) ---

func pad_active() -> bool:
	return active and _blocking and _btn.visible and _closing <= 0.0

func pad_first() -> Control:
	return _btn

func pad_hints() -> Array:
	return [["b:0", "Valider"]]


## Début de session : photographie du solde et de l'XP.
func begin() -> void:
	_b0 = Wallet.get_balance()
	_xp0 = _xp_now()
	_lv0 = RiderLevel.get_level()


func _xp_now() -> int:
	RiderLevel.get_level()   # charge la sauvegarde
	return RiderLevel.xp


## Gain depuis begin(), sans rien afficher.
func gained() -> int:
	return maxi(Wallet.get_balance() - _b0, 0)


## Lance l'animation si la session a rapporté des FINS (jamais à 0, même avec de l'XP : remi 26 déc.).
## Renvoie false sinon (rien affiché,
## on_done n'est PAS appelé : l'appelant continue seul). blocking = attend une touche (retour au menu) ;
## sinon ferme seule (fin de manche). La session suivante repart de zéro.
func show_bilan(title: String, blocking: bool, on_done: Callable = Callable()) -> bool:
	if active:
		return false
	var b1 := Wallet.get_balance()
	var xp1 := _xp_now()
	_gain = b1 - _b0
	_xp_gain = xp1 - _xp0
	if _gain <= 0:
		begin()
		return false
	_lv1 = RiderLevel.get_level()
	_lvl_fins = 0
	for lv in range(_lv0 + 1, _lv1 + 1):
		_lvl_fins += RiderLevel.level_fins(lv)
	_lvl_fins = mini(_lvl_fins, _gain)
	_build_xp_path(_xp0, xp1)
	_title = title
	_blocking = blocking
	_on_done = on_done
	_t = 0.0
	_coins.clear()
	_spawned = 0.0
	_landed = 0.0
	_ticks = 0
	_end_snd = false
	_pulse = 0.0
	_flash = 0.0
	_stamp_t = -1.0
	_lvl_done = 0
	_skip = false
	_closing = 0.0
	# durée : le compte, puis la barre d'XP (plus longue si plusieurs niveaux)
	var xp_start := T_COUNT_AT + T_COUNT + T_XP_GAP if _gain > 0 else T_IN
	var xp_dur := 0.0
	_seg_t.clear()
	var raw := 0.0
	for sg: Dictionary in _xp_path:
		raw += T_XP * (float(sg.to) - float(sg.from)) + 0.25   # 0,25 s de pause à chaque niveau
	var fit := minf(1.0, T_XP_MAX / maxf(raw, 0.01))      # beaucoup de niveaux : on accélère
	for i in _xp_path.size():
		_seg_t.append(xp_start + xp_dur)
		xp_dur += (T_XP * (float(_xp_path[i].to) - float(_xp_path[i].from)) + 0.25) * fit
	xp_dur = maxf(xp_dur, 0.6)
	_end_t = xp_start + xp_dur + T_HOLD
	active = true
	visible = true
	_veil.visible = blocking
	_shade.visible = not blocking
	_btn.visible = false
	if _coin3d == null:
		_coin3d = FinCoin3D.new()
		_ctl.add_child(_coin3d)
		_ctl.move_child(_coin3d, 0)
		_coin3d.set_process(false)   # elle se balance (_layout) : un tour complet la montrait par la tranche
	_coin3d.visible = _gain > 0
	_ctl.mouse_filter = Control.MOUSE_FILTER_STOP if blocking else Control.MOUSE_FILTER_IGNORE
	UiSfx.play("open")
	return true


## Segments de la barre de niveau : de la fraction de départ jusqu'au bout du niveau, puis niveau
## suivant depuis 0, etc. (to - from = part de barre parcourue, la durée y est proportionnelle.)
func _build_xp_path(xp_a: int, xp_b: int) -> void:
	_xp_path.clear()
	var lv := _lv0
	var cur := xp_a
	while true:
		if lv >= RiderLevel.MAX_LEVEL:
			_xp_path.append({"from": 1.0, "to": 1.0, "up": false, "level": lv})
			break
		var lo := RiderLevel.total_for(lv)
		var hi := RiderLevel.total_for(lv + 1)
		var f0 := clampf(float(cur - lo) / float(hi - lo), 0.0, 1.0)
		if xp_b >= hi:
			_xp_path.append({"from": f0, "to": 1.0, "up": true, "level": lv})
			lv += 1
			cur = hi
		else:
			_xp_path.append({"from": f0, "to": clampf(float(xp_b - lo) / float(hi - lo), 0.0, 1.0), "up": false, "level": lv})
			break
		if _xp_path.size() > 12:
			break


func _unhandled_input(ev: InputEvent) -> void:
	if not active or not _blocking or _closing > 0.0:
		return
	var press := false
	if ev is InputEventKey and ev.pressed and not ev.echo:
		press = true
	elif ev is InputEventMouseButton and ev.pressed:
		press = true
	elif ev is InputEventJoypadButton and ev.pressed:
		press = true
	if not press:
		return
	get_viewport().set_input_as_handled()
	if _t < _end_t:
		_fast_forward()
	else:
		_close()


func _input(ev: InputEvent) -> void:
	# l'écran est au-dessus des menus : on avale aussi ce que _unhandled_input ne verrait pas
	if active and _blocking and _closing <= 0.0:
		_unhandled_input(ev)


func _fast_forward() -> void:
	if _skip:
		return
	_skip = true
	_t = maxf(_t, _end_t - T_HOLD)
	# tout est crédité d'un coup : pas de pièces en route
	_landed = float(_gain)
	_spawned = float(_gain)
	_coins.clear()
	_lvl_done = _xp_path.size() - 1
	_pulse = 1.0


func _close() -> void:
	if _closing > 0.0:
		return
	_closing = 0.001


func _finish_close() -> void:
	active = false
	visible = false
	_coin3d.visible = false
	_btn.visible = false
	_coins.clear()
	var cb := _on_done
	_on_done = Callable()
	begin()
	closed.emit()
	if cb.is_valid():
		cb.call()


# --- Animation ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active:
		return
	delta /= maxf(Engine.time_scale, 0.05)
	_t += delta
	if _closing > 0.0:
		_closing += delta
		if _closing >= 0.28:
			_finish_close()
			return
	_pulse = maxf(_pulse - delta * 3.2, 0.0)
	_flash = maxf(_flash - delta * 2.4, 0.0)
	if _stamp_t >= 0.0:
		_stamp_t += delta
	if not _blocking and _t >= _end_t + AUTO_CLOSE - T_HOLD and _closing <= 0.0:
		_close()
	_update_count(delta)
	_update_coins(delta)
	_update_levels()
	_layout()
	_ctl.queue_redraw()


## Compte affiché des FINS gagnés : 0 -> gain, ease-out.
func _count_k() -> float:
	if _gain <= 0:
		return 1.0
	var k := clampf((_t - T_COUNT_AT) / T_COUNT, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 2.6)


func _update_count(_delta: float) -> void:
	if _gain <= 0 or _skip:
		return
	var shown := roundi(float(_gain) * _count_k())
	# compteur : une suite de tics qui montent du grave à l'aigu, régulièrement, au rythme du compte
	var steps := 26
	var want := int(floor(float(shown) / float(_gain) * float(steps)))
	while _ticks < want:
		_ticks += 1
		var kk := float(_ticks) / float(steps)
		UiSfx.play("tick", 0.7 * pow(2.9, kk))   # 0,7 -> 2,0 (progressif, une octave et demie)
	if _count_k() >= 1.0 and not _end_snd:
		_end_snd = true
		UiSfx.play("confirm", 1.0)
	# pièces lancées au rythme du compte
	var target := float(_gain) * _count_k()
	var coin_val := maxf(float(_gain) / float(COIN_MAX), 1.0)
	while _spawned + coin_val <= target + 0.001 and _coins.size() < 120:
		_spawn_coin(coin_val)
		_spawned += coin_val
	if _count_k() >= 1.0 and _spawned < float(_gain) - 0.5:
		_spawn_coin(float(_gain) - _spawned)
		_spawned = float(_gain)


func _spawn_coin(val: float) -> void:
	var s := _sc()
	var origin := _coin_c()
	var ang := _rng.randf_range(-PI * 0.95, -PI * 0.05)   # vers le haut
	var spd := _rng.randf_range(260.0, 620.0) * s
	_coins.append({
		"p": origin + Vector2(_rng.randf_range(-40.0, 40.0), 0.0) * s,
		"v": Vector2(cos(ang), sin(ang)) * spd,
		"t": 0.0,
		"fly": _rng.randf_range(0.28, 0.5),   # vol libre avant l'aspiration vers le solde
		"val": val,
		"r": _rng.randf_range(0.5, 1.0),
		"spin": _rng.randf_range(0.0, TAU),
	})


func _update_coins(delta: float) -> void:
	var dst := _chip_c
	var i := _coins.size() - 1
	while i >= 0:
		var c: Dictionary = _coins[i]
		c.t += delta
		if c.t < c.fly:
			c.v = Vector2(c.v.x, c.v.y + 1500.0 * _sc() * delta)   # gravité
			c.v *= (1.0 - 1.3 * delta)
			c.p += c.v * delta
		else:
			# aspirée vers la puce du solde : accélère, arrive en ~0,45 s
			var d: Vector2 = dst - c.p
			var dist := d.length()
			var k := clampf((c.t - c.fly) / 0.45, 0.0, 1.0)
			var sp := lerpf(380.0, 2400.0, k * k) * _sc()
			if dist <= sp * delta + 6.0 * _sc():
				_landed += float(c.val)
				_pulse = 1.0
				_coins.remove_at(i)
				i -= 1
				continue
			c.p += d / dist * sp * delta
		i -= 1


func _update_levels() -> void:
	# la barre franchit les niveaux au fil des segments
	if _xp_path.is_empty():
		return
	var seg := _cur_seg()
	while _lvl_done < seg and _lvl_done < _xp_path.size():
		if _xp_path[_lvl_done].up:
			_level_up(int(_xp_path[_lvl_done].level) + 1)
		_lvl_done += 1


func _level_up(lv: int) -> void:
	_flash = 1.0
	_stamp_t = 0.0
	_stamp_lv = lv
	_pulse = 1.0
	UiSfx.play("play", 1.15)


## Segment en cours de remplissage de la barre (== size une fois terminée).
func _cur_seg() -> int:
	var n := _xp_path.size()
	if _skip:
		return n - 1 if n > 0 else 0
	for i in n:
		var t0: float = _seg_t[i]
		var t1: float = _seg_t[i + 1] if i + 1 < n else _end_t - T_HOLD
		if _t < t1:
			return i
	return n


func _bar_state() -> Dictionary:
	# {level, frac}
	var n := _xp_path.size()
	if n == 0:
		var pg := RiderLevel.progress()
		return {"level": pg.level, "frac": pg.frac}
	if _skip or _t >= _end_t - T_HOLD:
		var last: Dictionary = _xp_path[n - 1]
		var lv := int(last.level) + (1 if last.up else 0)
		return {"level": lv, "frac": float(last.to) if not last.up else 0.0}
	for i in n:
		var t0: float = _seg_t[i]
		var t1: float = _seg_t[i + 1] if i + 1 < n else _end_t - T_HOLD
		if _t < t0:
			return {"level": int(_xp_path[i].level), "frac": float(_xp_path[i].from)}
		if _t < t1:
			var k := clampf((_t - t0) / maxf(t1 - t0, 0.01), 0.0, 1.0)
			k = 1.0 - pow(1.0 - k, 2.0)
			var seg: Dictionary = _xp_path[i]
			return {"level": int(seg.level), "frac": lerpf(float(seg.from), float(seg.to), k)}
	var l2: Dictionary = _xp_path[n - 1]
	return {"level": int(l2.level) + (1 if l2.up else 0), "frac": 0.0 if l2.up else float(l2.to)}


# --- Dessin ---------------------------------------------------------------------------------

func _vp() -> Vector2:
	return _ctl.size if _ctl != null else Vector2(1600, 900)


func _sc() -> float:
	return UITheme.ui_scale(_ctl)


func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


func _num(n: int) -> String:
	return ShopStyle.fmt(n)


func _top() -> float:
	return _vp().y * 0.5 - 330.0 * _sc()


func _coin_c() -> Vector2:
	return Vector2((EndStyle.MARGIN + 47.0) * _sc(), _top() + 327.0 * _sc())


## Fondus, pièce et bouton : le reste est dessiné dans _draw_ui.
func _layout() -> void:
	var s := _sc()
	var fade := 1.0 - clampf(_closing / 0.28, 0.0, 1.0)
	_ctl.modulate.a = fade
	for v: ColorRect in [_veil, _shade]:
		(v.material as ShaderMaterial).set_shader_parameter("k", _ease_out(_t / T_IN) * fade)
	var sz := 118.0 * s
	_coin3d.size = Vector2(sz, sz)
	_coin3d.position = _coin_c() - _coin3d.size * 0.5
	(_coin3d.get("_pivot") as Node3D).rotation.y = 0.55 * sin(_t * 1.3)
	_coin3d.modulate.a = smoothstep(0.2, 0.5, _t)
	if _blocking and _t >= _end_t:
		var k := _ease_out((_t - _end_t) / 0.35)
		_btn.sc = s
		_btn.size = Vector2(320, 68) * s
		_btn.position = Vector2(EndStyle.MARGIN * s, _top() + 592.0 * s + (1.0 - k) * 24.0 * s)
		_btn.modulate.a = k
		if not _btn.visible:
			_btn.visible = true
			_btn.grab_focus()


## Même colonne que l'écran de mort : titre, mode, FINS et solde, niveau, bouton.
func _draw_ui() -> void:
	if not active:
		return
	var s := _sc()
	var x := EndStyle.MARGIN * s
	var y0 := _top()
	var ft: Font = UITheme.font_title()
	var fh: Font = UITheme.font_hud()
	var a := _ease_out(_t / T_IN)
	var dx := -40.0 * s * (1.0 - a)
	EndStyle.text(_ctl, ft, "BILAN DE SESSION" if _blocking else "MANCHE TERMINÉE", Vector2(x + dx - 4.0 * s, y0 + 118.0 * s), (150.0 if _blocking else 96.0) * s, Color(WHITE, a))
	EndStyle.text(_ctl, fh, _title, Vector2(x, y0 + 190.0 * s), 46.0 * s, Color(WHITE, 0.86 * smoothstep(0.2, 0.55, _t)))

	# pièces en vol, aspirées par le solde (derrière les chiffres)
	for c: Dictionary in _coins:
		var rr: float = 9.0 * s * float(c.r) + 3.0 * s
		var sq := absf(cos(float(c.spin) + float(c.t) * 9.0))
		_ctl.draw_set_transform(c.p, 0.0, Vector2(maxf(sq, 0.2), 1.0))
		Hud.fin_coin(_ctl, Vector2.ZERO, rr, 0.35)
		_ctl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# FINS gagnés, et le solde qui monte à chaque pièce
	var fa := smoothstep(0.2, 0.5, _t)
	var shown := roundi(float(_gain) * _count_k()) if not _skip else _gain
	var fx := x + 128.0 * s
	EndStyle.text(_ctl, ft, "+" + _num(shown), Vector2(fx, y0 + 360.0 * s), 92.0 * s, Color(GREEN, fa))
	var bx := fx + EndStyle.width(_ctl, ft, "+" + _num(_gain), 92.0 * s) + 40.0 * s   # largeur finale : rien ne bouge
	var bal := mini(_b0 + roundi(_landed), _b0 + _gain) if not _skip else _b0 + _gain
	EndStyle.text(_ctl, fh, "SOLDE", Vector2(bx, y0 + 318.0 * s), 24.0 * s, Color(WHITE, 0.6 * fa))
	var bw := EndStyle.text(_ctl, ft, _num(bal), Vector2(bx, y0 + 360.0 * s), 46.0 * s, Color(WHITE.lerp(GREEN, 0.8 * _pulse), fa))
	_chip_c = Vector2(bx + bw * 0.5, y0 + 344.0 * s)
	if _lvl_fins > 0:
		var la := clampf((_t - T_COUNT_AT - T_COUNT) / 0.3, 0.0, 1.0)
		EndStyle.text(_ctl, fh, "dont %s FINS de niveau" % _num(_lvl_fins), Vector2(fx, y0 + 398.0 * s), 24.0 * s, Color(WHITE, 0.6 * la))

	# niveau : barre penchée de la largeur des deux boutons de l'écran de mort
	var lv_a := clampf((_t - T_COUNT_AT - T_COUNT) / 0.35, 0.0, 1.0)
	if _xp_gain > 0 and lv_a > 0.0:
		var st := _bar_state()
		var bar := Rect2(x, y0 + 496.0 * s, 664.0 * s, 20.0 * s)
		var kk := bar.size.y * EndStyle.Btn.SKEW
		_ctl.draw_colored_polygon(ShopStyle.para(bar, kk), Color(1, 1, 1, 0.16 * lv_a))
		var fr := clampf(float(st.frac), 0.0, 1.0)
		if bar.size.x * fr > kk * 2.0:
			_ctl.draw_colored_polygon(ShopStyle.para(Rect2(bar.position, Vector2(bar.size.x * fr, bar.size.y)), kk), Color(BLUE.lerp(CYAN, _flash), lv_a))
		var ly := bar.position.y - 16.0 * s
		var nw := EndStyle.text(_ctl, ft, "NIVEAU %d" % int(st.level), Vector2(x, ly), 38.0 * s, Color(WHITE, lv_a))
		if _stamp_t >= 0.0:      # niveau gagné : ses FINS à côté du nom
			EndStyle.text(_ctl, fh, "+%s FINS" % _num(RiderLevel.level_fins(_stamp_lv)), Vector2(x + nw + 24.0 * s, ly), 32.0 * s,
				Color(GREEN, lv_a * smoothstep(0.0, 0.2, _stamp_t)))
		var xp := "+%s XP" % _num(_xp_gain)
		EndStyle.text(_ctl, fh, xp, Vector2(bar.end.x - EndStyle.width(_ctl, fh, xp, 32.0 * s), ly), 32.0 * s, Color(CYAN, lv_a))

	if _blocking and _t < _end_t:
		EndStyle.text(_ctl, fh, "Touche : passer", Vector2(x, y0 + 640.0 * s), 24.0 * s, Color(WHITE, 0.45 * a))
