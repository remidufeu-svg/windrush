extends CanvasLayer
## Radio en jeu : quand on change de musique, de petits vinyles défilent en haut au milieu, puis
## s'effacent. Un vinyle d'art abstrait par morceau (assets/ui/radio), chacun avec sa couleur, sa forme
## et son étiquette. Celui du milieu tourne. Dessous, seulement « RADIO » et le titre. remi (26 déc.) : très discret, presque pas
## de texte, aucun fond.
## Transition : les voisins sortent de derrière le vinyle du milieu ; au changement les disques roulent
## jusqu'à leur place, le nouveau part vite comme un scratch puis se cale ; tout se range à la fin.
## Créé par main._build ; main appelle turn(). Radio : scripts/audio/radio.gd.

const Radio := preload("res://scripts/audio/radio.gd")

const SHOW_S := 2.2
const IN_S := 0.32
const OUT_S := 0.4
const TITLE_S := 0.28   # passage d'un titre à l'autre
const WHITE := Color(1.0, 0.99, 0.97)
const R := 21.0         # rayon du vinyle du milieu (écran de 900 px de haut)
const R_SIDE := 12.0    # rayon des voisins
const GAP := 40.0       # écart entre deux vinyles
const SPIN := 1.9       # rotation du vinyle du milieu (rad/s)
const SCRATCH := 17.0   # élan du nouveau vinyle, dans le sens du changement (rad/s)

var main: Node
var _t := SHOW_S
var _in := 0.0          # ouverture, 0 à 1
var _pos := 0.0         # défilement : le morceau i est au milieu quand _pos = i
var _goal := 0.0
var _vel := 0.0         # vitesse du défilement (crans/s)
var _boost := 0.0       # élan restant (rad/s)
var _ang := PackedFloat32Array()   # angle de chaque vinyle
var _title := ""
var _old := ""          # titre qui s'en va
var _title_k := 1.0
var _dir := 1
var _unsaved := false
var _tex: Array[Texture2D] = []
var _sheen: Texture2D
var _ctl: Control


func _ready() -> void:
	layer = 87   # sous les annonces de niveau et de succès
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)
	for f: String in Radio.WHEEL:
		_tex.append(load("res://assets/ui/radio/%s.png" % f.get_basename()))
	_sheen = load("res://assets/ui/radio/sheen.png")
	for i in _tex.size():
		_ang.append(randf() * TAU)
	set_process(false)


## Passe au morceau suivant (1) ou précédent (-1) et montre les vinyles.
func turn(dir: int) -> void:
	if _t >= SHOW_S:
		# cachés : ils reviennent là où en est la radio (les morceaux ont pu s'enchaîner)
		_in = 0.0
		_pos = Radio.index() if not Radio.auto() else (-1.0 if dir > 0 else Radio.WHEEL.size() - 1.0)
		_goal = _pos
		_vel = 0.0
		_title = ""
	else:
		# déjà à l'écran (ou en train de se ranger) : on repart de l'ouverture actuelle
		_in = minf(_in, (SHOW_S - _t) / OUT_S)
	PerfLog.mark("radio")
	Radio.step(dir)
	_unsaved = true
	_goal += dir
	_boost = SCRATCH * dir
	_dir = dir
	_old = _title
	_title = Radio.title(Settings.radio).to_upper()
	_title_k = 0.0
	_t = 0.0
	set_process(true)


## Écrit le morceau choisi dans les réglages, une fois les vinyles rangés (ou si le jeu se ferme avant).
func _save() -> void:
	if _unsaved:
		_unsaved = false
		Settings.save_cfg()


func _exit_tree() -> void:
	_save()


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.05)
	_t += delta
	_in = move_toward(_in, 1.0, delta / IN_S)
	_title_k = move_toward(_title_k, 1.0, delta / TITLE_S)
	_boost *= exp(-delta * 4.5)
	# ressort peu amorti : les disques dépassent un peu leur place, puis se calent
	var from := _pos
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		_vel += ((_goal - _pos) * 190.0 - _vel * 19.0) * h
		_pos += _vel * h
		left -= h
	# les disques roulent en se déplaçant ; celui du milieu tourne en plus sur lui-même
	var n := _ang.size()
	for i in n:
		var near := maxf(1.0 - absf(wrapf(i - _pos, -n * 0.5, n * 0.5)), 0.0)
		_ang[i] = fposmod(_ang[i] - (_pos - from) * GAP / R + (SPIN + _boost) * near * delta, TAU)
	# menus, photo, Ciné Studio, interface masquée : image propre
	if _t >= SHOW_S or main.paused or main.mode == "menu" or main.mode == "setup" or main.aids_hidden():
		_t = SHOW_S
		set_process(false)
		_save()
	_ctl.queue_redraw()


