extends Node3D
## Vagues qui percutent les rochers (14 déc., remi : « ajoute de l'écume et des particules sur
## les rochers quand une vague percute, dont les rochers de Hookoka »).
## 25 déc. (remi : « pas assez de gros jets de blanc sur les rochers quand il y a de la mer ») :
##   - toute la côte rocheuse compte, plus seulement les rochers isolés. Les points d'impact sont
##     lus dans le relief autour de la caméra (trait de côte raide), par cases, au fil du jeu : rien
##     n'est figé, une île déplacée garde ses gerbes ;
##   - la vague est lue devant le rocher, côté large. Avant, elle l'était sous le rocher, où le fond
##     sort de l'eau : hauteur presque nulle, 2 rochers sur 3 ne giclaient jamais ;
##   - toutes les gerbes tiennent dans un seul appel de dessin (shaders/rock_jet.gdshader).
## Chaque point est relu environ une fois par seconde : on calcule quand la prochaine crête le touche
## et la gerbe part à cette heure-là. La nappe d'écume au pied reste dans ocean.gdshader (rk_*).
## Créé par main après les props (preload, sans class_name).

const JET_SHADER := "res://shaders/rock_jet.gdshader"
const NOISE_PATH := "res://assets/fx/spray_noise.png"
const MAX_ROCKS := 24       # identique au shader de la mer
const NEAR := 230.0         # nappes d'écume : rayon autour de la caméra
const FAR := 380.0          # gerbes : rayon autour de la caméra
const CELL := 60.0
const JETS := 40            # identique à rock_jet.gdshader
const JET_K := 72           # identique à rock_jet.gdshader
const SCAN := 4.0           # pas de lecture du relief (m)
const SPACING := 12.0       # un point d'impact par tronçon de côte de cette longueur
const STEEP := 0.35         # pente du rivage : au-dessus, c'est de la roche ; en dessous, une plage
const AHEAD := 8.0          # la vague est lue à cette distance devant la roche
const CYCLE := 1.0          # chaque point est relu à ce rythme (s)
const H_MAX := 15.0

var main: Node
var _rocks: Array[Vector4] = []        # x, z, rayon à fleur d'eau, hauteur du sommet
var _sites: Array = []                 # points d'impact : [position, normale vers la terre (nulle = rocher), rayon]
var _grid := {}                        # case -> indices de points
var _scanned := {}                     # cases dont la côte a été lue
var _ring: Array[Vector2i] = []        # cases autour de la caméra, de la plus proche à la plus loin
var _hit_t := {}                       # indice -> heure du dernier choc
var _amp := {}                         # indice -> hauteur de la dernière vague lue
var _near := PackedInt32Array()        # points à portée
var _idx := 0
var _cur := 0.0                        # avancement de la relecture dans _near
var _due: Array = []                   # chocs à venir : [heure, indice, sens, amplitude]
var _tick := 0.0
var _refresh_in := 0
var _last_t := 0.0
var _rng := RandomNumberGenerator.new()
var _mm: MultiMeshInstance3D
var _mat: ShaderMaterial
var _ja := PackedVector4Array()
var _jb := PackedVector4Array()
var _jend := PackedFloat32Array()      # heure de fin de chaque gerbe
var _a := PackedVector4Array()
var _t := PackedFloat32Array()

func setup(p_main: Node) -> void:
	main = p_main
	top_level = true
	_rng.randomize()
	_collect()
	var n := ceili(FAR / CELL)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if Vector2(i, j).length() <= n + 0.5:
				_ring.append(Vector2i(i, j))
	_ring.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	_a.resize(MAX_ROCKS)
	_t.resize(MAX_ROCKS)
	_ja.resize(JETS)
	_jb.resize(JETS)
	_jend.resize(JETS)
	_mat = ShaderMaterial.new()
	_mat.shader = load(JET_SHADER)
	_mat.set_shader_parameter("noise_tex", load(NOISE_PATH))
	_mat.render_priority = -1   # après la mer, avant la voile (comme spray_fx)
	var q := QuadMesh.new()
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = JETS * JET_K
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-FAR - 60.0, -10.0, -FAR - 60.0), Vector3(2.0 * FAR + 120.0, 60.0, 2.0 * FAR + 120.0))
	_mm.visible = false
	add_child(_mm)

