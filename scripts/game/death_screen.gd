extends CanvasLayer
## Écran de mort (remi 18 déc., refait le 1er janv.) : impact très violent. Le jeu ralenti se floute et se
## désature derrière, puis à gauche, comme la pause : VOUS ÊTES MORT, la cause et la vitesse du choc, les FINS
## perdus qui se décomptent du solde, ce que le casque et le gilet ont sauvé, et deux boutons (RECOMMENCER,
## MENU PRINCIPAL, ceux de l'arrivée de course). Sans class_name : instancié par main.gd via preload.

signal settled                  # boutons affichés : main.gd fige le jeu derrière
signal finished(again: bool)    # true = recommencer, false = menu principal

const Wallet := preload("res://scripts/core/wallet.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const FinCoin3D := preload("res://scripts/ui/fin_coin_3d.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const HELMET_IMG := preload("res://assets/ui/shop/acc_helmet.png")
const VEST_IMG := preload("res://assets/ui/shop/acc_vest.png")

const FADE_START := 0.35
const FADE_END := 1.5
const TEXT_AT := 0.9
const FINS_AT := 1.4
const COUNT_S := 0.9
const GEAR_AT := 1.8
const BUTTONS_AT := 2.3
const MARGIN := 112.0
const WHITE := Color(0.95, 0.96, 0.98)
const LOSS := Color(1.0, 0.45, 0.36)
const SAVED := Color(0.47, 0.9, 0.67)

var reason := ""
var lost := 0
var gear := 0                   # 1 casque, 2 gilet, 3 les deux
var kts := 0
var again_label := "Recommencer"
var _t := 0.0
var _ctl: Control
var _veil: ColorRect
var _coin: Control
var _btns: Array[Button] = []
var _ticks := 0
var _ready_btn := false
var _done := false

func setup(p_reason: String, p_lost: int, p_gear: int, p_kts: int, p_again: String = "Recommencer") -> void:
	reason = p_reason
	lost = p_lost
	gear = p_gear
	kts = p_kts
	again_label = p_again

func _ready() -> void:
	layer = 18                  # au-dessus du jeu, sous le cadre de la manette (19) et la transition (20)
	_veil = _make_veil()
	add_child(_veil)
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_STOP
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)
	if lost > 0:
		_coin = FinCoin3D.new()
		_coin.modulate.a = 0.0
		_ctl.add_child(_coin)
		_coin.set_process(false)    # elle se balance (_layout) : un tour complet la montrait par la tranche
	for i in 2:
		var b := _Btn.new()
		b.label = again_label if i == 0 else "Menu principal"
		b.main_btn = i == 0
		b.visible = false
		b.pressed.connect(_finish.bind(i == 0))
		_ctl.add_child(b)
		_btns.append(b)
	PadUi.scope(self, 50)

