extends Control
## Enregistrement vidéo en jeu : B lance, B arrête. On filme ce qui est à l'écran (vue choisie
## avec C, HUD compris, sans le compteur FPS) dans un fichier .avi rangé dans Vidéos/WINDCHASERS :
## image MJPEG à la taille de l'écran (1080 px de haut en temps réel) + son du jeu (PCM 16 bits stéréo).
##
## Coût minimal pour le jeu : l'écran est d'abord réduit à 1080 px sur la carte graphique (un
## SubViewport qui affiche la texture de l'écran, créé seulement pendant la prise), relu sans
## attendre (texture_get_data_async), puis compressé en JPEG sur plusieurs fils à part ; le fil
## principal ne fait que lancer la relecture. Si la machine ne suit pas, on saute
## des images et on répète la précédente : la vidéo garde toujours la bonne durée (30 images/s).
## Le son est pris en sortie du bus Master (AudioEffectCapture posé seulement pendant la prise),
## les trous éventuels du tampon sont comblés par du silence pour rester synchro.
## Prise verrouillée (réglage par défaut) : 30 images différentes par seconde, garanties, avec le son.
## Si le PC ne suit pas, le jeu et ses sons ralentissent ensemble pendant la prise, et la vidéo est à
## vitesse normale : voir « Son de la prise verrouillée ». La musique entendue, elle, ne ralentit pas
## (rec_music.gd).
## Inactif, il ne coûte rien (ni _process, ni dessin, ni effet audio).

const RecMp4 := preload("res://scripts/player/rec_mp4.gd")

var FPS := 30                # 30 par défaut ; le Ciné Studio peut demander 60
const OUT_H := 1080          # hauteur de la vidéo (remi 13 déc. : 1080p)
const JPG_Q := 0.92
# Prise de la touche B à 30 FPS garantis (remi 26 déc. : « la qualité est médiocre, ça compresse ») :
# taille réelle de l'écran, presque sans compression. Le jeu ralentit si l'encodage ne suit pas.
const LOCK_Q := 0.96
const LOCK_H_MAX := 2160
# Ciné Studio : prise recadrée (ex. 9:16 pour TikTok) sans HUD ni témoin REC dans l'image
var crop_px := Rect2()            # zone de l'écran à filmer (pixels), vide = tout l'écran
var out_size := Vector2i.ZERO     # taille de la vidéo, vide = 1080 px de haut
var jpg_q := JPG_Q
var _q := JPG_Q                   # qualité de la prise en cours
var quiet := false                # pas de carré rouge ni de « REC » (ils seraient filmés)
const MAX_PENDING := 4       # relectures GPU en vol au-delà desquelles on saute
# Prise verrouillée (Ciné Studio) : une image capturée par image rendue, jamais d'image sautée ni
# répétée ; le Studio règle le temps du jeu (1/30 s par image) et attend quand can_take() est faux.
# Le son suit l'allure du jeu et est remis à vitesse normale dans le fichier. Remis à false à l'arrêt.
var locked := false
var hold := false                 # prise verrouillée : ne pas capturer cette image (fin de prise)
# Mode trailer : image du jeu relue telle quelle (déjà à la taille de la vidéo), sans son, nom choisi
var direct := false
var muet := false
var source := RID()               # texture à filmer à la place de l'écran (moyenne de film_smooth.gd)
var nom := ""
var note := ""                     # avancement affiché dans la fenêtre de contrôle
var _take_frame := -1
var _take_ok := true

var recording := false
var main: Node
# Touche B : « prise lisse » 30 FPS fixes. Le jeu ralentit tout seul si le PC ne suit pas (temps simulé
# ~1/30 s par image rendue), chaque image rendue est filmée, avec le son.
var self_pace := false            # video_rec règle lui-même Engine.time_scale (touche B, pas le Ciné Studio)
const FRAME_DT := 1.0 / 30.0
const MAX_STEP := 8.0 / 60.0      # après un blocage, Godot n'avance pas le jeu de plus de 8 pas de physique
var _lk_last := 0
var _lk_real := 0.0
var _saved_max_fps := 0
var _pace_v := 1.0                # allure de la prise (1 = temps réel)
var _base_ts := 1.0               # ralenti voulu par le jeu (chute, victoire), gardé pendant la prise
var _set_ts := 1.0                # dernière valeur écrite dans Engine.time_scale
var _clk := 0.0                   # temps de vidéo écoulé selon l'allure (s), comparé aux images prises
# fenêtre de contrôle (hors vidéo) : REC, FPS réels, allure du jeu
var _mon: Window
var _mon_dot: ColorRect
var _mon_l1: Label
var _mon_l2: Label
var _mon_t := 0.0
var _title_saved := ""

