extends CanvasLayer
## Annonces en jeu (remi 18 déc.) : montée de niveau célébrée et succès débloqués.
## Ne bloque rien : le jeu continue dessous, tout est en temps réel (le ralenti de la cinématique
## de victoire ne la rallonge pas). Les annonces s'enchaînent dans une file.
##   - niveau : flash, bande bleue penchée qui s'ouvre, gros chiffre qui rebondit, titre de rider,
##     FINS de niveau, puces "DÉBLOQUÉ" (motifs, couleurs, planches, voiles : level_rewards.gd), éclats.
##   - succès : carte en haut, médaillon de la couleur du palier, nom, description, gain.
## Créé par main._build ; se branche seul sur RiderLevel.bus().leveled. achievements.gd appelle badge().
## Sans class_name : const LevelUpFx := preload("res://scripts/game/level_up_fx.gd").

const RiderLevel := preload("res://scripts/core/rider_level.gd")
const LevelRewards := preload("res://scripts/core/level_rewards.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const Hud := preload("res://scripts/ui/hud.gd")

const LEVEL_S := 3.8          # durée d'une annonce de niveau (entrée 0,45 s, sortie 0,6 s)
const BADGE_S := 3.4
const BLUE := ShopStyle.BLUE
const CYAN := Color(0.36, 0.7, 1.0)
const WHITE := Color(1.0, 0.99, 0.97)
const TIERS := [Color(0.80, 0.52, 0.30), Color(0.78, 0.84, 0.92), Color(1.0, 0.80, 0.25)]   # bronze, argent, or

var _q: Array = []
var _cur: Dictionary = {}
var _t := 0.0
var _parts: Array = []
var _ctl: Control
var _rng := RandomNumberGenerator.new()
var _connected := false


func _ready() -> void:
	layer = 88
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ctl = Control.new()
	_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.draw.connect(_draw_ui)
	add_child(_ctl)
	_rng.randomize()
	RiderLevel.get_level()
	RiderLevel.bus().leveled.connect(_on_leveled)
	_connected = true


func _exit_tree() -> void:
	if _connected and RiderLevel.bus().leveled.is_connected(_on_leveled):
		RiderLevel.bus().leveled.disconnect(_on_leveled)


func _on_leveled(level: int, fins: int) -> void:
	queue_level(level, fins)


func queue_level(level: int, fins: int) -> void:
	_q.append({"kind": "level", "level": level, "fins": fins, "rewards": LevelRewards.rewards_for(level)})


## Succès débloqué : d = {name, desc, tier (0 à 2), fins}.
func badge(d: Dictionary) -> void:
	_q.append({"kind": "badge", "d": d})


func busy() -> bool:
	return not _cur.is_empty() or not _q.is_empty()


func _next() -> void:
	_cur = _q.pop_front()
	_t = 0.0
	_parts.clear()
	if str(_cur.kind) == "level":
		UiSfx.play("play", 1.1)
		UiSfx.play("confirm", 1.5)
	else:
		UiSfx.play("notify", 1.2)


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.05)
	if _cur.is_empty():
		if _q.is_empty():
			return
		_next()
	_t += delta
	var s := _sc()
	var total := LEVEL_S if str(_cur.kind) == "level" else BADGE_S
	if _t >= total:
		_cur = {}
		_parts.clear()
	_ctl.queue_redraw()


func _vp() -> Vector2:
	return _ctl.size if _ctl != null else Vector2(1600, 900)


func _sc() -> float:
	var vp := _vp()
	return clampf(minf(vp.x / 1600.0, vp.y / 900.0), 0.5, 2.0)


func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


