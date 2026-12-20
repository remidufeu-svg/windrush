extends CanvasLayer
## Bilan de fin de session (remi 18 déc.) : animation "juicy" des FINS gagnés, le solde monte sous les yeux.
## Une session = depuis _enter_game (begin) jusqu'au retour au menu ou à la fin d'une manche
## (vitesse, vague, freestyle). Les FINS et l'XP gagnés sont lus sur Wallet et RiderLevel : rien à
## brancher dans les autres scripts, tout ce qui passe par Wallet.add compte.
##
## Séquence (temps réel, le ralenti du jeu ne la rallonge pas) :
##   voile sombre, bandeau bleu penché qui entre, grosse pièce FINS qui tourne, "+N" qui compte avec un
##   tic par palier, pluie de pièces qui retombent dans le SOLDE (il monte à chaque pièce, la puce
##   rebondit), puis barre de niveau qui se remplit (montée de niveau : éclair, "NIVEAU X" frappé,
##   FINS de niveau). Une touche ou un clic termine l'animation, une seconde ferme.
## Style : constantes et formes de shop_style.gd (même bleu, même pente que la boutique), pièce de hud.gd.
## Sans class_name : const SessionBilan := preload("res://scripts/game/session_bilan.gd").

const Wallet := preload("res://scripts/core/wallet.gd")
const RiderLevel := preload("res://scripts/core/rider_level.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const Hud := preload("res://scripts/ui/hud.gd")
const FinCoin3D := preload("res://scripts/ui/fin_coin_3d.gd")   # la pièce qui tourne de l'accueil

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
const WHITE := Color(1.0, 0.99, 0.97)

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
var _blur: ColorRect = null   # jeu flouté derrière (même rendu que la pause) quand le bilan est bloquant
var _coin3d: Control = null   # pièce 3D qui tourne, en gros


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_blur = _make_blur()
	_blur.visible = false
	add_child(_blur)
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)
	visible = false
	_rng.randomize()


