extends RefCounted
## Style commun SURF SHOP / CUSTOM / accueil / MY RACK (maquettes de remi, 18 déc.) : couleurs, formes
## penchées, cartes sur dégradé sans plaque, cadenas brutal, pièce FINS, bloc niveau.
## Tout ce qui doit rester cohérent entre les écrans est ici : les autres écrans lisent ces constantes
## et appellent ces fonctions de dessin au lieu de recopier des valeurs.
## Pas de class_name : const ShopStyle := preload("res://scripts/ui/shop_style.gd").

# --- Couleurs ------------------------------------------------------------------
const WHITE := Color(1, 1, 1)
const BLUE := Color(0.08, 0.47, 1.0)                     # bleu JOUER / ACHETER
const TEXT_DIM := Color(0.66, 0.72, 0.82)
const TEXT_LOCKED := Color(0.59, 0.63, 0.69)
const OWNED_GREEN := Color(0.47, 0.9, 0.67)              # ÉQUIPÉE
const DARK_FADE := Color(0.024, 0.04, 0.08)              # bas des cartes, derrière le nom et le prix
const PANEL_SEL := Color(0.13, 0.2, 0.33, 0.95)          # ligne choisie
const LOCK_FILL := Color(0.14, 0.23, 0.38)               # carte verrouillée : fond monochrome bleu
const LOCK_ACCENT := Color(0.35, 0.49, 0.72)
const LOCK_ICON := Color(0.88, 0.92, 0.98)
const SKEW := 0.24                                       # pente des boutons et onglets (hauteur x SKEW)

## Teintes des cartes de la boutique : dégradé haut / bas, par objet.
const CARD_COLORS := {
	"board_rocket": [Color(0.09, 0.39, 0.67), Color(0.03, 0.09, 0.16)],
	"board_slalom": [Color(0.63, 0.14, 0.27), Color(0.17, 0.05, 0.12)],
	"board_bernard": [Color(0.13, 0.36, 0.55), Color(0.04, 0.07, 0.16)],
	"board_wave": [Color(0.09, 0.5, 0.59), Color(0.03, 0.16, 0.21)],
	"board_foil": [Color(0.35, 0.27, 0.67), Color(0.1, 0.08, 0.2)],
	"sail_freeride": [Color(0.75, 0.35, 0.09), Color(0.2, 0.09, 0.04)],
	"sail_slalom": [Color(0.12, 0.36, 0.8), Color(0.03, 0.1, 0.25)],
	"sail_race": [Color(0.55, 0.14, 0.14), Color(0.16, 0.05, 0.05)],
	"sail_foil": [Color(0.4, 0.22, 0.7), Color(0.1, 0.06, 0.2)],
}
const CARD_DEFAULT := [Color(0.12, 0.3, 0.6), Color(0.03, 0.08, 0.16)]


## Familles sans teinte propre : une teinte par préfixe d'identifiant.
const PREFIX_COLORS := {
	"boom_": [Color(0.5, 0.57, 0.67), Color(0.12, 0.15, 0.2)],
	"fin_": [Color(0.12, 0.42, 0.62), Color(0.03, 0.11, 0.18)],
	"foil_": [Color(0.05, 0.45, 0.45), Color(0.02, 0.13, 0.15)],
	"wfoil_": [Color(0.7, 0.33, 0.1), Color(0.19, 0.08, 0.04)],
	"wing_": [Color(0.1, 0.5, 0.58), Color(0.03, 0.15, 0.2)],
	"wboard_": [Color(0.72, 0.3, 0.08), Color(0.2, 0.07, 0.03)],
	"acc_": [Color(0.18, 0.28, 0.5), Color(0.05, 0.08, 0.17)],
}


static func card_colors(id: String) -> Array:
	if CARD_COLORS.has(id):
		return CARD_COLORS[id]
	for pre in PREFIX_COLORS:
		if id.begins_with(pre):
			return PREFIX_COLORS[pre]
	return CARD_DEFAULT


## Point du bord gauche / droit d'un parallélogramme penché à la hauteur y (haut décalé vers la droite).
static func para(r: Rect2, k: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + k, r.position.y), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - k, r.end.y), Vector2(r.position.x, r.end.y)])


## Carte : dégradé haut -> bas dans le parallélogramme, puis fondu sombre sur le bas (le nom et le prix
## se lisent sans plaque). fade = part de la hauteur couverte par le fondu.
static func draw_card(ci: CanvasItem, r: Rect2, k: float, c1: Color, c2: Color, fade: float, dofade: bool = true) -> void:
	ci.draw_polygon(para(r, k), PackedColorArray([c1, c1, c2, c2]))
	if dofade:
		draw_card_fade(ci, r, k, fade)


