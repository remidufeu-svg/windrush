class_name LoadingScreen
extends Control
## Écran de chargement : photos plein écran qui tournent en fondu (POOL), logo et barre de
## progression en bas à droite. Image brute, sans effet (remi 13 déc.).
## Barre blanche épaisse découpée en crans en parallélogrammes penchés. Angles droits partout.

## remi 15 déc. : photos qui tournent en fondu pendant tous les chargements. Même liste au
## lancement et en changeant de map (anciennes photos et vues des maps retirées, sauf le saut à Dakala). Pour en
## ajouter une : la poser dans assets/ui et l'ajouter ici.
## remi 20 déc. : une seule image de fond (WINDSURF WALLPAPER, 2560x1600, PNG sans perte), plus de diaporama.
## Anciennes photos : loading_slalom.jpg, loading_foil_wave.jpg, loading_wave.jpg, loading_foil_rochers.jpg.
## remi 23 déc. : plus aucune capture au chargement, fond bleu uni (POOL vide, rien n est chargé en mémoire).
const POOL: Array[String] = []
const HOLD_S := 4.5       # durée mini d une photo (remi 18 déc. : défilait trop vite)
const XFADE_S := 0.8      # fondu entre deux photos
const LOGO_PATH := "res://assets/ui/logo_windrush.png"
const SEGMENTS := 20
const BLUE := Color(0.035, 0.2, 0.62)

var progress := 0.0
var _shown := 0.0
var step_text := ""
var quiet := false         # lancement d'un mode (ScreenTransition) : ni musique ni clics
var _t := 0.0
var _fade_out := -1.0
var _bg: TextureRect
var _bg2: TextureRect      # photo suivante, en fondu par-dessus
var _imgs: Array[String] = []
var _img_i := 0
var _img_ms := 0           # heure d'affichage de la photo (ms)
var _fx: ColorRect
var _fg: Control
var _logo: Texture2D
# remi 13 déc. (chargement trop long) : la barre suit le vrai avancement au lieu de le
# freiner (avant : 6 crans/s, au moins 3,3 s même quand tout était prêt) et finit vite.
const SEG_RATE := 26.0    # crans par seconde pendant le chargement
const END_RATE := 80.0    # crans par seconde une fois le chargement fini
const FAKE_S := 7.0       # durée de la montée simulée jusqu'à 90 % (étapes longues)
const FADE_S := 0.25      # fondu de sortie
const CLICK_PATH := "res://assets/sounds/ui/ui_tick.ogg"   # cran du pack UI (même niveau que l'ancien clic)
var _seg_n := 0
var _click_t := -1.0
var _click_p: AudioStreamPlayer

## Petit clic à chaque cran, un peu plus aigu à mesure que la barre se remplit.
func _click(i: int) -> void:
	if quiet or Settings.get("sound_on") == false:
		return
	if _click_p == null:
		if not ResourceLoader.exists(CLICK_PATH):
			return
		_click_p = AudioStreamPlayer.new()
		_click_p.stream = load(CLICK_PATH)
		_click_p.max_polyphony = 3
		add_child(_click_p)
	_click_p.volume_db = -17.5 + linear_to_db(maxf(float(Settings.get("vol_sfx")), 0.0001))
	_click_p.pitch_scale = 0.9 + 0.25 * float(i) / float(SEGMENTS)
	_click_p.play()
## Musique du chargement (remi 12 déc.) : la musique des menus démarre sur son premier beat
## dès l'écran de chargement ; sfx.gd la reprend au même endroit (take_music) pour enchaîner
## sans coupure sur l'accueil.
const MUSIC_PATH := "res://assets/music/menu_music.ogg"
const MUSIC_BEAT_S := 33.5
static var _music: AudioStreamPlayer = null

## Lecteur de la musique du chargement, rendu une seule fois (null s'il n'y en a pas).
static func take_music() -> AudioStreamPlayer:
	var p := _music
	_music = null
	if p != null and is_instance_valid(p) and p.playing:
		return p
	return null

func _start_music() -> void:
	if Settings.get("music_on") == false or not ResourceLoader.exists(MUSIC_PATH):
		return
	var st := load(MUSIC_PATH) as AudioStream
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = -2.0 + linear_to_db(maxf(float(Settings.get("vol_music")), 0.0001))
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	# hors de l'écran de chargement (qui disparaît) : rattaché à la racine
	get_tree().root.add_child.call_deferred(p)
	p.ready.connect(func() -> void: p.play(MUSIC_BEAT_S), CONNECT_ONE_SHOT)
	_music = p

func _ready() -> void:
	# sous un CanvasLayer, les ancres seules laissaient une taille nulle : on cale sur la fenêtre
	_fit()
	if not quiet and (_music == null or not is_instance_valid(_music)):
		_start_music()
	get_viewport().size_changed.connect(_fit)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_bg = _photo()
	_bg2 = _photo()
	_bg2.modulate.a = 0.0
	for p: String in POOL:
		if not _imgs.has(p) and ResourceLoader.exists(p):
			_imgs.append(p)
	if not _imgs.is_empty():
		_bg.texture = load(_imgs[0])
		_preload_next()
	else:
		# fond uni : pas de TextureRect du tout
		_bg.queue_free()
		_bg2.queue_free()
		_bg = null
		_bg2 = null
	_img_ms = Time.get_ticks_msec()
	if ResourceLoader.exists(LOGO_PATH):
		_logo = load(LOGO_PATH)
	if _bg != null:
		add_child(_bg)
		add_child(_bg2)
	# remi 13 déc. : image brute, plus aucun effet (flou, aberration, assombrissement) par-dessus
	_fg = Control.new()
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.draw.connect(_draw_fg)
	add_child(_fg)
	_fit()

