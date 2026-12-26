shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Lanterne vue par l'oeil : point très vif et halo quand un pinceau passe sur la caméra, lueur faible sinon.
// Masqué d'un bloc quand la lanterne est derrière une falaise, une voile ou un rocher.
uniform float angle = 0.0;
uniform vec4 pinceaux = vec4(0.0);
uniform int nb = 1;
uniform float nuit = 0.0;         // lueur fixe de la lanterne, le soir
uniform float jour = 0.3;         // force de l'éclat : faible en plein soleil, 1 la nuit
uniform float brume = 0.2;
uniform float portee = 2400.0;
uniform vec3 teinte : source_color = vec3(1.0, 0.92, 0.76);
uniform sampler2D prof : hint_depth_texture, filter_nearest, repeat_disable;
varying flat float eclat;
varying flat float vis;
varying flat vec3 centre;         // uv écran, distance
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - c;
	float d = length(to);
	vec3 f = to / max(d, 0.01);
	float az = atan(to.x, to.z);
	float e = 0.0;
	for (int i = 0; i < nb; i++) {
		float o = az - angle - pinceaux[i];
		o = abs(atan(sin(o), cos(o)));
		e = max(e, exp(-pow(o / 0.05, 2.0)) + 0.12 * exp(-pow(o / 0.22, 2.0)));
	}
	eclat = e;
	vis = exp(-1.1 * d / portee);
	vec4 cc = PROJECTION_MATRIX * VIEW_MATRIX * vec4(c, 1.0);
	centre = vec3(cc.xy / max(cc.w, 0.001) * 0.5 + 0.5, cc.w);
	// taille apparente minimale : le feu se lit encore à 2 km ; halo plus large dans la brume
	float s = max(3.0, d * mix(0.05, 0.075, brume)) * (0.45 + 0.75 * nuit + 0.7 * e);
	vec3 p = c + f * min(2.6, d * 0.5) + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}
float libre(vec2 uv, mat4 ip) {
	float z = textureLod(prof, clamp(uv, vec2(0.001), vec2(0.999)), 0.0).r;
	vec4 v = ip * vec4(uv * 2.0 - 1.0, z, 1.0);
	return step(centre.z - 5.0, -v.z / v.w);
}
void fragment() {
	vec2 px = 1.5 / VIEWPORT_SIZE;
	float o = (libre(centre.xy, INV_PROJECTION_MATRIX) + libre(centre.xy + vec2(px.x, 0.0), INV_PROJECTION_MATRIX)
		+ libre(centre.xy - vec2(px.x, 0.0), INV_PROJECTION_MATRIX) + libre(centre.xy + vec2(0.0, px.y), INV_PROJECTION_MATRIX)) * 0.25;
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float coeur = exp(-r * r * 260.0) * 14.0;
	float halo = (exp(-r * 13.0) * 2.6 + exp(-r * 5.0) * 0.35) * mix(0.8, 1.4, brume);
	float raies = exp(-abs(q.y) * 70.0) * exp(-abs(q.x) * 6.0) * 0.5;
	float k = coeur * (0.10 + 0.6 * nuit + eclat) + halo * (0.05 + 0.75 * nuit + eclat) + raies * (0.05 + eclat);
	ALBEDO = teinte * k * jour * vis * o * (1.0 - smoothstep(0.7, 1.0, r));
}
