extends CanvasLayer
## Annonces en jeu (remi 18 déc.) : montée de niveau célébrée et succès débloqués.
## Ne bloque rien : le jeu continue dessous, tout est en temps réel (le ralenti de la cinématique
## de victoire ne la rallonge pas). Les annonces s'enchaînent dans une file.
##   - niveau : flash, bande bleue penchée qui s'ouvre, gros chiffre qui rebondit, titre de rider,
##     FINS de niveau, puces "DÉBLOQUÉ" (motifs, couleurs, planches, voiles : level_rewards.gd), éclats.
##   - succès : carte penchée en haut, bloc plein de la couleur du palier avec le picto du groupe, puis nom,
##     description et gain. Largeur calée sur le texte.
## Créé par main._build ; se branche seul sur RiderLevel.bus().leveled. achievements.gd appelle badge().
## Sans class_name : const LevelUpFx := preload("res://scripts/game/level_up_fx.gd").

const RiderLevel := preload("res://scripts/core/rider_level.gd")
const LevelRewards := preload("res://scripts/core/level_rewards.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const Hud := preload("res://scripts/ui/hud.gd")

const LEVEL_S := 3.8          # durée d'une annonce de niveau (entrée 0,45 s, sortie 0,6 s)
const BADGE_S := 3.8
const BLUE := ShopStyle.BLUE
const WHITE := Color(1.0, 0.99, 0.97)
const TIERS := [Color(0.80, 0.52, 0.30), Color(0.78, 0.84, 0.92), Color(1.0, 0.80, 0.25)]   # bronze, argent, or
const TIER_NAMES := ["BRONZE", "ARGENT", "OR"]
const CAP := 0.7   # hauteur des capitales de Barlow Condensed, en part du corps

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


## Succès débloqué : d = {name, desc, tier (0 à 2), fins, group (groupe du succès, choisit le picto)}.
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


## Largeur d'un texte tel que _txt le dessine.
func _txt_w(text: String, size: float, title: bool = false) -> float:
	var f: Font = UITheme.font_title(0) if title else UITheme.font_hud(0)
	return f.get_string_size(tr(text).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(size * _sc()))).x


