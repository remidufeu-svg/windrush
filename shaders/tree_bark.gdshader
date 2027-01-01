shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Écorce des arbres : même rendu que le StandardMaterial3D précalculé, avec le passage entre niveaux
// de détail par tramage (veg_lod.gd pose cette matière au chargement, mêmes noms de réglages).
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"
#include "res://shaders/veg_lod.gdshaderinc"
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic_specular : hint_range(0.0, 1.0) = 0.5;
uniform float normal_scale : hint_range(0.0, 4.0) = 1.4;
uniform sampler2D tex_c : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_n : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_r : hint_roughness_r, filter_linear_mipmap, repeat_enable;

varying vec3 lum;     // ombre des nuages et du relief, par sommet

void vertex() {
	lum = vec3(1.0);
	lod_k = lod_weights(INSTANCE_CUSTOM, MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	if (lod_k.x <= 0.0 || lod_k.y >= 1.0) {
		VERTEX = vec3(0.0);   // niveau caché : triangles réduits à un point, rien à remplir
	} else if (!IN_SHADOW_PASS) {   // la passe d'ombre n'a pas de couleur
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		lum = cloud_light(wp.xz) * relief_objet(wp, 0.5, 0.0);
	}
}

void fragment() {
	if (lod_hidden(lod_k, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = tune_col(texture(tex_c, UV).rgb * albedo_color.rgb * COLOR.rgb) * lum;
	ROUGHNESS = clamp(texture(tex_r, UV).r * roughness + tune_rough, 0.02, 1.0);
	SPECULAR = metallic_specular * tune_spec;
	NORMAL_MAP = texture(tex_n, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
}