## Jeu flouté et assombri vers un bleu nuit : même rendu que le fond de la pause (menu.gd _make_pause_blur).
func _make_blur() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear_mipmap;
void fragment() {
	vec3 c = textureLod(scr, SCREEN_UV, 3.5).rgb;
	vec3 tint = vec3(0.02, 0.035, 0.07);
	COLOR = vec4(mix(c, tint, 0.62), 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	return r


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


## Lance l'animation si la session a rapporté des FINS ou de l'XP. Renvoie false sinon (rien affiché,
## on_done n'est PAS appelé : l'appelant continue seul). blocking = attend une touche (retour au menu) ;
## sinon ferme seule (fin de manche). La session suivante repart de zéro.
func show_bilan(title: String, blocking: bool, on_done: Callable = Callable()) -> bool:
	if active:
		return false
	var b1 := Wallet.get_balance()
	var xp1 := _xp_now()
	_gain = b1 - _b0
	_xp_gain = xp1 - _xp0
	if _gain <= 0 and _xp_gain <= 0:
		begin()
		return false
	_gain = maxi(_gain, 0)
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
	_blur.visible = blocking
	_blur.modulate.a = 0.0
	if _coin3d == null:
		_coin3d = FinCoin3D.new()
		_ctl.add_child(_coin3d)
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
	_blur.visible = false
	_coin3d.visible = false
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
	var vp := _vp()
	var s := _sc()
	var origin := Vector2(vp.x * 0.5 - 170.0 * s, vp.y * 0.47)   # la grosse pièce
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
	var vp := _vp()
	return clampf(minf(vp.x / 1600.0, vp.y / 900.0), 0.5, 2.0)


func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


func _back(k: float) -> float:
	# dépassement léger (rebond d'entrée)
	var c1 := 1.7
	var c3 := c1 + 1.0
	k = clampf(k, 0.0, 1.0)
	return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)


func _txt(pos: Vector2, s: String, size: float, col: Color, align: int = -1, title: bool = false, outline: bool = true) -> float:
	var sc := _sc()
	var f: Font = UITheme.font_title(0) if title else UITheme.font_hud(0)
	var text := tr(s).to_upper()
	var fs := maxi(8, roundi(size * sc))
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := pos.x
	if align == 0:
		x -= w * 0.5
	elif align > 0:
		x -= w
	if outline:
		var o := maxi(2, roundi((4.0 if size >= 30.0 else 3.0) * sc))
		_ctl.draw_string_outline(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o, Color(0.0, 0.03, 0.08, 0.62 * col.a))
	_ctl.draw_string(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w


func _num(n: int) -> String:
	return ShopStyle.fmt(n)


func _draw_ui() -> void:
	if not active:
		return
	var vp := _vp()
	var s := _sc()
	var fade_out := 1.0 - clampf(_closing / 0.28, 0.0, 1.0) if _closing > 0.0 else 1.0
	var k_in := _ease_out(_t / T_IN)
	var a := k_in * fade_out
	# fond : flou de la pause (bloquant) ou simple voile léger (fin de manche)
	_blur.modulate.a = a
	if not _blocking:
		_ctl.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.03, 0.08, 0.3 * a))

	var cx := vp.x * 0.5
	# --- titre : bande bleue penchée translucide, sans lueur ------------------------------
	var bw := 520.0 * s
	var bh := 54.0 * s
	var bx := lerpf(-bw, cx - bw * 0.5, _back(_t / T_IN))
	var by := vp.y * 0.16
	var br := Rect2(bx, by, bw, bh)
	ShopStyle.draw_slant(_ctl, br, Color(0.08, 0.47, 1.0, 0.62 * a))
	_txt(Vector2(br.position.x + bw * 0.5, by + bh * 0.68), "BILAN DE SESSION", 26.0, Color(1, 1, 1, a), 0, true, false)
	if _title != "":
		_txt(Vector2(cx, by + bh + 28.0 * s), _title, 16.0, Color(1, 1, 1, 0.72 * a), 0, false)

	# --- pièce 3D qui tourne (celle de l'accueil), en gros, sans cercles autour ----------------
	var coin_c := Vector2(cx - 170.0 * s, vp.y * 0.47)
	var pop := _back((_t - 0.15) / 0.5)
	if _coin3d != null:
		var sz := 250.0 * s
		_coin3d.size = Vector2(sz, sz)
		_coin3d.position = coin_c - Vector2(sz, sz) * 0.5
		_coin3d.pivot_offset = Vector2(sz, sz) * 0.5
		var cs := maxf(pop, 0.0) * (1.0 + 0.08 * _pulse)
		_coin3d.scale = Vector2(cs, cs)
		_coin3d.modulate.a = fade_out
	var shown := roundi(float(_gain) * _count_k()) if not _skip else _gain
	var npos := Vector2(coin_c.x + 140.0 * s, coin_c.y + 26.0 * s)
	var scale_n := 1.0 + 0.06 * _pulse
	_ctl.draw_set_transform(npos, 0.0, Vector2(scale_n, scale_n))
	var nw := _txt(Vector2.ZERO, "+" + _num(shown), 92.0, Color(WHITE, a), -1, true)
	_txt(Vector2(nw + 12.0 * s, 0.0), "FINS", 28.0, Color(CYAN, a), -1, false)
	_ctl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _lvl_fins > 0 and _t > T_COUNT_AT + T_COUNT:
		var la := clampf((_t - T_COUNT_AT - T_COUNT) / 0.3, 0.0, 1.0) * a
		_txt(Vector2(npos.x, npos.y + 36.0 * s), "dont %s FINS de niveau" % _num(_lvl_fins), 17.0, Color(WHITE, 0.8 * la), -1, false)

	# --- SOLDE : une ligne claire, sans cadre ---------------------------------------------
	var bal_y := vp.y * 0.47 + 170.0 * s
	var bal_val := _b0 + roundi(_landed) if not _skip else _b0 + _gain
	bal_val = mini(bal_val, _b0 + _gain)
	var ba := clampf((_t - 0.3) / 0.35, 0.0, 1.0) * a
	var bnum := _num(bal_val)
	var bf: Font = UITheme.font_title(0)
	var bfs := roundi(50.0 * s)
	var lw := UITheme.font_hud(0).get_string_size(tr("SOLDE").to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(20.0 * s)).x
	var nw2 := bf.get_string_size(bnum, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x
	var gap := 18.0 * s
	var bx0 := cx - (lw + gap + nw2) * 0.5
	_txt(Vector2(bx0, bal_y), "SOLDE", 20.0, Color(WHITE, 0.6 * ba), -1, false, false)
	_chip_c = Vector2(bx0 + lw + gap + nw2 * 0.5, bal_y - 14.0 * s)
	_txt(Vector2(bx0 + lw + gap, bal_y + 4.0 * s), bnum, 50.0, Color(WHITE.lerp(CYAN, 0.7 * _pulse), ba), -1, true, false)

	# --- pièces en vol (petites, aspirées par le solde) ---------------------------------------
	for c: Dictionary in _coins:
		var rr: float = 9.0 * s * float(c.r) + 3.0 * s
		var sq := absf(cos(float(c.spin) + float(c.t) * 9.0))
		_ctl.draw_set_transform(c.p, 0.0, Vector2(maxf(sq, 0.2), 1.0))
		Hud.fin_coin(_ctl, Vector2.ZERO, rr, 0.35)
		_ctl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# --- niveau : barre d'XP, sobre ----------------------------------------------------
	var lv_y := bal_y + 100.0 * s
	var lv_a := clampf((_t - (T_COUNT_AT + T_COUNT if _gain > 0 else T_IN)) / 0.35, 0.0, 1.0) * a
	if _xp_gain > 0 and lv_a > 0.0:
		var st := _bar_state()
		var bw2 := 560.0 * s
		var bh2 := 14.0 * s
		var bar := Rect2(cx - bw2 * 0.5, lv_y, bw2, bh2)
		var kk := bh2 * ShopStyle.SKEW
		_ctl.draw_colored_polygon(ShopStyle.para(bar, kk), Color(1, 1, 1, 0.12 * lv_a))
		var fr := clampf(float(st.frac), 0.0, 1.0)
		if fr > 0.002:
			var fw := Rect2(bar.position.x, bar.position.y, bar.size.x * fr, bar.size.y)
			_ctl.draw_colored_polygon(ShopStyle.para(fw, kk), Color(BLUE.lerp(CYAN, _flash), lv_a))
		_txt(Vector2(bar.position.x, lv_y - 12.0 * s), "NIVEAU %d" % int(st.level), 26.0, Color(WHITE, lv_a), -1, true, false)
		_txt(Vector2(bar.end.x, lv_y - 12.0 * s), "+%s XP" % _num(_xp_gain), 20.0, Color(CYAN, lv_a), 1, false, false)
	# NIVEAU X frappé : texte seul, sans flash
	if _stamp_t >= 0.0:
		var k := _stamp_t
		var pop2 := 1.0 + 0.5 * clampf(1.0 - k / 0.18, 0.0, 1.0)
		var al := (1.0 - smoothstep(1.4, 2.0, k)) * fade_out
		_ctl.draw_set_transform(Vector2(cx, lv_y + 96.0 * s), 0.0, Vector2(pop2, pop2))
		_txt(Vector2.ZERO, "NIVEAU %d !" % _stamp_lv, 56.0, Color(WHITE, al), 0, true)
		_txt(Vector2(0, 36.0 * s), "+%s FINS" % _num(RiderLevel.level_fins(_stamp_lv)), 22.0, Color(CYAN, al), 0, false, false)
		_ctl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# --- CONTINUER -----------------------------------------------------------------------
	if _blocking and _t >= _end_t:
		var blink := 0.7 + 0.3 * sin(_t * 5.0)
		var bt := Rect2(cx - 150.0 * s, vp.y * 0.88, 300.0 * s, 46.0 * s)
		ShopStyle.draw_slant(_ctl, bt, Color(0.08, 0.47, 1.0, 0.62 * blink * fade_out))
		_txt(Vector2(cx, bt.position.y + bt.size.y * 0.7), "CONTINUER", 22.0, Color(1, 1, 1, fade_out), 0, true, false)
	elif _blocking:
		_txt(Vector2(cx, vp.y * 0.96), "Touche : passer", 13.0, Color(WHITE, 0.45 * a), 0, false, false)


