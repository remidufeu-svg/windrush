shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"

// Map HOOKOKA : côte volcanique tropicale. Criques de sable doré, basalte noir (falaises basses,
// banc de lave, récif), hautes herbes vertes et jaunies sur le plateau, terre rouge dans les
// talus, fond de sable clair entre les dalles sombres.
// COLOR : r = roche volcanique, g = bruit, b = herbe, a = sable doré.

uniform vec3 sand_col : source_color = vec3(0.86, 0.72, 0.48);
uniform vec3 wet_col : source_color = vec3(0.5, 0.41, 0.29);
uniform vec3 floor_col : source_color = vec3(0.8, 0.74, 0.6);
uniform vec3 lava_col : source_color = vec3(0.085, 0.08, 0.075);
uniform vec3 lava_hi : source_color = vec3(0.2, 0.18, 0.16);
uniform vec3 grass_col : source_color = vec3(0.22, 0.34, 0.11);
uniform vec3 grass_dry : source_color = vec3(0.58, 0.52, 0.26);
uniform vec3 red_dirt : source_color = vec3(0.42, 0.2, 0.12);
uniform vec3 algae_col : source_color = vec3(0.08, 0.13, 0.07);
uniform float grade = 0.7;

uniform bool use_sand = false;
uniform bool use_wet = false;
uniform bool use_rock = false;
uniform bool use_cliff = false;
uniform bool use_soil = false;
uniform bool use_gravel = false;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_wet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cliff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_cliff : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_gravel : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float time_s = 0.0;
uniform float caustics_on = 1.0;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return s;
}
vec3 grade_to(vec3 tex, vec3 target) {
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 tinted = target * clamp(l / 0.42, 0.45, 1.6);
	return mix(tex, tinted, grade);
}
vec3 tri1(sampler2D t, vec3 p, vec3 bw, float s) {
	return texture(t, p.zy * s).rgb * bw.x + texture(t, p.xz * s).rgb * bw.y + texture(t, p.xy * s).rgb * bw.z;
}
float caustic(vec2 p, float t) {
	float c = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (0.55 + float(k) * 0.37) + vec2(t * 0.21, -t * 0.17) * (float(k) * 2.0 - 1.0);
		vec2 i = floor(q);
		vec2 f = fract(q);
		float m = 1.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash(i + g), hash(i + g + 7.3));
			o = 0.5 + 0.45 * sin(t * 0.9 + 6.2831 * o);
			m = min(m, length(g + o - f));
		}
		c += pow(1.0 - smoothstep(0.0, 0.55, m), 3.0);
	}
	return c * 0.5;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float h = wp.y;
	float n = fbm(wp.xz * 0.05);
	float n2 = fbm(wp.xz * 0.5 + 3.1);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(60.0, 300.0, dist);
	vec2 uv = wp.xz;
	vec2 nd = vec2(0.0);
	vec3 ndw = vec3(0.0);

	float rockv = COLOR.r;
	float grassv = COLOR.b;
	float sandv = COLOR.a;
	vec3 bw = pow(abs(wn), vec3(6.0));
	bw /= (bw.x + bw.y + bw.z);

	// --- sable doré des criques
	vec3 sand = sand_col * (0.9 + 0.18 * n2);
	if (use_sand) {
		sand = grade_to(texture(tex_sand, uv * 0.3).rgb, sand_col);
		nd += (texture(nrm_sand, uv * 0.3).xy * 2.0 - 1.0) * 0.5;
	}
	float wet = 1.0 - smoothstep(0.05, 0.9, h + (n2 - 0.5) * 0.4);
	vec3 wetc = wet_col * (0.9 + 0.2 * n2);
	if (use_wet) wetc = grade_to(texture(tex_wet, uv * 0.3).rgb, wet_col);
	sand = mix(sand, wetc, wet);

	// --- basalte : noir, poreux, reflets gris sur les arêtes, mouillé près de l'eau
	vec3 lava = mix(lava_col, lava_hi, smoothstep(0.45, 0.8, fbm(wp.xz * 0.3 + wp.y * 0.2)) * 0.6);
	if (use_rock) {
		vec3 tr = tri1(tex_rock, wp, bw, 0.12);
		float tl = dot(tr, vec3(0.299, 0.587, 0.114));
		lava *= clamp(mix(1.0, tl / 0.35, 0.7), 0.55, 1.6);
	}
	if (use_cliff) {
		vec2 nx = texture(nrm_cliff, wp.zy * 0.12).xy * 2.0 - 1.0;
		vec2 ny = texture(nrm_cliff, wp.xz * 0.12).xy * 2.0 - 1.0;
		vec2 nz = texture(nrm_cliff, wp.xy * 0.12).xy * 2.0 - 1.0;
		ndw += (vec3(0.0, nx.y, nx.x) * bw.x + vec3(ny.x, 0.0, ny.y) * bw.y + vec3(nz.x, nz.y, 0.0) * bw.z) * 0.8;
	}
	float lwet = 1.0 - smoothstep(0.2, 2.5, h + (n2 - 0.5) * 0.8);
	lava *= mix(1.0, 0.7, lwet);
	// algues vertes et brunes au ras de l'eau sur le banc de lave
	lava = mix(lava, algae_col * (0.8 + 0.4 * n2), (1.0 - smoothstep(-0.6, 0.4, h)) * smoothstep(0.45, 0.6, fbm(wp.xz * 0.4)) * 0.7);

	// --- hautes herbes : vertes, jaunies par plaques, brins orientés par l'alizé
	float dryk = smoothstep(0.35, 0.7, fbm(wp.xz * 0.02 + 9.0) * 0.6 + fbm(wp.xz * 0.11 + 2.0) * 0.4 + (n2 - 0.5) * 0.25);
	vec3 grass = mix(grass_col, grass_dry, dryk * 0.6);
	float blade = vnoise(vec2(wp.x * 1.8 + wp.z * 0.6, wp.z * 0.25 - wp.x * 0.1) * 3.0);
	grass *= 0.75 + 0.45 * blade * near + 0.2 * n2;
	// touffes sombres, ombres entre les tiges
	grass *= 1.0 - 0.25 * smoothstep(0.55, 0.75, vnoise(wp.xz * 0.9));
	nd += vec2(cos(blade * 6.2831), sin(blade * 6.2831)) * 0.35 * near * grassv;
	// talus et sentiers de terre rouge
	vec3 dirt = red_dirt * (0.85 + 0.3 * n2);
	if (use_soil) dirt = grade_to(texture(tex_soil, uv * 0.25).rgb, red_dirt);
	float dirtk = smoothstep(0.25, 0.5, slope) * (1.0 - rockv) + smoothstep(0.7, 0.8, fbm(wp.xz * 0.03 + 4.0)) * 0.6;
	grass = mix(grass, dirt, clamp(dirtk, 0.0, 1.0) * 0.8);

	// --- fond : sable clair entre dalles de basalte, plus sombre en profondeur
	vec3 floorc = mix(floor_col * (0.85 + 0.25 * n2), lava_col * 2.2 + algae_col * 0.6, rockv);
	floorc *= 0.96 + 0.06 * n;   // pas de bandes sinusoïdales sur le fond

	vec3 col = mix(lava, sand, sandv);
	col = mix(col, grass, smoothstep(0.25, 0.6, grassv) * (1.0 - smoothstep(0.55, 0.8, slope)));
	// falaises : basalte franc sur les pentes raides, même dans l'herbe
	float cliffk = smoothstep(0.4, 0.62, slope + (n - 0.5) * 0.15);
	col = mix(col, lava * 1.15, cliffk * (1.0 - sandv * 0.7));
	// bandeau de terre rouge en haut des falaises (sol volcanique sous l'herbe)
	col = mix(col, dirt, cliffk * smoothstep(0.55, 0.9, fbm(vec2(wp.x * 0.05, wp.y * 0.4))) * smoothstep(6.0, 12.0, h) * 0.6);
	float under = 1.0 - smoothstep(-1.2, -0.2, h);
	col = mix(col, floorc, under * (1.0 - cliffk * 0.5));

	float uw = 1.0 - smoothstep(-0.2, 0.15, h);
	if (caustics_on > 0.5 && uw > 0.0) {
		float depth = max(-h, 0.0);
		float c = caustic(wp.xz * 0.9, time_s) * exp(-depth * 0.18) * uw;
		col += vec3(0.8, 0.97, 0.92) * c * 0.45 * max(sun_dir.y, 0.0);
	}
	ALBEDO = col * cloud_light(wp.xz);   // ombre des nuages
	float rk = max(rockv, cliffk);
	vec3 pn = normalize(wn + (vec3(nd.x, 0.0, -nd.y) * 0.5 * (0.35 + 0.65 * near) + ndw * rk) * (1.0 - under));
	NORMAL = normalize((VIEW_MATRIX * vec4(pn, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.9, 0.3, wet * sandv), 0.45, lwet * rk * (1.0 - under));
	SPECULAR = 0.35;
}
