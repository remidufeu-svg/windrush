class_name LensRain
extends Node
## LensRain : gouttes d'eau sur l'objectif, pour shaders/post.gdshader.
##
## Technique de la « carte d'eau » : les gouttes sont de vraies gouttes (elles se posent, coulent par
## à-coups, avalent celles qu'elles touchent, laissent des perles, sèchent), dessinées dans une petite
## image hors écran avec la pente de leur surface. Le post-traitement lit cette image une fois par
## pixel et courbe la vue à travers. Méthode de Lucas Bebber, « Rain & Water Effect Experiments »
## (Codrops, 2015, https://github.com/codrops/RainEffect), libre pour un projet commercial intégré ;
## code réécrit pour Godot. Voir docs/CREDITS_SHADERS.md.
##
## Unités : hauteur d'écran = 1, x de 0 à aspect, y vers le bas.

const MAP_SCALE := 0.5         # carte d'eau à la moitié de l'écran : bords encore nets après le seuil
const MAX_DROPS := 340
const BEADS := 230.0           # perles posées, à pleine pluie et densité 1
const R_RUN := 0.0085          # rayon à partir duquel une goutte peut se mettre à couler

class Drop:
	var p := Vector2.ZERO
	var r := 0.003             # rayon
	var age := 0.0
	var life := 5.0
	var seed := 0.0
	var run := false
	var v := 0.0               # vitesse de coulée
	var want := 0.0            # vitesse visée (par à-coups)
	var hold := 0.0            # temps avant de changer d'allure
	var gap := 0.0             # distance avant la prochaine perle laissée
	var k := 0.0               # taille affichée 0..1

class Sheet extends Node2D:
	var drops: Array = []
	var white: Texture2D
	var px := 540.0
	func _draw() -> void:
		for d: Drop in drops:
			# marge de 1/0,84 : le contour irrégulier occupe 84 % du carré
			var r := d.r * d.k * 1.19 * px
			if r < 0.6:
				continue
			var big := clampf(d.r / 0.014, 0.0, 1.0)
			var sy := 1.0 + 0.16 * big + clampf(d.v * 2.2, 0.0, 0.5)
			var hs := Vector2(r / sqrt(sy), r * sqrt(sy))
			draw_texture_rect(white, Rect2(d.p * px - hs, hs * 2.0), false, Color(d.seed, big, 0.0, 1.0))

var size_k := 1.0              # taille des gouttes (réglage lens_size, 1 = valeur par défaut)
var _vp: SubViewport
var _sheet: Sheet
var _drops: Array = []
var _rng := RandomNumberGenerator.new()
var _spawn := 0.0
var _aspect := 1.78

func _ready() -> void:
	_rng.randomize()
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.transparent_bg = true
	_vp.size = Vector2i(960, 540)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_sheet = Sheet.new()
	var im := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	_sheet.white = ImageTexture.create_from_image(im)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/lens_drop.gdshader")
	_sheet.material = m
	_sheet.drops = _drops
	_vp.add_child(_sheet)

func texture() -> Texture2D:
	return _vp.get_texture()

## Vrai tant qu'il reste de l'eau à l'écran (sinon le post-traitement ne lit rien).
func active() -> bool:
	return not _drops.is_empty()

func clear() -> void:
	_drops.clear()

## Même masque que post.gdshader : le centre de l'image reste net.
func _rim(p: Vector2) -> float:
	var c := Vector2((p.x / _aspect - 0.5) * _aspect / 1.78 * 0.85, (p.y - 0.5) * 1.15)
	return smoothstep(0.26, 0.56, c.length())

