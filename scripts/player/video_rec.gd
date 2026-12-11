extends Control
## Enregistrement vidéo en jeu : B lance, B arrête. On filme ce qui est à l'écran (vue choisie
## avec C, HUD compris) dans un fichier .avi (MJPEG, sans son) rangé dans Vidéos/WINDRUSH.
##
## Coût minimal pour le jeu : l'image est relue sur la carte graphique sans attendre
## (texture_get_data_async), puis réduite et compressée en JPEG sur un fil à part ; le fil
## principal ne fait que lancer la relecture. Si la machine ne suit pas, on saute des images et
## on répète la précédente : la vidéo garde toujours la bonne durée (30 images/s nominales).
## Inactif, il ne coûte rien (ni _process, ni dessin).

const FPS := 30
const MAX_W := 1280          # largeur maxi de la vidéo (au-delà : réduite)
const JPG_Q := 0.82
const MAX_QUEUE := 3         # images en attente d'encodage au-delà desquelles on saute

var recording := false
var main: Node

var _file: FileAccess
var _path := ""
var _t0 := 0
var _frames := 0             # images écrites dans le fichier (répétitions comprises)
var _w := 0
var _h := 0
var _idx := PackedByteArray()      # index AVI (16 octets par image)
var _movi_pos := 0
var _last_off := -1                # dernière image JPEG écrite (pour la répéter)
var _last_size := 0
var _pending := 0                  # relectures GPU en cours
# fil d'encodage
var _thread: Thread
var _mutex := Mutex.new()
var _sem := Semaphore.new()
var _queue: Array = []             # [Image brute, nombre d'images vidéo à écrire]
var _quit := false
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
		start()

func start() -> bool:
	if recording:
		return false
	var vs := get_viewport().get_texture().get_size()
	var k := minf(1.0, float(MAX_W) / maxf(vs.x, 1.0))
	_w = int(vs.x * k) & ~1
	_h = int(vs.y * k) & ~1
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
	_queue.clear()
	_quit = false
	_thread = Thread.new()
	_thread.start(_worker)
	_t0 = Time.get_ticks_usec()
	recording = true
	set_process(true)
	_toast("REC")
	return true

func stop() -> void:
	if not recording:
		return
	recording = false
	# on vide la file puis on ferme le fichier
	_mutex.lock()
	_quit = true
	_mutex.unlock()
	_sem.post()
	_thread.wait_to_finish()
	_thread = null
	# images dues jusqu'à l'arrêt mais pas encore écrites (relectures en vol, file sautée) :
	# on répète la dernière pour garder la durée réelle
	var due := int(float(Time.get_ticks_usec() - _t0) / 1e6 * FPS) + 1
	if _last_off >= 0 and due > _frames:
		_write_frame(PackedByteArray(), due - _frames)
	_finish_file()
	var secs := float(_frames) / FPS
	_toast("Vidéo enregistrée (%d s) : %s" % [roundi(secs), _path])
	print("VIDEO ", _path, " images=", _frames, " ", _w, "x", _h)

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
	_due = int(float(Time.get_ticks_usec() - _t0) / 1e6 * FPS) + 1
	if _due <= _queued:
		return
	_mutex.lock()
	var busy := _queue.size() + _pending >= MAX_QUEUE
	_mutex.unlock()
	if busy:
		return   # le fil d'encodage est en retard : l'image suivante comblera le trou
	var tex := get_viewport().get_texture()
	var rd := RenderingServer.get_rendering_device()
	var n := _due - _queued
	_queued = _due
	if rd != null:
		var rid := RenderingServer.texture_get_rd_texture(tex.get_rid())
		if rid.is_valid():
			var fmt := rd.texture_get_format(rid)
			var sz := Vector2i(fmt.width, fmt.height)
			_pending += 1
			rd.texture_get_data_async(rid, 0, _on_data.bind(sz, n))
			return
	# repli (rendu sans RenderingDevice) : relecture bloquante
	_push(tex.get_image(), n)

func _on_data(data: PackedByteArray, sz: Vector2i, n: int) -> void:
	_pending -= 1
	if not recording or data.size() < sz.x * sz.y * 4:
		return
	_push_raw(data, sz, n)