## Rochers qui sortent de l'eau ou affleurent : écueils de la carte, têtes de récif, gros blocs
## du décor posés dans l'eau (granit de Frénétrat, lave de Hookoka).
func _collect() -> void:
	var terrain: Terrain = main.terrain
	if Terrain.is_bretagne():
		for r: Vector4 in Terrain.PG_BRETAGNE.BaseSousMarine.foam_rocks():
			_add(r)
	for r: Vector4 in Terrain.rocks():
		if r.w > -0.8:
			_add(Vector4(r.x, r.y, r.z * 0.55, r.w))
	for r: Vector4 in Terrain.reef_heads():
		if r.w > -0.8:
			_add(Vector4(r.x, r.y, r.z * 0.5, r.w))
	var props = main.props
	# parc éolien offshore de Port Gwen : gerbes au pied des fondations
	var wf = props.get("farm") if props else null
	if wf != null:
		for r: Vector4 in wf.foam_rocks():
			_add(r)
	var par = props.get("parcours") if props else null
	if par != null:
		for r: Vector4 in par.foam_rocks():
			_add(r)
	if Terrain.is_bretagne():
		for r: Vector4 in load("res://scripts/world/bretagne/bunkers.gd").call("foam_rocks", terrain.height):
			_add(r)
	# Porz Gwenn : les obstacles « rochers » sont les mêmes blocs que Terrain.rocks()
	if props and not Terrain.is_porz():
		for o in props.obstacles:
			if o.size() >= 5 and str(o[4]) == "Dans les rochers !":
				var p: Vector2 = o[0]
				_add(Vector4(p.x, p.y, float(o[2]), float(o[3])))
		var lst = props.get("_rock_list")
		if lst is Array:
			for e in lst:
				var tr: Transform3D = e[0]
				var s := tr.basis.x.length()
				var h := terrain.height(tr.origin.x, tr.origin.z)
				# dans l'eau (fond entre -3 m et la laisse) et assez gros pour faire face aux vagues
				if s >= 1.6 and h < 0.2 and h > -3.5:
					_add(Vector4(tr.origin.x, tr.origin.z, s * 0.7, tr.origin.y + tr.basis.y.length()))
	# roche posée dans l'eau par le décor (fort, phares, digues) : absente du relief et de Terrain.rocks()
	if props and Terrain.is_porz():
		for o in props.obstacles:
			var nm := str(o[4]).to_lower() if o.size() >= 5 else ""
			if nm == "dans les rochers !" or not (nm.contains("roche") or nm.contains("digue")):
				continue
			var c: Vector2 = o[0]
			if _ground(c.x, c.y) < 0.0:
				_ring_sites(Vector4(c.x, c.y, float(o[2]), float(o[3])))

func _add(r: Vector4) -> void:
	_rocks.append(r)
	_site(Vector2(r.x, r.y), Vector2.ZERO, r.z)

var _extra: Array = []                 # [case, indice] des rochers posés pour une manche de tournoi

## Rochers d'une manche (course_nature.gd) : remplacent ceux de la manche d'avant.
func set_extra(list: Array) -> void:
	for e: Array in _extra:
		var cell: PackedInt32Array = _grid[e[0]]
		cell.remove_at(cell.find(e[1]))
		_grid[e[0]] = cell
	_extra = []
	for r: Vector4 in list:
		_extra.append([Vector2i(floori(r.x / CELL), floori(r.y / CELL)), _sites.size()])
		_site(Vector2(r.x, r.y), Vector2.ZERO, r.z)
	_refresh_in = 0

