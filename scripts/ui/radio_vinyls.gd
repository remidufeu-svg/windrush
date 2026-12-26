extends CanvasLayer
## Radio en jeu : quand on change de musique, de petits vinyles défilent en haut au milieu, puis
## s'effacent. Un vinyle d'art abstrait par morceau (assets/ui/radio, bleu, blanc et encre du jeu), celui
## du milieu tourne. Dessous, seulement « RADIO » et le titre. remi (26 déc.) : très discret, presque pas
## de texte, aucun fond.
## Créé par main._build ; main appelle turn(). Radio : scripts/audio/radio.gd.

const Radio := preload("res://scripts/audio/radio.gd")

const SHOW_S := 2.2
const OUT_S := 0.45
const WHITE := Color(1.0, 0.99, 0.97)
const R := 21.0         # rayon du vinyle du milieu (écran de 900 px de haut)
const R_SIDE := 12.0    # rayon des voisins
const GAP := 40.0       # écart entre deux vinyles
const SPIN := 1.9       # rotation du vinyle du milieu (rad/s)

var main: Node
var _t := SHOW_S
var _in := 0.0          # ouverture, 0 à 1
var _pos := 0.0         # défilement : le morceau i est au milieu quand _pos = i
var _goal := 0.0
var _spin := 0.0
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
	set_process(false)


## Passe au morceau suivant (1) ou précédent (-1) et montre les vinyles.
func turn(dir: int) -> void:
	if _t >= SHOW_S:
		# cachés : ils reviennent là où en est la radio (les morceaux ont pu s'enchaîner)
		_in = 0.0
		_pos = Radio.index() if not Radio.auto() else (-1.0 if dir > 0 else Radio.WHEEL.size() - 1.0)
		_goal = _pos
	Radio.step(dir)
	_goal += dir
	_t = 0.0
	set_process(true)


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.05)
	_t += delta
	_spin = fmod(_spin + SPIN * delta, TAU)
	_in = move_toward(_in, 1.0, delta / 0.2)
	_pos = lerpf(_pos, _goal, 1.0 - exp(-delta * 10.0))
	# menus, photo, Ciné Studio, interface masquée : image propre
	if _t >= SHOW_S or main.paused or main.mode == "menu" or main.mode == "setup" or main.aids_hidden():
		_t = SHOW_S
		set_process(false)
	_ctl.queue_redraw()


func _draw_ui() -> void:
	if _t >= SHOW_S:
		return
	var vp := _ctl.size
	var s := clampf(minf(vp.x / 1600.0, vp.y / 900.0), 0.5, 2.4)
	var a := _in * clampf((SHOW_S - _t) / OUT_S, 0.0, 1.0)
	var c := Vector2(vp.x * 0.5, 34.0 * s)
	var n := Radio.WHEEL.size()
	for i in n:
		# écart au milieu ; near = 1 pour le vinyle choisi, fade = 0 au-delà du deuxième voisin
		var d := wrapf(i - _pos, -n * 0.5, n * 0.5)
		var fade := clampf(2.6 - absf(d), 0.0, 1.0) * lerpf(1.0, 0.4, clampf(absf(d) - 1.0, 0.0, 1.0))
		if fade <= 0.0:
			continue
		var near := smoothstep(0.0, 1.0, 1.0 - absf(d))
		var r := lerpf(R_SIDE, R, near) * s
		var col := Color(1.0, 1.0, 1.0, lerpf(0.75, 1.0, near) * fade * a)
		var box := Rect2(-r, -r, r * 2.0, r * 2.0)
		var p := c + Vector2(d * GAP * s, 0.0)
		_ctl.draw_set_transform(p, _spin * near + d * 1.6)
		_ctl.draw_texture_rect(_tex[i], box, false, col)
		_ctl.draw_set_transform(p)   # le reflet reste fixe quand le disque tourne
		_ctl.draw_texture_rect(_sheen, box, false, col)
	_ctl.draw_set_transform(Vector2.ZERO)
	# RADIO et le titre, sur une seule petite ligne
	var f := UITheme.font_hud(0)
	var fs := roundi(13.0 * s)
	var title := Radio.title(Settings.radio).to_upper()
	var gap := 7.0 * s if title != "" else 0.0
	var w0 := f.get_string_size("RADIO", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w1 := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(c.x - (w0 + gap + w1) * 0.5, c.y + (R + 17.0) * s)
	_text(f, at, "RADIO", fs, 0.6 * a, s)
	_text(f, at + Vector2(w0 + gap, 0.0), title, fs, 0.95 * a, s)


## Texte avec le liseré sombre du HUD, pour rester lisible sur le ciel.
func _text(f: Font, pos: Vector2, t: String, fs: int, a: float, s: float) -> void:
	_ctl.draw_string_outline(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(1, roundi(3.0 * s)), Color(0.0, 0.03, 0.08, 0.5 * a))
	_ctl.draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, a))