func _push_raw(data: PackedByteArray, sz: Vector2i, n: int) -> void:
	_mutex.lock()
	_queue.append([data, sz, n])
	_mutex.unlock()
	_sem.post()

func _push(img: Image, n: int) -> void:
	if img == null:
		return
	_mutex.lock()
	_queue.append([img, Vector2i.ZERO, n])
	_mutex.unlock()
	_sem.post()

# --- Encodage (fil à part) ----------------------------------------------------------

func _worker() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		var item = _queue.pop_front() if not _queue.is_empty() else null
		var done := _quit and _queue.is_empty()
		_mutex.unlock()
		if item != null:
			_encode(item)
		if done and item == null:
			return
		if done:
			# derniers éléments traités : on sort au prochain tour
			_sem.post()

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
	var jpg := img.save_jpg_to_buffer(JPG_Q)
	_write_frame(jpg, int(item[2]))

# --- Fichier AVI (MJPEG) ---------------------------------------------------------------

func _open_file() -> String:
	var nm := "windrush_%s.avi" % Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	var dirs: Array = []
	var mov := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if mov != "":
		dirs.append(mov.path_join("WINDRUSH"))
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
	_tag("LIST"); f.store_32(4 + 8 + 56 + 8 + 4 + 8 + 56 + 8 + 40); _tag("hdrl")
	_tag("avih"); f.store_32(56)
	@warning_ignore("integer_division")
	f.store_32(1000000 / FPS)   # µs par image
	f.store_32(0)               # débit maxi
	f.store_32(0)
	f.store_32(0x10)            # AVIF_HASINDEX
	f.store_32(0)               # 32 : nombre d'images (rempli plus tard)
	f.store_32(0)
	f.store_32(1)               # flux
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
	f.store_32(0)                    # 140 : longueur (rempli plus tard)
	f.store_32(0); f.store_32(0xFFFFFFFF); f.store_32(0)
	f.store_16(0); f.store_16(0); f.store_16(_w); f.store_16(_h)
	_tag("strf"); f.store_32(40)
	f.store_32(40); f.store_32(_w); f.store_32(_h)
	f.store_16(1); f.store_16(24)
	_tag("MJPG")
	f.store_32(_w * _h * 3)
	for i in 4:
		f.store_32(0)
	_tag("LIST"); f.store_32(0); _tag("movi")
	_movi_pos = f.get_position() - 4

func _write_frame(jpg: PackedByteArray, repeat: int) -> void:
	var f := _file
	if jpg.is_empty() and _last_off < 0:
		return
	for r in repeat:
		if r == 0 and not jpg.is_empty():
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

func _finish_file() -> void:
	var f := _file
	if f == null:
		return
	var movi_end := f.get_position()
	_tag("idx1")
	f.store_32(_idx.size())
	f.store_buffer(_idx)
	var end := f.get_position()
	f.seek(4); f.store_32(end - 8)
	f.seek(48); f.store_32(_frames)
	f.seek(140); f.store_32(_frames)
	f.seek(_movi_pos - 4); f.store_32(movi_end - _movi_pos)
	f.close()
	_file = null

# --- Indicateur ------------------------------------------------------------------------

func _toast(s: String) -> void:
	_msg = s
	_msg_t = 3.0 if s != "REC" else 1.2
	set_process(true)

func _draw() -> void:
	var s := UITheme.ui_scale(self)
	var fh := UITheme.font_hud()
	var vs := get_viewport_rect().size
	if recording:
		# petit carré rouge discret en haut à droite (il apparaît dans la vidéo)
		@warning_ignore("integer_division")
		var a := 0.55 + 0.45 * float(int(Time.get_ticks_msec() / 500) % 2)
		var r := Rect2(vs.x - 22.0 * s, 14.0 * s, 8.0 * s, 8.0 * s)
		draw_rect(r, Color(UITheme.CORAL, a))
	if _msg_t > 0.0 and _msg != "":
		var a2 := clampf(_msg_t / 0.4, 0.0, 1.0)
		var fs := roundi((30 if _msg == "REC" else 18) * s)
		draw_string(fh, Vector2(0, 56.0 * s), _msg, HORIZONTAL_ALIGNMENT_CENTER, vs.x, fs, Color(1, 1, 1, a2))