var _file: FileAccess
var _path := ""
var _stem := ""                    # nom de la prise, sans extension
var _t0 := 0
var _frames := 0             # images écrites dans le fichier (répétitions comprises)
var _w := 0
var _h := 0
var _idx := PackedByteArray()      # index AVI (16 octets par image)
var _movi_pos := 0
var _last_off := -1                # dernière image JPEG écrite (pour la répéter)
var _last_size := 0
var _pending := 0                  # relectures GPU en cours
var _gen := 0                      # numéro de prise (ignore les relectures d'une prise précédente)
var _skip := 0
var _sv: SubViewport               # réduction de l'écran à la taille de la vidéo (GPU)
var _uniq := 0                     # images réellement encodées (le reste = répétitions)
# fils d'encodage
var _threads: Array = []
var _max_queue := 4                # images en attente d'encodage au-delà desquelles on saute
var _mutex := Mutex.new()
var _sem := Semaphore.new()
var _queue: Array = []             # [données, taille, nombre d'images vidéo, numéro d'ordre]
var _quit := false
var _seq_in := 0                   # numéro d'ordre donné à chaque image confiée aux fils
var _seq_out := 0                  # prochaine image à écrire (les fils finissent dans le désordre)
var _done := {}                    # numéro -> [jpeg, répétitions]
var _wmutex := Mutex.new()         # écriture du fichier
# son
var _cap: AudioEffectCapture
var _amutex := Mutex.new()
var _audio_q: Array = []           # PackedVector2Array (échantillons) ou int (silence, en trames)
var _a_disc := 0
var _a_frames := 0                 # trames audio écrites
var _a_rate := 48000
var _a_total := 0                  # trames confiées à l'écriture (son + silences), fil principal
var _a_drop := 0                   # trames à jeter (son en avance sur l'horloge)
var _a_err := 0.0                  # retard moyen du son sur l'horloge (trames)
var _a_delay := 0                  # retard donné au son pour coller à l'image (relue ~2 images après)
var _pcm := PackedByteArray()     # son converti, pas encore écrit (il ne dépasse jamais l'image)
var _part := 1                     # morceau de la prise (fichier coupé avant 4 Go, limite de l'AVI)
var _done_frames := 0              # images des morceaux déjà fermés
var _done_audio := 0
var _vlen_pos := 0
var _alen_pos := 0
var _due := 0                      # images vidéo dues depuis le début (horloge réelle)
var _queued := 0                   # images vidéo déjà confiées au fil
var _msg := ""
var _msg_t := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

## Touche B (action "filmer").
static func ensure_action() -> void:
	if InputMap.has_action("filmer"):
		return
	InputMap.add_action("filmer", 0.2)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_B
	InputMap.action_add_event("filmer", k)

func toggle() -> void:
	if recording:
		stop()
	else:
		locked = bool(UITheme.qget("rec_lock", true))
		self_pace = locked
		if not start():
			locked = false
			self_pace = false

func start() -> bool:
	if recording:
		return false
	var vs := get_viewport().get_texture().get_size()
	_h = mini(int(vs.y), LOCK_H_MAX) & ~1 if self_pace else OUT_H
	_w = int(round(vs.x * float(_h) / maxf(vs.y, 1.0))) & ~1
	_q = LOCK_Q if self_pace else jpg_q
	if out_size.x > 0 and out_size.y > 0:
		_w = out_size.x & ~1
		_h = out_size.y & ~1
	_a_rate = int(AudioServer.get_mix_rate())
	_part = 1
	_done_frames = 0
	_done_audio = 0
	_stem = (nom if nom != "" else "windchasers") + "_%s" % Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	_path = _open_file()
	if _path == "":
		_toast("Impossible de créer la vidéo")
		return false
	_write_header()
	_frames = 0
	_due = 0
	_queued = 0
	_idx.clear()
	_last_off = -1
	_pending = 0
	_gen += 1
	_skip = 4   # les premières images relues datent d'avant la prise (FPS et message encore affichés)
	_msg = ""   # le message de la prise précédente ne doit pas être filmé
	_msg_t = 0.0
	queue_redraw()
	_uniq = 0
	if direct:
		_skip = 0      # c'est au mode trailer de dire quelle image est la première (hold)
	else:
		_make_scaler()
	_queue.clear()
	_done.clear()
	_seq_in = 0
	_seq_out = 0
	_audio_q.clear()
	_a_frames = 0
	_a_disc = 0
	_a_total = 0
	_a_drop = 0
	# l'image écrite à l'instant t montre le jeu d'il y a ~2 images (mise à l'échelle + relecture) :
	# on retarde le son d'autant
	_a_delay = int(_a_rate * 2.0 / clampf(Engine.get_frames_per_second(), 30.0, 240.0))
	_a_err = float(_a_delay)   # premier appel : ce retard est posé en silence
	_pcm = PackedByteArray()
	_warp_reset()
	_quit = false
	@warning_ignore("integer_division")
	var nt := clampi(OS.get_processor_count() / 3, 2, 4)
	_max_queue = nt * 2
	_threads.clear()
	for i in nt:
		var th := Thread.new()
		th.start(_worker)
		_threads.append(th)
	if not muet:
		_audio_start()
	_t0 = Time.get_ticks_usec()
	recording = true
	set_process(true)
	_lk_last = 0
	# allure de départ : durée réelle des images juste avant la prise
	_lk_real = clampf(get_process_delta_time() / maxf(Engine.time_scale, 0.05), FRAME_DT, 0.2)
	_saved_max_fps = Engine.max_fps
	if locked and not muet:
		Engine.max_fps = FPS   # dès la première image, voir _process
	_clk = 0.0
	_pace_v = 1.0
	_base_ts = Engine.time_scale
	_set_ts = _base_ts
	if self_pace and main != null:
		main.rec_look(true)
	if bool(UITheme.qget("rec_monitor", true)):
		_mon_open()
	return true

