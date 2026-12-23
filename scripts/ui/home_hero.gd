extends SubViewportContainer
## Rider d'accueil (remi 22 déc.) : le rider du CUSTOM debout à gauche, une main posée sur sa
## planche wave TRIOTONE dressée, idle animé. Coût : une petite SubViewport transparente rendue
## 30 fois par seconde seulement, et plus du tout quand l'accueil n'est pas affiché.
## Pas de class_name : const HomeHero := preload("res://scripts/ui/home_hero.gd").

const RL := preload("res://scripts/player/rider_look.gd")
const HeroRig := preload("res://scripts/ui/hero_rig.gd")
const FPS := 30.0
const YAW := 1.1             # trois quarts, regard vers la mosaïque

var _vp: SubViewport
var _pivot: Node3D
var _char: Node3D
var _cam: Camera3D
var _rig = null
var _acc := 0.0
var _last := 0


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.68, 0.76)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.96, 0.9)
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 160, 0)
	rim.light_energy = 0.6
	rim.light_color = Color(0.75, 0.85, 1.0)
	_vp.add_child(rim)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	if ResourceLoader.exists(RL.SCENE):
		_char = (load(RL.SCENE) as PackedScene).instantiate()
		_pivot.add_child(_char)
		RL.apply(_char, RL.player_look(), load("res://shaders/rider_skin.gdshader"))
		RL.apply_gear_tune(_char)
		_rig = HeroRig.new()
		_pivot.rotation.y = YAW
		_rig.attach(_pivot, _char)
	_pivot.rotation.y = YAW
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.current = true
	_cam.look_at_from_position(Vector3(0.25, 1.25, 5.3), Vector3(0.25, 1.02, 0))
	set_process(true)


func _process(dt: float) -> void:
	if _vp == null:
		return
	if not is_visible_in_tree():
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_acc += dt
	if _acc < 1.0 / FPS:
		return
	if _rig != null:
		_rig.tick(_acc)
	_acc = 0.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
