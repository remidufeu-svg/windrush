class_name LoadingScreen
extends Control
## Écran de chargement : ardoise bretonne, mer en bandes de houle superposées (parallaxe douce),
## reflet du phare sur l'eau, écume discrète sur les crêtes,
## titre en capitales espacées, étape en cours, filet de progression, une astuce.

const TIPS := [
	"Choquez dans les rafales, bordez dans les molles.",
	"Crochetez le harnais (F) dès que la voile tire : les bras tiennent moins longtemps.",
	"Au planing, le vent apparent remonte : bordez un peu plus.",
	"Empannage : abattez franchement, changez la voile (E) juste après le vent arrière.",
	"Après une chute, bordez (D) pour vous faire tirer hors de l'eau.",
	"Petit aileron dans le clapot, grand aileron pour remonter au vent.",
]

var progress := 0.0
var _shown := 0.0
var step_text := "Préparation de la baie"
var tip := ""
var _t := 0.0
var _fade_out := -1.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	tip = TIPS[randi() % TIPS.size()]

func set_step(k: float, text: String) -> void:
	progress = clampf(k, 0.0, 1.0)
	step_text = text
	queue_redraw()

## Fondu de sortie, puis suppression du calque qui le porte.
func finished_free(layer: Node) -> void:
	tree_exited.connect(func() -> void: layer.queue_free())

## Fondu de sortie puis suppression.
func finish() -> void:
	progress = 1.0
	_fade_out = 0.0

func _process(dt: float) -> void:
	_t += dt
	_shown = move_toward(_shown, progress, dt * 1.8)
	if _fade_out >= 0.0:
		_fade_out += dt
		modulate.a = clampf(1.0 - _fade_out / 0.6, 0.0, 1.0)
		if _fade_out > 0.6:
			queue_free()
	queue_redraw()

func _draw() -> void:
	var sz := size
	var s := UITheme.ui_scale(self)
	var hy := sz.y * 0.58
	_draw_sky(sz, s, hy)
	var lx := sz.x * 0.78
	var beam := _draw_lighthouse(sz, s, hy, lx)
	_draw_sea(sz, s, hy, lx, beam)

	_draw_rider(sz, s, hy)

	var cx := sz.x * 0.5
	var f_caps := UITheme.font_caps(int(6 * s))
	var f := UITheme.font()
	# titre : gras italique « chrono », entrée en glissé, souligné turquoise
	var title_size := int(96 * s)
	var ty := sz.y * 0.34
	var enter := clampf(_t / 0.8, 0.0, 1.0)
	var slide := (1.0 - ease(enter, 0.3)) * 60.0 * s
	var tcol := Color(0.97, 0.97, 0.95, enter)
	UITheme.text(self, UITheme.font_num(), Vector2(cx - slide, ty), "WIND CHAOS", title_size, tcol, 0)
	var uw := 330.0 * s * ease(clampf((_t - 0.3) / 0.7, 0.0, 1.0), 0.4)
	draw_line(Vector2(cx - uw * 0.5, ty + 16 * s), Vector2(cx + uw * 0.5, ty + 16 * s), Color(UITheme.TURQ, 0.9), maxf(2.0, 4.0 * s), true)
	UITheme.text(self, f_caps, Vector2(cx, ty + 48 * s), "BAIE  ·  PHARE  ·  CLUB", int(16 * s), Color(0.95, 0.95, 0.93, 0.5), 0)

	# étape et progression : barre épaisse, petite planche qui avance au bout du remplissage
	var by := sz.y * 0.74
	var bw := minf(460.0 * s, sz.x * 0.6)
	var x0 := cx - bw * 0.5
	var th := maxf(3.0, 5.0 * s)
	UITheme.text(self, f, Vector2(cx, by - 18 * s), step_text, int(20 * s), Color(0.95, 0.95, 0.93, 0.85), 0)
	draw_line(Vector2(x0, by), Vector2(x0 + bw, by), Color(1, 1, 1, 0.12), th, true)
	var xe := x0 + bw * _shown
	if _shown > 0.001:
		draw_line(Vector2(x0, by), Vector2(xe, by), Color(UITheme.TURQ, 0.95), th, true)
		var gl := 0.5 + 0.5 * sin(_t * 6.0)
		draw_circle(Vector2(xe, by), th * (1.2 + 0.4 * gl), Color(UITheme.TURQ, 0.35), true, -1.0, true)
	# planche + voile miniature sur la barre
	var bs := 9.0 * s
	draw_colored_polygon(PackedVector2Array([Vector2(xe - bs * 1.6, by - th), Vector2(xe + bs * 1.8, by - th - bs * 0.15), Vector2(xe + bs * 1.4, by - th + bs * 0.3), Vector2(xe - bs * 1.6, by - th + bs * 0.25)]), Color(0.97, 0.97, 0.95))
	draw_colored_polygon(PackedVector2Array([Vector2(xe + bs * 0.2, by - th - bs * 0.2), Vector2(xe - bs * 0.4, by - th - bs * 3.4), Vector2(xe - bs * 1.5, by - th - bs * 0.5)]), Color(UITheme.CORAL, 0.95))
	UITheme.text(self, UITheme.font_num(), Vector2(cx, by + 40 * s), "%d %%" % int(round(_shown * 100.0)), int(22 * s), Color(1, 1, 1, 0.6), 0)
	UITheme.text(self, f, Vector2(cx, sz.y - 46 * s), tip, int(18 * s), Color(0.95, 0.95, 0.93, 0.65), 0)


