extends SubViewportContainer
## Salle d'attente 3D (lot reseau_b) : les planchistes du lobby alignés face caméra, chacun avec son
## apparence (tête, combinaison, casque), son pseudo en police titre et son état (CHEF / PRÊT / EN ATTENTE).
## Monde 3D propre (SubViewport transparent) posé sur le menu. Pas de class_name : preload.
##   set_players([{id, name, look, leader, ready, me}])

const StudioLight := preload("res://scripts/ui/studio_light.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const RiderIdle := preload("res://scripts/ui/rider_idle.gd")
const HARNESS := "res://assets/characters/harnais.glb"
const SPACING := 0.92

var _vp: SubViewport
var _cam: Camera3D
var _slots := {}                # id -> {root, char, sk, name, state, t0, bones, ...}
var _order: Array = []
var _t := 0.0
var _skin: Shader
var _last_size := Vector2.ZERO
var _pending: Array = []
var _has_pending := false
var _made := 0

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.handle_input_locally = false
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	StudioLight.add(_vp, Vector3(-32, -28, 0))
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.position = Vector3(0, 1.25, 5.0)
	_vp.add_child(_cam)
	if ResourceLoader.exists("res://shaders/rider_skin.gdshader"):
		_skin = load("res://shaders/rider_skin.gdshader")
	_frame_camera()
	if _has_pending:
		set_players(_pending)

func _process(dt: float) -> void:
	_t += dt
	if size != _last_size:
		_last_size = size
		_frame_camera()
	for id in _slots:
		_idle(_slots[id], dt)

## Liste des joueurs présents (appelée à chaque changement du lobby).
func set_players(list: Array) -> void:
	if _vp == null:
		_pending = list
		_has_pending = true
		return
	_has_pending = false
	var seen := {}
	_order = []
	for p in list:
		var id := int(p.id)
		seen[id] = true
		_order.append(id)
		if not _slots.has(id):
			_slots[id] = _make_slot(p)
		else:
			_slots[id].look_key = ""   # (le look ne change pas en lobby)
		_update_slot(_slots[id], p)
	for id in _slots.keys():
		if not seen.has(id):
			(_slots[id].root as Node3D).queue_free()
			_slots.erase(id)
	_arrange()

func count() -> int:
	return _slots.size()

# --- construction ---------------------------------------------------------------------------
func _make_slot(p: Dictionary) -> Dictionary:
	var root := Node3D.new()
	_vp.add_child(root)
	var s := {"root": root, "t0": randf() * 10.0, "bones": {}, "pos": Vector3.ZERO}
	# ombre au sol
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.42
	cm.height = 0.01
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0, 0, 0, 0.35)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material_override = dm
	disc.position.y = 0.005
	root.add_child(disc)
	if ResourceLoader.exists(RiderLook.SCENE):
		var ch: Node3D = (load(RiderLook.SCENE) as PackedScene).instantiate()
		root.add_child(ch)
		s["char"] = ch
		var sks := ch.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			var sk: Skeleton3D = sks[0]
			s["sk"] = sk
			if ResourceLoader.exists(HARNESS):
				var hips := sk.find_bone("Hips")
				if hips >= 0:
					var ba := BoneAttachment3D.new()
					ba.bone_name = "Hips"
					sk.add_child(ba)
					var hn: Node3D = (load(HARNESS) as PackedScene).instantiate()
					ba.add_child(hn)
					var hs := Vector3(0.93, 0.9, 0.93) * RiderLook.RiderBuild.harness_fit(p.get("look", {}))
					var hc := Vector3(-0.01, 0.97, -0.03)
					var shrink := Transform3D(Basis.from_scale(hs), hc - hs * hc + Vector3(0.0, 0.02, 0.01))
					hn.transform = sk.get_bone_global_rest(hips).affine_inverse() * shrink
		if _skin != null:
			RiderLook.apply(ch, p.get("look", {}), _skin)
		# attente debout (rider_idle.gd) : après RiderLook, qui replace les os des mains
		if s.has("sk"):
			var idle := RiderIdle.new()
			# voisins de rang : jamais la même attitude côte à côte au départ
			if idle.setup(s.sk, hash(str(p.get("id", 0)) + str(p.get("name", ""))), _made * 3 + 2):
				s["idle"] = idle
			_made += 1
	var nm := _label(56, 0.0)
	nm.position = Vector3(0, 2.2, 0)
	root.add_child(nm)
	s["name"] = nm
	var st := _label(34, 0.0)
	st.position = Vector3(0, 2.0, 0)
	root.add_child(st)
	s["state"] = st
	return s

