shader_type spatial;
// Embruns de la vague de surf (scripts/world/surf_wave.gd). Aucune simulation : la place de chaque goutte se calcule
// depuis l'heure de la mer, donc deux prises du même plan sont identiques et les ralentis restent justes.
// INSTANCE_CUSTOM : trois tirages au hasard, puis le genre : 0 fumée arrachée à la crête par le vent de terre,
// 1 gouttes projetées où la lèvre s'écrase, 2 nuage au-dessus du bouillon, 3 gouttes de la crête.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float time_s = 0.0;
#include "res://shaders/surf_wave.gdshaderinc"
uniform vec2 wind_to = vec2(0.0);      // vent, m/s
uniform vec3 lit = vec3(0.9);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float v_a;
varying vec3 v_r;

float h1(float x) { return fract(sin(x * 91.17) * 4375.85); }

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	int kind = int(r.w * 4.0 + 0.1);
	float T = kind == 0 ? 1.7 : (kind == 1 ? 1.35 : (kind == 2 ? 2.4 : 1.1));
	float k = time_s / T + r.x;
	float cyc = floor(k);
	float u = k - cyc;
	float age = u * T;
	float tb = time_s - age;
	float s1 = h1(r.y * 7.3 + mod(cyc, 97.0) * 0.137);
	float s2 = h1(r.z * 5.1 + mod(cyc, 89.0) * 0.211);
	float s3 = h1(r.x * 3.7 + mod(cyc, 83.0) * 0.173);
	float s4 = h1(r.y * 11.9 + r.z + mod(cyc, 79.0) * 0.119);
	float q = kind == 0 ? mix(-16.0, 11.0, pow(s1, 0.7)) : (kind == 1 ? mix(VS_LAND - 3.0, VS_LAND + 11.0, s1)
		: (kind == 2 ? VS_LAND - 1.0 + 44.0 * s1 * s1 : mix(-9.0, VS_LAND, s1)));
	// point de départ sur la vague à l'instant où elle est partie
	float fc = vs_p.x * (tb - vs_p.w) + vs_n * vs_p.z;
	float a = fc * vs_p.y / vs_p.x - q;
	float A = vs_amp(q, vs_n, a);
	float hk = A / 4.0;
	float x0 = kind == 1 ? mix(1.6, 4.2, s2) : (kind == 2 ? mix(-1.0, 4.0, s2) : -0.15 + 1.2 * smoothstep(0.0, VS_LAND, q) * s2);
	vec2 o = vs_o + vs_s * a + vs_d * (fc + vs_off(q, a, vs_n) + x0);
	float y0 = kind == 1 ? 0.25 : vs_shape(x0, q, A) + (kind == 2 ? 0.5 * s4 : 0.05);
	// vitesse de départ, puis l'air entraîne les gouttes fines
	float up = kind == 0 ? mix(0.8, 3.4, s3 * s3) : (kind == 1 ? mix(2.0, 8.5, s3 * s3) * sqrt(hk) : (kind == 2 ? mix(0.6, 3.4, s3 * s3) * hk : mix(0.8, 4.2, s3 * s3)));
	vec2 vh = vs_d * vs_p.x * (kind == 1 ? mix(0.6, 1.5, s4) : 0.85) + vs_s * (s4 - 0.5) * (kind == 1 ? 5.0 : 1.5);
	float drag = kind == 0 ? 2.2 : (kind == 2 ? 1.5 : (kind == 3 ? 0.9 : 0.35));
	float g = kind == 0 ? 2.4 : (kind == 2 ? 2.0 : 9.0);
	float e = (1.0 - exp(-drag * age)) / drag;
	vec2 wv = wind_to * 0.75;
	vec3 pos = vec3(o.x, y0, o.y) + vec3(wv.x, 0.0, wv.y) * (age - e) + vec3(vh.x, 0.0, vh.y) * e;
	pos.y += up * (kind == 1 || kind == 3 ? age : e) - 0.5 * g * age * age * (kind == 1 || kind == 3 ? 1.0 : 0.7);
	float born = kind == 2 ? smoothstep(0.0, 0.18, u) : smoothstep(0.0, 0.06, u);
	float fade = born * (1.0 - smoothstep(kind == 1 || kind == 3 ? 0.75 : 0.3, 1.0, u));
	float here = smoothstep(0.35, 1.0, hk) * (kind == 0 ? smoothstep(-16.0, -2.0, q) : 1.0) * (kind == 2 ? 1.0 - smoothstep(30.0, 46.0, q) : 1.0);
	float size = kind == 0 ? mix(0.35, 1.5, u) * (0.6 + 0.9 * s2) : (kind == 2 ? mix(0.8, 2.6, u) * (0.6 + 0.8 * s4) : mix(0.025, 0.085, s2 * s2 * s2));
	vec3 tc = CAMERA_POSITION_WORLD - pos;
	float dist = length(tc);
	// une goutte plus fine qu'un pixel garde la taille d'un pixel mais pâlit
	float px = dist * 0.0011 / max(PROJECTION_MATRIX[1][1], 0.3) * 1.7;
	float keep = 1.0;
	if (kind == 1 || kind == 3) {
		keep = min(1.0, size / px);
		size = max(size, px);
	}
	v_a = fade * here * keep * (kind == 0 ? 0.34 : (kind == 2 ? 0.30 : 0.9)) * smoothstep(0.6, kind == 1 || kind == 3 ? 1.5 : 5.0, dist);
	v_r = vec3(r.x + r.y, cyc * 0.37 + r.z, kind == 1 || kind == 3 ? 1.0 : 0.0);
	tc /= dist;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), tc));
	vec3 uu = cross(tc, side);
	float ro = (r.y - 0.5) * 6.28 * (1.0 - v_r.z) + age * (s2 - 0.5);
	vec2 c = mat2(vec2(cos(ro), sin(ro)), vec2(-sin(ro), cos(ro))) * VERTEX.xy;
	vec3 wp = pos + (side * c.x + uu * c.y * (1.0 + v_r.z * 0.7)) * size * 2.0;
	if (v_a < 0.004) wp = vec3(0.0, -500.0, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	VERTEX = wp;
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float al;
	if (v_r.z > 0.5) {
		al = 1.0 - smoothstep(0.55, 1.0, r);
	} else {
		float n = texture(noise_tex, UV * 0.45 + v_r.xy).r * 0.6 + texture(noise_tex, UV * 1.3 + v_r.yx).r * 0.4;
		al = (1.0 - smoothstep(0.1, 1.0, r + (n - 0.5) * 0.7)) * smoothstep(0.25, 0.75, n);
	}
	ALBEDO = lit * vec3(0.95, 0.985, 1.0);
	ALPHA = al * v_a;
}