func stop() -> void:
	if not recording:
		return
	var was_locked := locked
	_mon_close()
	_pull_audio()
	locked = false
	hold = false
	var by_key := self_pace
	if self_pace:
		self_pace = false
		if main != null:
			main.rec_look(false)
		if is_equal_approx(Engine.time_scale, _set_ts):
			Engine.time_scale = _base_ts
	if was_locked:
		Engine.max_fps = _saved_max_fps
	recording = false
	_audio_stop()
	if _sv != null:
		_sv.queue_free()
		_sv = null
	# on vide la file puis on ferme le fichier
	_mutex.lock()
	_quit = true
	_mutex.unlock()
	for th in _threads:
		_sem.post()
	for th in _threads:
		th.wait_to_finish()
	_threads.clear()
	_wmutex.lock()
	_flush_locked()
	_wmutex.unlock()
	# images dues jusqu'à l'arrêt mais pas encore écrites (relectures en vol, file sautée) :
	# on répète la dernière pour garder la durée réelle
	var due := int(float(Time.get_ticks_usec() - _t0) / 1e6 * FPS) + 1
	if not was_locked and _last_off >= 0 and due > _frames:
		_write_frame(PackedByteArray(), due - _frames)
	_finish_file()
	_frames += _done_frames
	_a_frames += _done_audio
	var secs := float(_frames) / FPS
	var lost := 0
	if _frames > 0:
		lost = roundi(100.0 * float(_frames - _uniq) / float(_frames))
	if was_locked:
		_toast("Vidéo enregistrée (%d s) : %s" % [roundi(secs), _path])
	else:
		_toast("Vidéo enregistrée (%d s, %d %% d'images répétées) : %s" % [roundi(secs), lost, _path])
	if by_key and bool(UITheme.qget("rec_mp4", true)):
		_mp4()
	print("VIDEO ", _path, " images=", _frames, " uniques=", _uniq, " ", _w, "x", _h, " son=", _a_frames)

func _exit_tree() -> void:
	stop()

# --- Capture (fil principal) --------------------------------------------------------

func _process(delta: float) -> void:
	if _msg_t > 0.0:
		_msg_t -= delta
	queue_redraw()
	if not recording:
		if _msg_t <= 0.0:
			set_process(false)
		return
	if muet:
		pass
	elif locked and _queued == 0:
		_audio_flush()   # le son de la prise part avec la première image
		_clk = -FRAME_DT
	if not muet:
		_pull_audio()
	if locked and not muet:
		# Une image rendue = une image de la vidéo : au-delà de FPS par seconde, le jeu et le son ne
		# suivraient plus, et le son aurait un trou de 0,1 s plusieurs fois par seconde (Ciné Studio).
		Engine.max_fps = FPS
	if self_pace:
		_pace()
	elif locked and not muet:
		# Ciné Studio : il règle Engine.time_scale, le son prend la même allure
		_clk += minf(_real_step() * _pace_v, MAX_STEP)
		_pace_v = Engine.time_scale
		_audio_pace(_pace_v)
	_mon_tick(delta)
	if _skip > 0:
		_skip -= 1
		return
	var n := 1
	if locked:
		# une image rendue = une image de la vidéo ; si l'encodage est en retard on n'en prend pas
		# (le Studio fige alors le temps du jeu, voir can_take)
		if hold or not can_take():
			return
	else:
		_due = int(float(Time.get_ticks_usec() - _t0) / 1e6 * FPS) + 1
		if _due <= _queued:
			return
		_mutex.lock()
		var busy := _queue.size() >= _max_queue or _pending >= MAX_PENDING
		_mutex.unlock()
		if busy:
			return   # le fil d'encodage est en retard : l'image suivante comblera le trou
		n = _due - _queued
	var tex: Texture2D = _sv.get_texture() if _sv != null else get_viewport().get_texture()
	var rd := RenderingServer.get_rendering_device()
	_queued += n
	if rd != null:
		var rid := source if source.is_valid() else RenderingServer.texture_get_rd_texture(tex.get_rid())
		if rid.is_valid():
			var fmt := rd.texture_get_format(rid)
			var sz := Vector2i(fmt.width, fmt.height)
			_pending += 1
			rd.texture_get_data_async(rid, 0, _on_data.bind(sz, n, _gen))
			return
	# repli (rendu sans RenderingDevice) : relecture bloquante
	_push(tex.get_image(), n)

## Prise lisse : règle l'allure du jeu pour que chaque image rendue dure ~1/30 s de temps de jeu.
## PC assez rapide : 30 images/s réelles, allure 1,0. PC trop lent : le jeu et le son ralentissent
## (1/30 s / durée réelle de l'image), aucune image n'est perdue. File d'encodage pleine : temps quasi
## figé, l'image n'est pas prise. Un ralenti lancé par le jeu (chute, victoire) est conservé.
func _pace() -> void:
	var real := _real_step()
	_clk += minf(real * _pace_v, MAX_STEP)
	_lk_real = real if _lk_real <= 0.0 else lerpf(_lk_real, real, 0.25)
	if not is_equal_approx(Engine.time_scale, _set_ts):
		_base_ts = Engine.time_scale
	if can_take():
		_pace_v = clampf(FRAME_DT / maxf(_lk_real, 0.001) * sync_gain(), 0.05, 1.1)
	else:
		_pace_v = 0.05
	_set_ts = _base_ts * _pace_v
	Engine.time_scale = _set_ts
	_audio_pace(_pace_v)

## Durée réelle de la dernière image (s).
func _real_step() -> float:
	var now := Time.get_ticks_usec()
	var real := FRAME_DT if _lk_last == 0 else minf(float(now - _lk_last) / 1e6, 0.5)
	_lk_last = now
	return real

## Correction légère de l'allure (±10 %) pour que le temps de jeu écoulé colle au nombre d'images
## prises : sans elle, l'image et le son se décaleraient peu à peu.
func sync_gain() -> float:
	return 1.0 + clampf(_queued * FRAME_DT - _clk, -0.1, 0.1)

