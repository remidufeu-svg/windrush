extends CanvasLayer
## Écran de mort (remi 18 déc.) : impact très violent. Image qui s'assombrit, "VOUS ÊTES MORT",
## cause, FINS perdus, effet du casque et du gilet, puis retour au menu principal (touche ou
## délai). Sans class_name : instancié par main.gd via preload.

signal finished

const FADE_START := 0.5
const FADE_END := 1.8
const TEXT_AT := 1.5
const SKIP_AT := 2.6
const AUTO_AT := 6.0

var reason := ""
var lost := 0
var gear := 0
var _t := 0.0
var _ctl: Control
var _done := false

func setup(p_reason: String, p_lost: int, p_gear: int) -> void:
	reason = p_reason
	lost = p_lost
	gear = p_gear

func _ready() -> void:
	layer = 120
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)

func _process(delta: float) -> void:
	# temps réel : le ralenti du jeu ne doit pas rallonger l'écran
	_t += delta / maxf(Engine.time_scale, 0.05)
	_ctl.queue_redraw()
	if _t >= AUTO_AT:
		_finish()

func _input(e: InputEvent) -> void:
	if _t < SKIP_AT or _done:
		return
	if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) \
			or (e is InputEventMouseButton and e.pressed):
		get_viewport().set_input_as_handled()
		_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()

func _gear_line() -> String:
	match gear:
		3: return "Casque et gilet : perte réduite"
		1: return "Casque : perte réduite"
		2: return "Gilet impact : perte réduite"
	return "Ni casque ni gilet : perte maximale"

func _draw_ui() -> void:
	var sz := _ctl.size
	var s := UITheme.ui_scale(_ctl)
	var a := smoothstep(FADE_START, FADE_END, _t)
	_ctl.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.03, 0.05, 0.94 * a))
	var ta := smoothstep(TEXT_AT, TEXT_AT + 0.8, _t)
	if ta <= 0.0:
		return
	var cx := sz.x * 0.5
	var y := sz.y * 0.40
	var ft: Font = UITheme.font_title(UITheme.px(4, s))
	var fh: Font = UITheme.font_hud(UITheme.px(2, s))
	_text(ft, "VOUS ÊTES MORT", Vector2(cx, y), roundi(88 * s), Color(1, 1, 1, ta))
	y += 58.0 * s
	_text(fh, reason, Vector2(cx, y), roundi(34 * s), Color(1, 1, 1, ta * 0.8))
	y += 62.0 * s
	var tl := smoothstep(TEXT_AT + 0.5, TEXT_AT + 1.2, _t)
	_text(ft, "- %s FINS" % _fmt(lost), Vector2(cx, y), roundi(58 * s), Color(0.55, 0.78, 1.0, tl))
	y += 50.0 * s
	_text(fh, _gear_line(), Vector2(cx, y), roundi(28 * s), Color(1, 1, 1, tl * 0.7))
	if _t >= SKIP_AT:
		var blink := 0.55 + 0.35 * sin(_t * 4.0)
		_text(fh, "Retour au menu · appuyez sur une touche", Vector2(cx, sz.y * 0.88), roundi(26 * s), Color(1, 1, 1, blink))

func _text(f: Font, txt: String, c: Vector2, fs: int, col: Color) -> void:
	txt = tr(txt).to_upper()
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_ctl.draw_string(f, Vector2(c.x - w * 0.5, c.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

static func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
