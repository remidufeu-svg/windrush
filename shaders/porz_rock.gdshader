shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"

// Porz Gwenn : blocs de granit arrondis (MultiMesh). Même granit que le relief
// (porz_common.gdshaderinc) : lichens dessus, pied mouillé, goémon. INSTANCE_CUSTOM.r = nuance.

#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/porz_shore.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

varying vec3 wp;
varying vec3 wn;
varying float tint;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tint = INSTANCE_CUSTOM.r;
}

void fragment() {
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	vec3 nrm;
	float rough;
	float cav;
	vec3 col = pz_granite(wp, normalize(wn), near, tint, nrm, rough, cav);
	// flaques de marée basse sur le dessus des blocs plats
	float pool_k = 0.0;
	if (wn.y > 0.9 && wp.y > 0.15 && wp.y < 3.9 && near > 0.0) {
		vec3 pcol;
		float prim;
		pool_k = sh_pool(wp, normalize(wn), col, pcol, prim);
		col = mix(col * mix(1.0, 0.62, prim), pcol, pool_k);
		nrm = normalize(mix(nrm, vec3(0.0, 1.0, 0.0), pool_k));
		rough = mix(mix(rough, 0.42, prim), 0.03, pool_k);
	}
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = rough;
	// creux et dessous à l'ombre (le bloc s'assoit dans l'eau), bande noire de lichen
	// marin (Verrucaria) juste au-dessus de la laisse
	float ao = mix(0.45, 1.0, smoothstep(-0.6, 0.5, wn.y)) * mix(0.6, 1.0, smoothstep(-0.5, 1.2, wp.y));
	ALBEDO = col * cloud_light(wp.xz);   // ombre des nuages
	AO = mix(ao * cav, 1.0, pool_k);
	AO_LIGHT_AFFECT = 0.4;
	ALBEDO = tune_col(ALBEDO);
	ROUGHNESS = clamp(ROUGHNESS + tune_rough, 0.02, 1.0);
	SPECULAR *= tune_spec;
	SPECULAR = mix(0.35 * ao, 0.55, pool_k);
}