func _label(fs: int, _y: float) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.0027
	l.font_size = fs
	l.outline_size = roundi(fs * 0.25)
	l.outline_modulate = Color(0.02, 0.04, 0.08, 0.95)
	l.modulate = Color.WHITE
	var f: Font = UITheme.font_title()
	if f != null:
		l.font = f
	return l

func _update_slot(s: Dictionary, p: Dictionary) -> void:
	var nm := s.name as Label3D
	nm.text = str(p.get("name", "?")).to_upper()
	nm.modulate = Color(0.55, 0.82, 1.0) if bool(p.get("me", false)) else Color.WHITE
	var st := s.state as Label3D
	var rdy := bool(p.get("ready", false))
	if rdy and not bool(s.get("ready", rdy)) and s.has("idle"):
		s.idle.nod()          # il vient de se dire prêt : petit signe de tête
	s["ready"] = rdy
	if bool(p.get("leader", false)):
		st.text = tr("CHEF")
		st.modulate = Color(1.0, 0.86, 0.45)
	elif bool(p.get("ready", false)):
		st.text = tr("PRÊT")
		st.modulate = Color(0.45, 0.85, 1.0)
	else:
		st.text = tr("EN ATTENTE")
		st.modulate = Color(1, 1, 1, 0.55)

# --- placement ------------------------------------------------------------------------------
func _arrange() -> void:
	var n := _order.size()
	for k in n:
		var s: Dictionary = _slots[_order[k]]
		var x := (float(k) - float(n - 1) * 0.5) * SPACING
		s.pos = Vector3(x, 0.0, -0.18 * absf(x) * 0.0)
		(s.root as Node3D).position = s.pos
		(s.root as Node3D).rotation.y = -x * 0.09      # tournés un peu vers le centre
		if s.has("idle"):
			# ce qu'il peut regarder : la caméra, puis ses voisins (de côté, pas de profil complet)
			var ry: float = (s.root as Node3D).rotation.y
			var looks := [atan2(-x, 4.5) - ry]
			if k > 0:
				looks.append(-0.95)
			if k < n - 1:
				looks.append(0.95)
			if n > 2:
				looks.append(clampf(-x * 0.5, -0.8, 0.8))    # quelqu'un plus loin dans le rang
			s.idle.set_looks(looks)
	_frame_camera()

## Cadre tout le monde : largeur du groupe et hauteur d'un planchiste.
func _frame_camera() -> void:
	if _cam == null:
		return
	var n := maxi(_order.size(), 1)
	var aspect := maxf(size.x, 1.0) / maxf(size.y, 1.0)
	var half_w := (float(n) * SPACING) * 0.5 + 0.2
	var tan_v := tan(deg_to_rad(_cam.fov) * 0.5)
	var d_w := half_w / (tan_v * aspect)
	var d_h := 1.3 / tan_v      # des pieds jusqu'au pseudo, au-dessus de la tête
	var d := maxf(maxf(d_w, d_h), 3.2)
	_cam.position = Vector3(0, 1.4, d)
	_cam.look_at(Vector3(0, 1.16, 0), Vector3.UP)

# --- attente animée -------------------------------------------------------------------------
func _idle(s: Dictionary, dt: float) -> void:
	if s.has("idle"):
		s.idle.update(dt)