func _draw_ui() -> void:
	if _t >= SHOW_S:
		return
	var vp := _ctl.size
	var s := clampf(minf(vp.x / 1600.0, vp.y / 900.0), 0.5, 2.4)
	# open : 0 rangé, 1 ouvert ; les voisins restent derrière le vinyle du milieu tant que c'est rangé
	var open := minf(_in, clampf((SHOW_S - _t) / OUT_S, 0.0, 1.0))
	open = 1.0 - pow(1.0 - open, 3.0)
	var a := smoothstep(0.0, 0.6, open)
	var c := Vector2(vp.x * 0.5, lerpf(12.0, 34.0, open) * s)
	var n := Radio.WHEEL.size()
	var order := range(n)
	order.sort_custom(func(x: int, y: int) -> bool:
		return absf(wrapf(x - _pos, -n * 0.5, n * 0.5)) > absf(wrapf(y - _pos, -n * 0.5, n * 0.5)))
	for i: int in order:
		# écart au milieu ; near = 1 pour le vinyle choisi, fade = 0 au-delà du deuxième voisin
		var d := wrapf(i - _pos, -n * 0.5, n * 0.5)
		var fade := clampf(2.6 - absf(d), 0.0, 1.0) * lerpf(1.0, 0.4, clampf(absf(d) - 1.0, 0.0, 1.0))
		if fade <= 0.0:
			continue
		var near := smoothstep(0.0, 1.0, 1.0 - absf(d))
		var r := lerpf(R_SIDE, R, near) * s
		var col := Color(1.0, 1.0, 1.0, lerpf(0.75, 1.0, near) * fade * a)
		var box := Rect2(-r, -r, r * 2.0, r * 2.0)
		var p := c + Vector2(d * GAP * open * s, 0.0)
		_ctl.draw_set_transform(p, _ang[i])
		_ctl.draw_texture_rect(_tex[i], box, false, col)
		_ctl.draw_set_transform(p)   # le reflet reste fixe quand le disque tourne
		_ctl.draw_texture_rect(_sheen, box, false, col)
	_ctl.draw_set_transform(Vector2.ZERO)
	# RADIO et le titre, sur une seule petite ligne ; l'ancien titre glisse et s'efface, le nouveau arrive
	var f := UITheme.font_hud(0)
	var fs := roundi(13.0 * s)
	var k := smoothstep(0.0, 1.0, _title_k)
	var w0 := _width(f, "RADIO", fs)
	var w1 := lerpf(_width(f, _old, fs), _width(f, _title, fs), k)
	var gap := minf(7.0 * s, w1)
	var at := Vector2(c.x - (w0 + gap + w1) * 0.5, c.y + (R + 17.0) * s)
	_text(f, at, "RADIO", fs, 0.6 * a, s)
	at.x += w0 + gap
	var slide := 6.0 * s * _dir
	if k < 0.5:
		_text(f, at - Vector2(0.0, slide * k * 2.0), _old, fs, 0.95 * a * (1.0 - k * 2.0), s)
	else:
		_text(f, at + Vector2(0.0, slide * (2.0 - k * 2.0)), _title, fs, 0.95 * a * (k * 2.0 - 1.0), s)


func _width(f: Font, t: String, fs: int) -> float:
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Texte avec le liseré sombre du HUD, pour rester lisible sur le ciel.
func _text(f: Font, pos: Vector2, t: String, fs: int, a: float, s: float) -> void:
	_ctl.draw_string_outline(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(1, roundi(3.0 * s)), Color(0.0, 0.03, 0.08, 0.5 * a))
	_ctl.draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, a))
