extends RefCounted
## SURF SHOP : visuels dessinés pour les objets sans rendu 3D (ailes de foil, wings, casque, gilet).
## Provisoire : remplacés plus tard par de vrais rendus. Chaque taille a son propre dessin (taille d'aile,
## surface de wing). Pas de class_name : const ShopArt := preload("res://scripts/ui/shop_art.gd").
##   ShopArt.draw(canvas_item, item, centre_conception, hauteur_conception, transform_conception_vers_écran, verrouillé)

const BLUE_LOCK := Color(0.30, 0.52, 0.85)


static func has_art(it: Dictionary) -> bool:
	var k := str(it.get("kind", ""))
	return k == "front" or k == "wing" or k == "helmet" or k == "vest"


static func _col(c: Color, locked: bool) -> Color:
	if not locked:
		return c
	var l := 0.12 + 0.5 * (0.3 * c.r + 0.59 * c.g + 0.11 * c.b)
	return Color(l * BLUE_LOCK.r, l * BLUE_LOCK.g, l * BLUE_LOCK.b, c.a)


static func _tf(m: Transform2D, pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(m * (p as Vector2))
	return out


static func _fill(ci: CanvasItem, m: Transform2D, pts: Array, c: Color) -> void:
	if pts.size() >= 3:
		ci.draw_colored_polygon(_tf(m, pts), c)


static func _line(ci: CanvasItem, m: Transform2D, pts: Array, c: Color, w: float) -> void:
	if pts.size() >= 2:
		ci.draw_polyline(_tf(m, pts), c, maxf(w * m.get_scale().x, 1.0), true)


static func draw(ci: CanvasItem, it: Dictionary, ctr: Vector2, h: float, m: Transform2D, locked: bool) -> void:
	match str(it.get("kind", "")):
		"front":
			_front(ci, it, ctr, h, m, locked)
		"wing":
			_wing(ci, it, ctr, h, m, locked)
		"helmet":
			_helmet(ci, ctr, h, m, locked)
		"vest":
			_vest(ci, ctr, h, m, locked)


## Aile avant de foil vue de dessus : l'envergure suit la surface, le bout est balayé vers l'arrière.
static func _front(ci: CanvasItem, it: Dictionary, ctr: Vector2, h: float, m: Transform2D, locked: bool) -> void:
	var area := float(it.get("area", 1750.0))
	var wing_family := str(it.get("family", "")) == "Wingfoil"
	var span := h * 1.2 * sqrt(area / 2400.0)
	var chord := span * 0.17
	var base := Color(0.13, 0.78, 0.72) if not wing_family else Color(0.95, 0.5, 0.18)
	var dark := Color(0.06, 0.09, 0.13)
	# fuselage et stabilisateur
	var fl := h * 0.92
	_fill(ci, m, _rrect(ctr + Vector2(0, h * 0.02), chord * 0.32, fl * 0.5), _col(dark, locked))
	var st_span := span * 0.34
	_fill(ci, m, _planform(ctr + Vector2(0, fl * 0.38), st_span, chord * 0.42, 0.5), _col(base.darkened(0.2), locked))
	# aile
	var pts := _planform(ctr + Vector2(0, -h * 0.04), span, chord, 1.0)
	_fill(ci, m, pts, _col(base, locked))
	_line(ci, m, pts + [pts[0]], _col(base.lightened(0.45), locked), 2.0)
	# bande centrale claire et mât
	_fill(ci, m, _rrect(ctr + Vector2(0, -h * 0.04), chord * 0.55, chord * 0.7), _col(dark.lightened(0.12), locked))
	_fill(ci, m, _rrect(ctr + Vector2(0, -h * 0.36), chord * 0.16, h * 0.16), _col(dark, locked))


## Contour d'une aile (envergure span, corde au centre chord, balayage sw) centrée sur c.
static func _planform(c: Vector2, span: float, chord: float, sw: float) -> Array:
	var le: Array = []
	var te: Array = []
	var n := 14
	for i in n + 1:
		var t := -1.0 + 2.0 * float(i) / float(n)
		var at := absf(t)
		var ch := chord * (1.0 - 0.62 * pow(at, 1.5))
		var y0 := chord * 0.5 * (-1.0) + sw * chord * 1.1 * pow(at, 1.7)
		le.append(c + Vector2(t * span * 0.5, y0))
		te.append(c + Vector2(t * span * 0.5, y0 + ch))
	te.reverse()
	return le + te


static func _rrect(c: Vector2, w: float, hh: float) -> Array:
	var pts: Array = []
	var r := minf(w, hh) * 0.5
	var corners := [Vector2(c.x + w * 0.5 - r, c.y - hh * 0.5 + r), Vector2(c.x + w * 0.5 - r, c.y + hh * 0.5 - r),
		Vector2(c.x - w * 0.5 + r, c.y + hh * 0.5 - r), Vector2(c.x - w * 0.5 + r, c.y - hh * 0.5 + r)]
	var starts := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for k in 4:
		for j in 7:
			var a: float = starts[k] + PI * 0.5 * float(j) / 6.0
			pts.append((corners[k] as Vector2) + Vector2(cos(a), sin(a)) * r)
	return pts


## Wing : tube de bord d'attaque arqué, voile dessous, barre centrale et poignée. Taille selon la surface.
static func _wing(ci: CanvasItem, it: Dictionary, ctr: Vector2, h: float, m: Transform2D, locked: bool) -> void:
	var area := float(it.get("area", 5.0))
	var k := 0.62 + 0.38 * (area - 3.0) / 4.0
	var rx := h * 0.62 * k
	var ry := h * 0.34 * k
	var tube := Color(0.98, 0.52, 0.16)
	var canopy := Color(0.93, 0.95, 0.98)
	var accent := Color(0.12, 0.64, 0.72)
	var o := ctr + Vector2(0, h * 0.06)
	var le: Array = []
	var n := 24
	for i in n + 1:
		var a := PI + PI * float(i) / float(n)
		le.append(o + Vector2(cos(a) * rx, sin(a) * ry * 1.25))
	# voile : du bord d'attaque vers un bord de fuite en creux
	var poly: Array = le.duplicate()
	for i in n + 1:
		var t := 1.0 - float(i) / float(n)
		poly.append(o + Vector2((t * 2.0 - 1.0) * rx * 0.96, ry * 0.95 + sin(t * PI) * ry * 0.5 - ry * 0.05 * 0.0))
	_fill(ci, m, poly, _col(canopy, locked))
	# panneau coloré
	var p2: Array = []
	for i in 9:
		var a2 := PI * 1.28 + PI * 0.44 * float(i) / 8.0
		p2.append(o + Vector2(cos(a2) * rx * 0.9, sin(a2) * ry * 1.1))
	for i in 9:
		var a3 := PI * 1.72 - PI * 0.44 * float(i) / 8.0
		p2.append(o + Vector2(cos(a3) * rx * 0.55, ry * 0.7 + sin(a3) * ry * 0.55))
	_fill(ci, m, p2, _col(accent, locked))
	# tube du bord d'attaque et barre centrale
	_line(ci, m, le, _col(tube, locked), h * 0.05 * k + 4.0)
	_line(ci, m, [o + Vector2(0, -ry * 1.25), o + Vector2(0, ry * 0.95 + ry * 0.5)], _col(tube.darkened(0.15), locked), h * 0.03 * k + 2.0)
	# poignée
	_fill(ci, m, _rrect(o + Vector2(0, ry * 0.15), rx * 0.34, h * 0.04), _col(Color(0.1, 0.12, 0.16), locked))


static func _dome(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int) -> Array:
	var pts: Array = []
	for i in n + 1:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func _helmet(ci: CanvasItem, ctr: Vector2, h: float, m: Transform2D, locked: bool) -> void:
	var c := ctr + Vector2(0, h * 0.04)
	var r := h * 0.42
	var shell := Color(0.96, 0.97, 0.99)
	var accent := Color(0.98, 0.5, 0.14)
	var dark := Color(0.08, 0.1, 0.14)
	# coque : dôme + bas légèrement arrondi
	var pts := _dome(c, r * 1.12, r * 1.0, PI, TAU, 24)
	pts.append(c + Vector2(r * 1.12, r * 0.28))
	pts.append(c + Vector2(r * 0.5, r * 0.5))
	pts.append(c + Vector2(-r * 0.7, r * 0.5))
	pts.append(c + Vector2(-r * 1.12, r * 0.28))
	_fill(ci, m, pts, _col(shell, locked))
	# bande de couleur et aérations
	_fill(ci, m, _dome(c, r * 1.12, r * 1.0, PI * 1.38, PI * 1.62, 8) + _dome(c, r * 0.9, r * 0.8, PI * 1.62, PI * 1.38, 8), _col(accent, locked))
	for i in 3:
		var x := c.x - r * 0.35 + r * 0.38 * float(i)
		_fill(ci, m, _rrect(Vector2(x, c.y - r * 0.4), r * 0.16, r * 0.42), _col(dark, locked))
	# jugulaire
	_line(ci, m, [c + Vector2(r * 0.7, r * 0.3), c + Vector2(r * 0.55, r * 0.95)], _col(dark, locked), 6.0)
	_line(ci, m, [c + Vector2(r * 0.1, r * 0.5), c + Vector2(r * 0.35, r * 0.95)], _col(dark, locked), 6.0)


static func _vest(ci: CanvasItem, ctr: Vector2, h: float, m: Transform2D, locked: bool) -> void:
	var c := ctr + Vector2(0, h * 0.02)
	var w := h * 0.42
	var hh := h * 0.5
	var body := Color(0.98, 0.5, 0.14)
	var dark := Color(0.08, 0.1, 0.14)
	var light := Color(0.96, 0.97, 0.99)
	var pts: Array = [
		c + Vector2(-w * 0.62, -hh), c + Vector2(-w * 0.2, -hh), c + Vector2(0, -hh * 0.82), c + Vector2(w * 0.2, -hh), c + Vector2(w * 0.62, -hh),
		c + Vector2(w * 0.72, -hh * 0.35), c + Vector2(w * 0.95, -hh * 0.1), c + Vector2(w * 0.78, hh * 0.15),
		c + Vector2(w * 0.78, hh * 0.92), c + Vector2(-w * 0.78, hh * 0.92),
		c + Vector2(-w * 0.78, hh * 0.15), c + Vector2(-w * 0.95, -hh * 0.1), c + Vector2(-w * 0.72, -hh * 0.35)]
	_fill(ci, m, pts, _col(body, locked))
	# panneaux et zip
	_fill(ci, m, [c + Vector2(-w * 0.6, hh * 0.1), c + Vector2(-w * 0.08, hh * 0.1), c + Vector2(-w * 0.08, hh * 0.8), c + Vector2(-w * 0.6, hh * 0.8)], _col(dark, locked))
	_fill(ci, m, [c + Vector2(w * 0.08, hh * 0.1), c + Vector2(w * 0.6, hh * 0.1), c + Vector2(w * 0.6, hh * 0.8), c + Vector2(w * 0.08, hh * 0.8)], _col(dark, locked))
	_line(ci, m, [c + Vector2(0, -hh * 0.82), c + Vector2(0, hh * 0.92)], _col(light, locked), 5.0)
	_line(ci, m, [c + Vector2(-w * 0.62, -hh), c + Vector2(-w * 0.2, -hh), c + Vector2(0, -hh * 0.82), c + Vector2(w * 0.2, -hh), c + Vector2(w * 0.62, -hh)], _col(light, locked), 5.0)
