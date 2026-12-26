extends Control
## Tableau WindProphet de la page TON MATÉRIEL : mêmes lignes, couleurs et logo que celui de la
## carte (forecast.gd) : heures, vent, rafales, direction, vagues, température ; colonne de
## l'heure de départ éclairée.
## Pas de class_name : const ForecastStrip := preload("res://scripts/ui/forecast_strip.gd").

var rows: Array = []
var now := 0
var s := 1.0
var _logo: Texture2D
const FC := preload("res://scripts/ui/forecast.gd")

func _fs(v: float) -> int:
	return UITheme.px(v, s)

func _draw() -> void:
	var w := size.x
	var dim := Color(1, 1, 1, 0.6)
	# fond : dégradé sombre léger, angles vifs
	var c0 := Color(0.02, 0.03, 0.05, 0.55)
	var c1 := Color(0.02, 0.03, 0.05, 0.25)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, size.y)]), PackedColorArray([c0, c1, c1, c0]))
	var pad := 20.0 * s              # aligné sur la fiche du dessus
	var ly := 38.0 * s
	if _logo == null and ResourceLoader.exists(FC.LOGO_PATH):
		_logo = load(FC.LOGO_PATH)
	if _logo != null:
		var lh := 24.0 * s
		var lw := lh * float(_logo.get_width()) / maxf(1.0, float(_logo.get_height()))
		draw_texture_rect(_logo, Rect2(Vector2(pad, ly - 20.0 * s), Vector2(lw, lh)), false)
	else:
		UITheme.text(self, UITheme.font_title(), Vector2(pad, ly), "WindProphet", _fs(22), Color.WHITE)
	UITheme.text(self, UITheme.font(), Vector2(w - pad, ly - 2.0 * s), "Prévisions du jour", _fs(15), Color(1, 1, 1, 0.8), 1)
	if rows.is_empty():
		UITheme.text(self, UITheme.font(), Vector2(pad, ly + 40.0 * s), "Prévisions indisponibles.", _fs(15), dim)
		return
	var top := ly + 14.0 * s
	var label_w := 102.0 * s
	var head_h := 30.0 * s
	var row_h := (size.y - top - head_h - 14.0 * s) / float(FC.ROWS.size())
	var x0 := pad + label_w
	var cw := (w - pad * 2.0 - label_w) / float(rows.size())
	var gap := maxf(1.0, 1.5 * s)
	var fb := UITheme.font_bold()
	# remi 13 déc. : tableau agrandi, chiffres à l'échelle des cases (lisibles d'un coup d'œil)
	var ts := clampf(minf(cw / (36.0 * s), row_h / (30.0 * s)), 0.85, 1.7)
	# colonne de l'heure de départ
	var ni := clampi(now, 0, rows.size() - 1)
	draw_rect(Rect2(Vector2(x0 + cw * ni, top), Vector2(cw, head_h + row_h * FC.ROWS.size())).grow(gap), Color(1, 1, 1, 0.14))
	for i in rows.size():
		var hc := Color.WHITE if i == ni else Color(1, 1, 1, 0.7)
		UITheme.text_mid(self, fb, Vector2(x0 + cw * (i + 0.5), top + head_h * 0.5), "%dh" % int(rows[i].get("hour", 0)), _fs(15 * ts), hc, 0)
	for r in FC.ROWS.size():
		var key: String = FC.ROWS[r]
		var yc := top + head_h + row_h * (r + 0.5)
		var lab: Array = FC.ROW_LABELS[key]
		var lt := str(lab[0]).capitalize() + ((" (" + str(lab[1]) + ")") if lab[1] != "" else "")
		UITheme.text_mid(self, UITheme.font(), Vector2(pad, yc), lt, _fs(14 * minf(ts, 1.25)), Color(1, 1, 1, 0.9))
		for i in rows.size():
			var d: Dictionary = rows[i]
			var cr := Rect2(Vector2(x0 + cw * i, top + head_h + row_h * r), Vector2(cw, row_h)).grow(-gap * 0.5)
			var c := cr.get_center()
			match key:
				"wind", "gust":
					var v := float(d.get(key, 0.0))
					var bg: Color = FC._windy(v)
					draw_rect(cr, bg)
					UITheme.text_mid(self, fb, c, str(roundi(v)), _fs((17.0 if key == "wind" else 15.0) * ts), UITheme.ink_on(bg), 0)
				"dir":
					var b := deg_to_rad(float(d.get("dir", 0.0)) + 180.0)
					UITheme.arrow(self, c, Vector2(sin(b), -cos(b)), minf(18.0 * s * ts, row_h * 0.7), 5.0 * s * ts, UITheme.TEXT)
				"swell":
					UITheme.text_mid(self, fb, c, UITheme.fr(float(d.get("swell", 0.0))), _fs(15 * ts), Color.WHITE, 0)
				"temp":
					UITheme.text_mid(self, fb, c, str(roundi(float(d.get("temp", 0.0)))) + "°", _fs(15 * ts), Color.WHITE, 0)
	draw_rect(Rect2(Vector2(x0 + cw * ni, top), Vector2(cw, head_h + row_h * FC.ROWS.size())).grow(gap), Color(1, 1, 1, 0.9), false, maxf(1.0, 2.0 * s))