# --- Décor ---------------------------------------------------------------------

## Silhouette de planchiste au planing qui traverse la houle (contre-jour), gerbe derrière.
func _draw_rider(sz: Vector2, s: float, hy: float) -> void:
	var i := 4
	var k := float(i) / float(LAYERS - 1)
	var base := lerpf(hy + 3.0 * s, sz.y * 0.93, pow(k, 1.45))
	var amp := lerpf(1.2, 15.0, pow(k, 1.3)) * s
	var wl := lerpf(140.0, 820.0, k) * s
	var span := sz.x + 300.0 * s
	var x := fposmod(_t * 70.0 * s, span) - 150.0 * s
	var y := _swell_y(x, i, k, base, amp, wl)
	var y2 := _swell_y(x + 6.0, i, k, base, amp, wl)
	var ang := atan2(y2 - y, 6.0)
	var sc := 1.3 * s
	var dark := Color(0.04, 0.05, 0.06, 0.95)
	var xf := Transform2D(ang, Vector2(x, y - 2.0 * s))
	draw_set_transform_matrix(xf)
	# planche
	draw_colored_polygon(PackedVector2Array([Vector2(-22, -1) * sc, Vector2(22, -3) * sc, Vector2(26, -1) * sc, Vector2(20, 1) * sc, Vector2(-22, 1) * sc]), dark)
	# voile : guindant courbe, chute droite, lattes claires
	var sail := PackedVector2Array([Vector2(4, -2) * sc, Vector2(10, -64) * sc, Vector2(-6, -58) * sc, Vector2(-20, -12) * sc])
	draw_colored_polygon(sail, Color(0.06, 0.08, 0.09, 0.92))
	for b in 5:
		var t := 0.15 + 0.17 * float(b)
		var a0 := Vector2(4, -2).lerp(Vector2(10, -64), t) * sc
		var a1 := Vector2(-20, -12).lerp(Vector2(-6, -58), t) * sc
		draw_line(a0, a1, Color(UITheme.TURQ, 0.35), maxf(1.0, 1.0 * s), true)
	# rider penché au vent, bras vers le wishbone
	draw_line(Vector2(-6, -1) * sc, Vector2(-12, -14) * sc, dark, 3.2 * sc, true)
	draw_line(Vector2(-12, -14) * sc, Vector2(-16, -30) * sc, dark, 4.0 * sc, true)
	draw_circle(Vector2(-17, -34) * sc, 3.2 * sc, dark, true, -1.0, true)
	draw_line(Vector2(-16, -28) * sc, Vector2(-2, -26) * sc, dark, 2.0 * sc, true)
	draw_line(Vector2(-2, -26) * sc, Vector2(-14, -24) * sc, Color(0.1, 0.1, 0.1), 1.6 * sc, true)
	draw_set_transform_matrix(Transform2D())
	# gerbe : gouttes claires derrière la planche
	for j in 14:
		var h := _hash(float(j), floorf(_t * 12.0))
		var d := Vector2(-(14.0 + 30.0 * h) * s, -(4.0 + 16.0 * _hash(float(j) + 4.0, floorf(_t * 12.0))) * s)
		draw_circle(Vector2(x, y) + d.rotated(ang), (0.8 + 1.4 * h) * s, Color(0.93, 0.95, 0.95, 0.35 * (1.0 - h * 0.6)), true, -1.0, true)

