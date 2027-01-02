extends Control
## Page Trailer du mode F8 : le film entier, scène par scène, calé sur la musique.
##  - data/trailer_film.json : scènes, coupes de la musique, bruitages, mix, image. Une scène = {id, nom, acte, temps (durée en temps de
##    la musique), plan (dictionnaire C de trailer_mode.gd), note}. Un id d'action, de caméra, de lieu, de rythme ou de lumière absent du
##    catalogue donne un écran noir qui dit ce qui manque, et s'allume dès qu'il existe ;
##  - les changements du joueur vont dans user://trailer_film.json : une scène qu'il n'a pas touchée suit le fichier du jeu ;
##  - tous les onglets de trailer_mode.gd règlent la scène choisie ;
##  - aperçu : chaque scène est gardée (toutes ses images, puis un passage pour le son), le film se lit alors sans pause et sort en MP4
##    avec la musique et les bruitages dans Vidéos/WINDCHASERS ;
##  - RENDRE TOUT : scènes en 4K, puis film assemblé. Seules les scènes changées sont refaites.
## Script sans class_name : préchargé par trailer_mode.gd.

const Shots := preload("res://scripts/player/trailer_shots.gd")
const Mix := preload("res://scripts/player/trailer_mix.gd")
const RecMp4 := preload("res://scripts/player/rec_mp4.gd")
const DEF := "res://data/trailer_film.json"
const PATH := "user://trailer_film.json"
const RENDU := "user://trailer_rendu.json"
const CACHE := "user://trailer_apercu"
const VIGN := "res://data/trailer_vignettes/"
const AP := Vector2i(1280, 720)      # images de l'aperçu
const AP_FPS := 30.0
const BAS := 250.0                  # hauteur de la timeline
const PAS := 0.5                    # les durées vont de demi-temps en demi-temps
const FIXE := {"tremble": true, "fond": true, "autres": 0, "sport": "windsurf"}
const ACTES := {"HOOK": Color(0.86, 0.3, 0.28), "CHILL": Color(0.35, 0.66, 0.86), "COURSE": Color(0.95, 0.68, 0.2), "POURSUITES": Color(0.38, 0.75, 0.45),
		"STORM": Color(0.55, 0.45, 0.85), "SILENCE": Color(0.75, 0.78, 0.82), "FIN": Color(0.95, 0.5, 0.3)}

var tr_: Control
var main: Node
var film := {}
var orig := {}              # id -> scène livrée avec le jeu
var on := false
var sel := 0
var joue := false
var cache_on := false
var rend := false
var _seule := false         # une prise, pas le film entier
var _libre := {}            # plan réglé hors du film
var _hist: Array = []
var _sale := false          # à enregistrer
var _rendu := {}            # id -> {h, out, wav}

# --- lecture
var _jt := 0.0
var _ji := 0
var _fin_i := 0
var _last_us := 0
var _saut := false          # changement de scène en cours
var _bande: AudioStreamPlayer
var _bande_h := ""
var _fil: Thread
var _fil_fini := Callable()
var _son: AudioStreamPlayer
var _cache_f := -1
var _cache_d := ""
var _mu_mute := false
# --- aperçu
var capte := false
var _capt: Array = []
var _capt_n := 0
var _capt_son := false      # deuxième passage : le son, en temps réel
var _slot := -1
var _scr_dessine := 0.0
var _sv: SubViewport
var _wav: AudioEffectRecord
var _ecrit: Array = []
var _video := ""            # dernier MP4 de l'aperçu
var _video_pid := 0         # son assemblage ; -1 = le son se mélange
# --- page
var _ui: Control
var _piste: Piste
var _temps: Label
var _gel: TextureRect
var _vue_c: TextureRect
var _noir: ColorRect
var _noir_l: Label
var _bords: Bords
var _prise: Control
var _etat: Label
var _vign := {}
var sans_3d := false        # banc : la page sans dessiner la 3D
var souris := "cadre"       # ce que la souris déplace : "cadre" ou "perso"
var _drag := {}
var _n_riders := 0          # riders listés par la page

# --- Données ----------------------------------------------------------------------------------------

static func norme(x: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(x))

static func empreinte(s: Dictionary) -> String:
	var c: Dictionary = norme(s)
	c.erase("o")
	return JSON.stringify(c, "", true).md5_text()

func charge() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEF)) if FileAccess.file_exists(DEF) else null
	film = d if d is Dictionary else {"bpm": 128.0, "scenes": [], "musique": [], "sons": [], "mix": {}, "image": {}}
	for s: Dictionary in film.scenes:
		orig[s.id] = s.duplicate(true)
		s["o"] = empreinte(s)
	film.mix.merge({"musique": 0.0, "sons": 0.0, "jeu": -4.0, "punch": 0.45})
	_reprend()
	var r = JSON.parse_string(FileAccess.get_file_as_string(RENDU)) if FileAccess.file_exists(RENDU) else null
	if r is Dictionary:
		_rendu = r

## Remet par-dessus le film livré ce que le joueur a changé.
func _reprend() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var u = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not u is Dictionary or not u.get("scenes") is Array or (u.scenes as Array).is_empty():
		return
	var neuf := {}
	for s: Dictionary in film.scenes:
		neuf[s.id] = s
	var l := []
	var vus := {}
	for s in u.scenes:
		if not s is Dictionary or not s.get("plan") is Dictionary:
			continue
		vus[s.id] = true
		if s.plan.get("son") is Dictionary and (s.plan.son as Dictionary).is_empty():
			s.plan.erase("son")      # écrit par la page du 2 janvier : pas une retouche
		if empreinte(s) == str(s.get("o", "")):
			if neuf.has(s.id):
				l.append(neuf[s.id])      # pas touchée : la version du jeu
		else:
			if neuf.has(s.id):
				_met_a_jour(s, neuf[s.id])
			l.append(s)
	# scènes ajoutées par une mise à jour : après celle qui les précède dans le film livré
	var connus: Array = u.get("connus", [])
	for i in film.scenes.size():
		var s: Dictionary = film.scenes[i]
		if vus.has(s.id) or connus.has(s.id):
			continue
		var at := l.size()
		if i > 0:
			for j in l.size():
				if l[j].id == film.scenes[i - 1].id:
					at = j + 1
		l.insert(mini(at, l.size()), s)
	if not l.is_empty():
		film.scenes = l
	for k in ["mix", "image"]:
		if u.get(k) is Dictionary:
			film[k].merge(u[k], true)
	if u.get("sons") is Array and bool(u.get("sons_mod", false)):
		film.sons = u.sons
		film["sons_mod"] = true

## Scène retouchée par le joueur et changée depuis dans le jeu : ses valeurs restent, le reste prend la nouvelle version.
## film.avant garde les versions livrées plus tôt des scènes changées, pour savoir ce qui vient de lui.
func _met_a_jour(s: Dictionary, n: Dictionary) -> void:
	for v: Dictionary in film.get("avant", []):
		if v.id == s.id and empreinte(v) == str(s.get("o", "")):
			s.plan = _trois(norme(v.plan), norme(s.plan), norme(n.plan))
			if JSON.stringify(norme(s.temps)) == JSON.stringify(norme(v.temps)):
				s.temps = n.temps
			s["o"] = str(n.o)
			return

## a : ancienne version livrée ; lui : la sienne ; n : la nouvelle.
static func _trois(a: Dictionary, lui: Dictionary, n: Dictionary) -> Dictionary:
	var out := {}
	for k in n.merged(lui):
		var x = a.get(k)
		var y = lui.get(k)
		var z = n.get(k)
		if y is Dictionary and z is Dictionary:
			out[k] = _trois(x if x is Dictionary else {}, y, z)
			continue
		var r = z if JSON.stringify(x, "", true) == JSON.stringify(y, "", true) else y
		if r != null:
			out[k] = r
	return out

func _garde() -> void:
	_sale = false
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"scenes": film.scenes, "connus": orig.keys(), "mix": film.mix, "image": film.image, "sons": film.sons,
				"sons_mod": film.get("sons_mod", false)}, "\t"))

func _retiens() -> void:
	_hist.append(JSON.stringify({"scenes": film.scenes, "sons": film.sons, "sel": sel}))
	if _hist.size() > 60:
		_hist.pop_front()

func annule() -> void:
	if _hist.is_empty():
		tr_._msg("Rien à annuler")
		return
	var d: Dictionary = JSON.parse_string(_hist.pop_back())
	film.scenes = d.scenes
	film.sons = d.sons
	_sale = true
	choisit(int(d.sel), false)

func bps() -> float:
	return 60.0 / float(film.bpm)

func temps_avant(i: int) -> float:
	var t := 0.0
	for j in mini(i, film.scenes.size()):
		t += float(film.scenes[j].temps)
	return t

func debut(i: int) -> float:
	return roundf(temps_avant(i) * bps() * fps()) / fps()

func fps() -> float:
	return float(tr_.X.fps)

func images(i: int) -> int:
	return maxi(roundi((debut(i + 1) - debut(i)) * fps()), 1)

func scene(i := -1) -> Dictionary:
	return film.scenes[sel if i < 0 else i]

func modifiee(s: Dictionary) -> bool:
	return empreinte(s) != str(s.get("o", ""))