static func draw_card_fade(ci: CanvasItem, r: Rect2, k: float, fade: float) -> void:
	var y0 := r.end.y - r.size.y * fade
	var steps := 8
	for i in steps:
		var ya := y0 + (r.end.y - y0) * float(i) / float(steps)
		var yb := y0 + (r.end.y - y0) * float(i + 1) / float(steps)
		var ta := float(i) / float(steps)
		var tb := float(i + 1) / float(steps)
		var aa := 0.94 * pow(ta, 1.3)
		var ab := 0.94 * pow(tb, 1.3)
		var xa := r.position.x + k * (1.0 - (ya - r.position.y) / r.size.y)
		var xb := r.position.x + k * (1.0 - (yb - r.position.y) / r.size.y)
		var ra := r.end.x - k * (ya - r.position.y) / r.size.y
		var rb := r.end.x - k * (yb - r.position.y) / r.size.y
		var ca := Color(DARK_FADE.r, DARK_FADE.g, DARK_FADE.b, aa)
		var cb := Color(DARK_FADE.r, DARK_FADE.g, DARK_FADE.b, ab)
		ci.draw_polygon(PackedVector2Array([Vector2(xa, ya), Vector2(ra, ya), Vector2(rb, yb), Vector2(xb, yb)]),
			PackedColorArray([ca, ca, cb, cb]))


static func draw_outline(ci: CanvasItem, r: Rect2, k: float, color: Color, width: float) -> void:
	var p := para(r, k)
	p.append(p[0])
	ci.draw_polyline(p, color, width, true)


## Bouton / onglet penché plat (sans dégradé), texte centré.
static func draw_slant(ci: CanvasItem, r: Rect2, fill: Color, outline: Color = Color(0, 0, 0, 0), width: float = 2.0) -> void:
	var k := r.size.y * SKEW
	ci.draw_colored_polygon(para(r, k), fill)
	if outline.a > 0.0:
		draw_outline(ci, r, k, outline, width)


## Reflet des boutons bleus au survol (remi 26 déc. : fin et rapide) : un trait de lumière à bords fondus, parallèle
## aux côtés du bouton, qui passe une fois. pts = haut gauche, haut droit, bas droit, bas gauche ; u = avancement 0..1.
const SHEEN_S := 0.26
const SHEEN_W := 30.0
const SHEEN_A := 0.26

static func draw_sheen(ci: CanvasItem, pts: PackedVector2Array, u: float, sc: float) -> void:
	if u <= 0.0 or u >= 1.0:
		return
	var half := SHEEN_W * 0.5 * sc
	var side := pts[3] - pts[0]
	var c := lerpf(-half, pts[1].x - pts[0].x + half, u)
	var lit := Color(1, 1, 1, SHEEN_A * minf(1.0, (1.0 - u) * 4.0))
	var off := Color(1, 1, 1, 0.0)
	for d in [-half, half]:
		# du centre éclairé vers un bord transparent, arrêté aux côtés du bouton
		var w: float = pts[1].x - pts[0].x
		var xa := clampf(c, 0.0, w)
		var xb := clampf(c + d, 0.0, w)
		if absf(xb - xa) < 0.5:
			continue
		var ca := lit.lerp(off, absf(xa - c) / half)
		var cb := lit.lerp(off, absf(xb - c) / half)
		var a := pts[0] + Vector2(xa, 0.0)
		var b := pts[0] + Vector2(xb, 0.0)
		ci.draw_polygon(PackedVector2Array([a, b, b + side, a + side]), PackedColorArray([ca, cb, cb, ca]))


## Cadenas brutal, sans fond : anse carrée épaisse, bloc massif, trou de serrure carré, penché.
## c = centre, sz = échelle (1 = 60 px de large).
static func draw_lock(ci: CanvasItem, c: Vector2, sz: float, col: Color = LOCK_ICON) -> void:
	var k := 0.18
	var dk := Color(0.04, 0.07, 0.13)
	_poly(ci, c, sz, k, [Vector2(-20, -6), Vector2(-20, -46), Vector2(20, -46), Vector2(20, -6),
		Vector2(10, -6), Vector2(10, -36), Vector2(-10, -36), Vector2(-10, -6)], col)
	_poly(ci, c, sz, k, [Vector2(-30, -6), Vector2(30, -6), Vector2(30, 34), Vector2(-30, 34)], col)
	_poly(ci, c, sz, k, [Vector2(-5, 6), Vector2(5, 6), Vector2(5, 14), Vector2(-5, 14)], dk)
	_poly(ci, c, sz, k, [Vector2(-3, 14), Vector2(3, 14), Vector2(3, 24), Vector2(-3, 24)], dk)


static func _poly(ci: CanvasItem, c: Vector2, sz: float, k: float, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for v in pts:
		var p: Vector2 = v
		out.append(Vector2(c.x + (p.x - k * p.y) * sz, c.y + p.y * sz))
	ci.draw_colored_polygon(out, col)


## Pièce FINS provisoire (hexagone blanc), r = rayon.
static func draw_coin(ci: CanvasItem, c: Vector2, r: float, col: Color = WHITE) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a := deg_to_rad(60.0 * float(i) + 30.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	ci.draw_colored_polygon(pts, col)
	var pts2 := PackedVector2Array()
	for i in 6:
		var a2 := deg_to_rad(60.0 * float(i) + 30.0)
		pts2.append(c + Vector2(cos(a2), sin(a2)) * r * 0.58)
	ci.draw_colored_polygon(pts2, Color(0.74, 0.78, 0.85))


## Nombre avec espaces fines : 12400 -> "12 400".
static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "\u202f"
		out += s[i]
	return ("-" if n < 0 else "") + out
