extends Node3D
## Plans spéciaux du mode trailer (trailer_mode.gd) : ce que le tracé, la caméra et la mer de base ne savent pas faire.
## Inactif hors du mode F8. Tout se règle dans trailer_shots.gd, par ces clés :
##
## ACTIONS : ap_en / tk_en = place imposée du sommet / du décollage, avec cap = route (degrés, 0 = nord) ; le vent vient alors
##   au travers. eolienne = [numéro, m devant le mât] : le sommet passe à côté de cette machine.
##   zodiac = [{f, w, v, dv}] : bateaux lancés comme les autres riders. dauphins = [{t, f, w, saut, ang, v}] : dauphin au sommet
##   de son saut à l'instant t, à f m devant et w m au vent du héros, saut = vitesse d'envol (m/s), ang = angle avec sa route.
##   chute = {t, k} : chute du héros (k = "catapult", "back", ...). bouees = [[f, w], ...] : bouées, comptées du sommet, w vers
##   l'intérieur du virage.
##   Dans « autres » : jt = retard de son jibe (s), sport = son sport à lui.
## CAMERAS : qui = rider suivi (0 héros, 1 le premier autre ; 0,5 = entre les deux). tete = 1 vise la vraie tête ; yeux = 1 la
##   caméra part de la tête ; avant = 1 regarde la route et non la cible ; ras = 1 y compté de l'eau sous l'objectif, même négatif.
##   Hors des clés : dlog = la distance change en proportion (long recul) ; planche = montée sur la coque (f, w, y depuis elle) ;
##   flou = 1 normal, 2 ou 3 = net sur la cible seule, 0 = tout net ; masque = "sort" (la voile couvre l'image à la fin),
##   "entre" (elle la découvre au début), "plonge" et "ressort" (pareil avec l'écume).
## RYTHMES et ACTIONS : foudre = [[repère, décalage en s de vidéo, tenue, force, silhouette 0..1], ...].
## LUMIERES : storm = 1 mer et ciel du mode STORM ; ambiance = "tidebull" mer et couleurs du Tide Bull.
## Une scène peut redire flou, masque et foudre : sa valeur passe avant celle de la caméra.

const Dauphin := preload("res://scripts/world/dolphin_event.gd")
const Foudre := preload("res://scripts/world/storm_fx.gd")
const T_VOILE := 0.5            # s de vidéo : durée du passage de la voile
const T_ECUME := 0.55
const V_VOILE := 5.4            # largeurs de voile parcourues : m/s, pour une image vue à 1 m

var tm: Control
var main: Node
var act := {}
var cam := {}
var c := {}
var zods: Array = []            # [ZBoat, Track]
var dols: Array = []            # [Dol, réglages, tracé du héros]
var _late: Array = []
var _bouees: Array = []         # [Node3D, place]
var _flash: Array = []          # [instant vidéo, tenue, force, silhouette]
var _lumieres := []             # énergie normale du soleil, de l'ambiance, du ciel ; vide = rien de changé
var _tables := {}
var _hd := {}                   # rider -> tête vue par la caméra, douce
var _tomb := false              # le héros est tombé
var _mer := ""                  # "", "storm", "tidebull"
var _panneau: MeshInstance3D
var _panneau_mat: ShaderMaterial
var _noir: MeshInstance3D
var _eau: MeshInstance3D
var _foils := {}                # foil -> sa copie vue sous l'eau
var _eau_mat: ShaderMaterial
var _voile: Node3D
var _dos_mat: StandardMaterial3D
var _cible := Vector3.ZERO
var _cible_ok := false

func _init(mode: Control) -> void:
	tm = mode
	name = "TrailerSpecial"

func _opt(k: String, d: Variant) -> Variant:
	var v: Variant = c.get(k)
	return cam.get(k, d) if v == null or (v is String and v == "") else v      # valeur neutre de la scène : celle de la caméra

# --- Place, vent et mer ----------------------------------------------------------------------------

## Avant tout calcul du plan. Renvoie l'action, avec sa place imposée s'il y en a une.
func avant(a: Dictionary, cm: Dictionary, cfg: Dictionary) -> Dictionary:
	if main == null:
		main = tm.main
		main.add_child(self)
	act = a
	cam = cm
	c = cfg
	if a.has("eolienne"):
		act = a.duplicate()
		var t: Vector2 = Terrain.PG_BRETAGNE.turbines()[int(a.eolienne[0])][0]
		# les pales tournent face au vent : il passe devant leur disque, dans l'axe du mât
		act["ap_en"] = t + Vector2.from_angle(deg_to_rad(_vent_de() - 90.0)) * float(a.eolienne[1])
	return act