## Gros massif rond : un point d'impact par tronçon de son tour, tourné vers son centre.
func _ring_sites(r: Vector4) -> void:
	if r.z < 6.0:
		_add(r)
		return
	var n := ceili(TAU * r.z / SPACING)
	for k in n:
		var d := Vector2.from_angle(TAU * k / n)
		_site(Vector2(r.x, r.y) + d * r.z, -d, 3.0)

func _site(p: Vector2, n: Vector2, rad: float) -> void:
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not _grid.has(key):
		_grid[key] = PackedInt32Array()
	_grid[key].append(_sites.size())
	_sites.append([p, n, rad])

## Hauteur du relief pour chercher la côte : la grille de la map si elle existe, sinon l'image du fond.
func _ground(x: float, z: float) -> float:
	return Terrain.PG.height(x, z) if (Terrain.is_porz() or Terrain.is_bretagne()) else main.terrain.height_fast(x, z)

## Trait de côte rocheux d'une case : là où le sol sort de l'eau avec une pente raide.
func _scan(key: Vector2i) -> void:
	_scanned[key] = true
	var n := int(CELL / SCAN)
	var ox := key.x * CELL
	var oz := key.y * CELL
	var w := n + 1
	var h := PackedFloat32Array()
	h.resize(w * w)
	for j in w:
		for i in w:
			h[j * w + i] = _ground(ox + i * SCAN, oz + j * SCAN)
	var seen := {}
	for j in n:
		for i in n:
			var a := h[j * w + i]
			var b := h[j * w + i + 1]
			var c := h[(j + 1) * w + i]
			if (a > 0.0) == (b > 0.0) and (a > 0.0) == (c > 0.0):
				continue
			var g := Vector2(b - a, c - a) / SCAN
			var s := g.length()
			if s < STEEP:
				continue
			# au plus une fois par tronçon ; le point est ramené sur la ligne d'eau
			var p := Vector2(ox + i * SCAN, oz + j * SCAN) - g / s * clampf(a / s, -SCAN, SCAN)
			var bk := Vector2i(floori(p.x / SPACING), floori(p.y / SPACING))
			if seen.has(bk):
				continue
			seen[bk] = true
			_site(p, g / s, 3.0)

## Appelé chaque image par main (après ocean.tick).
func tick(cam: Vector3, t: float, dt: float) -> void:
	var waves = main.waves
	if waves == null:
		return
	if absf(t - _last_t) > 3.0:   # l'horloge a sauté : plus rien de valable en attente
		_due.clear()
		_jb.fill(Vector4.ZERO)
		_jend.fill(-1.0e6)
		_hit_t.clear()
	_last_t = t
	var spray_on: bool = Settings.qv("embruns", true)
	_mm.visible = spray_on
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.15
		if _refresh_in <= 0:
			_refresh_in = 0 if _refresh(cam) else 3
		_refresh_in -= 1
		_foam(cam)
	_read(waves, t, dt)
	var fired := false
	for k in range(_due.size() - 1, -1, -1):
		var e: Array = _due[k]
		if t < e[0]:
			continue
		_due.remove_at(k)
		_hit_t[e[1]] = e[0]
		if spray_on and _fire(e, waves, cam, t):
			fired = true
	if fired:
		_mat.set_shader_parameter("jet_a", _ja)
		_mat.set_shader_parameter("jet_b", _jb)
	_mm.global_position = Vector3(cam.x, 0.0, cam.z)
	_mat.set_shader_parameter("time_s", t)

