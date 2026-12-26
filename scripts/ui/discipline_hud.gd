class_name DisciplineHud
extends Control
## Éléments propres aux disciplines, par-dessus le HUD du jeu (le bloc de manche en haut à gauche
## est dessiné par hud.gd, clé "disc") :
## - FREESTYLE : jauge de la figure en cours, zone blanche de réception propre ;
## - VITESSE : repère de la porte à viser en haut au centre (cap relatif et distance),
##   classement des planchistes IA en haut à droite (meilleure moyenne de la session).
## Texte blanc, police Barlow Condensed, angles droits, pas de cadre.

var disc: Disciplines
var _s := 1.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_dt: float) -> void:
	queue_redraw()

func _p(v: float) -> float:
	return v * _s

func _draw() -> void:
	if disc == null or not disc.is_active() or disc.main == null:
		return
	var m: Node = disc.main
	if m.mode != "free" or m.get("paused") == true:
		return
	if m.photo != null and m.photo.active:
		return
	if m.hud != null and not m.hud.visible:
		return
	# interface masquée : rien ; épurée : ni cible ni classement (le bloc de manche reste dans hud.gd)
	if int(UITheme.qget("hud_mode", 0)) >= 1 and disc.id != "freestyle":
		return
	if int(UITheme.qget("hud_mode", 0)) == 2:
		return
	_s = UITheme.ui_scale(self)
	var vp := get_viewport_rect().size
	if disc.id == "freestyle" or ((disc.id == "wave" or disc.id == "tidebull") and disc.freestyle.embedded):
		_draw_gauge(vp, disc.freestyle.gauge())
	if disc.id == "tidebull":
		_draw_zone(vp)
	elif disc.id == "speed":
		_draw_target(vp)
		_draw_speed_board(vp)

## Barre en parallélogramme (même pente que les boutons), sans arrondi.
func _skew_rect(x: float, y: float, w: float, h: float, col: Color) -> void:
	var k := h * UITheme.BUTTON_SKEW * 0.5
	draw_colored_polygon(PackedVector2Array([
		Vector2(x + k, y), Vector2(x + w + k, y), Vector2(x + w - k, y + h), Vector2(x - k, y + h)]), col)

func _draw_gauge(vp: Vector2, g: Dictionary) -> void:
	if g.is_empty():
		return
	var w := _p(420)
	var h := _p(12)
	var x := (vp.x - w) * 0.5
	var y := vp.y * 0.68
	UITheme.text(self, UITheme.font_title(), Vector2(vp.x * 0.5, y - _p(16)), str(g.name), int(_p(34)), Color.WHITE, 0)
	_skew_rect(x, y, w, h, Color(1, 1, 1, 0.16))
	var lo := float(g.lo)
	var hi := float(g.hi)
	_skew_rect(x + w * lo, y, w * (hi - lo), h, Color(1, 1, 1, 0.55))
	var k := float(g.k)
	_skew_rect(x, y + h * 0.35, w * k, h * 0.3, Color(1, 1, 1, 0.9))
	# curseur
	var cx := x + w * k
	draw_line(Vector2(cx, y - _p(5)), Vector2(cx, y + h + _p(5)), Color.WHITE, maxf(1.0, _p(3)))
	var pk := float(g.pressed)
	if pk >= 0.0:
		var px := x + w * pk
		var ok := pk >= lo and pk <= hi
		draw_line(Vector2(px, y - _p(8)), Vector2(px, y + h + _p(8)), Color(1, 1, 1, 1.0 if ok else 0.45), maxf(1.0, _p(2)))
	var key := UITheme.key_label(FreestyleContest.ACTION)
	UITheme.text(self, UITheme.font_caps(2), Vector2(vp.x * 0.5, y + h + _p(24)),
		("rappuyez " + (key if key != "" else "G") + " dans la zone blanche").to_upper(), int(_p(13)), Color(1, 1, 1, 0.7), 0)

## TIDE BULL : hors de la zone, chevron qui montre où elle est et la distance jusqu'à son bord.
func _draw_zone(vp: Vector2) -> void:
	var tb: TideBullChallenge = disc.tidebull
	if tb.done:
		return
	var p: Windsurfer = disc.main.player
	var edge := tb.zone_dist(p) - (230.0 if Terrain.is_bretagne() else TideBullChallenge.TideBuoy.ZONE_R)
	if edge < 0.0:
		return
	var to := (Vector2(693.6, -477.7) if Terrain.is_bretagne() else TideBullChallenge.TideBuoy.ZONE_C) - Vector2(p.pos.x, p.pos.z)
	var fwd := Vector2(-sin(p.yaw), -cos(p.yaw))
	var right := Vector2(cos(p.yaw), -sin(p.yaw))
	var rel := atan2(to.dot(right), to.dot(fwd))
	var c := Vector2(vp.x * 0.5, _p(118))
	UITheme.arrow(self, c, Vector2(sin(rel), -cos(rel)), _p(34), _p(14), Color(1, 1, 1, 0.9))
	UITheme.text(self, UITheme.font_caps(2), c + Vector2(0, _p(40)), ("zone tide bull  ·  %d m" % int(edge)).to_upper(), int(_p(13)), Color(1, 1, 1, 0.8), 0)