## Le plan complet d'une scène, prêt pour trailer_mode.gd.
func complet(i: int) -> Dictionary:
	var s := scene(i)
	var c: Dictionary = tr_.NEUTRE.duplicate(true)
	c.merge(FIXE, true)
	c["looks"] = {}
	c.merge((s.plan as Dictionary).duplicate(true), true)
	c.autres = int(c.autres)
	if c.has("look"):
		if (c.looks as Dictionary).is_empty():
			c.looks = {c.sport: _look(str(c.look), str(c.sport))}
	else:
		c["look"] = ""
	for k in c.looks:
		c.looks[k] = tr_.Style.tidy(c.looks[k])
	c["nom"] = s.nom
	var cp: Dictionary = c.coupe
	if not cp.has("r"):
		cp.merge({"r": "ap", "s": -0.5 * images(i) / fps()})
	cp["d"] = images(i) / fps()
	c["_s"] = s.id
	return c

## « local » : style tout fait ; « hasard:12 » : tenue et matériel tirés au sort, toujours les mêmes pour ce numéro.
func _look(l: String, sport: String) -> Dictionary:
	if l.begins_with("hasard:"):
		return tr_.Style.au_hasard(sport, int(l.substr(7)))
	var p: Dictionary = film.get("looks", {}).get(l, tr_._prets.get(l, tr_.styles.get(l, {})))
	return p.duplicate(true)

## Range les réglages en cours dans la scène choisie, seulement ce qui n'est pas neutre.
func note(c: Dictionary) -> void:
	if joue or capte or rend or str(c.get("_s", "")) != str(scene().id):
		return
	var s := scene()
	var p := {}
	for k in c:
		if k in ["nom", "_s", "_n", "_id", "_h"]:
			continue
		var n: Variant = tr_.NEUTRE.get(k, FIXE.get(k))
		if k in ["looks", "look"] or (n != null and JSON.stringify(norme(n)) == JSON.stringify(norme(c[k]))) or (n == null and (c[k] == null or (c[k] is Dictionary and c[k].is_empty()))):
			continue
		p[k] = norme(c[k])
	if p.has("coupe"):
		p.coupe.erase("d")
	var lk: Dictionary = c.looks.get(c.sport, {})
	var l0 := str(c.get("look", ""))
	if l0 != "" and JSON.stringify(norme(_tidy(_look(l0, c.sport)))) == JSON.stringify(norme(lk)):
		p["look"] = l0
	elif not lk.is_empty():
		p["looks"] = {c.sport: norme(lk)}
	if JSON.stringify(p, "", true) == JSON.stringify(norme(s.plan), "", true):
		return
	_retiens()
	s.plan = p
	_sale = true

func _tidy(l: Dictionary) -> Dictionary:
	return tr_.Style.tidy(l)

func libre() -> Dictionary:
	return _libre if on else tr_.C

## Ce que le catalogue n'a pas encore pour ce plan.
func manque(c: Dictionary) -> Array:
	var out := []
	for e in [["act", Shots.ACTIONS, "action"], ["cam", Shots.CAMERAS, "caméra"], ["lieu", Shots.LIEUX, "lieu"], ["lum", Shots.LUMIERES, "lumière"], ["ryt", Shots.RYTHMES, "rythme"]]:
		if str(Shots.by(e[1], str(c.get(e[0], ""))).id) != str(c.get(e[0], "")):
			out.append("%s « %s »" % [e[2], c.get(e[0], "")])
	return out

# --- Ouvrir, fermer -------------------------------------------------------------------------------------

func ouvre() -> void:
	if on or film.scenes.is_empty():
		tr_.play()
		return
	on = true
	_libre = tr_.C.duplicate(true)
	_bus()
	_construit()
	set_process(true)
	sel = clampi(int(tr_.X.get("scene", 0)), 0, film.scenes.size() - 1)
	tr_.tab = "film"
	tr_._onglets()
	choisit(sel, false)
	_mixe(Callable())

func ferme() -> void:
	if not on:
		return
	note(tr_.C)
	stoppe()
	if _sale:
		_garde()
	on = false
	if _fil != null:
		_fil.wait_to_finish()
		_fil = null
	tr_.C = _libre
	var mu := AudioServer.get_bus_index("Musique")
	if mu != -1:
		AudioServer.set_bus_mute(mu, _mu_mute)
	var b := AudioServer.get_bus_index("Trailer")
	if b != -1:
		_bande.stop()
		_son.stop()
		AudioServer.remove_bus(b)
	for c in get_children():
		c.queue_free()
	_ui = null
	tr_._cadre_off()
	tr_._grade({})
	set_process(false)

func _bus() -> void:
	var mu := AudioServer.get_bus_index("Musique")
	_mu_mute = mu != -1 and AudioServer.is_bus_mute(mu)
	if mu != -1:
		AudioServer.set_bus_mute(mu, true)
	if AudioServer.get_bus_index("Trailer") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Trailer")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_bande = AudioStreamPlayer.new()
	_bande.bus = "Trailer"
	add_child(_bande)
	_son = AudioStreamPlayer.new()
	_son.bus = "Trailer"
	add_child(_son)

## Choisit une scène et la joue en boucle.
func choisit(i: int, range_avant := true) -> void:
	if range_avant:
		note(tr_.C)
	if joue:
		stoppe(false)
	sel = clampi(i, 0, film.scenes.size() - 1)
	tr_.X["scene"] = sel
	tr_._pause = false
	tr_._suite = []
	tr_.C = complet(sel)
	tr_._fill.call_deferred()
	_gele()
	tr_.play(true)
	_piste.montre(sel)

# --- Écran ------------------------------------------------------------------------------------------------

func plein() -> bool:
	return joue or capte or (tr_._root != null and not tr_._root.visible)

## Cadre 16:9 (ou 9:16) du film dans la fenêtre.
func cadre() -> Rect2:
	var v := get_viewport_rect().size
	var s: float = tr_._s
	var z := Rect2(Vector2.ZERO, v - Vector2(0.0, 30.0 * s)) if plein() else Rect2(tr_.PANEL_W * s, 0.0, v.x - tr_.PANEL_W * s, v.y - BAS * s).grow(-10.0 * s)
	var a := 9.0 / 16.0 if tr_.X.fmt == "9:16" else 16.0 / 9.0
	var t := Vector2(minf(z.size.x, z.size.y * a), 0.0)
	t.y = t.x / a
	return Rect2((z.get_center() - t * 0.5).round(), t.round())

## Garde la dernière image à l'écran pendant qu'une scène se prépare.
func _gele() -> void:
	if _gel == null or DisplayServer.get_name() == "headless":
		return
	if not cache_on and not _gel.visible:
		var im := get_viewport().get_texture().get_image()
		if im != null and not im.is_empty():
			_gel.texture = ImageTexture.create_from_image(im)
	_gel.visible = _gel.texture != null

func gele() -> bool:
	return on

func reste() -> float:
	return 0.25 if on and not rend else float(tr_.PRE_SEEN)

func scene_prete(c: Dictionary) -> void:
	if _noir == null:
		return
	var m := manque(c)
	var n := str(c.get("note", ""))
	_noir.visible = not m.is_empty() or bool(c.get("noir", false))
	if _noir.visible:
		_noir_l.text = "" if bool(c.get("noir", false)) and m.is_empty() else "%s\n\nÀ FAIRE : %s%s" % [str(c.get("nom", "")).to_upper(), ", ".join(m), "\n" + n if n != "" else ""]
	_pose_noir()

func _pose_noir() -> void:
	var r := Rect2(Vector2.ZERO, get_viewport_rect().size) if rend else cadre()
	_noir.position = r.position
	_noir.size = r.size
	_noir_l.add_theme_font_size_override("font_size", roundi(r.size.y * 0.035))

# --- Lecture du film ----------------------------------------------------------------------------------------

## Lit les scènes de i à j (exclue).
func lire(i := 0, j := -1) -> void:
	if rend or capte or film.scenes.is_empty():
		return
	note(tr_.C)
	stoppe(false)
	if _bande.stream == null or _bande_h != _mix_h():
		tr_._msg("Le son du film se prépare, quelques secondes")
		_mixe(lire.bind(i, j))
		return
	_fin_i = film.scenes.size() if j < 0 else mini(j, film.scenes.size())
	_ji = i - 1
	_jt = debut(i)
	joue = true
	tr_._pause = false
	_page(false)
	_suivante()

func _suivante() -> void:
	_saut = false
	if not joue:
		return
	_ji += 1
	if _ji >= _fin_i:
		stoppe()
		return
	_jt = debut(_ji)
	var d := dossier(_ji)
	if FileAccess.file_exists(d + "/ok"):
		cache_on = true
		_cache_d = d
		_cache_f = -1
		_last_us = Time.get_ticks_usec()
		get_viewport().disable_3d = true
		Engine.time_scale = 1.0
		_noir.visible = false
		_sons_jeu(false)
		_vue_c.visible = true
		_cache_tick()
		_gel.visible = false
		var w := AudioStreamWAV.load_from_file(d + "/son.wav") if FileAccess.file_exists(d + "/son.wav") else null
		_son.stream = w
		if w != null:
			_son.volume_db = float(film.mix.jeu) + float(scene(_ji).plan.get("son", {}).get("jeu", 0.0))
			_son.play()
		_bande_la()
		return
	# en direct : la musique attend que la scène soit prête
	_bande.stream_paused = true
	_son.stop()
	_gele_cache()
	cache_on = false
	get_viewport().disable_3d = sans_3d
	_sons_jeu(true)
	tr_.C = complet(_ji)
	tr_.lance(tr_.C)

func _gele_cache() -> void:
	if cache_on:
		_gel.visible = false      # la dernière image de l'aperçu reste affichée par _vue_c
	else:
		_gele()

