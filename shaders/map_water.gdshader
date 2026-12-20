shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
// Eau de la carte maquette : couleur selon l'épaisseur d'eau (lagon turquoise -> large bleu
// profond), liseré d'écume à la côte, rides douces et petites étincelles.
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow_col : source_color = vec3(0.26, 0.58, 0.56);
uniform vec3 mid_col : source_color = vec3(0.045, 0.27, 0.40);
uniform vec3 deep_col : source_color = vec3(0.012, 0.075, 0.20);
uniform float k_shallow = 0.55;   // vitesse de passage turquoise -> bleu moyen (1/m)
uniform float k_deep = 0.05;      // passage bleu moyen -> profond (1/m)
uniform float foam_w = 0.55;
uniform float t = 0.0;
varying vec3 wpos;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	v.xyz /= v.w;
	float th = max(0.0, (-v.z) - (-VERTEX.z));          // épaisseur d'eau le long du rayon
	th *= max(abs(normalize(VIEW).y), 0.25);              // ramenée à la verticale
	float a1 = 1.0 - exp(-th * k_shallow);
	float a2 = 1.0 - exp(-th * k_deep);
	vec3 c = mix(shallow_col, mid_col, a1);
	c = mix(c, deep_col, a2);
	// grandes plaques de teinte, rides orientées (3 directions) et crêtes claires
	vec2 q = wpos.xz;
	float n1 = vnoise(q * 0.012 + vec2(t * 0.02, 0.0));
	float n2 = vnoise(q * 0.06 + vec2(-t * 0.05, t * 0.03));
	float warp = vnoise(q * 0.035) * 5.0;
	float rip = sin(dot(q, vec2(0.80, 0.60)) * 0.55 + warp + t * 0.6)
			+ sin(dot(q, vec2(-0.35, 0.94)) * 0.95 + warp * 1.3 - t * 0.5)
			+ sin(dot(q, vec2(0.97, -0.24)) * 1.7 + warp * 0.7 + t * 0.8);
	rip /= 3.0;
	float fine = vnoise(q * 0.5) - 0.5;
	c *= 0.92 + 0.12 * n1 + 0.10 * rip + 0.07 * fine;
	c += vec3(0.012, 0.03, 0.04) * (n2 - 0.5);
	float crest = smoothstep(0.55, 0.95, rip) * (0.5 + 0.5 * vnoise(q * 0.2));
	c += vec3(0.30, 0.42, 0.46) * crest * 0.20 * smoothstep(2.0, 14.0, th);
	// étincelles (soleil bas) : points qui scintillent
	float sp = vnoise(q * 0.9 + vec2(t * 0.6, t * 0.4));
	sp = smoothstep(0.90, 0.985, sp) * vnoise(q * 0.07 + t * 0.1);
	c += vec3(0.9, 0.95, 1.0) * sp * 0.22 * smoothstep(1.5, 12.0, th);
	// écume : liseré blanc qui respire à la côte
	float fw = foam_w * (0.85 + 0.3 * sin(t * 0.8 + n1 * 12.0));
	float foam = smoothstep(fw, fw * 0.25, th) * (0.55 + 0.45 * vnoise(q * 0.35 + t * 0.15));
	foam += smoothstep(fw * 2.6, fw * 1.6, th) * 0.18 * vnoise(q * 0.11 - t * 0.1);
	c = mix(c, vec3(0.96, 0.98, 1.0), clamp(foam, 0.0, 0.92));
	float far_k = smoothstep(-2300.0, -4300.0, wpos.z);
	c = mix(c, vec3(0.07, 0.20, 0.32), far_k * 0.8);
	ALBEDO = c;
	ALPHA = clamp(0.30 + 0.55 * (1.0 - exp(-th * 0.45)) + 0.15 * a2, 0.0, 1.0);
}
