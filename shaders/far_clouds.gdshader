shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Bancs de nuages accrochés à la montagne lointaine de Hookoka : panneaux verticaux tournés
// vers la caméra (axe vertical), bruit en coordonnées monde qui dérive avec le vent, fondus
// dans le relief par la profondeur (on voit la montagne entrer dans les nuages).
// Couleurs et couverture recopiées du ciel par far_clouds.gd.

uniform vec3 cloud_lit : source_color = vec3(0.84, 0.86, 0.88);
uniform vec3 cloud_shade : source_color = vec3(0.36, 0.4, 0.45);
uniform float cover = 0.5;
uniform float clouds_on = 1.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind_ms = 6.0;
uniform vec3 haze_col : source_color = vec3(0.55, 0.68, 0.82);
uniform float haze_dist = 11000.0;
uniform float haze_glow = 1.0;
uniform float fade_m = 220.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 wp;
varying vec2 corner;
varying float seed;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	// VERTEX = centre du panneau, UV = coin (-1..1), UV2 = taille (largeur, hauteur) en m
	vec3 c = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to = c - CAMERA_POSITION_WORLD;
	vec3 f = normalize(vec3(to.x, 0.0, to.z));
	vec3 r = vec3(-f.z, 0.0, f.x);
	wp = c + r * UV.x * UV2.x * 0.5 + vec3(0.0, UV.y * UV2.y * 0.5, 0.0);
	corner = UV;
	seed = hash(c.xz * 0.001);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

void fragment() {
	// dérive avec le vent (m/s réels, ralentie : la nappe est loin et grande)
	vec2 drift = wind_dir * TIME * wind_ms * 0.35;
	vec2 q = vec2(wp.x * 0.7 + wp.z * 0.7, wp.y * 1.7) + vec2(dot(drift, vec2(0.7)), 0.0);
	float n = fbm(q * 0.0032 + seed * 37.0);
	// forme : ellipse molle, base plus nette que le sommet
	vec2 e = corner * vec2(1.0, corner.y < 0.0 ? 1.25 : 0.95);
	float edge = 1.0 - clamp(length(e), 0.0, 1.0);
	float cov = mix(0.35, 0.95, clamp(cover, 0.0, 1.0));
	float d = smoothstep(0.5, 0.7, n * cov * 1.1 + edge * 0.5);
	// fondu dans le relief : la montagne disparaît progressivement dans le nuage
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_z = -sp.z / sp.w;
	float frag_z = -VERTEX.z;
	d *= clamp((scene_z - frag_z) / fade_m, 0.0, 1.0);
	// éclairage simple comme les nuages du ciel : dessus éclairé, dessous dans l'ombre
	vec3 col = mix(cloud_shade, cloud_lit, smoothstep(-0.9, 0.7, corner.y) * 0.7 + n * 0.45);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float hz = (1.0 - exp(-dist / haze_dist)) * 0.6;
	ALBEDO = mix(col, haze_col * haze_glow, hz);
	ALPHA = clamp(d * clouds_on, 0.0, 0.92);
}
