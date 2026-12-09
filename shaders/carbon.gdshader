shader_type spatial;
// Carbone tissé (texture Fabric004, ambientCG CC0) projeté en triplanaire dans le repère objet,
// sous un vernis brillant. Les sommets dont la couleur a un alpha < 0,5 sont en carbone,
// les autres gardent leur couleur (grips, sangles, plastique). force_carbon = 1 : tout en carbone.
render_mode cull_back;

uniform sampler2D tex_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 30.0;        // répétitions par mètre
uniform float normal_strength = 0.8;
uniform float other_roughness = 0.55;
uniform float force_carbon = 0.0;
uniform vec3 carbon_tint : source_color = vec3(1.0);

varying vec3 o_pos;
varying vec3 o_nrm;

void vertex() {
	o_pos = VERTEX;
	o_nrm = NORMAL;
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
	float c = max(force_carbon, 1.0 - step(0.5, COLOR.a));
	vec3 nv = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(mix(n, nb, c), 0.0)).xyz);
	NORMAL = nv;
	ALBEDO = mix(COLOR.rgb, col * carbon_tint, c);
	ROUGHNESS = mix(other_roughness, clamp(rgh, 0.2, 0.8), c);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	CLEARCOAT = c;
	CLEARCOAT_ROUGHNESS = 0.08;
}
