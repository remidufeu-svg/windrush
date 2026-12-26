extends Node
## Banc du foil de la wing (sans carte ni menu, quelques secondes) :
##   godot --headless --path . res://tools/wing_foil_test.tscn
##   option après « -- » : shots (captures shots/wing_foil/, écran requis)
## Fait voler la wing dans plusieurs vents, puis mesure de combien le point le plus haut des
## ailes du foil dépasse de l'eau réelle sous lui. Il doit rester immergé tant que la physique
## le croit immergé, et la planche ne doit pas toucher l'eau.

class FakeTerrain:
	func height_fast(_x: float, _z: float) -> float:
		return -20.0
	func slope_at(_x: float, _z: float) -> float:
		return 0.0

class FakeProps:
	var dyn_obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return []

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain := FakeTerrain.new()
	var props := FakeProps.new()
	var time_s := 20.0
	func fall_fade(change: Callable) -> void:
		change.call()

class FakeIn:
	var pad := -1
	var tap := {}
	var axis := {}
	func strength(a: String) -> float:
		return axis.get(a, 0.0)
	func held(a: String) -> bool:
		return axis.get(a, 0.0) > 0.5
	func tapped(a: String) -> bool:
		return tap.get(a, false)

const DT := 1.0 / 60.0
## nom, vent (nds), foil (cm²), wing bordée (0..1), virage (-1..1), gîte réglée
const CASES := [
	["15nds_droit", 15.0, 1900.0, 0.75, 0.0, 1.0],
	["18nds_droit", 18.0, 1500.0, 0.7, 0.0, 1.0],
	["24nds_droit", 24.0, 1500.0, 0.6, 0.0, 1.0],
	["24nds_carve", 24.0, 1500.0, 0.6, 0.6, 1.0],
	["24nds_gite_x2", 24.0, 1500.0, 0.6, 0.0, 2.0],
	["30nds_droit", 30.0, 1100.0, 0.5, 0.0, 1.0],
	["20nds_foil2400", 20.0, 2400.0, 0.6, 0.0, 1.0],
	["borde_a_fond", 18.0, 1500.0, 1.0, 0.0, 1.0],
]
const OUT_MAX := 0.02   # part du temps tolérée avec une pointe d'aile hors de l'eau

var m: FakeMain
var w: Windsurfer
var inp := FakeIn.new()
var _ko := 0
var _cam: Camera3D

