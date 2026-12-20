// Porz Gwenn : matières partagées par le sol (terrain_porz) et le décor (porz_rock, porz_build).
// Un seul granit (même photo, même teinte, mêmes coordonnées monde) : les rochers, les murs
// de pierre et les affleurements du relief se fondent les uns dans les autres.
// Palette bretonne désaturée : granit rose-gris, lichens gris-jaune, goémon brun-olive.

uniform vec3 granite_col : source_color = vec3(0.56, 0.47, 0.43);
uniform vec3 granite_dark : source_color = vec3(0.29, 0.27, 0.27);
uniform vec3 lichen_col : source_color = vec3(0.64, 0.63, 0.53);
uniform vec3 lichen_or : source_color = vec3(0.58, 0.47, 0.32);
uniform vec3 wet_rock : source_color = vec3(0.16, 0.15, 0.135);
uniform vec3 wrack_col : source_color = vec3(0.13, 0.11, 0.06);
uniform float grade = 0.72;
uniform bool use_granite = false;
uniform sampler2D tex_granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_granite : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float granite_uv = 0.11;
uniform float granite_nk = 2.1;     // intensité du relief (normal map) du granit de près
uniform float granite_tex_k = 1.0;  // contraste de la photo (1 = ancien rendu)
uniform float tex_near = 70.0;    // photo pleine jusqu'ici
uniform float tex_far = 240.0;    // plus aucune photo lue au-delà

float pz_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float pz_vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(pz_hash(i), pz_hash(i + vec2(1.0, 0.0)), f.x), mix(pz_hash(i + vec2(0.0, 1.0)), pz_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float pz_fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * pz_vn(p); p *= 2.03; a *= 0.5; }
	return s;
}
// photo ramenée vers une teinte cible (garde son relief lumineux)
vec3 pz_grade(vec3 tex, vec3 target) {
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	return mix(tex, target * clamp(l / 0.42, 0.45, 1.6), grade);
}
// pondération triplanaire
vec3 pz_bw(vec3 n) {
	vec3 bw = pow(abs(n), vec3(4.0));
	return bw / (bw.x + bw.y + bw.z);
}
vec3 pz_tri(sampler2D t, vec3 p, vec3 bw, float s) {
	return texture(t, p.zy * s).rgb * bw.x + texture(t, p.xz * s).rgb * bw.y + texture(t, p.xy * s).rgb * bw.z;
}
// normale triplanaire (mélange « whiteout ») en espace monde
vec3 pz_tri_n(sampler2D t, vec3 p, vec3 n, vec3 bw, float s, float k) {
	vec3 tx = texture(t, p.zy * s).rgb * 2.0 - 1.0;
	vec3 ty = texture(t, p.xz * s).rgb * 2.0 - 1.0;
	vec3 tz = texture(t, p.xy * s).rgb * 2.0 - 1.0;
	vec3 sg = sign(n);
	tx.x *= sg.x;
	ty.x *= sg.y;
	tz.x *= -sg.z;
	vec3 nx = vec3(tx.xy * k + n.zy, abs(tx.z) * n.x).zyx;
	vec3 ny = vec3(ty.xy * k + n.xz, abs(ty.z) * n.y).xzy;
	vec3 nz = vec3(tz.xy * k + n.xy, abs(tz.z) * n.z);
	return normalize(nx * bw.x + ny * bw.y + nz * bw.z);
}
// part de photo selon la distance (0 au loin : aucune texture lue)
float pz_near(vec3 p, vec3 cam) {
	return 1.0 - smoothstep(tex_near, tex_far, length(cam - p));
}

// Granit au point p (monde), normale n (monde). Sorties : normale perturbée, rugosité.
// Lichens sur les faces tournées vers le ciel au-dessus des embruns, pied mouillé sombre,
// goémon sous la laisse de pleine mer.
vec3 pz_granite(vec3 p, vec3 n, float near, float tint, out vec3 nout, out float rough, out float cav) {
	float big = pz_fbm(p.xz * 0.035 + p.y * 0.05);
	vec3 col = mix(granite_dark, granite_col, smoothstep(0.25, 0.75, big)) * (0.92 + 0.16 * tint);
	// grain (feldspath rose, quartz) même sans photo
	float grain = pz_vn(p.xz * 3.1 + p.y * 2.7) * 0.5 + pz_vn(p.zy * 3.3) * 0.5;
	col *= 0.9 + 0.2 * grain;
	nout = n;
	cav = 1.0;
	float rvar = 0.0;
	if (use_granite && near > 0.0) {
		vec3 bw = pz_bw(n);
		vec3 tr = pz_tri(tex_granite, p, bw, granite_uv);
		float tl = dot(tr, vec3(0.299, 0.587, 0.114));
		col = mix(col, col * clamp(tl / 0.36, 0.5 / granite_tex_k, 1.5 * granite_tex_k), near * grade);
		// creux de la photo = plus sombres (occlusion) ; grains clairs plus lisses, creux plus rugueux
		cav = mix(1.0, mix(0.55, 1.0, smoothstep(0.12, 0.5, tl)), near);
		rvar = (0.42 - tl) * 0.55 * near;
		nout = normalize(mix(n, pz_tri_n(nrm_granite, p, n, bw, granite_uv, granite_nk), near));
	}
	// lichens : taches gris-jaune et quelques orangées, sur le dessus, hors embruns
	float up = smoothstep(0.35, 0.8, n.y);
	float dry = smoothstep(1.8, 4.5, p.y);
	float lk = smoothstep(0.55, 0.7, pz_vn(p.xz * 0.9 + p.y * 0.3) * 0.6 + pz_vn(p.xz * 4.0) * 0.4);
	float lo = smoothstep(0.72, 0.8, pz_vn(p.xz * 1.7 + 11.0));
	col = mix(col, lichen_col * (0.9 + 0.2 * grain), lk * up * dry * 0.75);
	col = mix(col, lichen_or, lo * up * dry * 0.45);
	// pied mouillé et goémon
	float wet = 1.0 - smoothstep(0.1, 1.6, p.y + (big - 0.5) * 0.8);
	// ceinture de goémon (fucus, pelvétie) : bande brun-noir à la laisse, bord haut déchiqueté,
	// puis lichen noir (Verrucaria) juste au-dessus
	float edge = (pz_vn(p.xz * 0.6) - 0.5) * 0.7 + (pz_vn(p.xz * 3.7 + p.y) - 0.5) * 0.35;
	float wrack = 1.0 - smoothstep(0.55, 0.95, p.y + edge);
	float verr = smoothstep(0.75, 1.05, p.y + edge) * (1.0 - smoothstep(1.5, 2.3, p.y + edge * 1.6));
	col = mix(col, col * 0.45 + wet_rock * 0.4, wet * 0.85);
	col = mix(col, vec3(0.06, 0.06, 0.055), verr * 0.6);
	col = mix(col, wrack_col * (0.7 + 0.6 * grain), wrack * 0.92);
	wet = max(wet, wrack);
	rough = clamp(mix(0.88 + rvar, 0.32, wet), 0.3, 1.0);
	return col;
}