func _back(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 + 2.7 * pow(k - 1.0, 3.0) + 1.7 * pow(k - 1.0, 2.0)


func _txt(pos: Vector2, text: String, size: float, col: Color, align: int = -1, title: bool = false, outline: bool = true) -> float:
	var sc := _sc()
	var f: Font = UITheme.font_title(0) if title else UITheme.font_hud(0)
	var t := tr(text).to_upper()
	var fs := maxi(8, roundi(size * sc))
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := pos.x
	if align == 0:
		x -= w * 0.5
	elif align > 0:
		x -= w
	if outline:
		var o := maxi(2, roundi((4.0 if size >= 30.0 else 3.0) * sc))
		_ctl.draw_string_outline(f, Vector2(x, pos.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o, Color(0.0, 0.03, 0.08, 0.62 * col.a))
	_ctl.draw_string(f, Vector2(x, pos.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w


func _draw_ui() -> void:
	if _cur.is_empty():
		return
	if str(_cur.kind) == "level":
		_draw_level()
	else:
		_draw_badge()


func _draw_level() -> void:
	var vp := _vp()
	var s := _sc()
	var lv := int(_cur.level)
	var cx := vp.x * 0.5
	var cy := vp.y * 0.30
	var bh := 170.0 * s
	var k := bh * 0.18
	# entrée : la bande s'ouvre de gauche à droite (bord penché) ; sortie : elle se referme vers la droite
	var kin := _ease_out(_t / 0.45)
	var kout := clampf((_t - (LEVEL_S - 0.6)) / 0.6, 0.0, 1.0)
	kout = kout * kout * (3.0 - 2.0 * kout)
	var x0 := lerpf(-60.0 * s, vp.x + 60.0 * s, kout)
	var x1 := lerpf(-60.0 * s, vp.x + 60.0 * s, kin)
	if x1 > x0 + 1.0:
		var r := Rect2(x0, cy - bh * 0.5, x1 - x0, bh)
		# fond translucide uni, très peu d'effets
		_ctl.draw_colored_polygon(ShopStyle.para(r, k), Color(0.08, 0.42, 0.95, 0.5))
	# contenu : chaque bloc entre en glissant depuis la gauche puis sort vers la droite, en fondu
	var fo := 1.0 - clampf((_t - (LEVEL_S - 0.75)) / 0.4, 0.0, 1.0)
	var push := _ease_out(clampf((_t - (LEVEL_S - 0.75)) / 0.7, 0.0, 1.0)) * 140.0 * s
	# chiffre centré verticalement dans la bande : ligne de base = centre + demi-hauteur des chiffres
	var pop := _back((_t - 0.12) / 0.45)
	if pop > 0.01:
		var fsz := 190.0
		var base := cy + fsz * 0.35 * s
		var ox := (1.0 - _ease_out((_t - 0.12) / 0.4)) * -90.0 * s + push
		_ctl.draw_set_transform(Vector2(cx - 40.0 * s + ox, base), 0.0, Vector2(pop, pop))
		var nw := _txt(Vector2.ZERO, str(lv), fsz, Color(WHITE, fo), 1, true)
		_ctl.draw_set_transform(Vector2(cx - 40.0 * s + ox, base), 0.0, Vector2.ONE)
		_txt(Vector2(-nw * pop - 22.0 * s, -fsz * 0.35 * s + 12.0 * s), "NIVEAU", 40.0, Color(WHITE, 0.9 * fo), 1, true)
		_ctl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# titre de rider, FINS et déblocages à droite, centrés verticalement sur la bande
		var tin := _ease_out((_t - 0.4) / 0.35)
		var ta := tin * fo
		var tx := cx + 10.0 * s + (1.0 - tin) * -70.0 * s + push
		var rw: Array = _cur.rewards
		var extra := rw.size() > 1
		var y_title := cy - (14.0 if extra else 4.0) * s
		_txt(Vector2(tx, y_title), LevelRewards.title(lv), 46.0, Color(WHITE, ta), -1, true)
		var fin := _ease_out((_t - 0.6) / 0.35)
		var cc := Vector2(tx + 16.0 * s, y_title + 36.0 * s)
		Hud.fin_coin(_ctl, cc, 15.0 * s, 0.0)
		_txt(Vector2(cc.x + 30.0 * s, cc.y + 10.0 * s), "+%s FINS" % ShopStyle.fmt(int(_cur.fins)), 30.0, Color(WHITE, fin * fo), -1, true)
		if extra:
			var names: Array = []
			for i in range(1, rw.size()):
				names.append(str(tr(str(rw[i].label))))
			var un := _ease_out((_t - 0.85) / 0.35)
			_txt(Vector2(tx, y_title + 76.0 * s), "DÉBLOQUÉ : " + " · ".join(names), 17.0, Color(WHITE, 0.85 * un * fo), -1, false)


func _draw_badge() -> void:
	var vp := _vp()
	var s := _sc()
	var d: Dictionary = _cur.d
	var tier := clampi(int(d.get("tier", 0)), 0, 2)
	var col: Color = TIERS[tier]
	var kin := _ease_out(_t / 0.4)
	var kout := _ease_out((_t - (BADGE_S - 0.4)) / 0.4)
	var a := kin * (1.0 - kout)
	var w := 620.0 * s
	var h := 92.0 * s
	var x := vp.x * 0.5 - w * 0.5
	var y := lerpf(-h, vp.y * 0.1, kin) - kout * h * 1.4
	var r := Rect2(x, y, w, h)
	ShopStyle.draw_slant(_ctl, r, Color(0.03, 0.07, 0.14, 0.55 * a), Color(col, 0.55 * a), 2.0)
	# médaillon hexagonal à la couleur du palier
	var c := Vector2(x + 62.0 * s, y + h * 0.5)
	var rr := 30.0 * s
	var hexa := PackedVector2Array()
	for i in 6:
		var an := PI / 6.0 + TAU * float(i) / 6.0
		hexa.append(c + Vector2(cos(an), sin(an)) * rr)
	_ctl.draw_colored_polygon(hexa, Color(col, 0.28 * a))
	var ring := hexa.duplicate()
	ring.append(hexa[0])
	_ctl.draw_polyline(ring, Color(col, a), 3.0 * s, true)
	for p in tier + 1:   # un cran par palier
		var px := c.x + (float(p) - float(tier) * 0.5) * 12.0 * s
		var star := PackedVector2Array([Vector2(px, c.y - 9.0 * s), Vector2(px + 5.0 * s, c.y), Vector2(px, c.y + 9.0 * s), Vector2(px - 5.0 * s, c.y)])
		_ctl.draw_colored_polygon(star, Color(col, a))
	_txt(Vector2(x + 118.0 * s, y + 30.0 * s), "SUCCÈS DÉBLOQUÉ", 13.0, Color(col, a), -1, false, false)
	_txt(Vector2(x + 118.0 * s, y + 60.0 * s), str(d.get("name", "")), 30.0, Color(WHITE, a), -1, true)
	_txt(Vector2(x + 118.0 * s, y + 82.0 * s), str(d.get("desc", "")), 15.0, Color(WHITE, 0.7 * a), -1, false, false)
	var fins := int(d.get("fins", 0))
	if fins > 0:
		_txt(Vector2(r.end.x - 26.0 * s, y + 58.0 * s), "+%s FINS" % ShopStyle.fmt(fins), 24.0, Color(CYAN, a), 1, true)