func _ready() -> void:
	seed(7)
	var shots := OS.get_cmdline_user_args().has("shots")
	m = FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.inp = inp
	if shots:
		_stage()
	for i in 3:
		await get_tree().process_frame
	for c in CASES:
		await _run(c, shots)
	print("RESULTAT ", "OK" if _ko == 0 else "%d cas à revoir" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

func _run(c: Array, shots: bool) -> void:
	Settings.wind_kts = c[1]
	Settings.wing_foil_cm2 = c[2]
	Settings.q["wing_heel"] = c[5]
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
	w.set_wing(false)
	w.set_wing(true)
	var ctl: Object = w.wing_ctl
	var wd: Vector2 = m.wind.at(0.0, 0.0)
	w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(95.0)})
	var pts := _foil_points(c[2])
	var n := 0
	var out := 0
	var hi := -9.0
	var sum := 0.0
	var clear_min := 9.0
	var roll := 0.0
	var h_sum := 0.0
	var jump := 0.0
	var y_old := 0.0
	var fly_t := 0.0
	var falls := 0
	var was := w.state
	var shot := false
	for i in 60 * 30:
		m.time_s += DT
		inp.tap = {"pomper": not ctl.fly and i % 30 == 0}
		# cap tenu à 95° du vent (ou virage alterné), wing à l'ouverture demandée
		var err := wrapf(w.twa * w.side - deg_to_rad(95.0), -PI, PI)
		var st := clampf(-err * 2.0, -1.0, 1.0)
		if c[4] != 0.0 and fly_t > 4.0:
			st = signf(sin(fly_t * 1.3)) * float(c[4])
		inp.axis = {"abattre": maxf(st, 0.0), "lofer": maxf(-st, 0.0), "border": 1.0 if w.state == Windsurfer.S.WATER else 0.0}
		if w.state == Windsurfer.S.SAILING:
			w.sheet = c[3] if fly_t > 1.5 else 0.8   # décollage bordé
		w.tick(DT)
		if w.state == Windsurfer.S.FALL and was != Windsurfer.S.FALL:
			falls += 1
		was = w.state
		fly_t = fly_t + DT if ctl.fly else 0.0
		var y: float = w.hull.transform.origin.y
		if ctl.fly and fly_t > 0.1:
			jump = maxf(jump, absf(y - y_old))
		y_old = y
		if fly_t < 4.0:
			continue
		# profondeur physique : sous le seuil, le foil ventile et a le droit de sortir
		if Gear.WFOIL_MAST - ctl.h - 0.12 < 0.12:
			continue
		n += 1
		var hx: Transform3D = w.hull.global_transform
		var top := -9.0
		for p in pts:
			top = maxf(top, _above(hx * p))
		hi = maxf(hi, top)
		sum += top
		h_sum += ctl.h
		roll = maxf(roll, absf(w.roll))
		if top > 0.0:
			out += 1
		for p in [Vector3(-0.3, 0.02, 0.8), Vector3(0.3, 0.02, 0.8), Vector3(0.0, 0.05, -0.3)]:
			clear_min = minf(clear_min, _above(hx * p))
		if shots and not shot and fly_t > 7.0:
			shot = true
			await _shot(c[0])
	if n == 0:
		_ko += 1
		print("FAIL  %-15s pas de vol stable, chutes=%d v=%.1f h=%.2f twa=%.0f etat=%s" % [c[0], falls, w.vf, ctl.h, rad_to_deg(w.twa), w.state_name()])
		return
	var k := float(out) / n
	var bad := k > OUT_MAX
	if bad:
		_ko += 1
	print("%s  %-15s vol=%4.1fs hors_eau=%3.0f%% aile_haut: moy=%.2f max=%.2f  h_moy=%.2f garde_planche_min=%.2f gite_max=%.0f° pas_max=%.3f chutes=%d v=%.1f" % ["FAIL" if bad else "OK  ", c[0], n * DT, k * 100.0, sum / n, hi, h_sum / n, clear_min, rad_to_deg(roll), jump, falls, w.vf])

## Hauteur au-dessus de la mer affichée.
func _above(p: Vector3) -> float:
	return p.y - m.waves.sample(p.x, p.z, m.time_s).x

## Points hauts des deux ailes (repère planche), lus sur le maillage affiché.
func _foil_points(_cm2: float) -> Array[Vector3]:
	var mi := w.board.get_node("Foil") as MeshInstance3D
	var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var best := {}
	for p in v:
		var key := "%d%d" % [roundi(p.x / 0.15), int(p.z > 0.62)]
		if not best.has(key) or p.y > best[key].y:
			best[key] = p
	var out: Array[Vector3] = []
	for p: Vector3 in best.values():
		out.append(w.board.transform * mi.transform * p)
	return out

# --- Captures : ciel uni, mer reconstruite autour du rider ------------------------------------
var _sea: MeshInstance3D
func _stage() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.62, 0.74, 0.84)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.6
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 40.0, 0.0)
	add_child(sun)
	_sea = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.22, 0.27)
	mat.roughness = 0.35
	_sea.material_override = mat
	add_child(_sea)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	_cam.current = true

func _shot(tag: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 100
	var s := 0.25
	for j in n + 1:
		for i in n + 1:
			var x := w.pos.x + (i - n / 2) * s
			var z := w.pos.z + (j - n / 2) * s
			st.add_vertex(Vector3(x, m.waves.sample(x, z, m.time_s).x, z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for q in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(q)
	st.generate_normals()
	_sea.mesh = st.commit()
	# même point de vue que la caméra de poursuite : derrière, au vent, un peu au-dessus
	var back := Vector3(sin(w.yaw), 0.0, cos(w.yaw))
	var right := Vector3(cos(w.yaw), 0.0, -sin(w.yaw))
	_cam.position = w.pos + back * 4.2 + right * w.side * 2.4 + Vector3.UP * 2.6
	_cam.look_at(w.pos + Vector3.UP * 0.8)
	for i in 3:
		await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://shots/wing_foil")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, tag])
