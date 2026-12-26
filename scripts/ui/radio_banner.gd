extends CanvasLayer
## Bandeau de la radio : apparaît en haut de l'écran quand on change de station en jeu, puis s'efface.
## Station au centre dans un bloc bleu penché, voisines estompées de chaque côté, morceau dessous.
## Créé par main._build ; main appelle switch(). Radio : scripts/audio/radio.gd.

const Radio := preload("res://scripts/audio/radio.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")

const SHOW_S := 2.8
const OUT_S := 0.4
const WHITE := Color(1.0, 0.99, 0.97)
const CAP := 0.7   # hauteur des capitales de Barlow Condensed, en part du corps

var main: Node
var _t := SHOW_S
var _dir := 1
var _ctl: Control


func _ready() -> void:
	layer = 87   # sous les annonces de niveau et de succès
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)
	set_process(false)


## Change de station et montre le bandeau.
func switch(dir: int) -> void:
	Radio.step(dir)
	_dir = dir
	_t = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.05)
	# menus, photo, Ciné Studio, interface masquée : image propre
	if _t >= SHOW_S or main.paused or main.mode == "menu" or main.mode == "setup" or main.aids_hidden():
		_t = SHOW_S
		set_process(false)
	_ctl.queue_redraw()


func _w(text: String, fs: int, f: Font) -> float:
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _name(i: int) -> String:
	return tr(Radio.STATIONS[posmod(i, Radio.STATIONS.size())].name).to_upper()


func _draw_ui() -> void:
	if _t >= SHOW_S:
		return
	var vp := _ctl.size
	var s := clampf(minf(vp.x / 1600.0, vp.y / 900.0), 0.5, 2.0)
	var a := clampf(_t / 0.12, 0.0, 1.0) * clampf((SHOW_S - _t) / OUT_S, 0.0, 1.0)
	var slide := pow(1.0 - clampf(_t / 0.28, 0.0, 1.0), 3.0) * 60.0 * s * _dir
	var ft := UITheme.font_title(0)
	var fh := UITheme.font_hud(0)
	var cur := Radio.index()
	var h := 46.0 * s
	var k := h * ShopStyle.SKEW
	var y := 20.0 * s
	var cx := vp.x * 0.5
	var fs := roundi(30.0 * s)
	var base := y + h * 0.5 + fs * CAP * 0.5
	var nm := _name(cur)
	var w := _w(nm, fs, ft) + 2.0 * (k + 18.0 * s)
	_ctl.draw_colored_polygon(ShopStyle.para(Rect2(cx - w * 0.5, y, w, h), k), Color(ShopStyle.BLUE, 0.94 * a))
	_ctl.draw_string(ft, Vector2(cx - _w(nm, fs, ft) * 0.5 + slide * 0.3, base), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, a))
	# voisines
	var fn := roundi(20.0 * s)
	var bn := y + h * 0.5 + fn * CAP * 0.5
	for d: int in [-1, 1]:
		var t := _name(cur + d)
		var x := cx + d * (w * 0.5 + 22.0 * s) + slide
		if d < 0:
			x -= _w(t, fn, ft)
		_text(ft, Vector2(x, bn), t, fn, 0.8 * a, s)
	# morceau à l'antenne
	var ln: String = main.sfx.radio.line()
	var fl := roundi(17.0 * s)
	_text(fh, Vector2(cx - _w(ln, fl, fh) * 0.5, y + h + 10.0 * s + fl * CAP), ln, fl, a, s)


## Texte posé sur l'image : liseré sombre pour rester lisible sur le ciel.
func _text(f: Font, pos: Vector2, t: String, fs: int, a: float, s: float) -> void:
	_ctl.draw_string_outline(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(4.0 * s)), Color(0.0, 0.03, 0.08, 0.6 * a))
	_ctl.draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, a))
