shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"
#include "res://shaders/veg_lod.gdshaderinc"
// Feuillage/aiguilles en cartes alpha. COLOR.rgb = teinte x ombrage d'amas, COLOR.a = poids du vent.
// NORMAL = normale "de couronne" (arrondie) pour un éclairage doux malgré les cartes plates.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float wind_amp = 0.16;
uniform float wind_speed = 1.5;
uniform vec3 wind_dir = vec3(1.0, 0.0, 0.35);
uniform vec3 tone = vec3(1.0);
uniform float desat = 0.0;
uniform float lift = 0.0;
uniform vec4 fleur : source_color = vec4(0.0);   // fleurs jaunes (ajonc) : leur couleur ; alpha = part gardée, 0 = sans effet
uniform float sss : hint_range(0.0, 1.0) = 0.3;
varying vec3 vn;
varying vec3 lum;     // ombre des nuages et du relief, par sommet
varying vec3 vtint;

void vertex() {
	vtint = COLOR.rgb;
	lum = vec3(1.0);
	vn = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wind_speed;
	float g = sin(t + wp.x * 0.33 + wp.z * 0.27) + 0.5 * sin(t * 2.3 + wp.x * 0.9 + wp.z * 0.7);
	float flut = sin(t * 5.1 + wp.x * 2.3 + wp.y * 1.7) * 0.25;
	VERTEX += normalize(wind_dir) * (g * wind_amp * COLOR.a);
	VERTEX.y += flut * wind_amp * 0.5 * COLOR.a;
	lod_k = lod_weights(INSTANCE_CUSTOM, MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	if (lod_k.x <= 0.0 || lod_k.y >= 1.0) {
		VERTEX = vec3(0.0);   // niveau caché : triangles réduits à un point, rien à remplir
	} else if (!IN_SHADOW_PASS) {   // la passe d'ombre n'a pas de couleur
		lum = cloud_light(wp.xz) * relief_objet(wp, 0.6, 0.3);
	}
}

void fragment() {
	if (lod_hidden(lod_k, FRAGCOORD.xy)) {
		discard;
	}
	vec4 c = texture(tex, UV);
	// rameaux et tiges bruns de la texture : la teinte des feuilles les rougirait, ils gardent un brun neutre
	float bois = smoothstep(0.0, 0.015, c.r - c.g) * (1.0 - smoothstep(0.12, 0.25, c.g));
	vec3 al = c.rgb * vtint * mix(tone, vec3(0.9, 1.05, 1.25) * tone.g, bois);
	if (fleur.a > 0.0) {
		// p = part de pétale dans le texel : les mipmaps mêlent fleurs et tiges, on les sépare pour ne pas tout jaunir au loin
		float p = clamp((c.r - 0.06) / 0.70, 0.0, 1.0);
		vec2 q = floor(UV * 11.0) + floor(vtint.rg * 40.0);
		float reste = mix(step(fract(sin(dot(q, vec2(12.99, 78.23))) * 4375.85), fleur.a), fleur.a * 0.4, smoothstep(0.03, 0.2, fwidth(UV.x) * 11.0));
		vec3 tige = mix(c.rgb, vec3(0.045, 0.10, 0.016), min(p * 8.0, 1.0)) * tone;
		al = mix(tige, fleur.rgb, p * reste) * vtint;
	}
	float lu = dot(al, vec3(0.299, 0.587, 0.114));
	al = mix(al, vec3(lu), desat);
	ALBEDO = mix(al, vec3(0.62, 0.68, 0.56) * lu * 1.5, lift);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	ALBEDO = tune_col(ALBEDO) * lum;
	ROUGHNESS = clamp(ROUGHNESS + tune_rough, 0.02, 1.0);
	SPECULAR *= tune_spec;
	NORMAL = normalize(vn);
	BACKLIGHT = ALBEDO * sss;
}