func _bande_la() -> void:
	if not _bande.playing:
		_bande.play(_jt)
	_bande.stream_paused = false
	if absf(_bande.get_playback_position() - _jt) > 0.05:
		_bande.seek(_jt)

## Les sons du jeu se taisent pendant une scène lue depuis l'aperçu.
func _sons_jeu(oui: bool) -> void:
	for b in ["Ambiance", "Effets"]:
		var i := AudioServer.get_bus_index(b)
		if i != -1:
			if not has_meta(b):
				set_meta(b, AudioServer.is_bus_mute(i))
			AudioServer.set_bus_mute(i, bool(get_meta(b)) if oui else true)

## Trailer_mode : la scène commence à l'écran.
func scene_part() -> void:
	if not on:
		return
	_gel.visible = false
	_vue_c.visible = false
	if joue:
		_bande_la()
	elif capte:
		_capte_part()

## Temps de la scène en cours, celui de la musique.
func avance(reel: float) -> float:
	_jt += reel
	_cale()
	return _jt - debut(_ji)

func _cale() -> void:
	if _bande.playing and not _bande.stream_paused:
		var e := _bande.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() - _jt
		if absf(e) > 0.12:
			_bande.seek(_jt)
		else:
			_jt += e * 0.1

func scene_finie() -> void:
	if _saut:
		return
	_saut = true
	if joue:
		_suivante.call_deferred()
	elif capte:
		_capte_fin.call_deferred()
	else:
		(func() -> void:
			_saut = false
			if on and not joue and not capte and tr_.phase == "vue":
				_gele()
				tr_.relance()).call_deferred()

## Échap ou STOP. Vrai si quelque chose s'est arrêté.
func stoppe(rejoue := true) -> bool:
	if capte:
		_capte_arret()
		return true
	if not joue:
		return false
	joue = false
	cache_on = false
	_saut = false
	_bande.stop()
	_son.stop()
	_vue_c.visible = false
	get_viewport().disable_3d = sans_3d
	_sons_jeu(true)
	_page(true)
	if rejoue:
		sel = clampi(_ji, 0, film.scenes.size() - 1)
		tr_.C = complet(sel)
		tr_._fill()
		_piste.montre(sel)
		tr_.play(true)
	return true

func _page(oui: bool) -> void:
	_ui.visible = oui and tr_._panel_on
	tr_._root.visible = oui and tr_._panel_on
	_prise.visible = _ui.visible
	_etat.visible = not oui

func _cache_tick() -> void:
	var f := int((_jt - debut(_ji)) * AP_FPS)
	if f == _cache_f:
		return
	var p := "%s/%04d.jpg" % [_cache_d, f]
	while f > 0 and not FileAccess.file_exists(p):
		f -= 1      # image sautée pendant la prise : on garde la précédente
		p = "%s/%04d.jpg" % [_cache_d, f]
	if f == _cache_f:
		return
	_cache_f = f
	var im := Image.new()
	if im.load_jpg_from_buffer(FileAccess.get_file_as_bytes(p)) == OK:
		if _vue_c.texture is ImageTexture and _vue_c.texture.get_size() == Vector2(im.get_size()):
			(_vue_c.texture as ImageTexture).update(im)
		else:
			_vue_c.texture = ImageTexture.create_from_image(im)

func _process(_d: float) -> void:
	if not on:
		return
	if cache_on and joue:
		var now := Time.get_ticks_usec()
		_jt += minf(float(now - _last_us) / 1e6, 0.25)
		_last_us = now
		_cale()
		if _jt >= debut(_ji + 1) - 0.002:
			_suivante()
		else:
			_cache_tick()
	if _fil != null and not _fil.is_alive():
		var w: AudioStreamWAV = _fil.wait_to_finish()
		_fil = null
		_bande.stream = w
		var cb := _fil_fini
		_fil_fini = Callable()
		if _bande_h != _mix_h():
			_mixe(cb)
		elif cb.is_valid():
			cb.call()
	_ecrit = _ecrit.filter(func(id): return not WorkerThreadPool.is_task_completed(id) or WorkerThreadPool.wait_for_task_completion(id) != OK)
	if _ui == null:
		return
	if _etat.visible:
		_etat.text = ("%s / %s   %s   Échap : arrêter" % [_mmss(_jt), _mmss(debut(film.scenes.size())), scene(mini(_ji, film.scenes.size() - 1)).nom]) if joue \
				else ("Aperçu %d / %d   %s   Échap : arrêter" % [_capt_n - _capt.size(), _capt_n, scene().nom] if capte else "")
	if _ui.visible:
		if Engine.get_process_frames() % 20 == 0:
			note(tr_.C)
			if _sale and not _drag.has("b"):
				_garde()
		_piste.queue_redraw()
		_temps.text = "%s  sur  %s" % [_mmss(debut(sel) + clampf(tr_._scr, 0.0, 99.0)), _mmss(debut(film.scenes.size()))]
	_bords.visible = tr_.phase != "film" and not rend
	_bords.queue_redraw()
	var r := cadre()
	_vue_c.position = r.position
	_vue_c.size = r.size
	_prise.position = r.position
	_prise.size = r.size
	if _noir.visible:
		_pose_noir()

static func _mmss(t: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d.%d" % [int(t) / 60, int(t) % 60, int(t * 10.0) % 10]

func touche(k: int) -> bool:
	match k:
		KEY_SPACE:
			if not stoppe():
				lire(sel)
		KEY_P: pause()
		KEY_LEFT: choisit(sel - 1)
		KEY_RIGHT: choisit(sel + 1)
		KEY_Z, KEY_W:
			if not Input.is_key_pressed(KEY_CTRL):
				return false
			annule()
		_: return false
	return true

func pause() -> void:
	if joue or capte:
		return
	tr_._pause = not tr_._pause
	tr_._fill()

## Va à un instant de la scène (s) et s'y arrête : la scène est rejouée sans image jusque-là.
func va_a(s: float) -> void:
	tr_._pause = false
	_gele()
	tr_.lance(tr_.C, s)

## Trailer_mode : la scène est calculée, elle va se montrer (arret : figée sur un instant).
func chargee(arret: bool) -> void:
	if arret:
		_gel.visible = false
		_saut = false
	if on and tr_.tab == "scene" and not joue and not capte and not rend and _n_riders != tr_.actors.size():
		tr_._fill.call_deferred()      # la page liste les riders de la scène

# --- Son ------------------------------------------------------------------------------------------------------

func _mix_h() -> String:
	return JSON.stringify([film.bpm, film.musique, film.sons, film.mix.musique, film.mix.sons, film.mix.punch, temps_avant(film.scenes.size())]).md5_text()

## jeu : scène -> son du jeu enregistré ; vide, seulement la musique et les bruitages.
func _mix_d(jeu := Callable()) -> Dictionary:
	var d := {"duree": debut(film.scenes.size()), "bps": bps(), "musique": film.musique.duplicate(true), "sons": film.sons.duplicate(true),
			"mix": film.mix.duplicate(), "stream": load(Mix.MUS), "fichiers": {}, "scenes": []}
	for s in film.sons:
		if not d.fichiers.has(s.f):
			d.fichiers[s.f] = Mix.son(str(s.f))
	if jeu.is_valid():
		for i in film.scenes.size():
			var wav := str(jeu.call(i))
			if FileAccess.file_exists(wav) and manque(complet(i)).is_empty():
				d.scenes.append({"t": debut(i), "d": images(i) / fps(), "wav": wav, "db": float(scene(i).plan.get("son", {}).get("jeu", 0.0))})
	return d

## Musique et bruitages, dans un fil à part.
func _mixe(cb: Callable) -> void:
	if cb.is_valid():
		_fil_fini = cb
	if _fil != null:
		return
	_bande_h = _mix_h()
	_fil = Thread.new()
	_fil.start(Mix.film.bind(_mix_d()))

# --- Aperçu : chaque scène jouée une fois, images et son gardés -------------------------------------------------

## Dossier de l'aperçu d'une scène : il change dès qu'un réglage change.
func dossier(i: int) -> String:
	return "%s/%s" % [CACHE, JSON.stringify([2, norme(scene(i).plan), images(i), fps(), tr_.X.fmt, film.image, manque(complet(i))], "", true).md5_text()]

func a_preparer() -> Array:
	return range(film.scenes.size()).filter(func(i: int) -> bool: return not FileAccess.file_exists(dossier(i) + "/ok"))

func prepare_apercu() -> void:
	note(tr_.C)
	stoppe(false)
	_capt = a_preparer()
	if _capt.is_empty():
		film_apercu()
		return
	_menage()
	_capt_n = _capt.size()
	capte = true
	tr_._pause = false
	_sv = SubViewport.new()
	_sv.size = Vector2i(AP.y, AP.x) if tr_.X.fmt == "9:16" else AP
	_sv.disable_3d = true
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sv)
	_page(false)
	var r := cadre()
	var k := float(_sv.size.x) / r.size.x
	var im := TextureRect.new()
	im.texture = get_viewport().get_texture()
	im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	im.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	im.size = get_viewport_rect().size * k
	im.position = -r.position * k
	_sv.add_child(im)
	RenderingServer.frame_post_draw.connect(_capte_image)
	_capte_suivante()

## Efface les aperçus qui ne servent plus à aucune scène.
func _menage() -> void:
	var garde := {}
	for i in film.scenes.size():
		garde[dossier(i).get_file()] = true
	for d in DirAccess.get_directories_at(CACHE) if DirAccess.dir_exists_absolute(CACHE) else PackedStringArray():
		if not garde.has(d) and d.length() == 32:
			for f in DirAccess.get_files_at(CACHE + "/" + d):
				DirAccess.remove_absolute(CACHE + "/" + d + "/" + f)
			DirAccess.remove_absolute(CACHE + "/" + d)