## Points d'impact à portée. La côte est lue petit à petit, les cases proches d'abord.
## Vrai s'il reste des cases à lire.
func _refresh(cam: Vector3) -> bool:
	var c := Vector2i(floori(cam.x / CELL), floori(cam.z / CELL))
	var budget := 3
	_near.clear()
	for o in _ring:
		var key := c + o
		if budget > 0 and not _scanned.has(key):
			_scan(key)
			budget -= 1
		if _grid.has(key):
			_near.append_array(_grid[key])
	var om := main.ocean.mat as ShaderMaterial
	var st = om.get_shader_parameter("storm")
	var storm := clampf(float(st) if st != null else 0.0, 0.0, 1.0)
	_mat.set_shader_parameter("foam_c", Color(0.92, 0.94, 0.95).lerp(Color(0.8, 0.82, 0.84), storm * 0.4))
	_mat.set_shader_parameter("sky_k", 1.0 - 0.45 * storm)
	_mat.set_shader_parameter("wind", Settings.wind_to_dir() * Settings.wind_ms())
	return budget <= 0

## Relit une partie des points (tous en CYCLE secondes) et note les chocs de la seconde qui vient.
func _read(waves, t: float, dt: float) -> void:
	var n := _near.size()
	if n == 0 or dt <= 0.0:
		return
	# pulsation et vitesse de la plus grande vague de chaque famille (0 = houle, 1 = mer du vent, 2 = vagues de bord)
	var om := [0.0, 0.0, 0.0]
	var sp := [1.0, 1.0, 1.0]
	var top := [0.0, 0.0, 0.0]
	for i in waves.a_list.size():
		var k := int(waves.b_list[i].z + 0.5)
		if waves.a_list[i].w > top[k]:
			top[k] = waves.a_list[i].w
			sp[k] = waves.b_list[i].w
			om[k] = TAU / waves.a_list[i].z * waves.b_list[i].w
	_cur += minf(n * dt / CYCLE, 40.0)
	while _cur >= 1.0:
		_cur -= 1.0
		_idx = (_idx + 1) % n
		var i := _near[_idx]
		var s: Array = _sites[i]
		var p: Vector2 = s[0]
		var nrm: Vector2 = s[1]
		# parmi les vagues qui le touchent dans la seconde qui vient, on garde la plus haute
		var amp := 0.0      # plus haute vague lue (liseré d'écume)
		var hit := 0.0
		var hit_t := 0.0
		var dir := Vector2.ZERO
		for k in 3:
			if om[k] <= 0.0:
				continue
			var d: Vector2 = waves.dir_of(k, p.x, p.y).normalized()
			# une côte ne reçoit que les vagues qui viennent vers elle ; un rocher, toutes
			var face := 1.0 if nrm == Vector2.ZERO else smoothstep(0.0, 0.6, d.dot(nrm))
			if face <= 0.0:
				continue
			var q: Vector2 = p - (d if nrm == Vector2.ZERO else nrm) * (AHEAD + (s[2] if nrm == Vector2.ZERO else 0.0))
			var ph: Vector4 = waves.phase_of(k, q.x, q.y, t)
			var h := ph.z * face
			amp = maxf(amp, h)
			if h < 0.25 or h <= hit:
				continue
			# heure d'arrivée : la crête (sinus = 1) passe au point de lecture, puis parcourt AHEAD
			var per: float = TAU / om[k]
			var te := fposmod((atan2(ph.x, ph.y) - PI * 0.5) / om[k] + AHEAD / sp[k], per)
			if te > CYCLE * 1.3:
				continue
			hit = h
			hit_t = t + te
			dir = d
		_amp[i] = amp
		if hit <= 0.0 or hit_t - float(_hit_t.get(i, -100.0)) < 2.5:
			continue
		var known := false
		for e: Array in _due:
			if e[1] == i:
				known = true
				break
		if not known:
			_due.append([hit_t, i, dir, hit])