const SKY_TOP := Color(0.06, 0.075, 0.09)
const SKY_HOR := Color(0.30, 0.335, 0.355)
const HAZE := Color(0.62, 0.65, 0.66)
const SEA_FAR := Color(0.25, 0.29, 0.31)
const SEA_NEAR := Color(0.075, 0.10, 0.115)
const SEA_DEEP := Color(0.03, 0.045, 0.055)
const GLINT := Color(1.0, 0.93, 0.78)
const LAYERS := 7

static func _hash(a: float, b: float) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7) * 43758.5453, 1.0)

func _vgrad(r: Rect2, c0: Color, c1: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c0, c0, c1, c1]))

func _draw_sky(sz: Vector2, s: float, hy: float) -> void:
	_vgrad(Rect2(0, 0, sz.x, hy * 0.55), SKY_TOP, SKY_TOP.lerp(SKY_HOR, 0.35))
	_vgrad(Rect2(0, hy * 0.55, sz.x, hy * 0.45), SKY_TOP.lerp(SKY_HOR, 0.35), SKY_HOR)
	# brume légère posée sur l'horizon
	var h := 26.0 * s
	_vgrad(Rect2(0, hy - h, sz.x, h), Color(HAZE, 0.0), Color(HAZE, 0.16))

## Phare sur son rocher, lanterne qui tourne. Renvoie l'intensité du faisceau vers nous (0..1).
func _draw_lighthouse(sz: Vector2, s: float, hy: float, lx: float) -> float:
	var lh := 46.0 * s
	var rock := Color(0.12, 0.14, 0.15)
	draw_polygon(PackedVector2Array([Vector2(lx - 40 * s, hy + 1 * s), Vector2(lx - 18 * s, hy - 8 * s), Vector2(lx + 4 * s, hy - 10 * s),
		Vector2(lx + 22 * s, hy - 6 * s), Vector2(lx + 48 * s, hy + 1 * s)]), PackedColorArray([rock]))
	draw_polygon(PackedVector2Array([Vector2(lx - 3.4 * s, hy - 9 * s), Vector2(lx + 3.4 * s, hy - 9 * s), Vector2(lx + 2.4 * s, hy - lh), Vector2(lx - 2.4 * s, hy - lh)]),
		PackedColorArray([Color(0.72, 0.74, 0.75, 0.6)]))
	var ang := _t * 0.9
	var toward := pow(maxf(0.0, cos(ang)), 6.0)
	var lamp := Vector2(lx, hy - lh - 2.5 * s)
	# faisceau qui balaie : cône très pâle, fondu vers le bout
	var side := sin(ang)
	var reach := sz.x * 0.55 * absf(side)
	if reach > 4.0:
		var tip := lamp + Vector2(side * sz.x * 0.55, -6.0 * s)
		var spread := 10.0 * s + reach * 0.06
		draw_polygon(PackedVector2Array([lamp, tip + Vector2(0, -spread), tip + Vector2(0, spread)]),
			PackedColorArray([Color(GLINT, 0.10 + 0.08 * toward), Color(GLINT, 0.0), Color(GLINT, 0.0)]))
	draw_circle(lamp, 9.0 * s, Color(GLINT, 0.06 + 0.18 * toward), true, -1.0, true)
	draw_circle(lamp, 3.2 * s, Color(GLINT, 0.45 + 0.55 * toward), true, -1.0, true)
	return toward

func _swell_y(x: float, i: int, k: float, base: float, amp: float, wl: float) -> float:
	var spd := lerpf(0.05, 0.32, k)
	var ph := x / wl * TAU + _t * spd * TAU + float(i) * 1.9
	var w := 0.62 * sin(ph) + 0.38 * sin(ph * 1.87 - _t * spd * 2.3 + float(i) * 0.7)
	return base - amp * w