func _capte_suivante() -> void:
	if _capt.is_empty():
		_capte_arret()
		return
	sel = int(_capt.pop_front())
	_gele()
	tr_.C = complet(sel)
	_capt_son = false
	get_viewport().disable_3d = sans_3d
	_sons_jeu(false)
	tr_.lance(tr_.C)

func _capte_part() -> void:
	if not _capt_son:
		_cache_d = dossier(sel)
		DirAccess.make_dir_recursive_absolute(_cache_d)
		_slot = -1
		_scr_dessine = -1.0
		return
	_ji = sel
	_cache_f = -1
	_vue_c.visible = true
	_wav = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _wav)
	_wav.set_recording_active(true)

## Temps suivant de la prise : image par image d'abord (aucune n'est sautée, même si le PC est lent), en temps réel pour le son.
func pas_capte(avant: float, reel: float) -> float:
	if not _capt_son:
		return float(roundi(avant * AP_FPS) + 1) / AP_FPS
	_jt = debut(sel) + avant + reel
	_cache_tick()
	return avant + reel

func _capte_image() -> void:
	if not capte or _capt_son or tr_.phase != "vue":
		return
	var s := _scr_dessine      # l'image relue est celle d'avant
	_scr_dessine = tr_._scr
	var f := roundi(s * AP_FPS)
	if s < 0.0 or f == _slot or f >= ceili(images(sel) / fps() * AP_FPS):
		return
	_slot = f
	var im := _sv.get_texture().get_image()
	var p := "%s/%04d.jpg" % [_cache_d, f if f > 0 else 0]
	_ecrit.append(WorkerThreadPool.add_task(func() -> void:
		im.convert(Image.FORMAT_RGB8)
		im.save_jpg(p, 0.88)))

func _capte_fin() -> void:
	if not capte:
		_saut = false
		return
	if not _capt_son:
		await RenderingServer.frame_post_draw      # la dernière image se relit un dessin plus tard
		_saut = false
		if not capte:
			return
		for id in _ecrit:
			WorkerThreadPool.wait_for_task_completion(id)
		_ecrit.clear()
		_capt_son = true
		get_viewport().disable_3d = true
		_sons_jeu(true)
		tr_.relance()
		return
	_saut = false
	_wav.set_recording_active(false)
	var w := _wav.get_recording()
	if w != null:
		w.save_to_wav(_cache_d + "/son.wav")
	_wav_off()
	if FileAccess.file_exists(_cache_d + "/0000.jpg"):
		FileAccess.open(_cache_d + "/ok", FileAccess.WRITE).store_string(str(scene().nom))
		_vign.erase(scene().id)
	_capte_suivante()

func _wav_off() -> void:
	for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, i) == _wav:
			AudioServer.remove_bus_effect(0, i)
	_wav = null

func _capte_arret() -> void:
	var fini := _capt.is_empty()
	capte = false
	_saut = false
	_capt.clear()
	if _wav != null:
		_wav_off()
	if RenderingServer.frame_post_draw.is_connected(_capte_image):
		RenderingServer.frame_post_draw.disconnect(_capte_image)
	if _sv != null:
		_sv.queue_free()
		_sv = null
	_vue_c.visible = false
	get_viewport().disable_3d = sans_3d
	_sons_jeu(true)
	_page(true)
	if not fini:
		tr_._msg("Aperçu arrêté, les scènes déjà faites sont gardées")
	if fini:
		film_apercu()
		lire(0)
	else:
		choisit(sel, false)

## Dossier des vidéos du jeu.
static func dossier_videos() -> String:
	var mov := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	var d := mov.path_join("WINDCHASERS") if mov != "" else ""
	if d == "" or (DirAccess.make_dir_recursive_absolute(d) != OK and not DirAccess.dir_exists_absolute(d)):
		d = ProjectSettings.globalize_path("user://videos")
		DirAccess.make_dir_recursive_absolute(d)
	return d

func ouvre_dossier() -> void:
	if _video != "" and FileAccess.file_exists(_video):
		OS.shell_show_in_file_manager(_video)
	else:
		OS.shell_open(dossier_videos())

## L'aperçu en un fichier MP4 : les images gardées, la musique, les bruitages et le son du jeu.
func film_apercu() -> void:
	if not a_preparer().is_empty():
		return
	if _video_pid != 0:
		tr_._msg("La vidéo est déjà en cours d'assemblage")
		return
	_video_pid = -1
	var base := dossier_videos().path_join("WINDCHASERS_APERCU_%s" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_"))
	tr_._msg("La vidéo de l'aperçu s'assemble, une minute environ")
	# chaque image du film reprend celle de sa scène au même instant : la musique reste calée même si une scène a un nombre impair d'images
	var f := FileAccess.open(base + ".txt", FileAccess.WRITE)
	var n := roundi(debut(film.scenes.size()) * AP_FPS)
	var i := 0
	var wavs := {}
	for g in n:
		var t := (float(g) + 0.01) / AP_FPS
		while i + 1 < film.scenes.size() and t >= debut(i + 1):
			i += 1
		var d := ProjectSettings.globalize_path(dossier(i)) if not wavs.has(i) else str(wavs[i])
		wavs[i] = d
		var k := int((t - debut(i)) * AP_FPS)
		while k > 0 and not FileAccess.file_exists("%s/%04d.jpg" % [d, k]):
			k -= 1
		f.store_line("file '%s/%04d.jpg'\nduration %.6f" % [d.replace("'", "'\\''"), k, 1.0 / AP_FPS])
	f.close()
	var th := Thread.new()
	th.start(Mix.film.bind(_mix_d(func(j: int) -> String: return str(wavs.get(j, "")) + "/son.wav")))
	while th.is_alive():
		await get_tree().create_timer(0.2, true, false, true).timeout
	var w: AudioStreamWAV = th.wait_to_finish()
	w.save_to_wav(base + ".wav")
	var args := args_apercu(base)
	if OS.get_name() == "Windows":
		_video_pid = OS.create_process("powershell.exe", ["-NoProfile", "-WindowStyle", "Hidden", "-Command", script_colle(args, [base + ".txt", base + ".wav"])])
	else:
		_video_pid = OS.create_process("ffmpeg", args)
	while _video_pid > 0 and OS.is_process_running(_video_pid):
		await get_tree().create_timer(0.5, true, false, true).timeout
	_video_pid = 0
	if FileAccess.file_exists(base + ".mp4") and not FileAccess.file_exists(base + ".txt") or OS.get_name() != "Windows":
		_video = base + ".mp4"
		tr_._msg("Vidéo prête : Vidéos/WINDCHASERS/%s" % _video.get_file())
	else:
		tr_._msg("La vidéo n'a pas pu être assemblée : ffmpeg est introuvable ou a échoué")

static func args_apercu(base: String) -> PackedStringArray:
	return PackedStringArray(["-nostdin", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", base + ".txt", "-i", base + ".wav", "-map", "0:v", "-map", "1:a",
			"-r", "30"]) + RecMp4.FILTER.split(" ") + PackedStringArray(["-c:v", "libx264", "-preset", "veryfast", "-crf", "17", "-c:a", "aac", "-b:a", "256k", "-shortest",
			"-movflags", "+faststart", base + ".mp4"])

# --- Rendre tout ----------------------------------------------------------------------------------------------------

func _rendu_h(i: int) -> String:
	var x: Dictionary = tr_.X
	return JSON.stringify([norme(scene(i).plan), images(i), int(x.fps), x.res, x.fmt, int(x.lisse), x.fin, x.qmax, film.image, manque(complet(i))], "", true).md5_text()

func rendue(i: int) -> bool:
	var r: Dictionary = _rendu.get(scene(i).id, {})
	return str(r.get("h", "")) == _rendu_h(i) and FileAccess.file_exists(str(r.get("out", "")))

func a_rendre() -> Array:
	return range(film.scenes.size()).filter(func(i: int) -> bool: return not rendue(i))

## Boutons FILMER du mode : la page disparaît de l'image. La scène en cours passe par le même rendu que le film entier.
func filme(l: Array) -> void:
	if rend or joue or capte or l.is_empty():
		return
	if l.size() == 1 and str(l[0].get("_s", "")) == str(scene().id):
		_seule = true
		rendre([sel])
		_seule = rend
		return
	note(tr_.C)
	_seule = true
	_ecran_film()
	tr_.film(l)

func _ecran_film() -> void:
	rend = true
	tr_._pause = false
	set_meta("son", tr_.X.son)
	_gel.visible = false
	_vue_c.visible = false
	_noir.visible = false
	_ui.visible = false
	_prise.visible = false
	_bords.visible = false
	_etat.visible = false
	tr_._cadre_off()

func rendre(quoi: Array) -> void:
	if rend or joue or capte:
		return
	note(tr_.C)
	_garde()
	if quoi.is_empty():
		assemble()
		return
	var faut := place_utile(quoi)
	var libre := place_libre()
	if libre > 0.0 and libre < faut:
		tr_._msg("Pas assez de place sur le disque : il faut %d Go, il en reste %d. Libère de la place puis relance." % [ceili(faut), floori(libre)])
		return
	var l := []
	for i: int in quoi:
		var c := complet(i)
		c["_n"] = images(i)
		c["_id"] = scene(i).id
		c["_h"] = _rendu_h(i)
		l.append(c)
	_ecran_film()
	tr_.X.son = true
	tr_.film(l)

## Go libres sur le disque des vidéos (0 = inconnu).
func place_libre() -> float:
	var rep := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if rep == "" or not DirAccess.dir_exists_absolute(rep):
		rep = OS.get_user_data_dir()
	var d := DirAccess.open(rep)
	return float(d.get_space_left()) / 1e9 if d != null else 0.0

## Go nécessaires : deux AVI de la plus longue scène (l'un part quand sa copie MP4 est vérifiée), toutes les copies, le film
## assemblé, et 3 Go pour que Windows respire. Mesuré en 4K : 5,5 Mo par image en AVI, 0,7 Mo en MP4.
func place_utile(quoi: Array) -> float:
	var o: Vector2i = tr_._out()
	var k := float(o.x * o.y) / 8294400.0
	var maxi_ := 0
	var tout := 0
	for i: int in quoi:
		maxi_ = maxi(maxi_, images(i))
		tout += images(i)
	var film_ := 0
	for i in film.scenes.size():
		film_ += images(i)
	return k * (2.0 * maxi_ * 0.0055 + (tout + film_) * 0.0007) + 3.0

func scene_filmee(c: Dictionary, out: String) -> void:
	_rendu[c._id] = {"h": c._h, "out": out, "wav": out.get_basename() + ".wav"}
	var f := FileAccess.open(RENDU, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_rendu, "\t"))

