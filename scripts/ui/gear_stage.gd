extends SubViewportContainer
## Vue 3D de la page TON MATÉRIEL (gear_page.gd) : le matériel complet dans son propre monde de studio.
## La lumière ne dépend donc ni de la météo ni de l'heure du jeu : même exposition à chaque ouverture.
## La caméra cadre toujours la pièce choisie dans la zone laissée libre par les panneaux (free_rect).
## Glisser = tourner, molette = zoomer, double-clic = vue d'origine.
## Pas de class_name : const GearStage := preload("res://scripts/ui/gear_stage.gd").

const WingRig := preload("res://scripts/player/wing_rig.gd")

const FOV := 26.0              # longue focale : peu de perspective, comme une photo produit
const HOVER := 0.16            # écart entre le point le plus bas et le sol (m)
## Angle de vue par pièce (degrés) : 0 = depuis la poupe, 90 = depuis tribord.
const VIEWS := {
	"": [58.0, 9.0], "sail": [78.0, 4.0], "board": [42.0, 34.0], "fin": [38.0, 6.0], "foil": [50.0, 8.0],
	"outhaul": [66.0, 10.0], "mastfoot": [52.0, 26.0], "boom": [62.0, 10.0],
	"jibe": [-16.0, 20.0],   # de l'arrière, côté intérieur du virage : pont, gîte et voile couchée
}

var sport := "windsurf"
var sail_lock := 0.0           # voile imposée par le mode (m²), 0 = celle du joueur
var free_rect := Rect2(0.25, 0.05, 0.5, 0.85)   # zone libre, en fraction de l'écran (set_free_rect)

var _vp: SubViewport
var _cam: Camera3D
var _obj: Node3D
var _board: Node3D
var _board_key := ""
var _rig: SailRig
var _wing: Node3D
var _wing_key := ""
var _focus := ""
var _pool: ShaderMaterial
var _pool_k := 1.0
var _t := 0.0
var _settle := 0.0             # temps laissé à la toile pour prendre sa forme
var _yaw := 58.0
var _pitch := 9.0
var _user_yaw := 0.0
var _user_pitch := 0.0
var _zoom := 1.0
var _center := Vector3(0, 2, 0)
var _span := Vector2(3, 5)
var _snap := true
var _drag := false
## Pose de jibe montrée pendant ses réglages : gîte de la planche, écoute, gréement couché (radians).
const REST := {"heel": 0.0, "sheet": 0.16, "tilt": 0.0, "rake": 0.0}
var _pose_want := REST
var _pose_now := REST.duplicate()


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP


## Zone libre entre les panneaux. En gros plan, le matériel s'efface avant de passer derrière eux.
func set_free_rect(r: Rect2) -> void:
	free_rect = r
	var m := material as ShaderMaterial
	if m == null:
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform vec2 span;
void fragment() {
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= smoothstep(span.x - 0.012, span.x + 0.045, UV.x) * (1.0 - smoothstep(span.y - 0.045, span.y + 0.012, UV.x));
}
"""
		m = ShaderMaterial.new()
		m.shader = sh
		material = m
	m.set_shader_parameter("span", Vector2(r.position.x, r.end.x))


func build(p_sport: String) -> void:
	sport = p_sport
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	add_studio(_vp)
	_build_floor()
	_obj = Node3D.new()
	_vp.add_child(_obj)
	if sport != "wingfoil":
		_rig = SailRig.new()
		_obj.add_child(_rig)
		# ici la toile est éclairée de face : moins de lumière à travers le tissu, couleurs franches
		_rig._mat_sail.set_shader_parameter("trans_k", 0.8)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.1
	_cam.far = 60.0
	_vp.add_child(_cam)
	_cam.current = true


## Lumière de studio, partagée avec les vignettes. Peu de sources : la toile (sail.gdshader) laisse
## passer chaque lumière, en ajouter délave ses couleurs.
static func add_studio(vp: SubViewport, shadows: bool = true) -> void:
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.95, 0.97, 1.0)
	ps.sky_horizon_color = Color(0.30, 0.38, 0.5)
	ps.ground_horizon_color = Color(0.25, 0.33, 0.45)
	ps.ground_bottom_color = Color(0.06, 0.09, 0.15)
	var sky := Sky.new()
	sky.sky_material = ps
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 1.0
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 2.0
	var we := WorldEnvironment.new()
	we.environment = e
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 48, 0)
	key.light_energy = 1.05
	key.light_color = Color(1.0, 0.97, 0.92)
	key.shadow_enabled = shadows
	key.shadow_blur = 2.5
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 30.0
	vp.add_child(key)


## Sol : une flaque de lumière et l'ombre portée du matériel, le reste laisse voir le fond de la page.
func _build_floor() -> void:
	var pool := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.5, 6.5)
	pool.mesh = pm
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform float k = 1.0;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.42, 0.68, 1.0);
	ALPHA = 0.36 * k * pow(clamp(1.0 - r, 0.0, 1.0), 1.6);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	pool.material_override = m
	_pool = m
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(pool)
	var catcher := MeshInstance3D.new()
	catcher.mesh = pm
	var cm := StandardMaterial3D.new()
	cm.shadow_to_opacity = true
	cm.albedo_color = Color(0.0, 0.02, 0.06)
	cm.render_priority = 1
	catcher.material_override = cm
	catcher.position.y = 0.004
	catcher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(catcher)


## Relit les réglages : la planche n'est refaite que si elle change, la voile suit tout le reste.
func rebuild() -> void:
	if _obj == null:
		return
	var wg := sport == "wingfoil"
	var bm := "wingfoil" if wg else str(UITheme.sget("board_model", "slalom"))
	var bl := float(UITheme.sget("wing_board_l" if wg else "board_l", 0.0))
	var cm2 := float(UITheme.sget("wing_foil_cm2" if wg else "foil_cm2", 0.0))
	if wg and cm2 <= 0.0:
		cm2 = 1900.0
	var fin := float(UITheme.sget("fin_cm", 44.0))
	var key := "%s|%s|%s|%s" % [bm, bl, cm2, fin]
	if key != _board_key:
		_board_key = key
		if _board != null:
			_board.queue_free()
		_board = Gear.build_board(Color(1.0, 0.42, 0.18), fin, bm, bl if bl > 0.0 else -1.0, cm2)
		# la forme active de Gear place le rider : on remet celle du joueur
		Gear.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))
		_obj.add_child(_board)
	if wg:
		_rebuild_wing()
	else:
		var mf := float(UITheme.sget("mast_foot", 0.5))
		var area := sail_lock if sail_lock > 0.0 else float(UITheme.sget("sail_m2", 7.8))
		_rig.configure(area, float(UITheme.sget("outhaul", 0.5)), str(UITheme.sget("sail_model", "slalom")), float(UITheme.sget("boom_h", 0.5)))
		_rig.position = Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, mf)
		Gear.set_mast_foot(_board, mf)
	_settle = 0.8
	_pose(0.0)


func _rebuild_wing() -> void:
	var m2 := float(UITheme.sget("wing_m2", 0.0))
	var key := str(m2)
	if key == _wing_key:
		return
	_wing_key = key
	if _wing != null:
		_wing.queue_free()
	_wing = WingRig.build(m2 if m2 > 0.0 else 5.0, WingRig.saved_palette())
	_obj.add_child(_wing)
	# au-dessus de la planche, bord d'attaque vers l'avant, toile vers la caméra
	var span := Vector3(0.25, 0.35, -1.0).normalized()
	var tail := Vector3(1.0, -0.5, 0.15).normalized()
	var up := tail.cross(span).normalized()
	tail = span.cross(up).normalized()
	_wing.transform = Transform3D(Basis(span, up, tail), Vector3(-0.6, 1.55, 0.9))


## p = JibeTune.pose(...), ou vide pour la position normale.
func set_jibe_pose(p: Dictionary) -> void:
	_pose_want = p if not p.is_empty() else REST
	_settle = 1.2
	if not p.is_empty():
		set_focus("jibe")


func _pose(dt: float) -> void:
	var k := 1.0 - exp(-6.0 * dt)
	for key in _pose_now:
		_pose_now[key] = lerpf(float(_pose_now[key]), float(_pose_want[key]), k)
	_obj.rotation.z = float(_pose_now.heel)
	if _rig != null:
		# en courbe, le gréement ne suit que la moitié de la gîte (comme Windsurfer)
		_rig.basis = Basis(Vector3.BACK, float(_pose_now.tilt) - 0.5 * float(_pose_now.heel)) * Basis(Vector3.RIGHT, float(_pose_now.rake))
		_rig.set_state(1.0, float(_pose_now.sheet), lerpf(0.55, 0.15, float(UITheme.sget("outhaul", 0.5))), 0.35, 0.0, dt)
	_obj.position.y = HOVER - bounds(_board, Transform3D(_obj.basis, Vector3.ZERO)).position.y


func in_jibe() -> bool:
	return _pose_want.heel != 0.0


## Pièce cadrée par la caméra ("" = tout le matériel).
func set_focus(part: String) -> void:
	if part == _focus:
		return
	_focus = part
	reset_view()


func reset_view() -> void:
	_user_yaw = 0.0
	_user_pitch = 0.0
	_zoom = 1.0


## La prochaine image se place directement au bon cadrage (ouverture de la page).
func snap() -> void:
	_snap = true


## Boîte englobante des maillages visibles, dans le repère du parent de n.
static func bounds(n: Node3D, xf: Transform3D) -> AABB:
	var out: Array = []
	_collect(n, xf, out)
	return out[0] if not out.is_empty() else AABB()


static func _collect(n: Node3D, xf: Transform3D, out: Array) -> void:
	var t := xf * n.transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and n.visible:
		var bb: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if out.is_empty():
			out.append(bb)
		else:
			out[0] = (out[0] as AABB).merge(bb)
	for c in n.get_children():
		if c is Node3D and not c.is_queued_for_deletion():
			_collect(c as Node3D, t, out)


## Rectangle occupé par les maillages visibles dans le plan de la caméra (axes de bs).
static func _screen_box(n: Node3D, xf: Transform3D, bs: Basis) -> Rect2:
	var inv := bs.inverse()
	var out := Rect2()
	var t := xf * n.transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and n.visible:
		var bb := (n as MeshInstance3D).mesh.get_aabb()
		for i in 8:
			var q := inv * (t * bb.get_endpoint(i))
			out = out.expand(Vector2(q.x, q.y)) if i > 0 else Rect2(q.x, q.y, 0.0, 0.0)
	for c in n.get_children():
		if c is Node3D and not c.is_queued_for_deletion():
			var r := _screen_box(c as Node3D, t, bs)
			if r.has_area():
				out = out.merge(r) if out.has_area() else r
	return out


static func _around(p: Vector3, r: float) -> AABB:
	return AABB(p - Vector3.ONE * r, Vector3.ONE * r * 2.0)


## Volume à cadrer pour une pièce, dans le monde du studio.
func _part_box(part: String) -> AABB:
	var ox := _obj.transform
	match part:
		"board":
			var b := bounds(_board, ox)
			b.size.y += 0.35   # un peu du pied de mât et des straps
			return b
		"fin":
			return _around(anchor3("fin") + Vector3(0, 0.1, -0.15), 0.5)
		"foil":
			var f := _board.get_node_or_null("Foil") as Node3D
			if f != null:
				return bounds(f, ox * _board.transform)
		"outhaul", "boom":
			return _around(anchor3(part), 0.75)
		"mastfoot":
			return _around(anchor3(part), 0.5)
	return bounds(_obj, Transform3D.IDENTITY)


## Point d'accroche d'une pièce (repères cliquables de la page), dans le monde du studio.
func anchor3(part: String) -> Vector3:
	var bb := bounds(_board, Transform3D.IDENTITY)
	var p := bb.get_center()
	match part:
		"board":
			p = Vector3(0.0, 0.16, bb.position.z + 0.42)
		"fin":
			p = Vector3(0.0, bb.position.y + 0.12, bb.end.z - 0.1)
		"foil":
			p = Vector3(0.0, bb.position.y + 0.35, bb.end.z - 0.45)
		"mastfoot":
			if _rig != null:
				p = _rig.position + Vector3(0, 0.06, 0)
		"sail":
			if _rig != null:
				p = _rig.transform * Vector3(0.0, _rig._head_y * 0.72, 0.75)
			elif _wing != null:
				p = bounds(_wing, Transform3D.IDENTITY).get_center()
		"boom", "outhaul":
			if _rig != null:
				var h := _rig.hand_targets(1.0)
				var f: Vector3 = h["front"]
				var b: Vector3 = h["back"]
				return f if part == "boom" else b + (b - f).normalized() * maxf(0.55, _rig._boom_len * 0.52)
	return _obj.transform * p


## Position à l'écran (repère de ce contrôle) d'une pièce.
func anchor2(part: String) -> Vector2:
	var k := size / Vector2(_vp.size)
	return _cam.unproject_position(anchor3(part)) * k


func _process(dt: float) -> void:
	if not is_visible_in_tree() or _cam == null or _board == null or size.y < 10.0:
		return
	_t += dt
	if _settle > 0.0:
		_settle -= dt
		_pose(dt)
	var k := 1.0 if _snap else 1.0 - exp(-5.0 * dt)
	_snap = false
	var v: Array = VIEWS.get(_focus, VIEWS[""])
	_yaw = lerpf(_yaw, float(v[0]) + _user_yaw + sin(_t * 0.35) * 2.5, k)
	_pitch = lerpf(_pitch, clampf(float(v[1]) + _user_pitch, -12.0, 75.0), k)
	var yw := deg_to_rad(_yaw)
	var pt := deg_to_rad(_pitch)
	var back := Vector3(sin(yw) * cos(pt), sin(pt), cos(yw) * cos(pt))
	var bs := Basis.looking_at(-back, Vector3.UP)
	# taille de la pièce vue sous cet angle
	var box := _part_box(_focus)
	var c := box.get_center()
	var ext := Vector2.ZERO
	for i in 8:
		var q := box.get_endpoint(i) - c
		ext = ext.max(Vector2(absf(q.dot(bs.x)), absf(q.dot(bs.y))))
	if _focus == "jibe":
		# matériel penché : la boîte alignée sur les axes serait trop large, on mesure maillage par maillage
		var r := _screen_box(_obj, Transform3D.IDENTITY, bs)
		ext = r.size * 0.5
		c = bs * Vector3(r.get_center().x, r.get_center().y, (bs.inverse() * c).z)
	_center = _center.lerp(c, k)
	# en gros plan la flaque de lumière remplirait l'image : elle s'efface
	_pool_k = lerpf(_pool_k, 1.0 if _focus in ["", "sail", "jibe"] else 0.25, k)
	_pool.set_shader_parameter("k", _pool_k)
	_span = _span.lerp(ext * 2.0, k)
	var th := tan(deg_to_rad(FOV) * 0.5)
	var asp := size.x / size.y
	var dist := maxf(_span.y / (2.0 * th * free_rect.size.y), _span.x / (2.0 * th * asp * free_rect.size.x)) * _zoom
	_cam.transform = Transform3D(bs, _center + back * dist)
	# décale l'image pour centrer la pièce dans la zone libre
	var fc := free_rect.get_center() - Vector2(0.5, 0.5)
	_cam.h_offset = -fc.x * 2.0 * th * asp * dist
	_cam.v_offset = fc.y * 2.0 * th * dist


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_drag = mb.pressed
				if mb.double_click:
					reset_view()
			MOUSE_BUTTON_WHEEL_UP:
				_zoom = maxf(_zoom * 0.92, 0.35)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom = minf(_zoom * 1.08, 1.25)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		var r := (e as InputEventMouseMotion).relative
		_user_yaw -= r.x * 0.35
		_user_pitch = clampf(_user_pitch + r.y * 0.25, -60.0, 70.0)
		accept_event()