func impose() -> bool:
	return act.has("ap_en") or act.has("tk_en")

func site() -> Array:
	var r := deg_to_rad(float(act.cap))
	var d := Vector2(sin(r), -cos(r))
	if act.has("tk_en"):
		return [act.tk_en, d]
	return [(act.ap_en as Vector2) - d * float(act.v) * float(tm.ev.ap), d]

## Vent au travers de la route imposée, du côté le plus proche du vent habituel (300 degrés).
func _vent_de() -> float:
	if not act.has("cap"):
		return 300.0
	var a := fposmod(float(act.cap) - 90.0, 360.0)
	var b := fposmod(a + 180.0, 360.0)
	return a if absf(angle_difference(deg_to_rad(a), deg_to_rad(300.0))) < absf(angle_difference(deg_to_rad(b), deg_to_rad(300.0))) else b

func tempete() -> bool:
	return _mer == "storm"

func vent() -> float:
	return _vent_de()

## Mer du mode STORM ou du Tide Bull ; appelé avant que trailer_mode ne recalcule les vagues.
func mer(lum: Dictionary) -> void:
	var veut := "storm" if lum.has("storm") else str(lum.get("ambiance", ""))
	if veut == "" and _mer == "":
		return
	var wf = main.waves
	var st := veut == "storm"
	wf.rage = 1.0 if st else 0.0
	wf.swell_boost = 1.65 if st else 1.0
	wf.swell_long = 1.35 if st else 1.0
	if st:
		wf.shore_on = true
		wf.surf = 1.6
		wf.chop = 1.4
	elif veut == "tidebull":
		wf.shore_on = true
		wf.surf = 4.5
		wf.chop = 2.2
	if (_mer == "storm") != st:
		main.sky.set_mist(1.0 if st else 0.0)
		main.sky.set_murk(1.0 if st else 0.0)
	main.weather.storm = 0.85 if st else (0.45 if veut == "tidebull" else 0.0)
	_mer = veut

## Couleurs du Tide Bull : elles ne valent que pour l'heure où elles sont posées.
func ciel_pose() -> void:
	if _mer == "tidebull":
		main.sky.set_ambiance(Disciplines.TIDE_AMBIANCE)
	elif not (main.sky.ambiance as Dictionary).is_empty():
		main.sky.set_ambiance({})

# --- Un plan ---------------------------------------------------------------------------------------

func debut() -> void:
	_tomb = false
	_hd.clear()
	_cible_ok = false
	_tables.clear()
	main.dolphins._arm = 1e9
	_zodiacs()
	_dauphins()
	_poser_bouees()
	_flash.clear()
	for e: Array in c.get("foudre", act.get("foudre", []) + tm.rythme.get("foudre", [])):
		_flash.append([tm._screen_at(float(tm.ev[e[0]])) + float(e[1]), float(e[2]), float(e[3]), float(e[4])])
	if main.storm_fx != null:
		main.storm_fx._next_flash = 1e9       # la foudre du plan, et elle seule
		main.storm_fx._rng.seed = 77
	var m := str(_opt("masque", ""))
	if m in ["sort", "entre"]:
		_faire_voile()
	elif _voile != null:
		_voile.queue_free()
		_voile = null
	if _sous_eau():
		_faire_eau()
	elif _eau != null:
		_eau.visible = false

func fin() -> void:
	if main == null:
		return
	for m in _foils.values():
		if is_instance_valid(m):
			m.queue_free()
	_foils.clear()
	for z: Array in zods:
		if main.zodiacs.boats.has(z[0]):
			main.zodiacs._remove(z[0])
	if not zods.is_empty():
		main.zodiacs._push_wake()
	zods.clear()
	main.zodiacs.set_process(true)
	for d: Array in dols:
		d[0].root.visible = false
	if not dols.is_empty():
		main.dolphins.visible = false
	dols.clear()
	_late.clear()
	for b: Array in _bouees:
		b[0].queue_free()
	_bouees.clear()
	_lumiere(0.0, 0.0)
	if _panneau != null:
		_panneau.visible = false
	if _voile != null:
		_voile.visible = false
	if _eau != null:
		_eau.visible = false
	var w: Windsurfer = main.player
	w.chute_ok = false
	w._fall_fading = false
	w.rider.hide_head = false

## Fermeture du mode : mer et ciel rendus, objets jetés.
func ferme() -> void:
	if main == null:
		return
	fin()
	if _mer != "":
		mer({})
		main._murk = 0.0
	ciel_pose()
	main.dolphins._arm = Dauphin.ARM_TIME
	if main.storm_fx != null:
		main.storm_fx._next_flash = 8.0
	for n in [_panneau, _eau, _voile]:
		if n != null:
			n.queue_free()
	_panneau = null
	_eau = null
	_voile = null

