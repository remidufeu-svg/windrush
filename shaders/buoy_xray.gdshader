shader_type spatial;
// Contour blanc d'une bouée vue à travers la voile : seconde passe sans test de profondeur,
// dessinée après la voile. xray (0..1) est posé par race.gd quand la voile cache la bouée.
render_mode unshaded, depth_test_disabled, cull_back, shadows_disabled, blend_mix;
instance uniform float xray = 0.0;

void fragment() {
	float r = 1.0 - abs(dot(NORMAL, VIEW));
	float rim = smoothstep(0.3, 0.55, r);
	ALBEDO = vec3(1.0);
	ALPHA = xray * (rim + 0.12);
}