func rendu_fini() -> void:
	rend = false
	tr_.X.son = get_meta("son")
	_page(true)
	if _seule:
		_seule = false
		tr_._msg("Prise rangée dans Vidéos/WINDCHASERS")
		choisit(sel, false)
		return
	var n := a_rendre().size()
	if n == 0:
		assemble()
	else:
		tr_._msg("%d scène(s) à faire encore : RENDRE TOUT reprend où tu en es" % n)
	choisit(sel, false)

## Colle les scènes dans l'ordre et pose le son. Les images ne sont pas recompressées.
func assemble() -> void:
	var rep: String = str(_rendu[scene(0).id].out).get_base_dir()
	var base := rep.path_join("WINDCHASERS_TRAILER_%s" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_").left(16))
	tr_._msg("Assemblage du film : %s" % base.get_file())
	var f := FileAccess.open(base + ".txt", FileAccess.WRITE)
	for i in film.scenes.size():
		f.store_line("file '%s'" % str(_rendu[scene(i).id].out).get_file().replace("'", "'\\''"))
	f.close()
	var th := Thread.new()
	th.start(Mix.film.bind(_mix_d(func(i: int) -> String: return str(_rendu.get(scene(i).id, {}).get("wav", "")))))
	while th.is_alive():
		await get_tree().create_timer(0.2, true, false, true).timeout
	var w: AudioStreamWAV = th.wait_to_finish()
	w.save_to_wav(base + ".wav")
	if OS.get_name() == "Windows":
		OS.create_process("powershell.exe", ["-NoProfile", "-WindowStyle", "Hidden", "-Command", script_colle(args_colle(base), [base + ".txt"])])
	else:
		OS.create_process("ffmpeg", args_colle(base))

static func args_colle(base: String) -> PackedStringArray:
	return PackedStringArray(["-nostdin", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", base + ".txt", "-i", base + ".wav", "-map", "0:v", "-map", "1:a",
			"-c:v", "copy", "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart", base + ".mp4"])

## Pas de guillemet double dans le script (voir rec_mp4.gd).
static func script_colle(args: PackedStringArray, efface: Array) -> String:
	var ps := "$e=(Get-Command ffmpeg -ErrorAction SilentlyContinue).Source;"
	ps += "if(-not $e){$e=(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Microsoft\\WinGet\\Packages') -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue|Select-Object -First 1).FullName};"
	ps += "if($e){& $e %s;" % " ".join(Array(args).map(func(a: String) -> String: return RecMp4._q(a)))
	ps += "if($LASTEXITCODE -eq 0){Remove-Item -LiteralPath %s}}" % ",".join(efface.map(func(a: String) -> String: return RecMp4._q(a)))
	return ps

# --- Montage -----------------------------------------------------------------------------------------------------------

## Change la durée d'une scène. cale : la scène d'après donne ou reçoit le temps, le reste du film ne bouge pas.
func duree(i: int, t: float, cale := true) -> void:
	t = maxf(snappedf(t, PAS), PAS)
	var dt := t - float(scene(i).temps)
	if cale and i + 1 < film.scenes.size():
		dt = minf(dt, float(scene(i + 1).temps) - PAS)
		film.scenes[i + 1].temps = float(scene(i + 1).temps) - dt
	film.scenes[i].temps = float(scene(i).temps) + dt
	_sale = true

func deplace(i: int, j: int) -> void:
	if i == j or j < 0 or j >= film.scenes.size():
		return
	note(tr_.C)
	_retiens()
	var s: Dictionary = film.scenes.pop_at(i)
	film.scenes.insert(j, s)
	_sale = true
	choisit(j, false)

func duplique() -> void:
	note(tr_.C)
	_retiens()
	var a := scene()
	var b := a.duplicate(true)
	var n := 2
	while film.scenes.any(func(s): return s.id == "%s_%d" % [a.id, n]):
		n += 1
	b.id = "%s_%d" % [a.id, n]
	b.erase("o")
	# les deux se partagent le temps de la scène
	var t := float(a.temps)
	if t >= 2.0 * PAS:
		b.temps = snappedf(t * 0.5, PAS)
		a.temps = t - float(b.temps)
	film.scenes.insert(sel + 1, b)
	_sale = true
	choisit(sel + 1, false)

func supprime() -> void:
	if film.scenes.size() < 2:
		return
	_retiens()
	var s: Dictionary = film.scenes.pop_at(sel)
	var v := mini(sel, film.scenes.size() - 1) if sel == 0 else sel - 1
	film.scenes[v].temps = float(film.scenes[v].temps) + float(s.temps)      # la voisine prend sa place, la musique reste calée
	_sale = true
	choisit(v, false)

func d_origine() -> void:
	if not orig.has(scene().id):
		return
	_retiens()
	var t := float(scene().temps)
	var s: Dictionary = orig[scene().id].duplicate(true)
	s["o"] = empreinte(s)
	s.temps = t
	film.scenes[sel] = s
	_sale = true
	choisit(sel, false)

# --- Page ------------------------------------------------------------------------------------------------------------------

func _construit() -> void:
	var s: float = tr_._s
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bords = Bords.new()
	_bords.f = self
	_gel = TextureRect.new()
	_gel.visible = false
	_gel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vue_c = TextureRect.new()
	_vue_c.visible = false
	_vue_c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_noir = ColorRect.new()
	_noir.color = Color.BLACK
	_noir.visible = false
	_noir_l = Label.new()
	_noir_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_noir_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_noir_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_noir_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_noir_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_noir.add_child(_noir_l)
	for c: Control in [_noir, _gel, _vue_c, _bords]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_noir_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Control in [_gel, _bords]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prise = Control.new()
	_prise.gui_input.connect(_souris)
	add_child(_prise)
	_etat = Label.new()
	_etat.visible = false
	_etat.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_etat.add_theme_font_size_override("font_size", roundi(15 * s))
	_etat.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_etat.offset_top = -28.0 * s
	_etat.offset_left = 16.0 * s
	add_child(_etat)
	_ui = Panel.new()
	_ui.add_theme_stylebox_override("panel", UITheme.panel_box(s, UITheme.NIGHT_DEEP))
	_ui.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_ui.offset_top = -BAS * s
	_ui.offset_left = tr_.PANEL_W * s
	add_child(_ui)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(10 * s))
	v.add_theme_constant_override("separation", roundi(6 * s))
	_ui.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(6 * s))
	v.add_child(h)
	var b := func(t: String, cb: Callable, accent := false) -> Button:
		var x: Button = tr_._button(h, t, cb, accent)
		x.size_flags_horizontal = Control.SIZE_FILL
		return x
	b.call("LIRE LE FILM", func() -> void: lire(0), true)
	b.call("LIRE D'ICI", func() -> void: lire(sel))
	b.call("LIRE AUTOUR", func() -> void: lire(maxi(sel - 2, 0), sel + 3))
	b.call("PAUSE", pause)
	b.call("VIDÉO D'APERÇU", prepare_apercu)
	b.call("OUVRIR LE DOSSIER", ouvre_dossier)
	_temps = Label.new()
	_temps.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_temps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_temps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_temps.add_theme_font_size_override("font_size", roundi(17 * s))
	h.add_child(_temps)
	b.call("ANNULER", annule)
	b.call("-", func() -> void: _piste.zoome(0.7))
	b.call("+", func() -> void: _piste.zoome(1.4))
	_piste = Piste.new()
	_piste.f = self
	_piste.s = s
	_piste.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_piste.clip_contents = true
	v.add_child(_piste)

## Un curseur : get donne la valeur, set la pose ; fin est appelé quand la souris lâche.
func curseur(titre: String, lo: float, hi: float, pas: float, get_: Callable, set_: Callable, unite := "", fin := Callable()) -> void:
	var txt := func(x: float) -> String: return "%s  %s%s" % [tr(titre), str(snappedf(x, pas)), unite]
	var l: Label = tr_._text(tr_._body, "")
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var v0 := float(get_.call())
	l.text = txt.call(v0)
	var sl := HSlider.new()
	sl.min_value = minf(lo, v0)
	sl.max_value = maxf(hi, v0)
	sl.step = pas
	sl.value = v0
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(x: float) -> void:
		set_.call(x)
		l.text = txt.call(x))
	if fin.is_valid():
		sl.drag_ended.connect(func(ch: bool) -> void:
			if ch:
				fin.call())
	tr_._body.add_child(sl)

