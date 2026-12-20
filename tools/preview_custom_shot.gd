extends Node3D
## Génère assets/ui/preview_custom.png (1200 x 450) : deux planches côte à côte, qui se
## superposent, éclairage de studio (clé chaude, contre-jour bleu JOUER) sur fond sombre.
##   godot --path . --resolution 1200x570 res://tools/preview_custom_shot.tscn -- <fichier.png>
const Gear := preload("res://scripts/player/gear.gd")
var _out := "res://shots_home/preview_custom.png"
var _frames := 0
var _vp: SubViewport

const BG_UNUSED := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	vec2 uv = UV;
	vec2 c = (uv - vec2(0.5, 0.52)) * vec2(1.7, 1.0);
	float r = length(c);
	vec3 col = mix(vec3(0.075, 0.13, 0.22), vec3(0.012, 0.022, 0.045), smoothstep(0.0, 0.85, r));
	// faisceaux de lumière en diagonale
	float d = uv.x * 0.9 - uv.y * 0.55;
	float beam = smoothstep(0.06, 0.0, abs(fract(d * 2.1 + 0.15) - 0.5) - 0.38) * 0.0;
	float b1 = exp(-pow((d - 0.42) * 7.0, 2.0)) * 0.10;
	float b2 = exp(-pow((d - 0.74) * 11.0, 2.0)) * 0.07;
	float b3 = exp(-pow((d - 0.10) * 9.0, 2.0)) * 0.05;
	col += vec3(0.20, 0.42, 0.85) * (b1 + b2 + b3) * (1.0 - uv.y * 0.6);
	// sol de studio : léger reflet bleuté en bas
	col += vec3(0.05, 0.10, 0.2) * smoothstep(0.78, 1.0, uv.y) * 0.8;
	ALBEDO = col;
}
"""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		_out = a
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 450)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_vp = vp
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.5, 0.8)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = false
	env.glow_intensity = 0.9
	env.glow_strength = 1.1
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 18.0
	cam.position = Vector3(0.0, 0.0, 3.4)
	cam.far = 60.0
	vp.add_child(cam)
	# planches debout (nez en haut), côte à côte, chacune cachée à ~20 % par la suivante, en gros plan
	var specs := [
		["slalom", Color(0.12, 0.45, 1.0), 102.0, -2.5],
		["wave", Color(0.92, 0.93, 0.96), 80.0, 2.0],
		["slalom", Color(0.10, 0.12, 0.2), 112.0, -1.5],
	]
	var step := 0.40
	var x0 := 0.05
	for n in specs.size():
		var sp: Array = specs[n]
		var b := _board(sp[0], sp[1], sp[2])
		b.position = Vector3(x0 + step * n, 0.0, 0.07 * n)
		_stand(b, sp[3], 0.0)
		vp.add_child(b)
	# lumières : clé chaude en haut à gauche, contre-jour bleu à droite, appoint bas
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.92, 0.82)
	key.light_energy = 2.2
	key.rotation_degrees = Vector3(-38, -32, 0)
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.25, 0.55, 1.0)
	rim.light_energy = 2.4
	rim.rotation_degrees = Vector3(-10, 150, 0)
	vp.add_child(rim)
	var rim2 := OmniLight3D.new()
	rim2.light_color = Color(0.4, 0.7, 1.0)
	rim2.light_energy = 6.0
	rim2.omni_range = 7.0
	rim2.position = Vector3(3.6, 1.6, 1.6)
	vp.add_child(rim2)
	var low := SpotLight3D.new()
	low.light_color = Color(1.0, 0.85, 0.7)
	low.light_energy = 6.0
	low.spot_range = 12.0
	low.spot_angle = 30.0
	low.position = Vector3(-3.5, 2.4, 3.8)
	low.look_at_from_position(low.position, Vector3(-0.5, 0, 0))
	vp.add_child(low)

func _board(model: String, col: Color, vol: float) -> Node3D:
	return Gear.build_board(col, 44.0, model, vol)

## pont vers la caméra, nez vers le haut, roulis `roll` dans le plan de l'image, lacet `yaw`
func _stand(b: Node3D, roll: float, yaw: float) -> void:
	var f := Node3D.new()
	b.rotation = Vector3.ZERO
	b.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), b.position)
	b.transform.basis = Basis(Vector3.FORWARD, deg_to_rad(roll)) * Basis(Vector3.UP, deg_to_rad(yaw)) * b.transform.basis

func _process(_dt: float) -> void:
	_frames += 1
	if _frames == 12:
		var d := ProjectSettings.globalize_path(_out)
		DirAccess.make_dir_recursive_absolute(d.get_base_dir())
		_vp.get_texture().get_image().save_png(d)
		print("SHOT ", d)
		get_tree().quit()