func tick(dt: float) -> void:
	_chute()
	var fz: Node = main.zodiacs
	for z: Array in zods:
		var b = z[0]
		var tr = z[1]
		b.p = tr.pos(tm.t)
		b.yaw = tm._yaw(tr.dir(tm.t))
		b.yaw_rate = -tr.rate(tm.t)
		b.spd = tr.speed(tm.t)
		b.lod = 0
		b.frame += 1
		if dt > 0.0:
			fz._sim(b, dt, main.time_s)
			fz._wake(b, main.time_s)
			fz._update_fx(b, dt)
			fz._update_audio(b, dt)
		fz._apply_pose(b)
	if not zods.is_empty():
		fz._push_wake()
	_nage(dt)
	for b: Array in _bouees:
		var q: Vector2 = b[1]
		var s: Vector4 = main.waves.sample(q.x, q.y, main.time_s)
		var n := Vector3(-s.y, 1.0, -s.z).normalized()
		(b[0] as Node3D).global_transform = Transform3D(Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(n, 0.7))), Vector3(q.x, s.x - 0.42, q.y))

# --- Zodiac ----------------------------------------------------------------------------------------

func _zodiacs() -> void:
	var l: Array = act.get("zodiac", [])
	var tr0 = tm.actors[0].tr
	var p: Vector2 = tr0.pos(0.0)
	var d: Vector2 = tr0.dir(0.0)
	var r: Vector2 = tm._windward(d)
	if not l.is_empty():
		main.zodiacs.set_process(false)
		main.zodiacs._rng.seed = 5
		main.zodiacs.visible = true
	for o: Dictionary in l:
		var oo := o.duplicate()
		if act.has("ondule"):
			oo["ondule"] = act.ondule
		var tr = tm._track(p + d * float(o.f) + r * float(o.w), d, 0.0, float(o.get("v", act.v)), oo)
		var t0: float = tm.t
		var b = main.zodiacs.spawn_at(tr.pos(t0), tm._yaw(tr.dir(t0)))
		main.props.dyn_obstacles.erase(b.obs)
		b.natural = false
		zods.append([b, tr])

# --- Dauphins --------------------------------------------------------------------------------------

func _dauphins() -> void:
	var l: Array = act.get("dauphins", [])
	if l.is_empty():
		return
	var de: Node = main.dolphins
	while de.prepare():
		pass
	de._rng.seed = 9
	de.visible = true
	for i in mini(l.size(), Dauphin.MAX_DOLPHINS):
		var o: Dictionary = l[i]
		var d := Dauphin.Dol.new()
		d.id = i
		d.scl = float(o.get("taille", 0.95))
		d.phase = i * 1.7
		d.ph_a = i * 2.1
		d.turns = int(o.get("tours", 0))
		var v := float(o.get("v", act.v))
		d.spd = v
		d.jump_v = float(o.get("saut", 8.4))
		d.st = Dauphin.St.SWIM
		var tr = tm.actors[0].tr
		var t := float(tm.ev.ap) + float(o.t)
		var dir: Vector2 = tr.dir(t)
		var w: Vector2 = tm._windward(dir)
		var route: Vector2 = dir.rotated(deg_to_rad(float(o.get("ang", 0.0))))
		d.hdg = atan2(route.x, route.y)
		de._spawn_node(d)
		var dur := (d.jump_v + sqrt(maxf(d.jump_v * d.jump_v - 2.0 * Dauphin.G * 0.8, 0.0))) / Dauphin.G
		d.air_T = dur
		dols.append([d, {"t0": t - d.jump_v / Dauphin.G, "t1": t - d.jump_v / Dauphin.G + dur, "p": tr.pos(t) + dir * float(o.f) + w * float(o.w),
			"v": route * v, "t": t, "sorti": false, "entre": false}])

