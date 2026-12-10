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
	_s = UITheme.ui_scale(self)
	var vp := get_viewport_rect().size
	if disc.id == "freestyle" or (disc.id == "wave" and disc.freestyle.embedded):
		_draw_gauge(vp, disc.freestyle.gauge())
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
	UITheme.text(self, UITheme.font_num(), Vector2(vp.x * 0.5, y - _p(16)), str(g.name), int(_p(34)), Color.WHITE, 0)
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

## Classement Vitesse (planchistes IA) : colonne en haut à droite, rang, nom, meilleure moyenne.
## Le joueur ("VOUS") est en blanc plein, les autres atténués. Affiché seulement s'il y a des IA.
const BOARD_ROWS := 6

func _draw_speed_board(vp: Vector2) -> void:
	var crowd = disc.main.get("crowd")
	if crowd == null or not crowd.has_method("speed_ranking"):
		return
	var r: Array = crowd.speed_ranking()
	if r.size() < 2:
		return
	var right := vp.x - _p(36)
	var y := _p(56)
	var w := _p(250)
	# fond en dégradé léger vers la droite, sans cadre
	var h := _p(30) + _p(24) * float(mini(r.size(), BOARD_ROWS) + 1)
	var l := right - w - _p(14)
	draw_polygon(PackedVector2Array([Vector2(l, y - _p(26)), Vector2(vp.x, y - _p(26)), Vector2(vp.x, y + h), Vector2(l, y + h)]),
		PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0.0)]))
	UITheme.text(self, UITheme.font_caps(3), Vector2(right, y), "CLASSEMENT  ·  MOY. 500 M", int(_p(13)), Color(1, 1, 1, 0.7), 1)
	y += _p(30)
	# lignes à afficher : les premiers, et le joueur toujours visible (dernière ligne s'il est loin)
	var idx: Array[int] = []
	for k in mini(r.size(), BOARD_ROWS):
		idx.append(k)
	for k in r.size():
		if bool(r[k].me) and k >= BOARD_ROWS:
			idx[BOARD_ROWS - 1] = k
	for k in idx:
		var e: Dictionary = r[k]
		var me := bool(e.me)
		var col := Color(1, 1, 1, 1.0) if me else Color(1, 1, 1, 0.72)
		var avg := float(e.avg)
		var v := ("%.1f" % avg) if avg > 0.0 else "-"
		UITheme.text(self, UITheme.font_num(), Vector2(l + _p(18), y), str(k + 1), int(_p(20)), col, -1)
		UITheme.text(self, UITheme.font_hud(1), Vector2(l + _p(48), y), str(e.name).to_upper(), int(_p(17)), col, -1)
		UITheme.text(self, UITheme.font_num(), Vector2(right, y), v + " NDS", int(_p(19)), col, 1)
		if me:
			draw_line(Vector2(l + _p(10), y + _p(5)), Vector2(right, y + _p(5)), Color(1, 1, 1, 0.5), maxf(1.0, _p(1.5)))
		y += _p(24)