func _cle(titre: String, k: String, lo: float, hi: float, pas: float, unite := "", direct := true) -> void:
	curseur(titre, lo, hi, pas, func() -> float: return float(tr_.C.get(k, tr_.NEUTRE.get(k, 0.0))), func(x: float) -> void:
		tr_.C[k] = x
		if direct and not tr_._keys.is_empty() and not tr_._cam.has("jeu"):
			tr_._cam_keys(tr_.C), unite, Callable() if direct else tr_.play)

func _sous(titre: String, d: String, k: String, lo: float, hi: float, pas: float, neutre: Callable, unite := "", fin := Callable()) -> void:
	curseur(titre, lo, hi, pas, func() -> float: return float(tr_.C[d].get(k, neutre.call())), func(x: float) -> void:
		tr_.C[d][k] = x
		if d == "img":
			tr_._grade(tr_.C.img), unite, fin)

## Ajouts aux onglets CAMÉRA, ACTION et DÉCOR.
func regle_cam() -> void:
	_cle("Angle autour du rider", "kaz", -180.0, 180.0, 1.0, "°")
	_cle("Distance", "kd", 0.2, 4.0, 0.05)
	_cle("Hauteur de la caméra", "kup", -3.0, 25.0, 0.1, " m")
	_cle("Focale (zoom)", "kf", 0.3, 4.0, 0.05)
	_cle("Rider à gauche ou à droite", "kox", -0.9, 0.9, 0.02)
	_cle("Rider en bas ou en haut", "koy", -0.9, 0.9, 0.02)
	_cle("Point visé sur lui", "klh", -3.0, 3.0, 0.05, " m")
	_cle("Image penchée", "krl", -45.0, 45.0, 1.0, "°")
	_cle("Secousse", "sec", 0.0, 8.0, 0.1)
	_cle("Flou autour du rider", "flou", 0.0, 4.0, 0.1)

func regle_decor() -> void:
	var lum := func() -> Dictionary: return Shots.by(Shots.LUMIERES, tr_.C.lum)
	var mer := func() -> Dictionary: return Shots.by(Shots.LIEUX, tr_.C.lieu).get("mer", {})
	tr_._head("VENT ET MER")
	_sous("Vent", "mer", "kts", 4.0, 60.0, 1.0, func() -> float: return float(lum.call().kts), " nds", tr_.play)
	_sous("Houle", "mer", "swell", 0.0, 8.0, 0.1, func() -> float: return maxf(float(mer.call().get("swell", 0.0)), float(lum.call().swell)), " m", tr_.play)
	_sous("Clapot", "mer", "chop", 0.0, 3.0, 0.05, func() -> float: return float(mer.call().get("chop", lum.call().get("chop", 1.0))), "", tr_.play)
	_cle("Vague en avance ou en retard", "vt", -6.0, 6.0, 0.1, " s", false)
	tr_._head("CIEL")
	for e in [["Heure", "h", 6.0, 21.0, 0.1, " h"], ["Hauteur du soleil", "el", 1.0, 70.0, 1.0, "°"], ["Soleil : 0 contre-jour, 180 de face", "sol", -180.0, 180.0, 2.0, "°"],
			["Nuages", "cover", 0.0, 1.0, 0.01, ""], ["Ciel sombre", "dark", 0.0, 1.0, 0.01, ""], ["Pluie", "rain", 0.0, 1.0, 0.01, ""], ["Nuit", "nuit", 0.0, 1.0, 0.01, ""]]:
		var k: String = e[1]
		_sous(e[0], "ciel", k, e[2], e[3], e[4], func() -> float:
			var l: Dictionary = lum.call()
			return float(l.get(k, l.cles[0][1].get(k, 0.0) if l.has("cles") else 0.0)), e[5], tr_.play)
	tr_._button(tr_._body, "MER ET CIEL D'ORIGINE", func() -> void:
		tr_.C.mer = {}
		tr_.C.ciel = {}
		tr_.C.vt = 0.0
		tr_._fill.call_deferred()
		tr_.play())

func page_scene() -> void:
	if not on:
		tr_._text(tr_._body, "Ouvre la page TRAILER pour régler une scène du film.")
		return
	var s := scene()
	tr_._head("%d. %s" % [sel + 1, s.nom])
	if str(s.get("but", "")) != "":
		tr_._text(tr_._body, str(s.but))
	var m := manque(tr_.C)
	if not m.is_empty():
		tr_._text(tr_._body, "À FAIRE : " + ", ".join(m))
	var nm := LineEdit.new()
	nm.text = s.nom
	nm.text_submitted.connect(func(x: String) -> void:
		s.nom = x
		_sale = true
		nm.release_focus()
		tr_._fill.call_deferred())
	tr_._body.add_child(nm)
	var g: GridContainer = tr_._grid(3)
	tr_._button(g, "PLUS TÔT", func() -> void: deplace(sel, sel - 1))
	tr_._button(g, "PLUS TARD", func() -> void: deplace(sel, sel + 1))
	tr_._button(g, "DUPLIQUER", duplique)
	tr_._button(g, "SUPPRIMER", supprime)
	tr_._button(g, "D'ORIGINE", d_origine).disabled = not modifiee(s)
	tr_._button(g, "REMPLACER", func() -> void:
		tr_.tab = "plans"
		tr_._onglets())
	tr_._head("DURÉE ET INSTANT")
	curseur("Durée", 0.5, 16.0, PAS, func() -> float: return float(s.temps), func(x: float) -> void: duree(sel, x), " temps", func() -> void:
		choisit(sel))
	tr_._seg(tr_.C.coupe, "r", [["deb", "DÉBUT"], ["tk", "DÉCOLLAGE"], ["ap", "SOMMET"], ["ld", "RÉCEPTION"]], true)
	curseur("Départ par rapport à cet instant", -6.0, 6.0, 0.05, func() -> float: return float(tr_.C.coupe.get("s", 0.0)), func(x: float) -> void: tr_.C.coupe.s = x, " s", tr_.play)
	curseur("Arrêt sur un instant", 0.0, tr_.duration(), 0.02, func() -> float: return clampf(tr_._scr, 0.0, tr_.duration()) if tr_._pause else 0.0, func(x: float) -> void: set_meta("va", x), " s",
			func() -> void: va_a(float(get_meta("va"))))
	tr_._head("PLACE DES RIDERS")
	tr_._text(tr_._body, "Dans l'image : glisser bouge le cadre ou le rider, clic droit tourne, molette = distance, Maj + molette = focale.")
	var gs: GridContainer = tr_._grid(2)
	var grp := ButtonGroup.new()
	for e in [["cadre", "SOURIS : LA CAMÉRA"], ["perso", "SOURIS : LES RIDERS"]]:
		tr_._toggle(gs, e[1], souris == e[0], grp, func() -> void: souris = e[0])
	_n_riders = tr_.actors.size()
	if not tr_.actors.is_empty() and tr_.surf.w == null:
		for a: Dictionary in tr_.actors:
			var n := int(a.n)
			tr_._text(tr_._body, "HÉROS DE LA SCÈNE" if n < 0 else "RIDER %d" % (n + 2))
			var base := [Vector2.ZERO, 0.0]
			for e in [["Avancer", 0, 60.0], ["Vers le vent", 1, 60.0]] + ([["Tourner", 2, 180.0]] if n < 0 else []):
				var j: int = e[1]
				curseur(e[0], -e[2], e[2], 0.5, func() -> float: return 0.0, func(x: float) -> void:
					if j == 2:
						base[1] = x
					else:
						base[0][j] = x, "°" if j == 2 else " m", func() -> void:
					_pose_rider(n, base[0], base[1]))
			if n >= 0:
				tr_._button(tr_._body, "ENLEVER CE RIDER", func() -> void:
					_eux(n)["off"] = true
					tr_._fill.call_deferred()
					tr_.play())
		var ga: GridContainer = tr_._grid(2)
		tr_._button(ga, "AJOUTER UN RIDER", func() -> void:
			if tr_.actors.size() <= tr_.MAX_AUTRES:
				tr_.C.plus = tr_.C.plus + [{"f": -5.0 - 2.0 * tr_.C.plus.size(), "w": 4.0}]
				tr_._fill.call_deferred()
				tr_.play())
		tr_._button(ga, "PLACES D'ORIGINE", func() -> void:
			tr_.C.pos = {}
			tr_.C.eux = {}
			tr_.C.plus = []
			tr_._fill.call_deferred()
			tr_.play())
	tr_._head("IMAGE")
	tr_._switch("Afficher le HUD du jeu", tr_.C, "hud")
	for e in [["Luminosité", "lum", 0.5, 1.6], ["Contraste", "con", 0.6, 1.6], ["Saturation", "sat", 0.0, 1.8], ["Vignette", "vig", 0.0, 3.0]]:
		_sous(e[0], "img", e[1], e[2], e[3], 0.01, func() -> float: return 1.0)
	_sous("Froid ou chaud", "img", "tmp", -1.0, 1.0, 0.02, func() -> float: return 0.0)
	tr_._head("SON DE LA SCÈNE")
	if not tr_.C.has("son"):
		tr_.C["son"] = {}
	curseur("Sons du jeu", -40.0, 12.0, 1.0, func() -> float: return float(tr_.C.son.get("jeu", 0.0)), func(x: float) -> void: tr_.C.son["jeu"] = x, " dB")
	if not tr_.C.titre.is_empty():
		tr_._head("TITRE")
		for e in [["Distance", "dist", 20.0, 400.0, 1.0, 90.0], ["Largeur", "larg", 5.0, 250.0, 1.0, 46.0], ["Hauteur", "haut", -5.0, 80.0, 0.5, 7.0], ["Gauche ou droite", "x", -120.0, 120.0, 1.0, 0.0],
				["Arrivée du logo", "de", 0.0, 6.0, 0.1, 0.3], ["Arrivée du texte", "txt_de", 0.0, 8.0, 0.1, 2.5]]:
			_sous(e[0], "titre", e[1], e[2], e[3], e[4], func() -> float: return e[5], "", tr_.play)