## Nage, saut balistique et plongée, calculés depuis l'instant du plan.
func _nage(dt: float) -> void:
	if dols.is_empty():
		return
	var de: Node = main.dolphins
	de.visible = true
	for i in range(_late.size() - 1, -1, -1):
		_late[i][0] -= dt
		if _late[i][0] <= 0.0:
			var e: Array = _late.pop_at(i)
			de._burst(e[1], e[2], e[3], Dauphin.K_COLUMN)
	for x: Array in dols:
		var d = x[0]
		var o: Dictionary = x[1]
		var q: Vector2 = o.p + (o.v as Vector2) * (tm.t - float(o.t))
		var wy: float = main.waves.sample(q.x, q.y, main.time_s).x
		var f2: Vector2 = (o.v as Vector2).normalized()
		d.wy = wy
		if tm.t >= o.t0 and tm.t < o.t1:
			var s: float = tm.t - o.t0
			var p0: Vector2 = o.p + (o.v as Vector2) * (float(o.t0) - float(o.t))
			if not o.has("y0"):
				o["y0"] = main.waves.sample(p0.x, p0.y, tm._base + float(o.t0)).x - 0.8
			d.st = Dauphin.St.AIR
			d.air_t = s
			d.vy = d.jump_v - Dauphin.G * s
			d.pos = Vector3(q.x, float(o.y0) + d.jump_v * s - 0.5 * Dauphin.G * s * s, q.y)
			if not o.sorti and d.pos.y > wy - 0.1:
				o.sorti = true
				de._splash(Vector3(q.x, wy, q.y), f2, 0.7, true)
			elif o.sorti and not o.entre and d.vy < 0.0 and d.pos.y < wy + 0.1:
				o.entre = true
				de._splash(Vector3(q.x, wy, q.y), f2, 0.85, false)
				_late.append_array(de._late)
				de._late.clear()
		else:
			d.st = Dauphin.St.SWIM
			d.phase += 3.2 * dt
			var avant_saut: float = o.t0 - tm.t
			var off := -0.55 + 0.35 * sin(d.phase)
			if avant_saut > 0.0:
				off = lerpf(off, -0.8, 1.0 - smoothstep(0.0, 0.9, avant_saut))
				d.voff = lerpf(0.0, d.jump_v, 1.0 - smoothstep(0.0, 0.35, avant_saut))
			else:
				off = -0.8 - 1.6 * smoothstep(0.0, 0.8, -avant_saut)
				d.voff = -2.5
			d.pos = Vector3(q.x, wy + off, q.y)
		de._apply(d, dt)

# --- Chute, bouée ----------------------------------------------------------------------------------

func _chute() -> void:
	if not act.has("chute") or _tomb:
		return
	var o: Dictionary = act.chute
	if tm.t < float(tm.ev.ap) + float(o.get("t", 0.0)):
		return
	_tomb = true
	var w: Windsurfer = main.player
	w.chute_ok = true
	w._fall_fading = true       # pas de fondu au noir ni de remise en route pendant le plan
	w._fall(str(o.get("k", "catapult")), "")
	w.chute_ok = false

## Vrai quand ce rider est tombé : il n'est plus sur son tracé.
func tombe(w: Windsurfer) -> bool:
	return _tomb and w == main.player

func _poser_bouees() -> void:
	var l: Array = act.get("bouees", [])
	if l.is_empty():
		return
	var rc: Node = main.race
	rc._make_meshes()
	var tr = tm.actors[0].tr
	var p: Vector2 = tr.pos(tm.ev.ap)
	var d: Vector2 = tr.dir(tm.ev.ap)
	# côté intérieur du virage
	var r: Vector2 = d.orthogonal() * signf(tr.rate(tm.ev.ap))
	for o: Array in l:
		var n := Node3D.new()
		n.top_level = true
		var mi := MeshInstance3D.new()
		mi.mesh = rc._mark_mesh
		mi.material_override = rc._mat
		mi.position.y = 0.8
		mi.set_instance_shader_parameter("y_off", 0.8)
		mi.set_instance_shader_parameter("xray", 0.0)
		n.add_child(mi)
		for f in 2:
			var q := MeshInstance3D.new()
			q.mesh = rc._logo_mesh
			q.scale = Vector3(0.735, 0.735, 1.0)
			q.rotation.y = f * PI
			q.position = Vector3(sin(f * PI), 0.0, cos(f * PI)) * 0.784 + Vector3(0.0, 0.8, 0.0)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(q)
		n.scale = Vector3.ONE * 1.35
		add_child(n)
		_bouees.append([n, p + d * float(o[0]) + r * float(o[1])])

# --- Foudre ----------------------------------------------------------------------------------------

static func _eclat(s: float, tenue: float) -> float:
	if s < 0.0:
		return 0.0
	# montée sèche, tenue qui vibre à peine, extinction
	var a := smoothstep(0.0, 0.035, s) * (1.0 - smoothstep(tenue, tenue + 0.28, s))
	return a * (1.0 - 0.16 * smoothstep(0.05, 0.1, s) * (1.0 - smoothstep(0.13, 0.19, s)))