## Jeu flouté, désaturé et assombri, plus à gauche, derrière le texte. k : 0 = jeu intact, 1 = en place.
func _make_veil() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float k = 0.0;
void fragment() {
	float lod = 2.4 * k;
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod);
	vec3 c = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			float w = (x == 0 ? 0.5 : 0.25) * (y == 0 ? 0.5 : 0.25);
			c += textureLod(scr, SCREEN_UV + vec2(float(x), float(y)) * px, lod).rgb * w;
		}
	}
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), 0.7 * k);
	float veil = mix(0.9, 0.5, smoothstep(0.1, 0.85, SCREEN_UV.x));
	COLOR = vec4(mix(c, vec3(0.02, 0.04, 0.09), veil * k), 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	return r

func _process(delta: float) -> void:
	# temps réel : le ralenti du jeu ne doit pas rallonger l'écran
	_t += delta / maxf(Engine.time_scale, 0.05)
	(_veil.material as ShaderMaterial).set_shader_parameter("k", smoothstep(FADE_START, FADE_END, _t))
	_layout()
	_count_sound()
	_ctl.queue_redraw()
	if _t >= BUTTONS_AT and not _ready_btn:
		_ready_btn = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		for b in _btns:
			b.visible = true
		_btns[0].grab_focus()
		settled.emit()

## Aucune touche du jeu ne passe sous l'écran de mort avant l'arrivée des boutons.
func _input(e: InputEvent) -> void:
	if not _ready_btn and (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton):
		get_viewport().set_input_as_handled()

func _finish(again: bool) -> void:
	if _done or not _ready_btn:
		return
	_done = true
	for b in _btns:
		b.disabled = true
	UiSfx.play("click")
	finished.emit(again)

# --- Manette (pad_ui.gd) ---

func pad_active() -> bool:
	return _ready_btn and not _done

func pad_first() -> Control:
	return _btns[0]

func pad_hints() -> Array:
	return [["b:0", "Valider"]]

func _count_k() -> float:
	return 1.0 - pow(1.0 - clampf((_t - FINS_AT) / COUNT_S, 0.0, 1.0), 2.6)

func _count_sound() -> void:
	if lost <= 0:
		return
	var want := int(floor(_count_k() * 14.0))
	if want > _ticks:
		_ticks = want
		UiSfx.play("tick", 1.5 * pow(0.45, float(_ticks) / 14.0))   # de l'aigu au grave : ça descend

# --- Mise en page (unités à 1080p) ---------------------------------------------------

func _top(s: float) -> float:
	return _ctl.size.y * 0.5 - (330.0 if lost > 0 else 200.0) * s

func _layout() -> void:
	var s := UITheme.ui_scale(_ctl)
	if _coin != null:
		_coin.size = Vector2(118, 118) * s
		_coin.position = Vector2((MARGIN - 12.0) * s, _top(s) + 268.0 * s)
		(_coin.get("_pivot") as Node3D).rotation.y = 0.55 * sin(_t * 1.3)
		_coin.modulate.a = smoothstep(FINS_AT - 0.3, FINS_AT, _t)
	var k := 1.0 - pow(1.0 - clampf((_t - BUTTONS_AT) / 0.35, 0.0, 1.0), 3.0)
	var y := _top(s) + (592.0 if lost > 0 else 268.0) * s + (1.0 - k) * 24.0 * s
	for i in 2:
		var b := _btns[i] as _Btn
		b.sc = s
		b.size = Vector2(320, 68) * s
		b.position = Vector2((MARGIN + 344.0 * i) * s, y)
		b.modulate.a = k

func _draw_ui() -> void:
	var s := UITheme.ui_scale(_ctl)
	var x := MARGIN * s
	var y0 := _top(s)
	var ta := smoothstep(TEXT_AT, TEXT_AT + 0.35, _t)
	if ta <= 0.0:
		return
	var ft: Font = UITheme.font_title()
	var fh: Font = UITheme.font_hud()
	# le titre arrive en glissant, comme les entrées de la pause
	var dx := -40.0 * s * pow(1.0 - clampf((_t - TEXT_AT) / 0.45, 0.0, 1.0), 3.0)
	_text(ft, "VOUS ÊTES MORT", Vector2(x + dx - 11.0 * s, y0 + 118.0 * s), 150.0 * s, Color(WHITE, ta))
	var ca := smoothstep(TEXT_AT + 0.2, TEXT_AT + 0.55, _t)
	var w := _text(fh, tr(reason).trim_suffix("!").strip_edges(), Vector2(x, y0 + 190.0 * s), 46.0 * s, Color(WHITE, 0.86 * ca))
	if kts > 0:
		_text(fh, "%d %s" % [kts, tr("nds")], Vector2(x + w + 30.0 * s, y0 + 190.0 * s), 46.0 * s, Color(LOSS, ca))
	if lost <= 0:
		return
	# FINS perdus, et le solde qui descend
	var fa := smoothstep(FINS_AT - 0.3, FINS_AT, _t)
	var n := roundi(float(lost) * _count_k())
	var fx := x + 128.0 * s
	var nw := _text(ft, "-" + ShopStyle.fmt(n), Vector2(fx, y0 + 360.0 * s), 92.0 * s, Color(LOSS, fa))
	# à droite du nombre final : rien ne bouge pendant le décompte
	nw = maxf(nw, ft.get_string_size("-" + ShopStyle.fmt(lost), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(92.0 * s)).x)
	var bx := fx + nw + 40.0 * s
	_text(fh, "SOLDE", Vector2(bx, y0 + 318.0 * s), 24.0 * s, Color(WHITE, 0.6 * fa))
	_text(ft, ShopStyle.fmt(Wallet.get_balance() + lost - n), Vector2(bx, y0 + 360.0 * s), 46.0 * s, Color(WHITE, fa))
	# protections portées ou non
	var ga := smoothstep(GEAR_AT, GEAR_AT + 0.35, _t)
	_gear(HELMET_IMG, "CASQUE IMPACT", gear & 1 != 0, Vector2(x, y0 + 420.0 * s), s, ga)
	_gear(VEST_IMG, "GILET IMPACT", gear & 2 != 0, Vector2(x + 344.0 * s, y0 + 420.0 * s), s, ga)

## Vraie image de l'objet, son nom, et ce qu'il a sauvé ; en silhouette sombre s'il n'est pas porté.
func _gear(tex: Texture2D, title: String, on: bool, p: Vector2, s: float, a: float) -> void:
	var box := 104.0 * s
	var ts := tex.get_size()
	var sz := ts * (box / maxf(ts.x, ts.y))
	_ctl.draw_texture_rect(tex, Rect2(p + (Vector2(box, box) - sz) * 0.5, sz), false,
		Color(1, 1, 1, a) if on else Color(0.62, 0.68, 0.8, 0.6 * a))
	var tx := p.x + box + 18.0 * s
	_text(UITheme.font_hud(), title, Vector2(tx, p.y + 48.0 * s), 28.0 * s, Color(WHITE, (1.0 if on else 0.6) * a))
	_text(UITheme.font_hud(), "Perte -25 %" if on else "Non porté", Vector2(tx, p.y + 80.0 * s), 24.0 * s,
		Color(SAVED, a) if on else Color(WHITE, 0.6 * a))

func _text(f: Font, txt: String, p: Vector2, px: float, col: Color) -> float:
	txt = tr(txt).to_upper()
	var fs := maxi(8, roundi(px))
	_ctl.draw_string(f, p + Vector2(1.0, 2.0) * px * 0.02, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0.02, 0.06, 0.45 * col.a))
	_ctl.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Bouton penché, mêmes formes et couleurs que ceux de l'arrivée de course (race_victory.gd).
