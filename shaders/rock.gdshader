shader_type spatial;
#include "res://shaders/cloud_shadow.gdshaderinc"
// Blocs de granit (MultiMesh de Props) : textures PBR triplanaires en coordonnées monde,
// plus des détails qui se lisent de loin : teinte propre à chaque bloc, bande mouillée et
// algues au ras de l'eau, balanes en dessous, lichens jaunes et gris sur les faces du dessus.

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = false;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 0.92);
uniform float uv_scale = 0.4;
uniform float sea_level = 0.0;

varying vec3 wp;
varying vec3 wn;
varying float seed;

float hash1(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash1(i), hash1(i + vec3(1, 0, 0)), f.x), mix(hash1(i + vec3(0, 1, 0)), hash1(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash1(i + vec3(0, 0, 1)), hash1(i + vec3(1, 0, 1)), f.x), mix(hash1(i + vec3(0, 1, 1)), hash1(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// une valeur par bloc (origine de l'instance)
	seed = hash1(floor(MODEL_MATRIX[3].xyz * 0.73));
}

void fragment() {
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec2 ux = wp.zy * uv_scale;
	vec2 uy = wp.xz * uv_scale;
	vec2 uz = wp.xy * uv_scale;
	vec3 col = vec3(0.5, 0.47, 0.45);
	float rough = 0.9;
	vec3 nw = wn;
	if (use_tex) {
		col = texture(tex_albedo, ux).rgb * bw.x + texture(tex_albedo, uy).rgb * bw.y + texture(tex_albedo, uz).rgb * bw.z;
		rough = texture(tex_rough, ux).r * bw.x + texture(tex_rough, uy).r * bw.y + texture(tex_rough, uz).r * bw.z;
		// normales triplanaires (mélange « whiteout »), en espace monde
		vec3 tx = texture(tex_normal, ux).rgb * 2.0 - 1.0;
		vec3 ty = texture(tex_normal, uy).rgb * 2.0 - 1.0;
		vec3 tz = texture(tex_normal, uz).rgb * 2.0 - 1.0;
		vec3 s = sign(wn);
		tx.x *= s.x;
		ty.x *= s.y;
		tz.x *= -s.z;
		vec3 nx = vec3(abs(tx.z) * wn.x, tx.y + wn.y, tx.x + wn.z);
		vec3 ny = vec3(ty.x + wn.x, abs(ty.z) * wn.y, ty.y + wn.z);
		vec3 nz = vec3(tz.x + wn.x, tz.y + wn.y, abs(tz.z) * wn.z);
		nw = normalize(mix(wn, normalize(nx * bw.x + ny * bw.y + nz * bw.z), 0.9));
	}
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))), 0.65) * tint;
	// granit gris rosé ou gris froid selon le bloc, plus ou moins clair
	col *= mix(vec3(0.98, 1.0, 0.95), vec3(0.92, 0.95, 0.94), seed) * (0.82 + 0.3 * fract(seed * 7.13));

	float n1 = vnoise(wp * 0.9);
	float n2 = vnoise(wp * 3.1 + 17.0);
	float up = clamp(wn.y, 0.0, 1.0);
	float h = wp.y - sea_level;

	// zone des embruns : roche sombre et brillante, algues brunes et vertes au ras de l'eau
	float wet = 1.0 - smoothstep(0.2, 1.6 + 0.8 * n1, h);
	float weed = (1.0 - smoothstep(-0.2, 0.55 + 0.4 * n2, h)) * smoothstep(-1.8, -0.6, h);
	weed *= smoothstep(0.35, 0.6, n1 + 0.25 * n2);
	float barn = (1.0 - smoothstep(-0.1, 0.5, h)) * smoothstep(0.55, 0.75, n2);
	col = mix(col, col * vec3(0.55, 0.56, 0.58), wet * 0.85);
	col = mix(col, vec3(0.11, 0.14, 0.08), weed * 0.85);
	col = mix(col, vec3(0.62, 0.6, 0.55), barn * 0.6 * (1.0 - weed));
	// sous l'eau : se fond vers le bleu-vert
	col = mix(col, vec3(0.08, 0.16, 0.15), smoothstep(-0.3, -2.5, h) * 0.75);
	rough = mix(rough, 0.25, wet * 0.8);
	rough = mix(rough, 0.45, weed);

	// lichens : jaune-orange et gris clair sur les faces tournées vers le ciel, hors des embruns
	float dry = smoothstep(1.2, 2.8, h);
	float lich = smoothstep(0.62, 0.72, vnoise(wp * 1.7 + 41.0) + 0.15 * n2) * smoothstep(0.35, 0.8, up) * dry;
	float lich2 = smoothstep(0.66, 0.74, vnoise(wp * 2.3 + 7.0)) * smoothstep(0.1, 0.6, up) * dry;
	col = mix(col, vec3(0.5, 0.52, 0.4), lich * 0.4);
	col = mix(col, vec3(0.7, 0.73, 0.68), lich2 * 0.55 * (1.0 - lich));
	// fientes et sel sur les sommets
	col = mix(col, vec3(0.86, 0.85, 0.8), smoothstep(0.8, 0.95, up) * smoothstep(0.7, 0.8, n2) * dry * 0.5);
	// creux plus sombres (occlusion à bon marché)
	col *= 0.78 + 0.22 * smoothstep(0.2, 0.75, n1);

	ALBEDO = col * cloud_light(wp.xz);   // ombre des nuages
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nw, wn, 0.5 * weed)), 0.0)).xyz);
}
