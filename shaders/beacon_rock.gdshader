shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/cloud_shadow.gdshaderinc"
// (copie adaptée au socle de balise : vieillissement, patine, lichens, assombrissement du pied)
// Rochers scannés (Poly Haven, CC0) : textures d'origine (albedo, normale, ARM), rapprochées du
// granit rose breton (teinte), rugosité haute hors zone mouillée, pied mouillé sombre et brillant,
// balanes en colonies, algues au ras de l'eau, fond qui bleuit sous la surface.

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alg_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alg_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_alg = true;
uniform float alg_scale = 1.1;
uniform float alg_cover = 1.0;      // couverture d'algues séchées (0 = aucune)
uniform float sea_level = 0.0;
uniform vec3 granite_tint : source_color = vec3(1.08, 0.95, 0.93);
uniform float sat = 0.4;
uniform float gain = 0.82;
uniform float rough_min = 0.78;
uniform float shell_far = 40.0;
uniform float age = 1.0;            // vieillissement (0 = rocher neuf)

varying vec3 wp;
varying vec3 wn;

float hash1(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash1(i), hash1(i + vec3(1, 0, 0)), f.x), mix(hash1(i + vec3(0, 1, 0)), hash1(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash1(i + vec3(0, 0, 1)), hash1(i + vec3(1, 0, 1)), f.x), mix(hash1(i + vec3(0, 1, 1)), hash1(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm3(vec3 p) { return vnoise(p) * 0.55 + vnoise(p * 2.07 + 5.3) * 0.3 + vnoise(p * 4.3 + 1.7) * 0.15; }
float hash2d(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 barnacles(vec2 uv) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float best = 0.0;
	float ring = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = vec2(hash2d(i + g), hash2d(i + g + 71.3));
			if (r.x < 0.3) continue;
			vec2 c = g + 0.25 + 0.5 * vec2(hash2d(i + g + 9.1), hash2d(i + g + 4.7));
			float rad = 0.1 + 0.17 * r.y * r.y;
			float d = length(f - c);
			best = max(best, smoothstep(rad, rad * 0.35, d));
			ring = max(ring, smoothstep(rad * 1.55, rad, d));
		}
	}
	return vec2(best, ring);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = texture(tex_albedo, UV).rgb;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(vec3(l), c, sat) * granite_tint * gain;
	vec3 arm = texture(tex_arm, UV).rgb;
	float rough = max(arm.g, rough_min);
	c *= mix(0.75, 1.0, arm.r);   // occlusion peinte dans la couleur
	float h = wp.y - sea_level + (hash2d(floor(wp.xz * 1.3)) - 0.5) * 0.3;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	float zone = (1.0 - smoothstep(0.35, 1.2, h)) * smoothstep(-1.2, -0.2, h);
	float sk = 1.0 - smoothstep(shell_far * 0.6, shell_far, dist);
	if (zone * sk > 0.01) {
		vec2 p2 = bw.x > 0.4 ? wp.zy : (bw.z > 0.4 ? wp.xy : wp.xz);
		vec2 ci = floor(p2 * 1.6);
		vec2 cf = fract(p2 * 1.6);
		cf = cf * cf * (3.0 - 2.0 * cf);
		float colony = mix(mix(hash2d(ci), hash2d(ci + vec2(1, 0)), cf.x), mix(hash2d(ci + vec2(0, 1)), hash2d(ci + vec2(1, 1)), cf.x), cf.y);
		colony = smoothstep(0.55, 0.8, colony);
		vec2 b = barnacles(p2 * 34.0);
		float bm = zone * sk * colony;
		c = mix(c, c * 0.5, b.y * bm * 0.7);
		c = mix(c, vec3(0.48, 0.46, 0.42), b.x * bm * 0.6);
		rough = mix(rough, 0.45, b.x * bm);
	}
	float wet = 1.0 - smoothstep(0.2, 1.3, h);
	// algues séchées sombres (CC0 ambientCG Moss001 teintée brun-noir) : tapis qui montent
	// jusqu'à ~2,3 m (zone des embruns), plus denses et plus noirs en bas, par plaques
	vec3 nrm_alg = vec3(0.5, 0.5, 1.0);
	float alg_m = 0.0;
	if (use_alg) {
		float patch = 0.5 + 0.5 * sin(wp.x * 1.7 + sin(wp.z * 2.3) * 1.6) * sin(wp.z * 1.3 + wp.y * 2.1);
		patch = 0.65 * patch + 0.35 * hash1(floor(wp * 2.0));
		float band = (1.0 - smoothstep(0.2, 1.7, h)) * smoothstep(-1.0, -0.1, h);
		alg_m = clamp((band * 1.25 - 0.45 + (patch - 0.5) * 1.1) * alg_cover, 0.0, 1.0);
		alg_m = smoothstep(0.25, 0.6, alg_m);
		vec2 a_uv = (bw.x > 0.4 ? wp.zy : (bw.z > 0.4 ? wp.xy : wp.xz)) * alg_scale;
		vec3 at = texture(alg_albedo, a_uv).rgb;
		float al = dot(at, vec3(0.3, 0.55, 0.15));
		vec3 dark = mix(vec3(0.05, 0.04, 0.03), vec3(0.2, 0.15, 0.09), smoothstep(-0.2, 1.8, h)) * (0.55 + 1.6 * al);
		c = mix(c, dark, alg_m * 0.9);
		rough = mix(rough, 0.7, alg_m);
		nrm_alg = texture(alg_normal, a_uv).rgb;
	}
	c *= mix(1.0, 0.45, wet);
	c = mix(c, c * vec3(0.8, 0.78, 0.85), wet * 0.4);
	float alg = (1.0 - smoothstep(-0.4, 0.3, h)) * 0.75;
	c = mix(c, vec3(0.12, 0.15, 0.08) * (0.8 + 0.4 * hash1(floor(wp * 4.0))), alg);
	c = mix(c, vec3(0.05, 0.1, 0.1), smoothstep(-0.5, -2.5, h) * 0.7);
	// vieillissement : teintes par plaques, pied noirci, traînées, lichens, fientes, usure claire
	float hh = wp.y - sea_level;
	float up = wn.y;
	float tvar = fbm3(wp * 0.9);
	c *= mix(vec3(0.82, 0.8, 0.82), vec3(1.15, 1.0, 0.92), tvar);
	c = mix(c, c * vec3(0.7, 0.62, 0.6), smoothstep(0.55, 0.8, fbm3(wp * 2.3 + 9.0)) * 0.55 * age);
	float low = 1.0 - smoothstep(0.3, 3.8, hh);
	c *= mix(1.0, 0.3, low * age);
	c = mix(c, vec3(0.03, 0.028, 0.025), smoothstep(0.9, 0.0, hh) * 0.45 * age);
	float steep = 1.0 - smoothstep(0.5, 0.9, up);
	float streak = smoothstep(0.45, 0.8, vnoise(vec3(wp.x * 7.0, wp.y * 0.9, wp.z * 7.0)));
	c *= 1.0 - streak * steep * 0.4 * age;
	float lich = smoothstep(0.62, 0.78, fbm3(wp * 3.1 + 21.0)) * smoothstep(0.3, 0.7, up) * smoothstep(1.2, 2.2, hh);
	c = mix(c, mix(vec3(0.28, 0.22, 0.05), vec3(0.3, 0.33, 0.1), vnoise(wp * 9.0)), lich * 0.75 * age);
	float guano = smoothstep(0.7, 0.9, up) * smoothstep(1.8, 2.8, hh) * smoothstep(0.62, 0.8, fbm3(wp * 5.0 + 3.0));
	c = mix(c, vec3(0.62, 0.6, 0.56), guano * 0.6 * age);
	rough = mix(rough, 0.95, lich * 0.6 + guano * 0.3);
	ALBEDO = c * cloud_light(wp.xz);
	ROUGHNESS = mix(rough, 0.42, wet);
	SPECULAR = mix(0.35, 0.6, wet);
	vec3 nm = texture(tex_normal, UV).rgb * 2.0 - 1.0;
	vec3 na = nrm_alg * 2.0 - 1.0;
	nm = normalize(vec3(mix(nm.xy, nm.xy + na.xy * 0.8, alg_m), nm.z));
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
}