func _draw_badge() -> void:
	var vp := _vp()
	var s := _sc()
	var d: Dictionary = _cur.d
	var tier := clampi(int(d.get("tier", 0)), 0, 2)
	var col: Color = TIERS[tier]
	var fins := int(d.get("fins", 0))
	var title := str(d.get("name", ""))
	var desc := str(d.get("desc", ""))
	var gain := "+%s FINS" % ShopStyle.fmt(fins)
	var h := 92.0 * s
	var k := h * ShopStyle.SKEW
	var pad := 24.0 * s
	# largeur calée sur le contenu : bloc du palier, textes, gain
	var bw := 104.0 * s
	var head_w := _txt_w("SUCCÈS DÉBLOQUÉ", 15.0) + 10.0 * s + _txt_w(TIER_NAMES[tier], 15.0)
	var tw := maxf(maxf(_txt_w(title, 36.0, true), _txt_w(desc, 17.0)), maxf(head_w, 200.0 * s))
	var coin_r := 15.0 * s
	var gw := 0.0
	if fins > 0:
		gw = pad * 2.0 + coin_r * 2.0 + 10.0 * s + _txt_w(gain, 28.0, true)
	var w := bw + pad + tw + pad + (gw if fins > 0 else k)
	var x := vp.x * 0.5 - w * 0.5
	var y := vp.y * 0.1
	# entrée : le bloc du palier tombe en place, puis la carte se déroule vers la droite ;
	# sortie : la carte se replie dans le bloc, qui s'efface
	var out_t := _t - (BADGE_S - 0.5)
	var b_in := _ease_out(_t / 0.25)
	var b_a := b_in * (1.0 - clampf((out_t - 0.32) / 0.18, 0.0, 1.0))
	var unroll := _ease_out((_t - 0.15) / 0.4) * (1.0 - _ease_out((out_t - 0.1) / 0.3))
	var fade_out := 1.0 - clampf(out_t / 0.12, 0.0, 1.0)
	y -= (1.0 - b_in) * 40.0 * s
	var pw := (w - bw) * unroll
	if pw > k + 1.0:
		# k de recouvrement : les deux bords penchés se rejoignent sans jour
		_ctl.draw_colored_polygon(ShopStyle.para(Rect2(x + bw - k, y, pw + k, h), k), Color(ShopStyle.PANEL_DARK, 0.88 * b_a))
	_ctl.draw_colored_polygon(ShopStyle.para(Rect2(x, y, bw, h), k), Color(col, b_a))
	var pop := _back((_t - 0.1) / 0.4)
	if pop > 0.01:
		_draw_group_icon(str(d.get("group", "")), Vector2(x + bw * 0.5, y + h * 0.5), 27.0 * s * pop, Color(ShopStyle.DARK_FADE, b_a))
	# textes : chaque ligne suit la pente du bloc, en glissant légèrement à l'entrée
	var t1 := _ease_out((_t - 0.3) / 0.3) * fade_out
	var t2 := _ease_out((_t - 0.38) / 0.3) * fade_out
	var t3 := _ease_out((_t - 0.46) / 0.3) * fade_out
	var lx := func(base: float, t: float) -> float:
		return x + bw + pad - k * (base - y) / h - (1.0 - t) * 24.0 * s
	var b1 := y + 14.0 * s + 15.0 * CAP * s
	var b2 := b1 + 10.0 * s + 36.0 * CAP * s
	var b3 := b2 + 9.5 * s + 17.0 * CAP * s
	var x1: float = lx.call(b1, t1)
	var hw := _txt(Vector2(x1, b1), "SUCCÈS DÉBLOQUÉ", 15.0, Color(WHITE, 0.72 * t1), -1, false, false)
	_txt(Vector2(x1 + hw + 10.0 * s, b1), TIER_NAMES[tier], 15.0, Color(col, t1), -1, false, false)
	_txt(Vector2(lx.call(b2, t2), b2), title, 36.0, Color(WHITE, t2), -1, true, false)
	_txt(Vector2(lx.call(b3, t3), b3), desc, 17.0, Color(WHITE, 0.72 * t3), -1, false, false)
	if fins > 0:
		var g := _ease_out((_t - 0.55) / 0.3) * fade_out
		var cy := y + h * 0.5
		var gx := x + bw + pad + tw + pad - k * 0.5
		_ctl.draw_line(Vector2(gx + k * 0.3, cy - h * 0.3), Vector2(gx - k * 0.3, cy + h * 0.3), Color(WHITE, 0.2 * g), maxf(1.0, 1.5 * s), true)
		var cc := Vector2(gx + pad + coin_r, cy)
		if g > 0.0:
			_ctl.draw_set_transform(cc, 0.0, Vector2(g, g))
			Hud.fin_coin(_ctl, Vector2.ZERO, coin_r, 0.0)
			_ctl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_txt(Vector2(cc.x + coin_r + 10.0 * s, cy + 28.0 * CAP * 0.5 * s), gain, 28.0, Color(WHITE, g), -1, true, false)


