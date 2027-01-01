shader_type spatial;
// Éclair du mode trailer : ce qui est devant le ciel, près de l'objectif, devient noir (trailer_special.gd).
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D dep : hint_depth_texture, filter_linear, repeat_disable;
uniform float force = 0.0;
uniform float portee = 60.0;         // m

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(dep, SCREEN_UV, 0.0).r, 1.0);
	float d = length(v.xyz / v.w);
	ALBEDO = vec3(0.006, 0.008, 0.012);
	ALPHA = force * (1.0 - smoothstep(portee * 0.6, portee, d));
}