## Ciel de l'image : la foudre du plan, après la météo.
func ciel() -> void:
	if main == null:
		return
	if _mer == "storm":
		main._murk = 1.0
		main.post_mat.set_shader_parameter("murk", 1.0)
	var k := 0.0
	var sil := 0.0
	for e: Array in _flash:
		var x: float = _eclat(tm._scr - float(e[0]), float(e[1])) * float(e[2])
		if x > k:
			k = x
			sil = e[3]
	_lumiere(k, sil)
	_noircir(k * sil)
	if k <= 0.0:
		if _panneau != null:
			_panneau.visible = false
		return
	if _panneau == null:
		_panneau = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1500.0, 820.0)
		_panneau_mat = ShaderMaterial.new()
		_panneau_mat.shader = load("res://shaders/lightning.gdshader")
		q.material = _panneau_mat
		_panneau.mesh = q
		_panneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_panneau.top_level = true
		add_child(_panneau)
	# derrière le rider, l'arc un peu à côté de lui
	var cm: Camera3D = tm.camera
	var v := _cible - cm.global_position
	var an := atan2(v.x, v.z) + deg_to_rad(cm.fov) * 0.22
	var ech := clampf(cm.fov / 34.0, 0.22, 1.6)
	var el := atan2(v.y, Vector2(v.x, v.z).length())
	_panneau.global_position = cm.global_position + Vector3(sin(an) * 1500.0, 1500.0 * tan(clampf(el, -0.2, 0.9)) + 60.0 * ech, cos(an) * 1500.0)
	_panneau.rotation = Vector3(0.0, an + PI, 0.0)
	_panneau.scale = Vector3.ONE * ech
	_panneau.visible = true
	_panneau_mat.set_shader_parameter("flash", k * 1.5)
	_panneau_mat.set_shader_parameter("bolt", 1.0)
	_panneau_mat.set_shader_parameter("seed", 0.37)

func _noircir(f: float) -> void:
	if f <= 0.0:
		if _noir != null:
			_noir.visible = false
		return
	if _noir == null:
		_noir = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.0, 2.0)
		var mt := ShaderMaterial.new()
		mt.shader = load("res://shaders/trailer_silhouette.gdshader")
		mt.render_priority = 119
		q.material = mt
		_noir.mesh = q
		_noir.extra_cull_margin = 16384.0
		_noir.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_noir.top_level = true
		add_child(_noir)
	var g: Transform3D = tm.camera.global_transform
	_noir.global_position = g.origin - g.basis.z * 2.0
	_noir.visible = true
	var mat := (_noir.mesh as QuadMesh).material as ShaderMaterial
	mat.set_shader_parameter("force", minf(f * 1.05, 0.97))
	mat.set_shader_parameter("portee", maxf(2.0 * (_cible - g.origin).length(), 30.0))

## k = force de l'éclair, sil = 1 : tout ce qui est devant devient noir ; 0 : la mer entière s'éclaire.
func _lumiere(k: float, sil: float) -> void:
	var sky: Node = main.sky
	if k <= 0.0:
		if not _lumieres.is_empty():
			sky.env.background_energy_multiplier = 1.0
			sky.sun.light_energy = _lumieres[0]
			sky.env.ambient_light_energy = _lumieres[1]
			sky.env.ambient_light_sky_contribution = _lumieres[2]
			sky.env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			_lumieres.clear()
		return
	if _lumieres.is_empty() or tm._lum.has("cles"):
		_lumieres = [sky.sun.light_energy, sky.env.ambient_light_energy, sky.env.ambient_light_sky_contribution]
	sky.env.background_energy_multiplier = 1.0 + k * lerpf(0.9, 1.9, sil)
	sky.sun.light_energy = _lumieres[0] * (1.0 + k * lerpf(2.4, -0.95, sil))
	sky.env.ambient_light_energy = _lumieres[1] * (1.0 + k * lerpf(1.1, -0.85, sil))
	# le ciel de l'éclair n'éclaire pas ce qui est devant lui
	sky.env.ambient_light_sky_contribution = _lumieres[2] * (1.0 - k * sil)
	sky.env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if k * sil > 0.5 else Environment.REFLECTION_SOURCE_SKY

# --- Caméra ----------------------------------------------------------------------------------------

