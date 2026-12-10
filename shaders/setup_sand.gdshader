shader_type spatial;
// Sable de l'écran Matériel (seulement là : coût nul en jeu). Même photo et même étalonnage
// que le sable du terrain, en plus fin et en vrai relief : rides de vent déplacées dans le
// maillage, normales des rides calculées analytiquement, grain de la photo en normal map,
// creux qui gardent un peu d'humidité. Bord du carré fondu en tramage dans le terrain.
render_mode cull_back;

uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rgh_sand : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sand_col : source_color = vec3(0.80, 0.74, 0.60);
uniform float grade = 0.45;
uniform vec2 ripple_dir = vec2(0.0, 1.0);   // direction du vent (rides perpendiculaires)
uniform float ripple_h = 0.018;             // creux des rides (m)
uniform float half_size = 7.0;              // demi-côté du carré (m)
uniform vec2 center = vec2(0.0);            // centre du carré (monde, xz)

varying vec3 wp;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

// Rides éoliennes : profil dissymétrique (pente douce au vent, raide sous le vent),
// longueur d'onde ~9 cm qui ondule, crêtes qui se ramifient.
float ripple(vec2 p) {
	vec2 d = normalize(ripple_dir);
	vec2 q = vec2(dot(p, d), dot(p, vec2(-d.y, d.x)));
	float warp = vnoise(q * vec2(0.9, 0.6)) * 0.35 + vnoise(q * 2.3 + 7.0) * 0.08;
	float ph = (q.x + warp) / 0.09;
	float f = fract(ph);
	float prof = f < 0.72 ? f / 0.72 : (1.0 - f) / 0.28;
	prof = smoothstep(0.0, 1.0, prof);
	// les rides s'effacent par plaques (sable piétiné, tassé)
	float amp = smoothstep(0.25, 0.7, vnoise(p * 0.45 + 3.0));
	return (prof - 0.5) * amp;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += ripple(wp.xz) * ripple_h;
}

void fragment() {
	vec2 uv = wp.xz;
	float r = ripple(uv);
	// normale des rides par différences finies (1 cm)
	float e = 0.01;
	float hx = (ripple(uv + vec2(e, 0.0)) - r) * ripple_h / e;
	float hz = (ripple(uv + vec2(0.0, e)) - r) * ripple_h / e;
	float m = vnoise(uv * 0.15);
	vec3 tex = mix(texture(tex_sand, uv * 0.35).rgb, texture(tex_sand, uv * 0.1 + 0.37).rgb, m * 0.6);
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(tex, sand_col * clamp(l / 0.42, 0.3, 1.9), grade);
	// creux un peu plus sombres et plus humides, crêtes plus claires et sèches
	col *= 1.0 + r * 0.16;
	// grains clairs isolés (quartz, coquillages broyés)
	float g = hash(floor(uv * 900.0));
	col = mix(col, vec3(0.95, 0.93, 0.88), step(0.985, g) * 0.6);
	ALBEDO = col;
	// grain de la photo en normal map, à deux échelles, + pente des rides
	vec3 tn = texture(nrm_sand, uv * 0.35).xyz * 2.0 - 1.0;
	vec3 tn2 = texture(nrm_sand, uv * 1.4 + 0.5).xyz * 2.0 - 1.0;
	vec3 nt = normalize(vec3((tn.xy + tn2.xy * 0.6) * 0.9, 1.0));
	vec3 nw = normalize(vec3(-hx + nt.x * 0.35, 1.0, -hz - nt.y * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float rough = texture(rgh_sand, uv * 0.35).r;
	ROUGHNESS = clamp(mix(rough, 0.97, 0.5) - max(-r, 0.0) * 0.18, 0.6, 1.0);
	SPECULAR = 0.35;
	// fondu du bord du carré dans le terrain : tramage (pas de tri de transparence)
	vec2 dd = abs(wp.xz - center) / half_size;
	float edge = 1.0 - smoothstep(0.6, 1.0, max(dd.x, dd.y));
	if (edge < hash(floor(FRAGCOORD.xy)) * 0.999) {
		discard;
	}
}