func page_film() -> void:
	if not on:
		tr_._text(tr_._body, "Le trailer entier, scène par scène, calé sur la musique.")
		tr_._button(tr_._body, "OUVRIR LE TRAILER", ouvre, true)
		return
	var n := a_preparer().size()
	tr_._text(tr_._body, "Clique sur une scène en bas, puis change ce que tu veux dans les onglets. Espace : lire d'ici. Flèches : scène d'avant, d'après. P : pause. Ctrl+Z : annuler.")
	tr_._text(tr_._body, "Aperçu fluide prêt." if n == 0 else "%d scène(s) sans aperçu : le film marque une pause avant chacune." % n)
	tr_._head("MIX")
	for e in [["Musique", "musique", -30.0, 6.0, 0.5, " dB"], ["Sons du jeu", "jeu", -30.0, 12.0, 0.5, " dB"], ["Bruitages ajoutés", "sons", -30.0, 12.0, 0.5, " dB"], ["Compression de la musique", "punch", 0.0, 1.0, 0.05, ""]]:
		var k: String = e[1]
		curseur(e[0], e[2], e[3], e[4], func() -> float: return float(film.mix[k]), func(x: float) -> void:
			film.mix[k] = x
			_sale = true, e[5], func() -> void: _mixe(Callable()))
	tr_._head("IMAGE DE TOUT LE FILM")
	for e in [["Luminosité", "lum", 0.5, 1.6, 1.0], ["Contraste", "con", 0.6, 1.6, 1.0], ["Saturation", "sat", 0.0, 1.8, 1.0], ["Vignette", "vig", 0.0, 3.0, 1.0], ["Froid ou chaud", "tmp", -1.0, 1.0, 0.0]]:
		var k: String = e[1]
		curseur(e[0], e[2], e[3], 0.01, func() -> float: return float(film.image.get(k, e[4])), func(x: float) -> void:
			film.image[k] = x
			tr_._grade(tr_.C.img)
			_sale = true)
	tr_._head("BRUITAGES")
	tr_._text(tr_._body, "Les repères sous la musique se glissent à la souris.")
	for i in film.sons.size():
		var e: Dictionary = film.sons[i]
		curseur("%s, temps %s" % [e.get("nom", e.f), str(e.t)], -30.0, 15.0, 1.0, func() -> float: return float(e.get("db", 0.0)), func(x: float) -> void:
			e["db"] = x
			film["sons_mod"] = true
			_sale = true, " dB", func() -> void: _mixe(Callable()))
	tr_._head("FILM FINAL")
	var r := a_rendre().size()
	tr_._text(tr_._body, ("%d scène(s) à calculer sur %d." % [r, film.scenes.size()] if r > 0 else "Toutes les scènes sont calculées.") + " Taille, images par seconde et lissage : onglet EXPORT. Le PC doit rester allumé, sans autre jeu ouvert.")
	tr_._button(tr_._body, "RENDRE TOUT" if r > 0 else "ASSEMBLER LE FILM", func() -> void: rendre(a_rendre()), true)
	tr_._button(tr_._body, "RENDRE SEULEMENT CETTE SCÈNE", func() -> void: rendre([sel]))
	tr_._button(tr_._body, "QUITTER LE MONTAGE", func() -> void:
		ferme()
		tr_._onglets()
		tr_.play())

# --- Souris dans l'image ------------------------------------------------------------------------------------------------------

## Point de la mer sous la souris.
func _rayon(m: Vector2) -> Vector3:
	var cam: Camera3D = tr_.camera
	var r := Rect2(Vector2.ZERO, _prise.size)
	var q := (m - r.get_center()) / (r.size.y * 0.5) * tan(deg_to_rad(cam.fov) * 0.5)
	return (cam.global_basis * Vector3(q.x, -q.y, -1.0)).normalized()

## Mouvement de la souris (px) ramené sur l'eau, à la distance du rider : de côté il la suit, en profondeur il avance au plus 8 fois plus vite
## (caméra au ras de l'eau : sans cette borne un pixel vaudrait des centaines de mètres).
func _sol(v: Vector2, w: Vector3) -> Vector2:
	var cam: Camera3D = tr_.camera
	var o := cam.global_position
	var l := maxf(o.distance_to(w), 1.0)
	var mpp := 2.0 * l * tan(deg_to_rad(cam.fov) * 0.5) / _prise.size.y
	var x := cam.global_basis.x
	var z := -cam.global_basis.z
	var cote := Vector2(x.x, x.z).normalized()
	var loin := Vector2(z.x, z.z).normalized()
	return cote * v.x * mpp - loin * v.y * mpp * clampf(l / maxf(absf(o.y - w.y), 0.01), 1.0, 8.0)

func _souris(e: InputEvent) -> void:
	if joue or capte or tr_._keys.is_empty() and not tr_._cam.has("jeu"):
		return
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and b.pressed:
			var k := "kf" if b.shift_pressed else "kd"
			var z := 1.06 if (b.button_index == MOUSE_BUTTON_WHEEL_UP) == (k == "kf") else 1.0 / 1.06
			tr_.C[k] = clampf(float(tr_.C[k]) * z, 0.1, 8.0)
			_cam_direct()
		elif b.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if b.pressed:
				_drag = {"b": b.button_index, "n": -1, "d": Vector2.ZERO, "rot": 0.0, "bouge": false}
				if souris == "perso":
					var ray := _rayon(b.position)
					var best := INF
					for a: Dictionary in tr_.actors:
						var w: Vector3 = a.w.global_position + Vector3(0, 1.5, 0)
						var ang := ray.angle_to(w - tr_.camera.global_position)
						if ang < best:
							best = ang
							_drag.n = int(a.n)
							_drag["w"] = a.w
			elif not _drag.is_empty():
				var d := _drag
				_drag = {}
				if d.bouge and souris == "perso":
					var dir: Vector2 = tr_._place[1]
					_pose_rider(d.n, Vector2(d.d.dot(dir), d.d.dot(tr_._windward(dir))), d.rot)
				elif d.bouge:
					tr_._fill.call_deferred()
	elif e is InputEventMouseMotion and not _drag.is_empty():
		var v := (e as InputEventMouseMotion).relative
		_drag.bouge = true
		if souris == "perso":
			if _drag.b == MOUSE_BUTTON_RIGHT:
				_drag.rot += v.x * 0.3
				return
			if not is_instance_valid(_drag.get("w")):
				return
			var dd := _sol(v, _drag.w.global_position)
			_drag.d += dd
			if tr_.surf.w == null:
				for a: Dictionary in tr_.actors:
					if int(a.n) == _drag.n:      # il suit la souris tout de suite ; la scène est recalculée au lâcher
						var q: PackedVector2Array = a.tr.p
						for i in q.size():
							q[i] += dd
						a.tr.p = q
		elif _drag.b == MOUSE_BUTTON_RIGHT:
			tr_.C.kaz = wrapf(float(tr_.C.kaz) + v.x * 0.35 * (-1.0 if tr_.C.cote else 1.0), -180.0, 180.0)
			tr_.C.kup = clampf(float(tr_.C.kup) + v.y * 0.03, -5.0, 60.0)
			_cam_direct()
		else:
			tr_.C.kox = clampf(float(tr_.C.kox) + 2.0 * v.x / _prise.size.x, -1.5, 1.5)
			tr_.C.koy = clampf(float(tr_.C.koy) - 2.0 * v.y / _prise.size.y, -1.5, 1.5)
			_cam_direct()

func _cam_direct() -> void:
	if not tr_._cam.has("jeu"):
		tr_._cam_keys(tr_.C)

func _eux(n: int) -> Dictionary:
	var l: Array = tr_.actors[0].act.get("autres", [])
	var i := str(int(l[n].get("i", n))) if n < l.size() else str(n)
	if not tr_.C.eux.has(i):
		tr_.C.eux[i] = {}
	return tr_.C.eux[i]

## d : m devant, m vers le vent ; rot : degrés. Place imposée : elle ne bouge plus quand on change de caméra.
func _pose_rider(n: int, d: Vector2, rot: float) -> void:
	if tr_.surf.w != null:
		tr_._msg("Sur la vague de surf, la place du rider suit la vague")
		return
	if n < 0:
		var p: Vector2 = tr_._place[0]
		var dir: Vector2 = tr_._place[1]
		p += dir * d.x + tr_._windward(dir) * d.y
		tr_.C.pos = {"x": p.x, "z": p.y, "cap": rad_to_deg(dir.angle()) + rot}
	else:
		var e := _eux(n)
		e["f"] = float(e.get("f", 0.0)) + d.x
		e["w"] = float(e.get("w", 0.0)) + d.y
	tr_._fill.call_deferred()
	tr_.play()

# --- Dessin ----------------------------------------------------------------------------------------------------------------------

