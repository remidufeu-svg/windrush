extends StyleBox
## Fond commun des cards sombres (remi 25 déc.) : jamais un aplat. Dégradé bleu nuit translucide, plus léger en haut à
## gauche, qui laisse passer les lignes de carte marine du fond, et un reflet penché discret.
## Pas de class_name : const DarkCard := preload("res://scripts/ui/dark_card.gd").
##   dans un _draw : DarkCard.paint(self, points, survol, densité)
##   en style de panneau ou de champ : DarkCard.new() avec slant et dense

const LIGHT := Color(0.045, 0.115, 0.27, 0.5)
const DEEP := Color(0.015, 0.045, 0.115, 0.62)
const LIGHT_HOT := Color(0.16, 0.31, 0.56, 0.62)
const DEEP_HOT := Color(0.05, 0.12, 0.26, 0.74)
const SHEEN := 0.07

## Pente des côtés (UITheme.BUTTON_SKEW pour un parallélogramme, 0 pour un rectangle).
var slant := 0.0
## Opacité du dégradé : plus de 1 sur un fond chargé, pour que le texte reste lisible.
var dense := 1.0


static func paint(ci: CanvasItem, pts: PackedVector2Array, hot := 0.0, density := 1.0) -> void:
	paint_rid(ci.get_canvas_item(), pts, hot, density)


## pts : polygone convexe. La couleur suit la diagonale du cadre, sans cassure entre les triangles.
static func paint_rid(rid: RID, pts: PackedVector2Array, hot := 0.0, density := 1.0) -> void:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	if r.size.x < 1.0 or r.size.y < 1.0:
		return
	var a := LIGHT.lerp(LIGHT_HOT, hot)
	var b := DEEP.lerp(DEEP_HOT, hot)
	a.a = minf(a.a * density, 0.95)
	b.a = minf(b.a * density, 0.95)
	var cols := PackedColorArray()
	for p in pts:
		var q := (p - r.position) / r.size
		cols.append(a.lerp(b, clampf(q.x * 0.3 + q.y * 0.7, 0.0, 1.0)))
	RenderingServer.canvas_item_add_polygon(rid, pts, cols)
	# reflet : une bande penchée au tiers droit, qui s'éteint vers le bas ; pas sur les lignes et les champs, trop plats
	if r.size.x > r.size.y * 3.0:
		return
	var w := minf(r.size.x * 0.24, r.size.y * 0.9)
	var k := r.size.y * 0.45
	var x := r.position.x + r.size.x * 0.6
	var band := PackedVector2Array([Vector2(x + k, r.position.y), Vector2(x + k + w, r.position.y),
		Vector2(x + w, r.end.y), Vector2(x, r.end.y)])
	for poly in Geometry2D.intersect_polygons(band, pts):
		var sc := PackedColorArray()
		for p in poly:
			sc.append(Color(0.75, 0.88, 1.0, SHEEN * (1.0 + hot) * (1.0 - (p.y - r.position.y) / r.size.y)))
		RenderingServer.canvas_item_add_polygon(rid, poly, sc)


func _draw(to: RID, rect: Rect2) -> void:
	var k := rect.size.y * slant * 0.5
	paint_rid(to, PackedVector2Array([Vector2(rect.position.x + k, rect.position.y), Vector2(rect.end.x + k, rect.position.y),
		Vector2(rect.end.x - k, rect.end.y), Vector2(rect.position.x - k, rect.end.y)]), 0.0, dense)