func _draw_sea(sz: Vector2, s: float, hy: float, lx: float, beam: float) -> void:
	_vgrad(Rect2(0, hy, sz.x, sz.y - hy), SEA_FAR, SEA_DEEP)
	var step := maxf(8.0, 10.0 * s)
	for i in LAYERS:
		var k := float(i) / float(LAYERS - 1)
		var base := lerpf(hy + 3.0 * s, sz.y * 0.93, pow(k, 1.45))
		var amp := lerpf(1.2, 15.0, pow(k, 1.3)) * s
		var wl := lerpf(140.0, 820.0, k) * s
		var top := SEA_FAR.lerp(SEA_NEAR, pow(k, 0.8))
		var bot := top.lerp(SEA_DEEP, 0.55)
		var edge := PackedVector2Array()
		var x := -step
		while x <= sz.x + step:
			edge.append(Vector2(x, _swell_y(x, i, k, base, amp, wl)))
			x += step
		# bande remplie en bandes verticales (dégradé de la crête vers le creux)
		var cols := PackedColorArray()
		for v in edge:
			var crest := clampf((base - v.y) / maxf(amp, 0.001) * 0.5 + 0.5, 0.0, 1.0)
			cols.append(top.lerp(top.lightened(0.18), crest * 0.6))
		for j in edge.size() - 1:
			var p0: Vector2 = edge[j]
			var p1: Vector2 = edge[j + 1]
			draw_primitive(PackedVector2Array([p0, p1, Vector2(p1.x, sz.y), Vector2(p0.x, sz.y)]),
				PackedColorArray([cols[j], cols[j + 1], bot, bot]), PackedVector2Array())
		# bord doux : halo large très pâle puis filet fin
		draw_polyline(edge, Color(0.85, 0.89, 0.9, lerpf(0.025, 0.05, k)), maxf(1.0, lerpf(2.0, 6.0, k) * s), true)
		draw_polyline(edge, Color(0.88, 0.91, 0.92, lerpf(0.06, 0.12, k)), maxf(1.0, lerpf(0.7, 1.4, k) * s), true)
		# écume : quelques points sur les crêtes des bandes proches
		if i >= 2:
			for j in edge.size():
				var v: Vector2 = edge[j]
				var crest := (base - v.y) / maxf(amp, 0.001)
				if crest > 0.72 and _hash(float(j), float(i)) > 0.55:
					var flick := 0.5 + 0.5 * sin(_t * 2.0 + float(j) * 3.1)
					var r := lerpf(0.6, 1.8, k) * s * (0.6 + 0.6 * _hash(float(j) + 9.0, float(i)))
					var off := Vector2((_hash(float(j), float(i) + 3.0) - 0.5) * step, r * 0.8)
					draw_circle(v + off, r, Color(0.93, 0.95, 0.95, (crest - 0.72) * 0.9 * flick * lerpf(0.5, 1.0, k)), true, -1.0, true)
	_draw_glint(sz, s, hy, lx, beam)

## Chemin de lumière sous le phare : tirets scintillants qui s'élargissent vers nous.
func _draw_glint(sz: Vector2, s: float, hy: float, lx: float, beam: float) -> void:
	var rows := 46
	var tick := floorf(_t * 5.0)
	for j in rows:
		var d := float(j) / float(rows - 1)
		var y := hy + 2.0 * s + (sz.y - hy) * pow(d, 1.5) * 0.95
		var width := lerpf(5.0, 170.0, pow(d, 1.2)) * s
		var strength := (0.10 + 0.55 * beam) * (1.0 - d * 0.75)
		for n in 2:
			var h := _hash(float(j) * 1.7 + float(n) * 5.3, tick + float(n))
			if h < 0.25:
				continue
			var cx := lx + (_hash(float(j), tick * 0.37 + float(n) * 2.0) - 0.5) * width
			var ln := lerpf(3.0, 34.0, d) * s * (0.4 + 0.6 * h)
			var a := strength * (0.35 + 0.65 * h)
			draw_line(Vector2(cx - ln * 0.5, y), Vector2(cx + ln * 0.5, y), Color(GLINT, a), maxf(1.0, lerpf(0.8, 2.0, d) * s), true)
