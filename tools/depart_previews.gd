extends Node
## Images des départs du mode libre (page CONDITIONS, Bretagne) : assets/ui/departs/<id>.jpg.
## Depuis le 26 déc., les images du jeu viennent de tools/card_shots.tscn (plans depart_*, beau temps) puis de
## card_grade.py ; ce banc-ci sert surtout à contrôler les positions et la présence des riders.
## À relancer quand la carte ou DEPARTS (scripts/world/bretagne.gd) change :
##   godot --path . --resolution 960x540 --fixed-fps 20 res://tools/depart_previews.tscn
## Options après « -- » : des id de départ (tous sinon), « leger » = réglages bas (machine sans carte graphique).
## Un rider du spot est cadré au premier plan, le lieu derrière lui ; la vue suit donc la carte toute seule.
## Affiche aussi, par départ, la profondeur et la distance des riders.

const BR := preload("res://scripts/world/bretagne.gd")
const METEO := 5          # vent des images : toute la troupe est dehors
const SIM := 260          # images de simulation avant la photo
const RENDU := 8         # images vraiment dessinées à la fin (les nuages se lissent)
const RECUL := 45.0       # m derrière le rider : au téléobjectif, le lieu paraît grand derrière lui
const FOCALE := 17.0      # angle vertical (deg)
const GRAND_ANGLE := {"eoliennes": 2.0}   # plus large et plus près : plusieurs machines dans le champ

var main: Node
var cam: Camera3D
var _ids: Array = []
var _i := -1
var _n := 0
var _choisi: Windsurfer = null    # rider cadré, gardé jusqu'à la photo

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for d in BR.DEPARTS:
		if args.has(d[0]):
			_ids.append(d[0])
	if _ids.is_empty():
		_ids = BR.DEPARTS.map(func(d): return d[0])
	Settings.q["droplets"] = false     # pas de gouttes sur l'objectif
	if args.has("leger"):
		for k in Settings.GFX_PRESETS[0]:   # sans enregistrer : les réglages du joueur ne bougent pas
			Settings.q[k] = Settings.GFX_PRESETS[0][k]
		Settings.q["render_auto"] = false
		Settings.q["render_scale"] = 1.0
	Terrain.pending_page = "launch:"   # pas d'accueil ni de tutoriel
	Terrain._set_id("bretagne")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/departs"))
	RenderingServer.render_loop_enabled = false   # rien à voir pendant le chargement : bien plus rapide
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

## Ce qu'on veut reconnaître derrière le rider.
func _repere(id: String) -> Vector2:
	match id:
		"port": return BR.PORT
		"recif": return BR.depart_info()[4] + Vector2(-60.0, 400.0)
		"large":
			for r in BR.REPERES:
				if r[0] == "Phare carré":
					return r[1]
		"eoliennes":
			var s := Vector2.ZERO
			var t: Array = BR.turbines()
			for e in t:
				s += e[0] / float(t.size())
			return s
	return BR.stage_spot()

func _hide_ui() -> void:
	for c in main.get_children():
		if c is CanvasLayer and c.layer != 0:
			c.visible = false

func _process(_dt: float) -> void:
	if main == null or not main.built:
		return
	if _i < 0:
		ScreenTransition._inst._changes.clear()   # on ne passe ni par l'accueil ni par la page matériel
	elif ScreenTransition.busy():
		return
	if _i < 0 or _n > SIM + RENDU:
		if _i >= 0:
			_save()
		_i += 1
		_n = 0
		if _i >= _ids.size():
			get_tree().quit()
			return
		BR.depart = _ids[_i]
		main._shot_mode = true    # sans l'intro caméra
		main.start_free(METEO)
		_choisi = null
		main._shot_mode = false
		if cam == null:
			cam = Camera3D.new()
			cam.fov = FOCALE
			cam.far = 6000.0
			add_child(cam)
		_infos()
	_n += 1
	_hide_ui()
	cam.make_current()
	RenderingServer.render_loop_enabled = _n > SIM
	_cadre()

func _infos() -> void:
	var p: Vector3 = main.player.pos
	print("DEPART %s  pos=(%.0f, %.0f)  fond=%.1f m" % [_ids[_i], p.x, p.z, main.terrain.depth_at(p.x, p.z)])

func _cadre() -> void:
	var l := _repere(_ids[_i])
	var best := Vector2(main.player.pos.x, main.player.pos.z)
	var bs := -1e9
	var rider: Windsurfer = null
	for k in main.crowd._active:   # « visible » est coupé hors champ
		var w: Windsurfer = main.crowd.riders[k]
		var q := Vector2(w.pos.x, w.pos.z)
		var c := q + (q - l).normalized() * RECUL
		var deep: float = main.terrain.depth_at(c.x, c.y)
		var sc: float = -q.distance_to(l) * 0.05 + w.vf * 6.0 - (500.0 if deep < 1.0 else 0.0)
		if sc > bs:
			bs = sc
			best = q
			rider = w
	if _choisi != null:
		best = Vector2(_choisi.pos.x, _choisi.pos.z)
	elif _n > SIM - 40:
		_choisi = rider
	# le lieu au centre, le rider décalé d'un tiers
	var g := float(GRAND_ANGLE.get(_ids[_i], 1.0))
	cam.fov = FOCALE * g
	var dir := (l - best).normalized()
	var from := best - dir * RECUL / g + dir.orthogonal() * 3.6
	var y: float = maxf(main.waves.sample(from.x, from.y, main.time_s).x, 0.0) + 4.0
	var to := (l - from).normalized() * 100.0
	cam.look_at_from_position(Vector3(from.x, y, from.y), Vector3(from.x + to.x, y - 1.8 * g, from.y + to.y), Vector3.UP)

func _save() -> void:
	var p := Vector2(main.player.pos.x, main.player.pos.z)
	var d: Array = []
	for k in main.crowd._active:
		var w: Windsurfer = main.crowd.riders[k]
		d.append(roundi(p.distance_to(Vector2(w.pos.x, w.pos.z))))
	print("APERCU %s  riders=%d  distances=%s" % [_ids[_i], d.size(), d])
	if DisplayServer.get_name() == "headless":   # contrôle des positions seulement
		return
	var img := get_viewport().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(ProjectSettings.globalize_path("res://assets/ui/departs/%s.jpg" % _ids[_i]), 0.88)
