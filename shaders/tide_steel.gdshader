shader_type spatial;
// Acier des pylones TIDE BULL : galvanise a chaud (fleurage), ou peint (COLOR.a > 0.5), rouille aux
// noeuds et aux boulons, zone de marnage. Pylones fixes : y local = altitude au-dessus de la mer.
// COLOR.rgb = peinture (sRGB). UV = metres (le long, autour). UV2.x = proximite d'un noeud (0..1).
uniform sampler2D galva_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D galva_nr : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float water_y = 0.0;   // -100 : piece qui ne trempe pas
varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float dist = length(VERTEX);
	vec2 uv = UV * 1.6;
	vec3 g = texture(galva_a, uv).rgb;
	vec3 nr = texture(galva_nr, uv).rgb;
	float big = texture(galva_nr, lp.xz * 0.21 + lp.y * 0.13).z;
	float paint = step(0.5, COLOR.a);
	vec3 c = g;
	float metal = 0.82;
	float rough = nr.z;
	vec2 n = (nr.xy - 0.5) * 0.5;
	// peinture ecaillee aux noeuds
	float chip = smoothstep(0.60, 0.66, nr.z + UV2.x * 0.14 + (big - 0.42) * 0.6);
	float pk = paint * (1.0 - chip);
	c = mix(c, lin(COLOR.rgb), pk);
	metal = mix(metal, 0.0, pk);
	rough = mix(rough, 0.36 + 0.2 * (nr.z - 0.42), pk);
	// rouille : noeuds, coulures, zone de marnage
	float wl = lp.y - water_y + (big - 0.42) * 1.6;
	float splash = smoothstep(3.4, 0.6, wl);
	float r = smoothstep(0.52, 0.72, nr.z * 0.55 + UV2.x * 0.24 + big * 0.45 + splash * 0.13);
	vec3 rust = mix(vec3(0.20, 0.065, 0.02), vec3(0.09, 0.03, 0.014), nr.z);
	c = mix(c, rust, r * 0.8);
	metal *= 1.0 - r;
	rough = mix(rough, 0.86, r);
	float alg = 1.0 - smoothstep(-0.1, 0.75, wl);
	c = mix(c, vec3(0.03, 0.036, 0.014), alg * 0.85);
	metal *= 1.0 - alg;
	float wet = 1.0 - smoothstep(0.6, 1.9, wl);
	c *= 1.0 - 0.3 * wet;
	rough = mix(rough, 0.22, wet * 0.7);
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0 - smoothstep(20.0, 60.0, dist);
}