func vignette(s: Dictionary) -> Texture2D:
	if _vign.has(s.id):
		return _vign[s.id]
	var t: Texture2D = null
	var i: int = film.scenes.find(s)
	var d := dossier(i)
	if FileAccess.file_exists(d + "/ok"):
		var im := Image.new()
		var f := int(images(i) / fps() * AP_FPS * 0.5)
		while f > 0 and not FileAccess.file_exists("%s/%04d.jpg" % [d, f]):
			f -= 1
		if im.load_jpg_from_buffer(FileAccess.get_file_as_bytes("%s/%04d.jpg" % [d, f])) == OK:
			im.resize(192, 108)
			t = ImageTexture.create_from_image(im)
	elif not modifiee(s) and ResourceLoader.exists(VIGN + str(s.id) + ".jpg"):
		t = load(VIGN + str(s.id) + ".jpg")
	_vign[s.id] = t
	return t

## Tout ce qui est hors du cadre est assombri.
class Bords extends Control:
	var f: Control
	func _draw() -> void:
		var v := size
		var r: Rect2 = f.cadre()
		var c := Color.BLACK if f.plein() else Color(0.01, 0.02, 0.04, 0.93)
		draw_rect(Rect2(0, 0, v.x, r.position.y), c)
		draw_rect(Rect2(0, r.end.y, v.x, v.y - r.end.y), c)
		draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), c)
		draw_rect(Rect2(r.end.x, r.position.y, v.x - r.end.x, r.size.y), c)

## La timeline : actes, scènes, musique, bruitages.
class Piste extends Control:
	var f: Control
	var s := 1.0
	var z := 1.0             # 1 = tout le film visible
	var x0 := 0.0            # temps (musique) au bord gauche
	var d := {}
	func total() -> float:
		return maxf(f.temps_avant(f.film.scenes.size()), 1.0)
	func ppt() -> float:
		return size.x / total() * z
	func zoome(k: float, au := -1.0) -> void:
		var c: float = f.temps_avant(f.sel) if au < 0.0 else au
		var a: float = (c - x0) * ppt()
		z = clampf(z * k, 1.0, 24.0)
		_va(c - a / ppt())
	func _va(x: float) -> void:
		x0 = clampf(x, 0.0, maxf(total() - size.x / ppt(), 0.0))
	func montre(i: int) -> void:
		var a: float = f.temps_avant(i)
		if a < x0 or a + 1.0 > x0 + size.x / ppt():
			_va(a - size.x / ppt() * 0.3)
	func _h() -> Array:      # haut des lignes : actes, scènes, musique, bruitages
		return [0.0, 20.0 * s, size.y - 62.0 * s, size.y - 22.0 * s]
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			var t: float = x0 + e.position.x / ppt()
			if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
				zoome(1.2, t)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
				zoome(1.0 / 1.2, t)
			elif e.button_index == MOUSE_BUTTON_MIDDLE or e.button_index == MOUSE_BUTTON_RIGHT:
				d = {"q": "vue"} if e.pressed else {}
			elif e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					d = _pris(e.position, t)
				else:
					_lache(e)
		elif e is InputEventMouseMotion:
			var t: float = x0 + e.position.x / ppt()
			match d.get("q", ""):
				"vue": _va(x0 - e.relative.x / ppt())
				"bord":
					if not d.has("vu"):
						d["vu"] = true
						f.note(f.tr_.C)
						f._retiens()
					f.duree(d.i, t - f.temps_avant(d.i), not e.ctrl_pressed)
				"scene":
					d["x"] = e.position.x
					if absf(e.position.x - d.x1) > 14.0 * s:
						d["bouge"] = true
				"son":
					f.film.sons[d.i].t = maxf(snappedf(t, 0.25), 0.0)
					f.film["sons_mod"] = true
					f._sale = true
				_:
					mouse_default_cursor_shape = CURSOR_HSIZE if _pris(e.position, t).get("q", "") == "bord" else CURSOR_ARROW
			queue_redraw()
	func _pris(p: Vector2, t: float) -> Dictionary:
		var h := _h()
		if p.y >= h[3]:
			for i in f.film.sons.size():
				if absf(float(f.film.sons[i].t) - t) * ppt() < 9.0 * s:
					return {"q": "son", "i": i}
			return {}
		var a := 0.0
		for i in f.film.scenes.size():
			var b: float = a + float(f.film.scenes[i].temps)
			if absf(t - b) * ppt() < 5.0 * s and p.y > h[1] and p.y < h[2] and i + 1 < f.film.scenes.size():
				return {"q": "bord", "i": i}
			if t < b:
				return {"q": "scene", "i": i, "x1": p.x, "x": p.x}
			a = b
		return {}
	func _lache(e: InputEventMouseButton) -> void:
		var q := d
		d = {}
		match q.get("q", ""):
			"scene":
				if q.get("bouge", false):
					var t: float = x0 + e.position.x / ppt()
					var j := 0
					while j < f.film.scenes.size() - 1 and f.temps_avant(j + 1) < t:
						j += 1
					f.deplace(q.i, j)
				else:
					f.choisit(q.i)
			"bord":
				f._vign.clear()
				f.choisit(f.sel)
			"son": f._mixe(Callable())
	func _draw() -> void:
		var h := _h()
		var k := ppt()
		var ft := UITheme.font_bold()
		var fs := roundi(11 * s)
		var a := 0.0
		var acte := ""
		for i in f.film.scenes.size():
			var c: Dictionary = f.film.scenes[i]
			var w := float(c.temps) * k
			var x := (a - x0) * k
			a += float(c.temps)
			var col: Color = f.ACTES.get(c.acte, Color.GRAY)
			if x + w < 0.0 or x > size.x:
				acte = c.acte
				continue
			draw_rect(Rect2(x, h[0], w, 16.0 * s), Color(col, 0.75))
			if c.acte != acte or x <= 0.0:
				draw_string(ft, Vector2(maxf(x, 0.0) + 4.0 * s, 12.0 * s), tr(c.acte), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
			acte = c.acte
			var r := Rect2(x + 1.0, h[1], w - 2.0, h[2] - h[1] - 4.0 * s)
			var v: Texture2D = f.vignette(c)
			var vide: bool = not f.manque(c.plan).is_empty()
			if v != null and not vide:
				# image remplie sans être déformée
				var vs := v.get_size()
				var sw := minf(vs.x, vs.y * r.size.x / r.size.y)
				var sh := minf(vs.y, vs.x * r.size.y / maxf(r.size.x, 1.0))
				draw_texture_rect_region(v, r, Rect2((vs - Vector2(sw, sh)) * 0.5, Vector2(sw, sh)))
			else:
				draw_rect(r, Color.BLACK if vide else Color(col.darkened(0.55), 1.0))
			if w > 26.0 * s:
				draw_rect(Rect2(r.position, Vector2(r.size.x, 15.0 * s)), Color(0, 0, 0, 0.6))
				draw_string(ft, r.position + Vector2(3.0 * s, 11.5 * s), ("%d  %s" % [i + 1, c.nom]) if w > 60.0 * s else str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 5.0 * s, fs, Color.WHITE)
			if vide:
				draw_rect(Rect2(r.position.x, r.end.y - 4.0 * s, r.size.x, 4.0 * s), UITheme.DANGER)
			elif f.modifiee(c):
				draw_rect(Rect2(r.position.x, r.end.y - 4.0 * s, r.size.x, 4.0 * s), Color(1.0, 0.72, 0.2))
			if i == f.sel:
				draw_rect(r, Color.WHITE, false, 2.5 * s)
		# musique : niveau, puis les mesures et les temps
		var en: Array = f.film.get("energie", [])
		for m: Dictionary in f.film.musique:
			var n := int(float(m.n) * 2.0)
			for j in n:
				var x := (float(m.t) + j * 0.5 - x0) * k
				if x < -k or x > size.x:
					continue
				var v := clampf((float(en[int(float(m.de) / f.bps() * 2.0 + j) % en.size()]) + 32.0) / 22.0, 0.04, 1.0) if not en.is_empty() else 0.5
				var hh: float = (h[3] - h[2] - 4.0 * s) * v
				draw_rect(Rect2(x, h[3] - 4.0 * s - hh, maxf(k * 0.5 - 1.0, 1.0), hh), Color(0.45, 0.72, 0.95, 0.8 if float(m.get("pb", 0.0)) <= 0.0 else 0.4))
		for b in range(int(x0), int(x0 + size.x / k) + 1):
			if b % 4 == 0 or k > 14.0 * s:
				draw_rect(Rect2((b - x0) * k, h[2], 1.0, h[3] - h[2]), Color(1, 1, 1, 0.35 if b % 4 == 0 else 0.12))
		for i in f.film.sons.size():
			var x := (float(f.film.sons[i].t) - x0) * k
			draw_rect(Rect2(x - 2.0 * s, h[3], 4.0 * s, 20.0 * s), Color(1.0, 0.75, 0.3))
			if k > 9.0 * s:
				draw_string(ft, Vector2(x + 5.0 * s, h[3] + 14.0 * s), str(f.film.sons[i].get("nom", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.75))
		if d.get("bouge", false):
			draw_rect(Rect2(float(d.x) - 1.5 * s, h[1], 3.0 * s, h[2] - h[1]), Color.WHITE)
		# tête de lecture
		var tl: float = f.temps_avant(f.sel) + clampf(f.tr_._scr, 0.0, f.tr_.duration()) / f.bps()
		draw_rect(Rect2((tl - x0) * k - s, 0.0, 2.0 * s, size.y), Color(1.0, 0.35, 0.3))