class _Btn extends Button:
	const SKEW := 0.32
	var label := ""
	var main_btn := false
	var sc := 1.0

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(func() -> void:
			if not has_focus():
				grab_focus())
		focus_entered.connect(func() -> void:
			UiSfx.play("hover")
			queue_redraw())
		focus_exited.connect(queue_redraw)
		resized.connect(queue_redraw)

	func pad_shape(g: float) -> PackedVector2Array:
		var r := get_global_rect().grow(g)
		return _quad(r)

	static func _quad(r: Rect2) -> PackedVector2Array:
		var k := r.size.y * SKEW
		return PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x, r.end.y)])

	func _draw() -> void:
		var on := has_focus()
		var a := Color(0.08, 0.47, 1.0, 0.95)
		var b := Color(0.16, 0.56, 1.0, 0.95) if on else Color(0.05, 0.36, 0.86, 0.9)
		if not main_btn:
			a = Color(0.16, 0.2, 0.27, 0.9 if on else 0.7)
			b = Color(0.26, 0.31, 0.39, 0.9 if on else 0.6)
		draw_polygon(_quad(Rect2(Vector2.ZERO, size)), PackedColorArray([a, b, b, a]))
		if on:
			draw_line(Vector2(0, size.y + 7.0 * sc), Vector2(size.x - size.y * SKEW, size.y + 7.0 * sc), Color.WHITE, maxf(2.0, 3.0 * sc))
		var f := UITheme.font_title(UITheme.px(2, sc))
		var fs := UITheme.px(32, sc)
		var t := tr(label).to_upper()
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var cap := fs * 0.7          # hauteur des capitales : centrées à l'œil
		draw_string(f, Vector2((size.x - w) * 0.5, (size.y + cap) * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