## Picto plein du groupe de succès, centré sur c, dans un carré de demi-côté r.
func _draw_group_icon(group: String, c: Vector2, r: float, col: Color) -> void:
	var poly := func(pts: Array) -> void:
		var o := PackedVector2Array()
		for p in pts:
			o.append(c + (p as Vector2) * r)
		_ctl.draw_colored_polygon(o, col)
	match group:
		"Navigation":   # voile et planche
			poly.call([Vector2(-0.05, -1.0), Vector2(0.45, -0.45), Vector2(0.68, 0.2), Vector2(0.6, 0.5), Vector2(-0.3, 0.5)])
			poly.call([Vector2(-0.95, 0.66), Vector2(0.95, 0.66), Vector2(0.7, 0.92), Vector2(-0.7, 0.92)])
		"Vitesse":   # deux chevrons vers l'avant
			for i in 2:
				var ox := -0.85 + 0.8 * float(i)
				poly.call([Vector2(ox, -0.75), Vector2(ox + 0.4, -0.75), Vector2(ox + 0.95, 0.0), Vector2(ox + 0.4, 0.75), Vector2(ox, 0.75), Vector2(ox + 0.55, 0.0)])
		"Sauts":   # flèche vers le haut, au-dessus de l'eau
			poly.call([Vector2(0, -1.0), Vector2(0.72, -0.2), Vector2(0.27, -0.2), Vector2(0.27, 0.5), Vector2(-0.27, 0.5), Vector2(-0.27, -0.2), Vector2(-0.72, -0.2)])
			poly.call([Vector2(-0.72, 0.68), Vector2(0.72, 0.68), Vector2(0.72, 0.92), Vector2(-0.72, 0.92)])
		"Figures":   # rotation complète
			_ctl.draw_arc(c, 0.68 * r, -PI * 0.22, PI * 1.45, 40, col, 0.27 * r, true)
			poly.call([Vector2(0.1, -0.35), Vector2(0.98, -0.35), Vector2(0.75, -1.02)])
		"Manoeuvres":   # demi-tour du jibe
			_ctl.draw_arc(c + Vector2(0, -0.2) * r, 0.5 * r, -PI, 0.0, 28, col, 0.28 * r, true)
			poly.call([Vector2(-0.64, -0.21), Vector2(-0.36, -0.21), Vector2(-0.36, 0.85), Vector2(-0.64, 0.85)])
			poly.call([Vector2(0.36, -0.21), Vector2(0.64, -0.21), Vector2(0.64, 0.2), Vector2(0.98, 0.2), Vector2(0.5, 0.85), Vector2(0.02, 0.2), Vector2(0.36, 0.2)])
		"Chutes":   # plongeon : flèche vers l'eau
			poly.call([Vector2(0, 0.5), Vector2(0.72, -0.3), Vector2(0.27, -0.3), Vector2(0.27, -1.0), Vector2(-0.27, -1.0), Vector2(-0.27, -0.3), Vector2(-0.72, -0.3)])
			poly.call([Vector2(-0.72, 0.68), Vector2(0.72, 0.68), Vector2(0.72, 0.92), Vector2(-0.72, 0.92)])
		"Courses":   # drapeau à damier
			poly.call([Vector2(-0.8, -0.95), Vector2(-0.6, -0.95), Vector2(-0.6, 0.95), Vector2(-0.8, 0.95)])
			for i in 4:
				for j in 3:
					if (i + j) % 2 == 0:
						var a := Vector2(-0.6 + 0.38 * float(i), -0.95 + 0.38 * float(j))
						poly.call([a, a + Vector2(0.38, 0), a + Vector2(0.38, 0.38), a + Vector2(0, 0.38)])
		"Défis":   # cible
			_ctl.draw_arc(c, 0.76 * r, 0.0, TAU, 48, col, 0.24 * r, true)
			_ctl.draw_circle(c, 0.32 * r, col, true, -1.0, true)
		"Progression":   # barres qui montent
			for i in 3:
				var bx := -0.85 + 0.62 * float(i)
				var top := 0.25 - 0.55 * float(i)
				poly.call([Vector2(bx, top), Vector2(bx + 0.46, top), Vector2(bx + 0.46, 0.85), Vector2(bx, 0.85)])
		_:   # étoile (premiers pas)
			var star: Array = []
			for i in 10:
				var an := -PI * 0.5 + TAU * float(i) / 10.0
				star.append(Vector2(cos(an), sin(an)) * (1.0 if i % 2 == 0 else 0.44))
			poly.call(star)