## Le rider suivi : [place, hauteur visée, eau lissée].
func sujet(i: float, hero: Vector2, hy: float, hw: float) -> Array:
	var n: int = tm.actors.size()
	i = clampf(i, 0.0, n - 1.0)
	if i <= 0.0:
		return [hero, hy, hw]
	var a := int(i)
	var u := i - a
	var l := []
	for j in ([a, a + 1] if u > 0.0 else [a]):
		if j == 0:
			l.append([hero, hy, hw])
			continue
		if not _tables.has(j):
			_tables[j] = tm._tables_de(tm.actors[j])
		l.append([tm.actors[j].tr.pos(tm.t), tm._tab(_tables[j][1], tm.t), tm._tab(_tables[j][0], tm.t)])
	if l.size() == 1:
		return l[0]
	return [(l[0][0] as Vector2).lerp(l[1][0], u), lerpf(l[0][1], l[1][1], u), lerpf(l[0][2], l[1][2], u)]

func _tete_de(j: int, dt: float) -> Vector3:
	var a: Dictionary = tm.actors[j]
	var w: Windsurfer = a.w
	var q: Vector2 = a.tr.pos(tm.t)
	var h: Vector3 = w.rider.head_global()
	var o := h if tombe(w) else h - Vector3(q.x, 0.0, q.y)
	# seul l'écart au tracé est adouci : la tête ne traîne pas derrière la vitesse
	var base := Vector3.ZERO if tombe(w) else Vector3(q.x, 0.0, q.y)
	var key := [w, tombe(w)]
	var tau := 0.012 if cam.has("dlog") and tm._scr < tm._screen_at(float(tm.ev.tk)) + 0.3 else 0.09      # dans ses yeux : aucun retard
	var v: Vector3 = (_hd[key] as Vector3).lerp(o, 1.0 - exp(-dt / tau)) if _hd.has(key) else o
	if _hd.has(key) and bool(tm._lum.get("storm", false)):
		v.y = lerpf(_hd[key].y, o.y, 1.0 - exp(-dt / 0.02))      # lames énormes : il monte de 5 m/s, en gros plan le retard le sortait du cadre
	_hd[key] = v
	return base + _hd[key]

func tete(i: float, dt: float) -> Vector3:
	i = clampf(i, 0.0, tm.actors.size() - 1.0)
	var a := int(i)
	var p := _tete_de(a, dt)
	return p.lerp(_tete_de(a + 1, dt), i - a) if i - a > 0.0 else p

## Eau moyenne autour de l'objectif : la ligne d'eau danse, elle ne tressaute pas.
func _eau_douce(p: Vector3) -> float:
	var v: Vector2 = tm.actors[0].tr.dir(tm.t) * tm.actors[0].tr.speed(tm.t) * tm._ch("k", tm._scr)
	var s := 0.0
	for i in 7:
		var u := (i - 3) * 0.07
		s += main.waves.sample(p.x + v.x * u, p.z + v.y * u, main.time_s + u).x
	return s / 7.0

## Vue de très loin en STORM : 0 = rien ne cache le rider, négatif = mètres de vague devant lui. Le début du plan est
## choisi (_wave_time) pour que la mer s'ouvre au bon moment.
func cache(p: Vector2, d: Vector2, base: float) -> float:
	var o: Array = cam.degage
	var r: Vector2 = tm._windward(d) * (-1.0 if bool(c.get("cote", false)) else 1.0)
	var az := deg_to_rad(float(o[0]))
	var k: float = float(c.get("kd", 1.0))
	var pire := 0.0
	var ap := p + d * float(act.v) * float(tm.ev.ap)
	var h: float = float(act.get("h", 0.0)) * float(c.get("kh", 1.0))
	var fi := p + d * float(act.v) * float(tm.ev.ld)
	var y0: float = main.waves.sample(p.x, p.y, base).x
	var y1: float = main.waves.sample(fi.x, fi.y, base + float(tm.ev.ld)).x
	for u: float in [0.2, 0.5, 0.8]:
		var tt: float = float(tm.ev.ld) * u
		var q := p + d * float(act.v) * tt
		var ce := (ap if not cam.has("dlog") else q) + (d * cos(az) + r * sin(az)) * float(o[1]) * k
		var t := base + tt
		var so := q if cam.has("dlog") else ap
		var cy: float = main.waves.sample(so.x, so.y, t).x + float(o[2])
		cy = maxf(cy, main.waves.sample(ce.x, ce.y, t).x + 1.5)
		var hy: float = lerpf(y0, y1, u) + h * 4.0 * u * (1.0 - u) + 1.0
		for i in 16:
			var f := (i + 0.5) / 16.0
			var x := ce.lerp(q, f)
			pire = minf(pire, lerpf(cy, hy, f) - main.waves.sample(x.x, x.y, t).x - 2.5)
	return pire

func _sous_eau() -> bool:
	if str(_opt("masque", "")) in ["plonge", "ressort"]:
		return true
	for k in cam.get("cles", []):
		if float(k[2].get("ras", 0.0)) > 0.0:
			return true
	return false

