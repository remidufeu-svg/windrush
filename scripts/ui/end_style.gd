extends RefCounted
## Style commun des écrans de fin (remi 1er janv.) : mort (death_screen.gd) et FINS gagnés (session_bilan.gd).
## Jeu flouté et grisé derrière, colonne de texte à gauche, boutons penchés. Mesures à 1080p.
## Pas de class_name : const EndStyle := preload("res://scripts/ui/end_style.gd").

const MARGIN := 112.0
const WHITE := Color(0.95, 0.96, 0.98)
const GREEN := Color(0.47, 0.9, 0.67)

## Jeu flouté, désaturé et assombri, plus à gauche, derrière le texte. Paramètre k : 0 = jeu intact,
## 1 = en place. left / right : assombrissement des deux bords.
static func make_veil(left := 0.9, right := 0.5, blur := 2.4, gray := 0.7) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float k = 0.0;
uniform float left = 0.9;
uniform float right = 0.5;
uniform float blur = 2.4;
uniform float gray = 0.7;
void fragment() {
	float lod = blur * k;
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod);
	vec3 c = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			float w = (x == 0 ? 0.5 : 0.25) * (y == 0 ? 0.5 : 0.25);
			c += textureLod(scr, SCREEN_UV + vec2(float(x), float(y)) * px, lod).rgb * w;
		}
	}
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), gray * k);
	float veil = mix(left, right, smoothstep(0.1, 0.85, SCREEN_UV.x));
	COLOR = vec4(mix(c, vec3(0.02, 0.04, 0.09), veil * k), 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	for it in [["left", left], ["right", right], ["blur", blur], ["gray", gray]]:
		mat.set_shader_parameter(it[0], it[1])
	r.material = mat
	return r

## Texte en capitales avec une ombre légère, p = début de la ligne de base. Renvoie sa largeur.
static func text(ci: CanvasItem, f: Font, txt: String, p: Vector2, px: float, col: Color) -> float:
	txt = ci.tr(txt).to_upper()
	var fs := maxi(8, roundi(px))
	ci.draw_string(f, p + Vector2(1.0, 2.0) * px * 0.02, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0.02, 0.06, 0.45 * col.a))
	ci.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

static func width(ci: CanvasItem, f: Font, txt: String, px: float) -> float:
	return f.get_string_size(ci.tr(txt).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(px))).x


## Bouton penché, mêmes formes et couleurs que ceux de l'arrivée de course (race_victory.gd).
class Btn extends Button:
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
