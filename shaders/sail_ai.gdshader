// Voile des planchistes IA : même texture que la voile du joueur (albedo_tex, posée par
// SailRig.set_accent), teinte multipliée par IA, sans copie d'écran ni translucidité
// calculée (bien moins cher que shaders/sail.gdshader). Remplace SailRig._mat_sail des IA.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 back_tint : source_color = vec3(0.78, 0.76, 0.72);

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	ALBEDO = a.rgb * tint.rgb;
	ROUGHNESS = 0.4;
	SPECULAR = 0.5;
	// contre-jour : la toile laisse passer un peu de lumière
	BACKLIGHT = back_tint * 0.45 * a.rgb;
}