## Place et cible de la caméra : [place, cible, regarde la route 0..1].
func cadre(p: Vector3, tgt: Vector3, off: Vector2, s: float, dt: float) -> Array:
	var qui: float = tm._ch("qui", s)
	var yeux: float = tm._ch("yeux", s)
	var vt: float = tm._ch("tete", s)
	if _cam_planche():
		return _sur_la_planche(s, dt)
	if vt > 0.0 or yeux > 0.0:
		var h := tete(qui, dt)
		if yeux > 0.0:
			p = p.lerp(h + Vector3(off.x, tm._ch("y", s), off.y), yeux)
		if vt > 0.0:
			tgt = tgt.lerp(h + Vector3(0.0, tm._ch("lh", s) * (1.0 - vt), 0.0), vt)
	return [p, tgt]

func _cam_planche() -> bool:
	return bool(cam.get("planche", false))

## Fixée à la coque : elle tape, gîte et pique avec elle.
func _sur_la_planche(s: float, dt: float) -> Array:
	var w: Windsurfer = main.player
	var hx := w.hull.global_transform
	var b := hx.basis.orthonormalized()
	var sg: float = w.side * float(tm._keys.sg)
	var p := hx.origin + b * Vector3(tm._ch("w", s) * sg, tm._ch("y", s), -tm._ch("f", s))
	# la tête tant qu'il tient, puis son corps qui part
	var h := w.rider.head_global() as Vector3
	h.y -= 0.35
	h.y = maxf(h.y, tm._sea_y(h.x, h.z) + 0.15)
	if not _cible_ok:
		_cible = h
		_cible_ok = true
	_cible = (_cible + w.vh * dt).lerp(h, 1.0 - exp(-dt / 0.1))
	return [p, _cible]

func sol(y0: float, p: Vector3) -> float:
	if _cam_planche():
		return tm._sea_y(p.x, p.z) + 0.1
	if tm._ch("ras", tm._scr) > 0.0:
		return main.terrain.height_fast(p.x, p.z) + 0.6
	return y0

## Hauteur comptée de l'eau sous l'objectif.
func ras(p: Vector3, s: float) -> Vector3:
	var r: float = tm._ch("ras", s)
	if r > 0.0:
		p.y = lerpf(p.y, _eau_douce(p) + float(tm._ch("y", s)), r)
	return p

## Une fois la caméra posée : tête cachée si on est dedans, eau sur l'objectif, voile qui passe.
func apres(tgt: Vector3, s: float) -> void:
	if not _cam_planche():
		_cible = tgt
	var cm: Camera3D = tm.camera
	for a: Dictionary in tm.actors:
		var w: Windsurfer = a.w
		w.rider.hide_head = tm._ch("yeux", s) > 0.0 and cm.global_position.distance_to(w.rider.head_global()) < 0.42
	_passer_voile(s)
	_passer_eau(s)

func flou() -> float:
	return float(c.get("flou", 1.0)) * float(cam.get("flou", 1.0))      # 1 : le flou prévu par la caméra

# --- Voile devant l'objectif -----------------------------------------------------------------------

## Copie de la voile du héros, vivante (même maillage, mêmes couleurs), doublée d'une toile : la fenêtre ne perce pas.
func _faire_voile() -> void:
	if _voile != null:
		_voile.queue_free()
	_voile = Node3D.new()
	_voile.top_level = true
	add_child(_voile)
	var j := 0
	var rg = tm.actors[j].w.rig
	if rg == null or rg._sail_mi == null:
		return
	if _dos_mat == null:
		_dos_mat = StandardMaterial3D.new()
		_dos_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dos_mat.albedo_color = Color(0.05, 0.06, 0.08)
		_dos_mat.roughness = 0.35
	for src: MeshInstance3D in [rg._sail_mi, rg._parts_mi, rg._sail_mi]:
		var m := MeshInstance3D.new()
		m.mesh = src.mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 50.0
		m.transform = src.transform
		_voile.add_child(m)
	var dos := _voile.get_child(2) as MeshInstance3D
	dos.material_override = _dos_mat
	dos.position.x -= 0.02
	_voile.visible = false

