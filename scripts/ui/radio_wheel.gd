extends CanvasLayer
## Roue de la radio : apparaît à droite de l'écran quand on change de musique en jeu, tourne d'un cran,
## puis s'efface. Un dessin par morceau (assets/ui/radio), le choisi en haut et en grand. Au centre,
## seulement « RADIO » et le titre (remi, 26 déc. : presque pas de texte).
## Créée par main._build ; main appelle turn(). Radio : scripts/audio/radio.gd.

const Radio := preload("res://scripts/audio/radio.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")

const SHOW_S := 2.6
const OUT_S := 0.35
const WHITE := Color(1.0, 0.99, 0.97)
const DARK := Color(0.035, 0.06, 0.1)
const R := 158.0        # rayon du cercle des dessins (écran de 900 px de haut)
const DISC := 32.0      # rayon d'un dessin
const PICK := 48.0      # rayon du dessin choisi

var main: Node
var _t := SHOW_S
var _in := 0.0          # ouverture, 0 à 1
var _rot := 0.0         # rotation en crans : le morceau i est en haut quand _rot = i
var _goal := 0.0
var _tex: Array[Texture2D] = []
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
	set_process(false)


## Tourne d'un cran et montre la roue.
func turn(dir: int) -> void:
	var n := Radio.WHEEL.size()
	if _t >= SHOW_S:
		# roue cachée : elle se rouvre là où en est la radio (les morceaux ont pu s'enchaîner)
		_in = 0.0
		_rot = Radio.index() if not Radio.auto() else (-1.0 if dir > 0 else float(n - 1))
		_goal = _rot
	Radio.step(dir)
	_goal += dir
	_t = 0.0
	set_process(true)


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.05)
	_t += delta
	_in = move_toward(_in, 1.0, delta / 0.18)
	_rot = lerpf(_rot, _goal, 1.0 - exp(-delta * 11.0))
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
	var zoom := s * lerpf(0.86, 1.0, 1.0 - pow(1.0 - _in, 3.0))
	var c := Vector2(vp.x - (R + PICK + 44.0) * s, vp.y * 0.43)
	var n := Radio.WHEEL.size()
	_ctl.draw_arc(c, R * zoom, 0.0, TAU, 96, Color(DARK, 0.62 * a), 84.0 * zoom, true)
	_ctl.draw_circle(c, (R - 50.0) * zoom, Color(DARK, 0.82 * a), true, -1.0, true)
	for i in n:
		# écart au haut de la roue, en crans (-n/2 à n/2) ; near = 1 pour le morceau choisi
		var d := wrapf(i - _rot, -n * 0.5, n * 0.5)
		var near := clampf(1.0 - absf(d), 0.0, 1.0)
		near = near * near * (3.0 - 2.0 * near)
		var p := c + Vector2.UP.rotated(d * TAU / n) * (R + 8.0 * near) * zoom
		var r := lerpf(DISC, PICK, near) * zoom
		if near > 0.01:
			_ctl.draw_circle(p, r + 5.0 * zoom, Color(WHITE, near * a), true, -1.0, true)
		_ctl.draw_texture_rect(_tex[i], Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false,
			Color(1.0, 1.0, 1.0, lerpf(0.72, 1.0, near) * a))
	# texte : RADIO, puis le titre sur une ou deux lignes
	var ft := UITheme.font_title(0)
	var fr := roundi(20.0 * zoom)
	var fs := roundi(31.0 * zoom)
	var lines := _lines(Radio.title(Settings.radio), ft, fs, 172.0 * zoom)
	var lh := 32.0 * zoom
	var y := c.y - lines.size() * lh * 0.5
	_center(ft, Vector2(c.x, y), "RADIO", fr, Color(ShopStyle.BLUE.lightened(0.25), a))
	for i in lines.size():
		_center(ft, Vector2(c.x, y + lh * (i + 1)), lines[i], fs, Color(WHITE, a))


## Coupe un titre trop long en deux lignes, à l'espace le plus proche du milieu.
func _lines(t: String, f: Font, fs: int, w: float) -> PackedStringArray:
	t = t.to_upper()
	if t == "":
		return []
	if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w:
		return [t]
	var best := -1
	for i in t.length():
		if t[i] == " " and (best < 0 or absf(i - t.length() * 0.5) < absf(best - t.length() * 0.5)):
			best = i
	return [t] if best < 0 else [t.left(best), t.substr(best + 1)]


## Texte centré en largeur et en hauteur sur pos.
func _center(f: Font, pos: Vector2, t: String, fs: int, col: Color) -> void:
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_ctl.draw_string(f, Vector2(pos.x - w * 0.5, pos.y + fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