## Nappes d'écume au pied des points les plus proches (ocean.gdshader).
func _foam(cam: Vector3) -> void:
	var near: Array = []
	for i in _near:
		var p: Vector2 = _sites[i][0]
		var d := Vector2(p.x - cam.x, p.y - cam.z).length()
		if d < NEAR:
			near.append(Vector2(d, i))
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var n := mini(near.size(), MAX_ROCKS)
	var bmin := Vector2(INF, INF)
	var bmax := Vector2(-INF, -INF)
	for k in MAX_ROCKS:
		if k >= n:
			_a[k] = Vector4.ZERO
			_t[k] = -1000.0
			continue
		var i := int(near[k].y)
		var p: Vector2 = _sites[i][0]
		var rad: float = _sites[i][2]
		_a[k] = Vector4(p.x, p.y, rad, clampf(float(_amp.get(i, 0.0)) / 0.9, 0.0, 1.4))
		_t[k] = _hit_t.get(i, -1000.0)
		var ext := Vector2.ONE * (rad + 30.0)
		bmin = bmin.min(p - ext)
		bmax = bmax.max(p + ext)
	var mat: ShaderMaterial = main.ocean.mat
	mat.set_shader_parameter("rk_a", _a)
	mat.set_shader_parameter("rk_t", _t)
	if n > 0:
		var c := (bmin + bmax) * 0.5
		mat.set_shader_parameter("rk_box", Vector4(c.x, c.y, (bmax - bmin).length() * 0.5, float(n)))
	else:
		mat.set_shader_parameter("rk_box", Vector4.ZERO)

## Hauteur de la gerbe (m) : proportionnelle à la vague qui frappe (26 déc., remi : « taille des écumes
## proportionnelle à la vague, il y en a un peu trop »). Environ 1,5 fois la hauteur creux-crête par
## petite brise, 5 fois par tempête (remi : petit vent parfait, coup de vent un peu plus gros) : près des rochers la vague est limitée par le fond, c'est la
## houle du large qui fait exploser l'eau.
func _height(amp: float, waves) -> float:
	return 2.0 * amp * lerpf(1.3, 5.15, smoothstep(0.7, 3.4, Settings.swell_m * waves.swell_boost))

func _fire(e: Array, waves, cam: Vector3, t: float) -> bool:
	var s: Array = _sites[e[1]]
	var p: Vector2 = s[0]
	var rock: bool = s[1] == Vector2.ZERO
	var d := Vector2(p.x - cam.x, p.y - cam.z).length()
	# au loin, une gerbe sur trois suffit ; les petites vagues giclent moins souvent que les grosses
	if d > FAR or _rng.randf() > lerpf(0.9, 0.3, d / FAR) * clampf(e[3] / 0.7, 0.3, 1.0):
		return false
	var hh := _height(e[3], waves) * _rng.randf_range(0.75, 1.25)
	if rock:
		hh *= clampf(0.55 + 0.2 * float(s[2]), 0.6, 1.0)   # un petit caillou arrête moins d'eau
	hh = minf(hh, H_MAX)
	# invisible de loin
	if hh < 0.5 or hh / maxf(d, 1.0) < 0.012:
		return false
	var slot := -1
	var worst := d * 1.3
	for k in JETS:
		if _jend[k] <= t:
			slot = k
			break
		# plus de place : une gerbe nettement plus lointaine cède la sienne
		var dk := Vector2(_ja[k].x - cam.x, _ja[k].z - cam.z).length()
		if dk > worst:
			worst = dk
			slot = k
	if slot < 0:
		return false
	var dir: Vector2 = e[2] if rock else s[1]
	var foot := p - dir * (float(s[2]) * 0.8 if rock else 0.8)
	var wide := clampf(float(s[2]) * 0.8, 0.5, 5.0) if rock else 1.5 + 0.35 * hh
	_ja[slot] = Vector4(foot.x, waves.sample(foot.x, foot.y, t).x - 0.2, foot.y, t)
	_jb[slot] = Vector4(dir.x, dir.y, hh, wide)
	_jend[slot] = t + maxf(2.0 * sqrt(2.0 * hh / 9.81) * 1.12 + 0.9, 2.9 + 0.18 * hh)
	return true