func _passer_voile(s: float) -> void:
	if _voile == null:
		return
	var sort := str(_opt("masque", "")) == "sort"
	var u: float = s - float(tm.duration()) if sort else s      # 0 = image couverte
	if absf(u) > T_VOILE or _voile.get_child_count() == 0:
		_voile.visible = false
		return
	var cm: Camera3D = tm.camera
	var vs: Vector2 = tm.get_viewport_rect().size
	var tx := tan(deg_to_rad(cm.fov) * 0.5) * maxf(vs.x / maxf(vs.y, 1.0), 1.0)
	var d := 0.58 / tx                                         # 1,16 m de voile dans la largeur de l'image
	# mât devant, de gauche à droite, un peu penché ; la vitesse est la même avant et après la coupe
	var b := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
	b = Basis(Vector3.BACK, deg_to_rad(-9.0)) * b
	var centre := b * Vector3(0.0, 2.75, 1.0)
	var x := Transform3D(b, Vector3(u * V_VOILE, 0.0, -d) - centre)
	_voile.global_transform = cm.global_transform * x
	_voile.visible = true

# --- Objectif à moitié ou tout entier sous l'eau ---------------------------------------------------

func _faire_eau() -> void:
	if _eau != null:
		return
	_eau = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	_eau_mat = ShaderMaterial.new()
	_eau_mat.shader = load("res://shaders/trailer_eau.gdshader")
	_eau_mat.render_priority = 120
	q.material = _eau_mat
	_eau.mesh = q
	_eau.extra_cull_margin = 16384.0
	_eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eau.top_level = true
	_eau.visible = false
	add_child(_eau)

## Les foils se verraient à travers la surface : copies dessinées par-dessus l'eau, sous la ligne.
func _foils_sous_l_eau(l: Vector3, s: float, jour: float, sol: Vector3) -> void:
	for a: Dictionary in tm.actors:
		var w: Windsurfer = a.w
		var src: MeshInstance3D = w._foil_mi
		if src == null or not is_instance_valid(src) or not w.foil:
			continue
		if not _foils.has(src):
			var m := MeshInstance3D.new()
			m.mesh = src.mesh
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mt := ShaderMaterial.new()
			mt.shader = load("res://shaders/trailer_foil.gdshader")
			mt.render_priority = 121
			m.material_override = mt
			src.add_child(m)
			_foils[src] = m
		var mat := (_foils[src] as MeshInstance3D).material_override as ShaderMaterial
		var q := src.global_position
		mat.set_shader_parameter("ligne", l)
		mat.set_shader_parameter("tv", s)
		mat.set_shader_parameter("eau_y", tm._sea_y(q.x, q.z))
		mat.set_shader_parameter("jour", jour)
		mat.set_shader_parameter("soleil", sol)

func _passer_eau(s: float) -> void:
	if _eau == null or not _sous_eau():
		return
	var cm: Camera3D = tm.camera
	if cm._uw_veil != null:
		cm._uw_veil.visible = false
	var g := cm.global_transform
	var vs: Vector2 = tm.get_viewport_rect().size
	var ty := tan(deg_to_rad(cm.fov) * 0.5)
	var tx := ty * vs.x / maxf(vs.y, 1.0)
	const D := 0.45
	var l := Vector3.ZERO
	var av := -g.basis.z
	for i in 3:
		# là où le bord du hublot coupe l'eau, à gauche, au milieu, à droite
		var q := g.origin + av * D + g.basis.x * (i - 1) * tx * D
		l[i] = (tm._sea_y(q.x, q.z) - q.y) / maxf(g.basis.y.y, 0.3) / (ty * D)
	var prof: float = tm._sea_y(g.origin.x, g.origin.z) - g.origin.y
	var m := str(_opt("masque", ""))
	var u := 9.0
	if m == "plonge":
		u = s - float(tm.duration())
	elif m == "ressort":
		u = s
	var sk: Node = main.sky
	var jour: float = clampf(float(sk.sun.light_energy) * 0.5 + 0.3, 0.25, 1.1) * (0.45 if _mer == "storm" else 1.0)
	_eau.global_position = g.origin + av * 2.0
	_eau.visible = prof > -3.0 or absf(u) < T_ECUME
	_foils_sous_l_eau(l, s, jour, sk.sun.global_basis.z)
	_eau_mat.set_shader_parameter("ligne", l)
	_eau_mat.set_shader_parameter("prof", prof)
	_eau_mat.set_shader_parameter("tv", s if absf(u) > 8.0 else u)
	_eau_mat.set_shader_parameter("ecume", 1.0 - smoothstep(0.1, T_ECUME, absf(u)) if absf(u) < 8.0 else 0.0)
	_eau_mat.set_shader_parameter("couvre", 1.0 - smoothstep(0.0, 0.16, absf(u)) if absf(u) < 8.0 else 0.0)
	_eau_mat.set_shader_parameter("soleil", sk.sun.global_basis.z)
	_eau_mat.set_shader_parameter("jour", jour)
