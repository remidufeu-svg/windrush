shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Drapeau en tissu (bateau comité) : le point d'attache est à UV.x = 0 (ralingue + gaine blanche avec deux oeillets),
// les ondulations partent de la drisse et grandissent vers le bord libre (battant), normales recalculées dans le vertex
// pour que la lumière suive les plis, ourlets cousus, trame du tissu en normal map, translucidité à contre-jour.
uniform vec4 col : source_color = vec4(1.0, 0.42, 0.04, 1.0);
uniform vec4 col2 : source_color = vec4(0.02, 0.02, 0.02, 1.0);
uniform int emblem = 0;              // 0 uni, 1 disque col2 centré, 2 bande horizontale col2, 3 croix col2
uniform vec2 size = vec2(1.3, 0.85); // m, pour la pente des plis
uniform float phase = 0.0;
uniform float wave_amp = 0.12;       // m, au bord libre
uniform float wave_speed = 7.0;      // rad/s
uniform float flutter = 1.0;         // 0..1.5, nervosité du battant (vent)
uniform sampler2D cloth_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cloth_r : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec2 weave_tiles = vec2(9.0, 6.0);
varying float v_fold;
varying float v_edge;

float disp(float u, float v, out float du, out float dv, out float fold) {
	float a = smoothstep(0.02, 0.9, u);
	float da = (u > 0.02 && u < 0.9) ? (6.0 * (u - 0.02) * (0.9 - u) / pow(0.88, 3.0)) : 0.0;
	float k = 8.5 + 2.0 * flutter;
	float t = TIME * wave_speed * (0.8 + 0.4 * flutter);
	float p1 = u * k - t + phase + v * 1.6;
	float p2 = u * k * 1.9 - t * 1.35 + phase * 1.7 - v * 2.3;
	float p3 = u * 3.1 - t * 0.55 + phase * 0.6 + v * 3.2;
	float w = sin(p1) + 0.38 * sin(p2) * flutter + 0.30 * sin(p3);
	float dw_du = k * cos(p1) + 0.38 * flutter * k * 1.9 * cos(p2) + 0.30 * 3.1 * cos(p3);
	float dw_dv = 1.6 * cos(p1) - 0.38 * flutter * 2.3 * cos(p2) + 0.30 * 3.2 * cos(p3);
	float z = wave_amp * (a * w);
	du = wave_amp * (da * w + a * dw_du);
	dv = wave_amp * a * dw_dv;
	fold = cos(p1);
	return z;
}

void vertex() {
	float du; float dv;
	float fold;
	float z = disp(UV.x, UV.y, du, dv, fold);
	v_fold = fold;
	VERTEX.z += z;
	VERTEX.y -= 0.045 * size.y * UV.x * UV.x;
	// bord libre qui se raccourcit un peu quand le tissu ondule
	VERTEX.x -= 0.10 * abs(z) * UV.x;
	float dzx = du / size.x;
	float dzy = -dv / size.y;       // v vers le bas, y vers le haut
	vec3 n = normalize(vec3(-dzx, -dzy, 1.0));
	NORMAL = n;
	TANGENT = normalize(vec3(1.0, 0.0, dzx));
	BINORMAL = normalize(cross(n, TANGENT));
	v_edge = UV.x;
}

void fragment() {
	vec2 uv = UV;
	vec2 px = uv * size;                       // position en m sur le drapeau
	float hoist = 0.075;                       // gaine d'attache en m
	float hem = 0.018;                         // ourlet
	// tissu de base + emblème
	vec3 c = col.rgb;
	vec2 q = (uv - 0.5) * size;
	if (emblem == 1) {
		c = mix(c, col2.rgb, smoothstep(0.012, 0.0, length(q) - 0.22 * min(size.x, size.y)));
	} else if (emblem == 2) {
		c = mix(c, col2.rgb, step(abs(q.y), 0.16 * size.y));
	} else if (emblem == 3) {
		float cr = min(step(abs(q.x), 0.09 * size.y), 1.0) + step(abs(q.y), 0.09 * size.y);
		c = mix(c, col2.rgb, clamp(cr, 0.0, 1.0));
	}
	// ourlets sur les trois bords libres, plus sombres, avec ligne de couture
	float d_top = px.y;
	float d_bot = size.y - px.y;
	float d_free = size.x - px.x;
	float d_edge = min(min(d_top, d_bot), d_free);
	float hem_m = step(d_edge, hem);
	c *= mix(1.0, 0.86, hem_m);
	float seam_pos = hem * 0.55;
	float on_seam = smoothstep(0.0022, 0.0006, abs(d_edge - seam_pos));
	float dash = step(0.5, fract((d_top < d_bot ? px.x : px.x) * 160.0 + (d_free < min(d_top, d_bot) ? px.y * 160.0 : 0.0)));
	c = mix(c, c * 0.62 + vec3(0.04), on_seam * dash * step(d_edge, hem));
	// gaine d'attache (toile claire) + deux oeillets métal
	float in_hoist = step(px.x, hoist);
	vec3 tape = vec3(0.86, 0.85, 0.80);
	c = mix(c, tape, in_hoist);
	float seam2 = smoothstep(0.0022, 0.0006, abs(px.x - hoist + 0.006)) * step(0.5, fract(px.y * 150.0));
	c = mix(c, c * 0.6, seam2);
	float metal = 0.0;
	for (int i = 0; i < 2; i++) {
		float cy = (i == 0) ? 0.07 * size.y + 0.015 : size.y - 0.07 * size.y - 0.015;
		float dg = length(vec2(px.x - 0.036, px.y - cy));
		float ring = smoothstep(0.0125, 0.0105, dg) * smoothstep(0.0045, 0.0065, dg);
		metal = max(metal, ring);
		c = mix(c, c * 0.25, smoothstep(0.0055, 0.004, dg));
	}
	// salissures légères vers le bord libre (sel, soleil)
	float wear = smoothstep(0.3, 1.0, uv.x) * 0.10;
	c = mix(c, c * 0.88 + vec3(0.05, 0.045, 0.03), wear);
	// pli : plus sombre dans les creux
	float shade = 0.80 + 0.20 * v_fold;
	c *= mix(1.0, shade, 0.7 * smoothstep(0.0, 0.4, uv.x));
	vec2 wuv = uv * weave_tiles;
	ALBEDO = mix(c, vec3(0.7, 0.72, 0.75), metal * 0.8);
	NORMAL_MAP = texture(cloth_n, wuv).rgb;
	NORMAL_MAP_DEPTH = 0.28;
	ROUGHNESS = mix(0.85, 0.35, metal) * mix(0.9, 1.0, texture(cloth_r, wuv).r);
	METALLIC = metal * 0.9;
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.45;
}
