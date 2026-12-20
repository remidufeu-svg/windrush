extends RefCounted
## Page SUCCÈS (dans DÉFIS ET RECORDS) : grille de médaillons, bronze / argent / or, avec jauge
## d'avancement et gain. Données : scripts/game/achievements.gd. Construit par records_page.gd.
## Sans class_name : const BadgesView := preload("res://scripts/ui/badges_view.gd").

const Achievements := preload("res://scripts/game/achievements.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")

const BLUE := Color(0.08, 0.47, 1.0)
const TIERS := [Color(0.80, 0.52, 0.30), Color(0.78, 0.84, 0.92), Color(1.0, 0.80, 0.25)]
const TIER_NAMES := ["BRONZE", "ARGENT", "OR"]


## Contenu : titre + compteur, puis la grille défilante. w, h = place disponible.
static func make(scl: float, w: float, h: float) -> Control:
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(w, h)
	root.add_theme_constant_override("separation", roundi(10.0 * scl))
	var head := Label.new()
	head.text = "SUCCÈS  %d / %d" % [Achievements.count_done(), Achievements.defs().size()]
	head.theme_type_variation = "AccentLabel"
	head.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	root.add_child(head)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", roundi(14.0 * scl))
	grid.add_theme_constant_override("v_separation", roundi(12.0 * scl))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(grid)
	var tw := (w - 2.0 * 14.0 * scl - 16.0 * scl) / 3.0
	# débloqués d'abord (récents en tête n'est pas suivi : ordre du catalogue), puis les autres
	var list: Array = []
	for d in Achievements.defs():
		if Achievements.is_done(str(d[0])):
			list.append(d)
	for d in Achievements.defs():
		if not Achievements.is_done(str(d[0])):
			list.append(d)
	for d in list:
		var t := _Tile.new()
		t.d = d
		t.sc = scl
		t.custom_minimum_size = Vector2(tw, 96.0 * scl)
		grid.add_child(t)
	return root


class _Tile extends Control:
	var d: Array = []
	var sc := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var done := Achievements.is_done(str(d[0]))
		var tier := clampi(int(d[3]), 0, 2)
		var col: Color = TIERS[tier] if done else Color(0.45, 0.5, 0.58)
		var k := h * UITheme.BUTTON_SKEW * 0.5
		var a0 := Color(1, 1, 1, 0.16 if done else 0.07)
		var a1 := Color(1, 1, 1, 0.03)
		draw_polygon(PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)]), PackedColorArray([a0, a1, a1, a0]))
		if done:
			draw_polyline(PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h), Vector2(k, 0)]), Color(col, 0.55), maxf(1.5, 2.0 * sc), true)
		# médaillon hexagonal
		var c := Vector2(k * 0.5 + h * 0.5, h * 0.5)
		var r := h * 0.3
		var hexa := PackedVector2Array()
		for i in 6:
			var an := PI / 6.0 + TAU * float(i) / 6.0
			hexa.append(c + Vector2(cos(an), sin(an)) * r)
		draw_colored_polygon(hexa, Color(col, 0.3 if done else 0.12))
		var ring := hexa.duplicate()
		ring.append(hexa[0])
		draw_polyline(ring, col, maxf(2.0, 3.0 * sc), true)
		if done:
			for p in tier + 1:   # un cran par palier
				var px := c.x + (float(p) - float(tier) * 0.5) * 11.0 * sc
				draw_colored_polygon(PackedVector2Array([Vector2(px, c.y - 8.0 * sc), Vector2(px + 4.5 * sc, c.y), Vector2(px, c.y + 8.0 * sc), Vector2(px - 4.5 * sc, c.y)]), col)
		else:
			# cadenas du style boutique, petit
			ShopStyle.draw_lock(self, c + Vector2(0, 1.0), r / 60.0 * 0.8, Color(0.6, 0.64, 0.72))
		var x := c.x + r + 16.0 * sc
		var right := w - k - 12.0 * sc
		var title_f := UITheme.font_title()
		var ts := int(22.0 * sc)
		UITheme.text(self, title_f, Vector2(x, h * 0.34), str(d[1]), ts, Color(1, 1, 1, 1.0 if done else 0.75))
		# description (réduite si trop longue)
		var desc := TranslationServer.translate(str(d[2]))
		var df := UITheme.font_bold()
		var ds := int(14.0 * sc)
		var room := right - x
		var dw := df.get_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, -1, ds).x
		if dw > room and dw > 0.0:
			ds = maxi(9, int(float(ds) * room / dw))
		draw_string(df, Vector2(x, h * 0.54), desc, HORIZONTAL_ALIGNMENT_LEFT, -1, ds, Color(1, 1, 1, 0.62 if done else 0.5))
		if done:
			UITheme.text(self, UITheme.font_caps(2), Vector2(x, h * 0.84), "DÉBLOQUÉ", int(12.0 * sc), Color(col, 0.95))
			UITheme.text(self, title_f, Vector2(right, h * 0.86), "+%d FINS" % int(d[7]), int(16.0 * sc), Color(BLUE.lerp(Color.WHITE, 0.3), 0.9), 1)
		else:
			# jauge en crans penchés
			var segs := 12
			var bh := 6.0 * sc
			var by := h * 0.74
			var g := 2.5 * sc
			var sw := (room - g * float(segs - 1) - bh * 0.5) / float(segs)
			var fill := int(floor(Achievements.ratio(d) * float(segs) + 0.0001))
			for i in segs:
				var sx := x + float(i) * (sw + g)
				var on := i < fill
				draw_colored_polygon(PackedVector2Array([Vector2(sx + bh * 0.5, by), Vector2(sx + sw + bh * 0.5, by), Vector2(sx + sw, by + bh), Vector2(sx, by + bh)]),
					BLUE if on else Color(1, 1, 1, 0.12))
			UITheme.text(self, UITheme.font_caps(2), Vector2(x, h * 0.93), Achievements.progress_text(d), int(11.0 * sc), Color(1, 1, 1, 0.55))
			UITheme.text(self, title_f, Vector2(right, h * 0.93), "+%d FINS" % int(d[7]), int(13.0 * sc), Color(BLUE, 0.75), 1)