## Prise verrouillée : peut-on capturer l'image de ce tour ? La réponse est figée pour l'image
## en cours, pour que le Studio et la capture décident pareil.
func can_take() -> bool:
	var f := Engine.get_process_frames()
	if f != _take_frame:
		_take_frame = f
		_mutex.lock()
		_take_ok = _queue.size() < _max_queue and _pending < MAX_PENDING
		_mutex.unlock()
	return _take_ok

## Place pour une image de plus (le mode trailer attend, il ne saute jamais d'image).
func room() -> bool:
	_mutex.lock()
	var ok := _queue.size() < _max_queue
	_mutex.unlock()
	return ok

## Fichiers AVI de la dernière prise, et nom de sa copie MP4.
func last_parts() -> PackedStringArray:
	var parts := PackedStringArray()
	for k in range(1, _part + 1):
		parts.append(_stem + ("" if k == 1 else "_%d" % k) + ".avi")
	return parts

func last_out() -> String:
	return _path.get_base_dir().path_join(_stem + ".mp4")

## Plus aucune image en vol ni en attente d'encodage.
func idle() -> bool:
	_mutex.lock()
	var q := _queue.is_empty()
	_mutex.unlock()
	return _pending == 0 and q

func _on_data(data: PackedByteArray, sz: Vector2i, n: int, gen: int) -> void:
	if gen != _gen:
		return
	_pending -= 1
	if not recording or data.size() < sz.x * sz.y * 4:
		return
	_push_raw(data, sz, n)

func _push_raw(data: PackedByteArray, sz: Vector2i, n: int) -> void:
	_mutex.lock()
	_queue.append([data, sz, n, _seq_in])
	_seq_in += 1
	_mutex.unlock()
	_sem.post()

func _push(img: Image, n: int) -> void:
	if img == null:
		return
	_mutex.lock()
	_queue.append([img, Vector2i.ZERO, n, _seq_in])
	_seq_in += 1
	_mutex.unlock()
	_sem.post()

## Écran réduit sur la carte graphique : un SubViewport à la taille de la vidéo affiche la
## texture de l'écran (image précédente) en filtrage linéaire. Évite de relire et de réduire
## 2560x1600 sur le processeur (~30 ms par image).
func _make_scaler() -> void:
	_sv = SubViewport.new()
	_sv.size = Vector2i(_w, _h)
	_sv.disable_3d = true
	_sv.transparent_bg = false
	_sv.gui_disable_input = true
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := TextureRect.new()
	rect.texture = get_viewport().get_texture()
	if crop_px.size.x > 8.0 and crop_px.size.y > 8.0:
		var at := AtlasTexture.new()
		at.atlas = get_viewport().get_texture()
		at.region = crop_px
		rect.texture = at
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	rect.position = Vector2.ZERO
	rect.size = Vector2(_w, _h)
	_sv.add_child(rect)
	add_child(_sv)

# --- Son (fil principal : on vide le tampon de capture à chaque image) ----------------