## amount : eau 0..1. speed01 : vitesse de la planche, l'air chasse les gouttes vers les bords.
func tick(dt: float, amount: float, density: float, speed01: float, screen: Vector2) -> void:
	if amount < 0.01 and _drops.is_empty():
		if _vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var want := Vector2i((screen * MAP_SCALE).max(Vector2(64, 36)))
	if _vp.size != want:
		_vp.size = want
	_aspect = screen.x / maxf(screen.y, 1.0)
	_sheet.px = float(want.y)
	if dt > 0.0:
		_step(dt, clampf(amount * density / 1.3, 0.0, 1.4), speed01)
	_sheet.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _step(dt: float, amount: float, speed01: float) -> void:
	# arrivée des gouttes : assez pour tenir le nombre voulu avec une vie de ~5 s
	var target := minf(BEADS * amount, float(MAX_DROPS) * 0.8)
	if amount > 0.01:
		_spawn += dt * target / 5.0
		# objectif sec qui prend l'averse ou une gerbe : on remplit vite, pas en 5 s
		if _drops.size() < target * 0.5:
			_spawn += dt * target * 1.2
	else:
		_spawn = 0.0
	while _spawn >= 1.0:
		_spawn -= 1.0
		_add_bead()
	var runners: Array = []
	for d: Drop in _drops:
		d.age += dt
		if d.run:
			runners.append(d)
		# se pose d'un coup, puis sèche lentement à la fin
		d.k = smoothstep(0.0, 0.07, d.age) * (1.0 - smoothstep(0.72, 1.0, d.age / d.life))
	for d: Drop in runners:
		_run(d, dt, speed01)
	var n := 0
	for d: Drop in _drops:
		if d.age < d.life and d.p.y < 1.03 and d.p.x > -0.03 and d.p.x < _aspect + 0.03:
			_drops[n] = d
			n += 1
	_drops.resize(n)

func _add_bead() -> void:
	if _drops.size() >= MAX_DROPS:
		return
	var p := Vector2.ZERO
	for i in 6:
		p = Vector2(_rng.randf() * _aspect, _rng.randf())
		if _rim(p) > 0.12:
			break
	if _rim(p) <= 0.12:
		return
	var d := Drop.new()
	d.p = p
	# beaucoup de fines gouttelettes, quelques-unes plus grosses
	var u := _rng.randf()
	d.r = (0.0023 + 0.0028 * u + 0.0078 * pow(u, 9.0)) * size_k
	d.seed = _rng.randf()
	d.life = _rng.randf_range(3.0, 7.0)
	if d.r > R_RUN * size_k and _rng.randf() < 0.6:
		d.run = true
		d.life = _rng.randf_range(5.0, 9.0)
		d.hold = _rng.randf_range(0.3, 1.6)     # elle tient un moment avant de partir
	_drops.append(d)

func _run(d: Drop, dt: float, speed01: float) -> void:
	d.hold -= dt
	if d.hold <= 0.0:
		# avance par à-coups : presque arrêtée, puis file
		var go := _rng.randf() < 0.6
		d.want = _rng.randf_range(0.07, 0.24) if go else _rng.randf_range(0.0, 0.012)
		d.hold = _rng.randf_range(0.12, 0.5) if go else _rng.randf_range(0.2, 0.9)
	d.v = lerpf(d.v, d.want, 1.0 - exp(-7.0 * dt))
	if d.v < 0.002:
		return
	# vers le bas à l'arrêt ; lancé, l'air de la course la pousse vers le bord de l'écran
	var side := signf(d.p.x - _aspect * 0.5)
	var dir := Vector2(side * 1.3 * speed01 + 0.22 * sin(d.p.y * 34.0 + d.seed * 20.0), 1.0 - 0.55 * speed01).normalized()
	var mv := d.v * dt * (1.0 + 0.8 * speed01)
	d.p += dir * mv
	d.gap -= mv
	if d.gap <= 0.0 and _drops.size() < MAX_DROPS:
		# perles très fines laissées derrière, vite sèches : pas de longue coulure
		d.gap = _rng.randf_range(0.007, 0.022)
		var b := Drop.new()
		b.p = d.p - dir * d.r * 1.3 + Vector2(_rng.randf_range(-0.25, 0.25) * d.r, 0.0)
		b.r = d.r * _rng.randf_range(0.14, 0.34)
		b.seed = _rng.randf()
		b.life = _rng.randf_range(0.7, 1.8)
		_drops.append(b)
		d.r *= 0.992
	# avale les perles touchées et grossit un peu
	for o: Drop in _drops:
		if o == d or o.run or o.age < 0.5:
			continue
		var reach := (d.r + o.r) * 0.8
		if absf(o.p.x - d.p.x) < reach and absf(o.p.y - d.p.y) < reach:
			o.age = o.life
			d.r = minf(sqrt(d.r * d.r + o.r * o.r * 0.4), 0.0145 * size_k)
