shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"
#include "res://shaders/veg_lod.gdshaderinc"
// Fourrés et haies vus de loin (scripts/world/bretagne/cotes.gd) : dômes opaques, sans découpe alpha, une lecture de
// texture. De près, veg_lod les remplace par les buissons à feuilles de la map. COLOR.r = hauteur dans le dôme.
uniform sampler2D cote_detail : filter_linear_mipmap, repeat_enable;
uniform float genre = 0.0;      // 0 ajonc, 1 ronce et prunellier
uniform vec3 ajonc : source_color = vec3(0.33, 0.37, 0.21);
uniform vec3 ronce : source_color = vec3(0.35, 0.39, 0.22);
uniform vec3 prunel : source_color = vec3(0.37, 0.37, 0.24);
uniform vec3 fleur : source_color = vec3(0.68, 0.57, 0.24);
varying vec3 wp;
varying vec3 wn;
varying flat vec2 rnd;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	rnd = fract(sin(vec2(dot(org.xz, vec2(12.99, 78.23)), dot(org.xz, vec2(39.35, 11.14)))) * 4375.85);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lod_k = lod_weights(INSTANCE_CUSTOM, org, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	if (lod_k.x <= 0.0 || lod_k.y >= 1.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (lod_hidden(lod_k, FRAGCOORD.xy)) {
		discard;
	}
	vec4 d = texture(cote_detail, vec2(wp.x + wp.z * 0.6, wp.y * 1.3 + wp.z * 0.8) / 21.0 + rnd);
	vec3 c = mix(ajonc, mix(ronce, prunel, smoothstep(0.6, 0.9, rnd.x)), genre);
	c = mix(c, fleur, (1.0 - genre) * smoothstep(0.55, 0.8, d.r) * smoothstep(0.45, 0.9, COLOR.r) * rnd.y * 0.55);
	c *= (0.75 + 0.5 * rnd.y) * (0.45 + 0.95 * d.r) * mix(0.5, 1.1, COLOR.r);
	vec3 n = normalize(normalize(wn) + vec3(d.g - 0.5, 0.12, d.b - 0.5) * 2.2);
	ALBEDO = tune_col(c * cloud_light(wp.xz) * relief_sol(wp, n, length(CAMERA_POSITION_WORLD - wp)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	AO = mix(0.4, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.3;
}