func _photo() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	# remi 17 déc. : photo nette, filtre linéaire explicite (pas de mipmaps, rien d'hérité)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Photo suivante lue en arrière-plan : le fondu n'attend jamais le disque.
func _preload_next() -> void:
	if _imgs.size() > 1:
		ResourceLoader.load_threaded_request(_imgs[(_img_i + 1) % _imgs.size()])

func swap_due() -> bool:
	return _imgs.size() > 1 and _fade_out < 0.0 and Time.get_ticks_msec() - _img_ms >= int(HOLD_S * 1000.0) \
		and ResourceLoader.load_threaded_get_status(_imgs[(_img_i + 1) % _imgs.size()]) == ResourceLoader.THREAD_LOAD_LOADED

## Fondu vers la photo suivante. Appelé par main.gd entre deux étapes : pendant une étape le jeu
## ne dessine rien, un fondu lancé là sauterait d'un coup.
func swap() -> void:
	_img_i = (_img_i + 1) % _imgs.size()
	_bg2.texture = ResourceLoader.load_threaded_get(_imgs[_img_i]) as Texture2D
	var k := 0.0
	while k < 1.0:
		await get_tree().process_frame
		# 1re image après une étape longue : le temps écoulé ne compte pas en entier
		k = minf(k + minf(get_process_delta_time(), 0.05) / XFADE_S, 1.0)
		_bg2.modulate.a = smoothstep(0.0, 1.0, k)
	_bg.texture = _bg2.texture
	_bg2.modulate.a = 0.0
	_img_ms = Time.get_ticks_msec()
	_preload_next()

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	for c in [_bg, _bg2, _fx, _fg]:
		if c != null:
			c.position = Vector2.ZERO
			c.size = size

var _step_t := 0.0
func set_step(k: float, text: String) -> void:
	progress = maxf(progress, clampf(k, 0.0, 1.0))   # ne recule jamais
	step_text = text
	_step_t = _t

## Fondu de sortie, puis suppression du calque qui le porte.
func finished_free(layer: Node) -> void:
	tree_exited.connect(func() -> void: layer.queue_free())

## Fondu de sortie puis suppression.
func finish() -> void:
	progress = 1.0
	_fade_out = 0.0

func _process(dt: float) -> void:
	_t += dt
	# remi 12 déc. : progression régulière, cran par cran (un clic par cran), au lieu de
	# 3 grands sauts. Le vrai avancement est borné par une montée simulée vers 90 %.
	# remi 22 déc. : plus de fausse montée à 90 % en 7 s (la barre s'arrêtait à 90 % pendant tout le
	# reste du chargement, qui paraissait bloqué) : la barre suit l'avancement réel, avec une
	# avance de 2 % qui ne grandit que doucement pendant une étape
	var creep := minf(0.02, (_t - _step_t) * 0.01)
	var target := minf(progress + creep, 0.995) if progress < 1.0 else 1.0
	var rate := SEG_RATE if progress < 1.0 else END_RATE
	_shown = move_toward(_shown, target, dt * rate / float(SEGMENTS))
	var seg := int(floor(_shown * float(SEGMENTS) + 0.001))
	if seg > _seg_n:
		_seg_n = seg
		# barre rapide : un clic au plus toutes les 40 ms (sinon crépitement)
		if _t - _click_t > 0.04:
			_click_t = _t
			_click(seg)
	if _fade_out >= 0.0 and _shown >= 0.999:
		_fade_out += dt
		modulate.a = clampf(1.0 - _fade_out / FADE_S, 0.0, 1.0)
		if _fade_out > FADE_S:
			_release_music()
			queue_free()
	if _fg != null:
		_fg.queue_redraw()

## Si sfx.gd n'a pas repris la musique (son coupé, pas de menu), elle s'éteint en fondu.
func _release_music() -> void:
	var p := _music
	if p == null or not is_instance_valid(p):
		return
	var tw := p.create_tween()
	tw.tween_interval(1.5)
	tw.tween_callback(func() -> void:
		if _music == p:
			_music = null
			var t2 := p.create_tween()
			t2.tween_property(p, "volume_db", -60.0, 1.2)
			t2.tween_callback(p.queue_free))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BLUE)

func _draw_fg() -> void:
	var sz := size
	var s := UITheme.ui_scale(self)
	var enter := clampf(_t / 0.6, 0.0, 1.0)
	var mx := sz.x - 64.0 * s
	var by := sz.y - 64.0 * s
	# barre : crans en parallélogrammes penchés
	var bw := minf(460.0 * s, sz.x * 0.45)
	var bh := 22.0 * s
	var gap := 6.0 * s
	var skew := bh * 0.55
	var seg := (bw - gap * float(SEGMENTS - 1) - skew) / float(SEGMENTS)
	var x0 := mx - bw
	var filled := _shown * float(SEGMENTS)
	for i in SEGMENTS:
		var x := x0 + float(i) * (seg + gap)
		var poly := PackedVector2Array([Vector2(x + skew, by - bh), Vector2(x + skew + seg, by - bh), Vector2(x + seg, by), Vector2(x, by)])
		var f := clampf(filled - float(i), 0.0, 1.0)
		var a := lerpf(0.16, 1.0, f)
		_fg.draw_colored_polygon(poly, Color(1, 1, 1, a * enter))
	# logo aligné à droite au-dessus de la barre
	if _logo != null:
		var lh := 62.0 * s   # logo sur une ligne (remi 20 déc.)
		var lw := lh * float(_logo.get_width()) / float(_logo.get_height())
		_fg.draw_texture_rect(_logo, Rect2(Vector2(mx - lw, by - bh - 18.0 * s - lh), Vector2(lw, lh)), false, Color(1, 1, 1, 1))
	# pourcentage discret à gauche de la barre
