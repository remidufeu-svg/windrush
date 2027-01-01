shader_type spatial;
// Carbone tissé (texture Fabric004, ambientCG CC0) projeté en triplanaire dans le repère objet,
// sous un vernis brillant. Les sommets dont la couleur a un alpha < 0,5 sont en carbone,
// les autres gardent leur couleur (grips, sangles, plastique). force_carbon = 1 : tout en carbone.
// Peinture (CUSTOM de la voile) : alpha ~0,15 = mât, ~0,25 = bras de wishbone, ~0,75 = tête de
// wishbone ; paint_*_k = 1 les repeint (laque brillante), 0 = carbone / couleur d'origine.
render_mode cull_back;

uniform sampler2D tex_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 30.0;        // répétitions par mètre
uniform float normal_strength = 0.8;
uniform float other_roughness = 0.55;
uniform float force_carbon = 0.0;
uniform vec3 carbon_tint : source_color = vec3(1.0);
uniform vec3 paint_boom : source_color = vec3(1.0);
uniform float paint_boom_k = 0.0;
uniform vec3 paint_mast : source_color = vec3(1.0);
uniform float paint_mast_k = 0.0;
uniform float boom_alu = 0.0;   // 1 : bras de wishbone (zone alpha 0,25) en aluminium brossé

varying vec3 o_pos;
varying vec3 o_nrm;

#include "res://shaders/foot_shift.gdshaderinc"

void vertex() {
	o_pos = VERTEX;
	o_nrm = NORMAL;
	VERTEX = foot_shifted(VERTEX);
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-4);
}

void fragment() {
	vec3 n = normalize(o_nrm);
	vec3 w = tri_w(n);
	vec3 p = o_pos * uv_scale;
	vec2 ux = p.zy, uy = p.xz, uz = p.xy;
	vec3 col = texture(tex_color, ux).rgb * w.x + texture(tex_color, uy).rgb * w.y + texture(tex_color, uz).rgb * w.z;
	float rgh = texture(tex_rough, ux).g * w.x + texture(tex_rough, uy).g * w.y + texture(tex_rough, uz).g * w.z;
	// normales triplanaires (mélange « whiteout ») en repère objet
	vec3 tx = texture(tex_normal, ux).xyz * 2.0 - 1.0;
	vec3 ty = texture(tex_normal, uy).xyz * 2.0 - 1.0;
	vec3 tz = texture(tex_normal, uz).xyz * 2.0 - 1.0;
	tx.xy *= normal_strength; ty.xy *= normal_strength; tz.xy *= normal_strength;
	vec3 nx = vec3(tx.xy + n.zy, abs(tx.z) * n.x).zyx;
	vec3 ny = vec3(ty.xy + n.xz, abs(ty.z) * n.y).xzy;
	vec3 nz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 nb = normalize(nx * w.x + ny * w.y + nz * w.z);
	float ca = COLOR.a;
	float c = max(force_carbon, 1.0 - step(0.5, ca));
	float zb = (step(0.2, ca) - step(0.3, ca)) + (step(0.7, ca) - step(0.8, ca));
	float zm = step(0.1, ca) - step(0.2, ca);
	float foam = step(0.88, ca) - step(0.95, ca);   // mousse / néoprène : alpha 0,92
	float plas = step(0.95, ca) - step(0.99, ca);   // plastique moulé : alpha 0,97
	float pk = zb * paint_boom_k + zm * paint_mast_k;
	float al = (step(0.2, ca) - step(0.3, ca)) * boom_alu * (1.0 - pk);
	c *= 1.0 - al;
	vec3 pc = zb > 0.5 ? paint_boom : paint_mast;
	vec3 nv = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(mix(n, nb, c * (1.0 - pk)), 0.0)).xyz);
	NORMAL = nv;
	// textures des parties non carbone : perforations régulières sur la mousse, grain fin sur le plastique
	vec3 q3 = o_pos * 62.0;
	float cell = sin(q3.x) * sin(q3.y) * sin(q3.z);
	float hole = smoothstep(0.1, 0.45, cell);
	float grain = fract(sin(dot(floor(o_pos * 420.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALBEDO = mix(mix(mix(COLOR.rgb, col * carbon_tint, c), vec3(0.66, 0.68, 0.71), al), pc, pk);
	ROUGHNESS = mix(mix(mix(other_roughness, clamp(rgh, 0.2, 0.8), c), 0.36, al), 0.3, pk);
	ALBEDO *= 1.0 + foam * (0.35 * hole - 0.25) + plas * (grain - 0.5) * 0.3;
	ROUGHNESS = mix(ROUGHNESS, 0.95, foam);
	ROUGHNESS = mix(ROUGHNESS, 0.55 + 0.2 * grain, plas);
	METALLIC = al * 0.85;
	SPECULAR = 0.5;
	CLEARCOAT = max(c, pk);
	CLEARCOAT_ROUGHNESS = 0.08;
}