## Repère de porte : chevron qui indique de combien tourner, distance dessous.
func _draw_target(vp: Vector2) -> void:
	var sp: SpeedRun = disc.speed
	if sp.phase == "run":
		return
	var p: Windsurfer = disc.main.player
	var tgt := sp.a
	var to := tgt - Vector2(p.pos.x, p.pos.z)
	var dist := to.length()
	if dist < 25.0:
		return
	var fwd := Vector2(-sin(p.yaw), -cos(p.yaw))
	var right := Vector2(cos(p.yaw), -sin(p.yaw))
	var rel := atan2(to.dot(right), to.dot(fwd))   # > 0 : à droite à l'écran
	var c := Vector2(vp.x * 0.5, _p(118))
	var d := Vector2(sin(rel), -cos(rel))
	UITheme.arrow(self, c, d, _p(34), _p(14), Color(1, 1, 1, 0.9))
	UITheme.text(self, UITheme.font_caps(2), c + Vector2(0, _p(40)), ("porte de départ  ·  %d m" % int(dist)).to_upper(), int(_p(13)), Color(1, 1, 1, 0.8), 0)

## Classement Vitesse : colonne en haut à droite, sous les FPS et le solde FINS (même marge
## que le HUD). Rang, nom, meilleure moyenne de la session. Texte du HUD (Barlow Condensed gras
## italique, capitales, liseré sombre), pas de fond ni de cadre, angles droits.
## Le joueur est marqué d'un trait vertical et en blanc plein, les autres atténués.
const BOARD_ROWS := 6
const SHADE := Color(0.0, 0.03, 0.08, 0.62)
const MARGIN := 24.0

func _txt(pos: Vector2, text: String, sz: float, col: Color, align: int, spacing := 0) -> float:
	var f: Font = UITheme.font_hud(UITheme.px(spacing, _s) if spacing > 0 else 0)
	text = tr(text).to_upper()
	var fs := int(round(_p(sz) * 1.12))
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := pos.x - (w if align > 0 else (w * 0.5 if align == 0 else 0.0))
	draw_string_outline(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(_p(3))), Color(SHADE, SHADE.a * col.a))
	draw_string(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w

func _draw_speed_board(vp: Vector2) -> void:
	var crowd = disc.main.get("crowd")
	if crowd == null or not crowd.has_method("speed_ranking"):
		return
	var r: Array = crowd.speed_ranking()
	if r.size() < 2:
		return
	var right := vp.x - _p(MARGIN)
	# sous les FPS (option) et le solde FINS, dessinés par hud.gd au même bord
	var y := _p(MARGIN) + _p(24) + _p(44)
	if bool(UITheme.qget("show_fps", true)):
		y += _p(34)
	var w := _p(230)
	var left := right - w
	_txt(Vector2(right, y), "CLASSEMENT  ·  MOY. 500 M", 11, Color(1, 1, 1, 0.6), 1, 2)
	y += _p(8)
	draw_line(Vector2(left, y), Vector2(right, y), Color(SHADE, 0.5), maxf(1.0, _p(1)) + maxf(1.5, _p(2)))
	draw_line(Vector2(left, y), Vector2(right, y), Color(1, 1, 1, 0.35), maxf(1.0, _p(1)))
	y += _p(26)
	# lignes : les premiers, et le joueur toujours visible (à la dernière ligne s'il est loin)
	var idx: Array[int] = []
	for k in mini(r.size(), BOARD_ROWS):
		idx.append(k)
	for k in r.size():
		if bool(r[k].me) and k >= BOARD_ROWS:
			idx[BOARD_ROWS - 1] = k
	var kts := tr("nds").to_upper()
	for k in idx:
		var e: Dictionary = r[k]
		var me := bool(e.me)
		var col := Color(1, 1, 1, 1.0) if me else Color(1, 1, 1, 0.7)
		var avg := float(e.avg)
		var nm := tr("vous") if me else str(e.name)
		if me:
			# repère du joueur : trait vertical plein à gauche de la ligne
			draw_rect(Rect2(left - _p(10), y - _p(17), _p(3), _p(21)), Color.WHITE)
		_txt(Vector2(left + _p(14), y), str(k + 1), 18, col, 0)
		_txt(Vector2(left + _p(34), y), nm, 17, col, -1, 1)
		if avg > 0.0:
			var uw := _txt(Vector2(right, y), kts, 11, Color(col, col.a * 0.75), 1, 1)
			_txt(Vector2(right - uw - _p(5), y), "%.1f" % avg, 19, col, 1)
		else:
			_txt(Vector2(right, y), "-", 19, Color(col, col.a * 0.6), 1)
		y += _p(26)