func _audio_start() -> void:
	_cap = AudioEffectCapture.new()
	_cap.buffer_length = 1.0   # tient une grosse saccade sans perte
	if not locked:
		AudioServer.add_bus_effect(0, _cap)
		return
	_cap.buffer_length = 2.0
	_pil_cap = AudioEffectCapture.new()
	_pil_cap.buffer_length = 2.0
	var bi := AudioServer.get_bus_index(PILOT_BUS)
	if bi < 0:
		# gardé ensuite : l'enlever décalerait les numéros des bus créés après lui
		AudioServer.add_bus()
		bi = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, PILOT_BUS)
	AudioServer.set_bus_mute(bi, true)   # inaudible, mais ses effets tournent
	var gi := 0
	var mi := -1
	var sfx = main.get("sfx") if main != null else null
	if sfx != null and AudioServer.get_bus_index(RecMusic.MUSIC_BUS) != -1:
		_mus = RecMusic.new()
		add_child(_mus)
		_mus.begin(sfx.music_players())
		gi = AudioServer.get_bus_index(RecMusic.GAME_BUS)
		mi = AudioServer.get_bus_index(RecMusic.FILM_BUS)
		bi = AudioServer.get_bus_index(PILOT_BUS)   # les bus ont bougé
		_mus_cap = AudioEffectCapture.new()
		_mus_cap.buffer_length = 2.0
	AudioServer.lock()   # les captures démarrent sur la même trame
	AudioServer.add_bus_effect(gi, _cap)
	if mi != -1:
		AudioServer.add_bus_effect(mi, _mus_cap)
	AudioServer.add_bus_effect(bi, _pil_cap)
	AudioServer.unlock()
	var d := PackedByteArray()
	d.resize(PILOT_N * 4)
	for k in PILOT_N:
		d.encode_s16(k * 4, int(cos(TAU * k / PILOT_N) * 16000.0))
		d.encode_s16(k * 4 + 2, int(sin(TAU * k / PILOT_N) * 16000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = _a_rate
	w.data = d
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = PILOT_N
	_pil = AudioStreamPlayer.new()
	_pil.stream = w
	_pil.bus = PILOT_BUS
	add_child(_pil)
	_pil.play()

func _audio_flush() -> void:
	_pull_locked()
	_amutex.lock()
	_audio_q.clear()
	_amutex.unlock()

## Allure du son : tout ralentit, sauf la musique dans les haut-parleurs.
func _audio_pace(pace: float) -> void:
	if _mus != null:
		_mus.tick(pace)
	else:
		AudioServer.playback_speed_scale = pace

func _audio_stop() -> void:
	AudioServer.playback_speed_scale = 1.0
	if _mus != null:
		_mus.end()   # vide aussi les bus où étaient posées les captures
		_mus.queue_free()
		_mus = null
		_mus_cap = null
	if _pil != null:
		_pil.queue_free()
		_pil = null
	if _pil_cap != null:
		var bi := AudioServer.get_bus_index(PILOT_BUS)
		for i in AudioServer.get_bus_effect_count(bi):
			if AudioServer.get_bus_effect(bi, i) == _pil_cap:
				AudioServer.remove_bus_effect(bi, i)
				break
		_pil_cap = null
	if _cap == null:
		return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _cap:
			AudioServer.remove_bus_effect(0, i)
			break
	_cap = null

## Le son suit l'horloge réelle, comme l'image : s'il prend du retard (tampon perdu, bus muet,
## fréquence réelle différente) on comble par du silence, s'il prend de l'avance on jette des
## trames. L'écart est moyenné sur ~1 s (le son arrive par paquets) et corrigé au-delà de
## SYNC_TOL, pour ne pas hacher le son à chaque image.
const SYNC_TOL := 0.03

func _pull_audio() -> void:
	if _cap == null:
		return
	if locked:
		_pull_locked()
		return
	var d := _cap.get_discarded_frames()
	var n := _cap.get_frames_available()
	var add: Array = []
	if d > _a_disc:
		add.append(d - _a_disc)   # trames perdues : silence de même durée
		_a_total += d - _a_disc
		_a_disc = d
	if n > 0:
		var buf := _cap.get_buffer(n)
		if _a_drop > 0:
			var k := mini(_a_drop, buf.size())
			_a_drop -= k
			buf = buf.slice(k)
		if not buf.is_empty():
			add.append(buf)
			_a_total += buf.size()
	var expect := int(float(Time.get_ticks_usec() - _t0) / 1e6 * _a_rate) + _a_delay
	var err := float(expect - (_a_total - _a_drop))
	_a_err = lerpf(_a_err, err, clampf(get_process_delta_time(), 0.0, 0.1))
	var tol := SYNC_TOL * _a_rate
	if _a_err > tol:
		var k := int(_a_err)
		add.append(k)   # son en retard : silence
		_a_total += k
		_a_err -= k
	elif _a_err < -tol:
		var k := int(-_a_err)
		_a_drop += k    # son en avance : on jettera ces trames
		_a_err += k
	if add.is_empty():
		return
	_amutex.lock()
	_audio_q.append_array(add)
	_amutex.unlock()

# --- Son de la prise verrouillée -------------------------------------------------------
# Quand le jeu ralentit, tous les sons sont joués à la même allure (AudioServer.playback_speed_scale),
# sauf la musique des haut-parleurs (rec_music.gd en joue un double au ralenti pour la vidéo) :
# plus lents et plus graves dans les haut-parleurs, mais il suffit de les relire plus vite pour
# retrouver le son d'origine, à la bonne vitesse et à la bonne hauteur. Pour connaître l'allure exacte
# de chaque instant, un signal témoin (sinus et cosinus) est joué sur un bus muet et capturé en même
# temps que le son du jeu : l'angle parcouru donne le temps de vidéo écoulé. Le rééchantillonnage se
# fait dans les fils d'encodage.

const PILOT_BUS := &"RecTemoin"
const PILOT_N := 480          # trames par tour du témoin à l'allure 1
const WARP_BLK := 32          # l'allure est relue toutes les 32 trames
const RESYNC := 0.2           # s : au-delà, recalage d'un coup (silence ou son sauté)
const LOCK_DELAY := 2.0 / 30.0   # l'image filmée montre le jeu d'il y a 2 images

var _pil: AudioStreamPlayer
var _pil_cap: AudioEffectCapture
const RecMusic := preload("res://scripts/player/rec_music.gd")
var _mus: RecMusic                    # musique à part pendant la prise (null : pas de musique)
var _mus_cap: AudioEffectCapture      # musique de la vidéo, au ralenti comme le reste
var _wp_in := PackedVector2Array()    # son du jeu en attente
var _wp_pil := PackedVector2Array()   # témoin en attente
var _wp_o := 0.0                      # position, dans la vidéo, du prochain bloc (trames)
var _wp_next := 0                     # prochaine trame à produire
var _wp_err := 0.0

func _warp_reset() -> void:
	_wp_in = PackedVector2Array()
	_wp_pil = PackedVector2Array()
	_wp_o = LOCK_DELAY * _a_rate
	_wp_next = 0
	_wp_err = 0.0

func _pull_locked() -> void:
	AudioServer.lock()
	var n := mini(_cap.get_frames_available(), _pil_cap.get_frames_available())
	if _mus_cap != null:
		n = mini(n, _mus_cap.get_frames_available())
	var a := _cap.get_buffer(n)
	var p := _pil_cap.get_buffer(n)
	var m := _mus_cap.get_buffer(n) if _mus_cap != null else PackedVector2Array()
	AudioServer.unlock()
	if a.is_empty() or p.size() != a.size():
		return
	_amutex.lock()
	_audio_q.append([a, p, float(_queued) / FPS, m])
	_amutex.unlock()

## Sons du jeu + musique, chacun déjà limité à -1 dB : les crêtes de la somme sont arrondies.
func _add_music(a: PackedVector2Array, m: PackedVector2Array) -> PackedVector2Array:
	if m.size() != a.size():
		return a
	for i in a.size():
		var v := a[i] + m[i]
		if absf(v.x) > 0.8:
			v.x = signf(v.x) * (0.8 + 0.2 * tanh((absf(v.x) - 0.8) * 5.0))
		if absf(v.y) > 0.8:
			v.y = signf(v.y) * (0.8 + 0.2 * tanh((absf(v.y) - 0.8) * 5.0))
		a[i] = v
	return a

## Remet un paquet à vitesse normale (fil d'encodage, _wmutex tenu). vt : temps de vidéo à sa réception.
func _warp(item: Array) -> void:
	_wp_in.append_array(_add_music(item[0], item[3]))
	_wp_pil.append_array(item[1])
	var out := PackedByteArray()
	out.resize(_wp_in.size() * 5 + 64)
	var np := 0
	var i := 1
	var last := _wp_in.size() - WARP_BLK - 2
	var turn := PILOT_N / TAU
	# petit écart image / son rattrapé en douceur : 1 % au plus, 4 % après une saccade du PC
	var gap := _wp_err / _a_rate
	var lim := 0.01 if absf(gap) < 0.05 else 0.04
	var slew := 1.0 - clampf(gap * 0.5, -lim, lim)
	while i <= last:
		var p0 := _wp_pil[i]
		var p1 := _wp_pil[i + WARP_BLK]
		var adv := float(WARP_BLK)
		if p0.length_squared() > 0.01 and p1.length_squared() > 0.01:
			adv = clampf(p0.angle_to(p1) * turn, 0.5, WARP_BLK * 1.5)
		adv *= slew
		var end := _wp_o + adv
		var inv := WARP_BLK / adv
		while _wp_next < end:
			var v := Vector2.ZERO
			if _wp_next >= _wp_o:
				var x := (_wp_next - _wp_o) * inv
				var k := mini(int(x), WARP_BLK - 1)
				v = _wp_in[i + k].cubic_interpolate(_wp_in[i + k + 1], _wp_in[i + k - 1], _wp_in[i + k + 2], x - k)
			if np + 4 > out.size():
				out.resize(out.size() * 2)
			out.encode_s16(np, int(clampf(v.x, -1.0, 1.0) * 32767.0))
			out.encode_s16(np + 2, int(clampf(v.y, -1.0, 1.0) * 32767.0))
			np += 4
			_wp_next += 1
		_wp_o = end
		i += WARP_BLK
	_wp_in = _wp_in.slice(i - 1)
	_wp_pil = _wp_pil.slice(i - 1)
	out.resize(np)
	_pcm.append_array(out)
	# écart entre le son produit et l'image (positif : son en avance)
	var err := _wp_o + _wp_in.size() * 0.5 - (float(item[2]) + LOCK_DELAY) * _a_rate
	if absf(err) > RESYNC * _a_rate:
		_wp_o -= err   # gros blocage du PC : on recale d'un coup
		_wp_err = 0.0
	else:
		_wp_err = lerpf(_wp_err, err, 0.05)

# --- Encodage (fil à part) ----------------------------------------------------------

func _worker() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		var item = _queue.pop_front() if not _queue.is_empty() else null
		var quit := _quit
		_mutex.unlock()
		if item != null:
			_encode(item)
		elif quit:
			return

func _encode(item: Array) -> void:
	var img: Image
	if item[0] is Image:
		img = item[0]
	else:
		var sz: Vector2i = item[1]
		img = Image.create_from_data(sz.x, sz.y, false, Image.FORMAT_RGBA8, item[0])
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	if img.get_width() != _w or img.get_height() != _h:
		img.resize(_w, _h, Image.INTERPOLATE_BILINEAR)
	var jpg := img.save_jpg_to_buffer(_q)
	_wmutex.lock()
	if not jpg.is_empty():
		_uniq += 1
	_done[int(item[3])] = [jpg, int(item[2])]
	_flush_locked()
	_wmutex.unlock()

## Écrit dans l'ordre les images prêtes, puis le son reçu entre-temps (_wmutex tenu).
func _flush_locked() -> void:
	if _file == null:
		return
	while _done.has(_seq_out):
		var e: Array = _done[_seq_out]
		_done.erase(_seq_out)
		_write_frame(e[0], e[1])
		_seq_out += 1
	_amutex.lock()
	var aq := _audio_q
	_audio_q = []
	_amutex.unlock()
	for a in aq:
		if a is Array:
			_warp(a)
		else:
			_to_pcm(a)
	_write_audio(false)

## Copie .mp4 à côté de l'AVI, en tâche de fond. Les morceaux d'une longue prise sont réunis.
func _mp4() -> void:
	RecMp4.launch(last_parts(), last_out(), "-preset medium -crf 14", "-c:a aac -b:a 256k",
		true, float(_frames) / FPS if bool(UITheme.qget("rec_trash", true)) else 0.0)

# --- Fichier AVI (MJPEG) ---------------------------------------------------------------

## Au-delà, la prise continue dans un nouveau fichier (_2, _3...) : un AVI ne peut pas dépasser 4 Go.
var part_max := 3_800_000_000

func _open_file() -> String:
	var nm := _stem + ("" if _part == 1 else "_%d" % _part) + ".avi"
	var dirs: Array = []
	var mov := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if mov != "":
		dirs.append(mov.path_join("WINDCHASERS"))
	dirs.append(ProjectSettings.globalize_path("user://videos"))
	for d in dirs:
		if DirAccess.make_dir_recursive_absolute(d) != OK and not DirAccess.dir_exists_absolute(d):
			continue
		var p: String = d.path_join(nm)
		_file = FileAccess.open(p, FileAccess.WRITE)
		if _file != null:
			return p
	return ""

func _tag(s: String) -> void:
	_file.store_buffer(s.to_ascii_buffer())

## En-tête : tailles et nombre d'images remplis à la fermeture.
func _write_header() -> void:
	var f := _file
	_tag("RIFF"); f.store_32(0); _tag("AVI ")
	_tag("LIST"); f.store_32(4 + 8 + 56 + (8 + 4 + 8 + 56 + 8 + 40) + (8 + 4 + 8 + 56 + 8 + 18)); _tag("hdrl")
	_tag("avih"); f.store_32(56)
	@warning_ignore("integer_division")
	f.store_32(1000000 / FPS)   # µs par image
	f.store_32(0)               # débit maxi
	f.store_32(0)
	f.store_32(0x110)           # AVIF_HASINDEX | AVIF_ISINTERLEAVED
	f.store_32(0)               # 32 : nombre d'images (rempli plus tard)
	f.store_32(0)
	f.store_32(2)               # flux : image + son
	f.store_32(0)
	f.store_32(_w); f.store_32(_h)
	for i in 4:
		f.store_32(0)
	_tag("LIST"); f.store_32(4 + 8 + 56 + 8 + 40); _tag("strl")
	_tag("strh"); f.store_32(56)
	_tag("vids"); _tag("MJPG")
	f.store_32(0); f.store_16(0); f.store_16(0); f.store_32(0)
	f.store_32(1); f.store_32(FPS)   # échelle / cadence
	f.store_32(0)
	_vlen_pos = f.get_position()
	f.store_32(0)                    # longueur (rempli plus tard)
	f.store_32(0); f.store_32(0xFFFFFFFF); f.store_32(0)
	f.store_16(0); f.store_16(0); f.store_16(_w); f.store_16(_h)
	_tag("strf"); f.store_32(40)
	f.store_32(40); f.store_32(_w); f.store_32(_h)
	f.store_16(1); f.store_16(24)
	_tag("MJPG")
	f.store_32(_w * _h * 3)
	for i in 4:
		f.store_32(0)
	# flux son : PCM 16 bits stéréo à la fréquence de mixage
	_tag("LIST"); f.store_32(4 + 8 + 56 + 8 + 18); _tag("strl")
	_tag("strh"); f.store_32(56)
	_tag("auds"); f.store_32(0)
	f.store_32(0); f.store_16(0); f.store_16(0); f.store_32(0)
	f.store_32(1); f.store_32(_a_rate)   # échelle / cadence (trames par seconde)
	f.store_32(0)
	_alen_pos = f.get_position()
	f.store_32(0)                        # longueur en trames (rempli plus tard)
	f.store_32(_a_rate * 4); f.store_32(0xFFFFFFFF); f.store_32(4)
	f.store_16(0); f.store_16(0); f.store_16(0); f.store_16(0)
	_tag("strf"); f.store_32(18)
	f.store_16(1); f.store_16(2)         # PCM, stéréo
	f.store_32(_a_rate); f.store_32(_a_rate * 4)
	f.store_16(4); f.store_16(16); f.store_16(0)
	_tag("LIST"); f.store_32(0); _tag("movi")
	_movi_pos = f.get_position() - 4

func _write_frame(jpg: PackedByteArray, repeat: int) -> void:
	var f := _file
	if jpg.is_empty() and _last_off < 0:
		return
	for r in repeat:
		if r == 0 and not jpg.is_empty():
			if f.get_position() + _idx.size() + jpg.size() > part_max:
				_next_part()
				f = _file
				if f == null:
					return
			_last_off = f.get_position() - _movi_pos
			_last_size = jpg.size()
			_tag("00dc")
			f.store_32(jpg.size())
			f.store_buffer(jpg)
			if jpg.size() % 2 == 1:
				f.store_8(0)
		# chaque image vidéo pointe vers le dernier JPEG (répétition sans le réécrire)
		var e := PackedByteArray()
		e.resize(16)
		e.encode_u32(0, 0x63643030)   # "00dc"
		e.encode_u32(4, 0x10)         # image clé
		e.encode_u32(8, _last_off)
		e.encode_u32(12, _last_size)
		_idx.append_array(e)
		_frames += 1

## Ferme le fichier en cours et continue la prise dans le suivant.
func _next_part() -> void:
	_finish_file()
	_done_frames += _frames
	_done_audio += _a_frames
	_frames = 0
	_a_frames = 0
	_idx.clear()
	_last_off = -1
	_part += 1
	var p := _open_file()
	if p != "":
		_path = p
		_write_header()

## Morceau de son : échantillons flottants -> PCM 16 bits, ou silence (int = nombre de trames).
func _to_pcm(a) -> void:
	var pcm := PackedByteArray()
	if a is int:
		pcm.resize(int(a) * 4)
	else:
		var buf: PackedVector2Array = a
		pcm.resize(buf.size() * 4)
		var i := 0
		for v in buf:
			pcm.encode_s16(i, int(clampf(v.x, -1.0, 1.0) * 32767.0))
			pcm.encode_s16(i + 2, int(clampf(v.y, -1.0, 1.0) * 32767.0))
			i += 4
	_pcm.append_array(pcm)

## Écrit le son en attente, sans dépasser l'image : le surplus attend les images suivantes. À la
## fermeture (close) on complète par du silence pour que le son dure exactement comme l'image.
func _write_audio(close: bool) -> void:
	@warning_ignore("integer_division")
	var want := (_frames * _a_rate / FPS - _a_frames) * 4
	if close and _pcm.size() < want:
		_pcm.resize(want)
	var n := mini(want, _pcm.size())
	if n <= 0:
		return
	var pcm := _pcm.slice(0, n)
	_pcm = _pcm.slice(n)
	var f := _file
	var off := f.get_position() - _movi_pos
	_tag("01wb")
	f.store_32(pcm.size())
	f.store_buffer(pcm)
	var e := PackedByteArray()
	e.resize(16)
	e.encode_u32(0, 0x62773130)   # "01wb"
	e.encode_u32(4, 0x10)
	e.encode_u32(8, off)
	e.encode_u32(12, pcm.size())
	_idx.append_array(e)
	@warning_ignore("integer_division")
	_a_frames += pcm.size() / 4

func _finish_file() -> void:
	var f := _file
	if f == null:
		return
	_write_audio(true)
	var movi_end := f.get_position()
	_tag("idx1")
	f.store_32(_idx.size())
	f.store_buffer(_idx)
	var end := f.get_position()
	f.seek(4); f.store_32(end - 8)
	f.seek(48); f.store_32(_frames)
	f.seek(_vlen_pos); f.store_32(_frames)
	f.seek(_alen_pos); f.store_32(_a_frames)
	f.seek(_movi_pos - 4); f.store_32(movi_end - _movi_pos)
	f.close()
	_file = null

# --- Fenêtre de contrôle (hors vidéo) ----------------------------------------------------
# Vraie fenêtre système, petite, toujours au-dessus, sans focus ni souris : elle n'est pas dans la
# texture de rendu, donc jamais dans la vidéo. Si la fenêtre est incluse dans le jeu (éditeur en mode
# « jeu intégré »), on se rabat sur le titre de la fenêtre.

func _mon_open() -> void:
	_mon_close()
	if DisplayServer.get_name() == "headless":
		return
	var s := UITheme.ui_scale(self)
	var w := Window.new()
	w.title = "WINDCHASERS REC"
	w.size = Vector2i(roundi(330.0 * s), roundi(62.0 * s))
	w.set_flag(Window.FLAG_BORDERLESS, true)
	w.set_flag(Window.FLAG_RESIZE_DISABLED, true)
	w.set_flag(Window.FLAG_ALWAYS_ON_TOP, true)
	w.set_flag(Window.FLAG_NO_FOCUS, true)
	w.set_flag(Window.FLAG_MOUSE_PASSTHROUGH, true)
	add_child(w)
	if w.is_embedded():
		w.queue_free()
		_title_saved = str(ProjectSettings.get_setting("application/config/name", "WINDCHASERS"))   # pas de window_get_title() en Godot 4
		return
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.10, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.add_child(bg)
	_mon_dot = ColorRect.new()
	_mon_dot.color = UITheme.CORAL
	_mon_dot.position = Vector2(12.0, 12.0) * s
	_mon_dot.size = Vector2(12.0, 12.0) * s
	bg.add_child(_mon_dot)
	_mon_l1 = Label.new()
	_mon_l1.position = Vector2(34.0, 4.0) * s
	_mon_l1.add_theme_font_size_override("font_size", roundi(20.0 * s))
	bg.add_child(_mon_l1)
	_mon_l2 = Label.new()
	_mon_l2.position = Vector2(12.0, 32.0) * s
	_mon_l2.add_theme_font_size_override("font_size", roundi(15.0 * s))
	_mon_l2.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	bg.add_child(_mon_l2)
	_mon = w
	_mon_t = 0.0
	_mon_tick(1.0)

func _mon_close() -> void:
	if _mon != null:
		_mon.queue_free()
		_mon = null
	if _title_saved != "":
		DisplayServer.window_set_title(_title_saved)
		_title_saved = ""

func _mon_tick(delta: float) -> void:
	if _mon == null and _title_saved == "":
		return
	_mon_t += delta
	if _mon_t < 0.25:
		return
	_mon_t = 0.0
	var secs := int(float(Time.get_ticks_usec() - _t0) / 1e6)
	var t1 := "REC  %02d:%02d" % [floori(secs / 60.0), secs % 60]
	var fps := roundi(Engine.get_frames_per_second())
	var t2 := ""
	if self_pace:
		t2 = "%s %d FPS  |  %s 30 FPS  |  %s x%.2f" % [tr("Rendu"), fps, tr("vidéo"), tr("jeu"), Engine.time_scale]
	else:
		t2 = "%s %d FPS  |  %s 30 FPS" % [tr("Rendu"), fps, tr("vidéo")]
	if note != "" and muet:
		t2 = note
	if _mon == null:
		DisplayServer.window_set_title("WINDCHASERS - %s - %s" % [t1, t2])
		return
	_mon_l1.text = t1
	_mon_l2.text = t2
	_mon_dot.modulate.a = 0.4 + 0.6 * float(int(Time.get_ticks_msec() / 500) % 2)
	var wp := DisplayServer.window_get_position()
	var ws := DisplayServer.window_get_size()
	var m := roundi(16.0 * UITheme.ui_scale(self))
	_mon.position = Vector2i(wp.x + ws.x - _mon.size.x - m, wp.y + m)

# --- Indicateur ------------------------------------------------------------------------

func _toast(s: String) -> void:
	if recording:
		return   # rien de filmé : l'état de la prise est dans la fenêtre de contrôle (_mon)
	_msg = s
	_msg_t = 3.0 if s != "REC" else 1.2
	set_process(true)

func _draw() -> void:
	var s := UITheme.ui_scale(self)
	var fh := UITheme.font_game()
	var vs := get_viewport_rect().size
	# plus de carré rouge : tout ce qui est dessiné ici serait filmé
	if _msg_t > 0.0 and _msg != "":
		var a2 := clampf(_msg_t / 0.4, 0.0, 1.0)
		var fs := roundi((30 if _msg == "REC" else 18) * s)
		draw_string(fh, Vector2(0, 56.0 * s), tr(_msg), HORIZONTAL_ALIGNMENT_CENTER, vs.x, fs, Color(1, 1, 1, a2))
