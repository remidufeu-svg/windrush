extends RefCounted
## Touches de la manette Xbox dessinées, comme dans les autres jeux : pastille sombre et lettre de couleur pour
## A B X Y, touches claires pour LB / RB / LT / RT, pictos pour Start, Back, la croix et les sticks.
## Les touches sont nommées comme dans keybinds.gd : "b:<bouton>", "a:<axe>:<signe>". Noms en plus : "stick_l",
## "stick_r" (le stick entier), "dpad" (la croix entière), "nav" (croix, gauche / droite allumés).
## Pas de class_name : const PadGlyph := preload("res://scripts/ui/pad_glyph.gd").

const FACE := {
	"b:0": ["A", Color(0.50, 0.84, 0.30)],
	"b:1": ["B", Color(0.98, 0.36, 0.33)],
	"b:2": ["X", Color(0.30, 0.66, 1.0)],
	"b:3": ["Y", Color(1.0, 0.80, 0.22)],
}
const WIDE := {"b:9": "LB", "b:10": "RB", "a:4:1": "LT", "a:5:1": "RT", "b:7": "L3", "b:8": "R3",
	"b:16": "P1", "b:17": "P2", "b:18": "P3", "b:19": "P4"}
const DISC := Color(0.055, 0.065, 0.085)
const LIGHT := Color(0.94, 0.96, 0.99)


static func known(code: String) -> bool:
	return FACE.has(code) or WIDE.has(code) or code in ["b:4", "b:6", "b:11", "b:12", "b:13", "b:14",
		"stick_l", "stick_r", "dpad", "nav"] or code.begins_with("a:")


## Largeur du dessin pour une hauteur h.
static func width(code: String, h: float) -> float:
	return h * 1.42 if WIDE.has(code) else h


## Dessine la touche centrée en c, hauteur h.
static func draw(ci: CanvasItem, code: String, c: Vector2, h: float, a := 1.0) -> void:
	var r := h * 0.5
	if FACE.has(code):
		var col: Color = FACE[code][1]
		ci.draw_circle(c + Vector2(0, h * 0.05), r * 1.02, Color(0, 0, 0, 0.35 * a), true, -1.0, true)
		ci.draw_circle(c, r, Color(DISC, a), true, -1.0, true)
		ci.draw_arc(c, r * 0.94, 0.0, TAU, 40, Color(col, 0.9 * a), maxf(1.5, h * 0.07), true)
		_txt(ci, str(FACE[code][0]), c, h * 0.68, Color(col.lightened(0.12), a))
		return
	if WIDE.has(code):
		var t := str(WIDE[code])
		var sz := Vector2(width(code, h), h * 0.80)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(LIGHT, a)
		box.anti_aliasing = true
		var big := roundi(h * (0.42 if t.begins_with("LT") or t.begins_with("RT") else 0.26))
		var small := roundi(h * 0.16)
		box.set_corner_radius_all(small)
		if t in ["LT", "RT"]:      # gâchettes : bombées en haut
			box.corner_radius_top_left = big
			box.corner_radius_top_right = big
		elif t == "LB":
			box.corner_radius_top_left = roundi(h * 0.40)
		elif t == "RB":
			box.corner_radius_top_right = roundi(h * 0.40)
		ci.draw_style_box(box, Rect2(c - sz * 0.5, sz))
		_txt(ci, t, c, h * 0.56, Color(DISC, a))
		return
	ci.draw_circle(c, r, Color(DISC, a), true, -1.0, true)
	ci.draw_arc(c, r * 0.94, 0.0, TAU, 40, Color(LIGHT, 0.75 * a), maxf(1.2, h * 0.055), true)
	var w := maxf(1.5, h * 0.075)
	var ink := Color(LIGHT, a)
	match code:
		"b:6":      # Start (menu) : trois traits
			for i in 3:
				var y := c.y + (i - 1) * h * 0.17
				ci.draw_line(Vector2(c.x - h * 0.22, y), Vector2(c.x + h * 0.22, y), ink, w, true)
			return
		"b:4":      # Back (vue) : deux fenêtres
			var q := h * 0.26
			ci.draw_rect(Rect2(c + Vector2(-h * 0.23, -h * 0.20), Vector2(q, q)), ink, false, w * 0.8)
			ci.draw_rect(Rect2(c + Vector2(-h * 0.04, -h * 0.05), Vector2(q, q)), Color(DISC, a), true)
			ci.draw_rect(Rect2(c + Vector2(-h * 0.04, -h * 0.05), Vector2(q, q)), ink, false, w * 0.8)
			return
	if code.begins_with("b:1") or code in ["dpad", "nav"]:
		var lit: Array = {"b:11": [0], "b:12": [2], "b:13": [3], "b:14": [1], "nav": [1, 3]}.get(code, [0, 1, 2, 3])
		for i in 4:
			var d := Vector2.UP.rotated(i * PI * 0.5)
			var n := d.orthogonal()
			var col := ink if i in lit else Color(LIGHT, 0.28 * a)
			var hw := h * 0.105
			ci.draw_colored_polygon(PackedVector2Array([c + d * h * 0.07 + n * hw, c + d * h * 0.33 + n * hw, c + d * h * 0.33 - n * hw, c + d * h * 0.07 - n * hw]), col)
		return
	# sticks : lettre, et la direction demandée en flèche
	var left := code == "stick_l" or code.begins_with("a:0") or code.begins_with("a:1")
	_txt(ci, "L" if left else "R", c, h * 0.52, ink)
	if code.begins_with("a:"):
		var p := code.split(":")
		var sg := float(p[2]) if p.size() > 2 else 1.0
		var d := Vector2(sg, 0) if int(p[1]) in [0, 2] else Vector2(0, sg)
		var tip := c + d * r * 1.42
		var nn := d.orthogonal() * h * 0.17
		ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * h * 0.19 + nn, tip - d * h * 0.19 - nn]), ink)


static func _txt(ci: CanvasItem, t: String, c: Vector2, px: float, col: Color) -> void:
	var f := UITheme.font_bold()
	var fs := maxi(7, roundi(px))
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, c + Vector2(-w * 0.5, fs * 0.355), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
