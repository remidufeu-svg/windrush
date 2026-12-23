shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Deux pinceaux de lumière qui tournent (tout au GPU). night = 0 : le noeud est caché.
uniform float night = 0.0;
uniform float turn_s = 12.0;
uniform float strength = 0.16;
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.76);
void vertex() {
	float a = TIME * TAU / turn_s;
	mat3 r = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	VERTEX = r * VERTEX;
	NORMAL = r * NORMAL;
}
void fragment() {
	// bord doux : la paroi du cône s'efface quand elle est vue de profil
	float e = abs(dot(normalize(NORMAL), VIEW));
	float soft = e * e * e;
	float len = pow(clamp(1.0 - UV.x, 0.0, 1.0), 2.2) * (1.0 / (1.0 + UV.x * 9.0));
	// pas de voile plein écran quand la caméra traverse le pinceau
	float near = smoothstep(3.0, 25.0, length(VERTEX));
	ALBEDO = tint * night * strength * soft * len * near;
	ALPHA = 1.0;
}
