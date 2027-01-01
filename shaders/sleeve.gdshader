shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Fourreau de voile (23 déc.) : tissu tissé + coutures plates surpiquées + renforts + usure.
// UV  = (distance au milieu avant en m le long de la section, hauteur y en m)
// UV2 = (distance totale milieu avant -> bord de fuite en m, hauteur au-dessus du pied en m)
// Tout est calculé en mètres depuis l'UV (pas de triplanar, pas de texture) : le relief est une
// hauteur analytique dont on tire le gradient, perturbé sur la normale lissée du maillage.
// Les détails fins s'effacent avec fwidth (pas de scintillement au loin).

uniform vec4 albedo : source_color = vec4(0.03, 0.032, 0.04, 1.0);
uniform float head_len = 4.0;      // hauteur de la tête au-dessus du pied (m)
uniform float boom_v = 1.27;       // hauteur du wishbone au-dessus du pied (m)
uniform float weave_p = 0.0016;    // période du tissage (m)
uniform float relief = 1.0;
uniform float wear_k = 1.0;
uniform float thread_tint = 1.0;   // contraste des fils de couture


float h21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

// ligne fine de largeur w autour de d = 0 (profil lisse), effacée quand elle passe sous le pixel
float line(float d, float w, float aa) {
	float k = 1.0 - smoothstep(0.0, 1.0, clamp(aa / w * 0.5, 0.0, 1.0));
	return exp(-pow(d / w, 2.0)) * k;
}

// points de couture le long de la couture : tirets de 1,8 mm tous les 2,8 mm
float dashes(float t, float aa) {
	float f = abs(fract(t / 0.0028) - 0.5) * 2.0;     // 0 au centre du point, 1 entre deux points
	float k = 1.0 - smoothstep(0.0012, 0.0040, aa);
	return mix(0.5, 1.0 - smoothstep(0.55, 0.75, f), k);
}

// Hauteur (m) : tissage + coutures. out_st : intensité des fils de couture, out_hole : trou d'aiguille.
float height(vec2 uv, vec2 uv2, float aa, out float st, out float hole, out float band) {
	float u = uv.x;
	float v = uv2.y;
	float um = uv2.x;
	float du_t = um - u;                              // distance au bord de fuite
	st = 0.0;
	hole = 0.0;
	band = 0.0;
	float h = 0.0;

	// --- tissage toile : fils de chaîne le long de v, de trame le long de u (ripstop tous les 8 fils)
	float p = weave_p;
	float foot = 1.0 - smoothstep(0.09, 0.11, v);      // renfort de pied plus épais
	p *= mix(1.0, 1.5, foot);
	vec2 g = vec2(u, v) / p;
	vec2 cell = floor(g);
	vec2 fr = fract(g);
	float a = pow(sin(3.14159 * fr.x), 0.7);
	float b = pow(sin(3.14159 * fr.y), 0.7);
	float over = mod(cell.x + cell.y, 2.0);
	float wv = mix(a, b, over);
	float rip = max(step(7.0, mod(cell.x, 8.0)), step(7.0, mod(cell.y, 8.0)));
	float wfade = 1.0 - smoothstep(0.16, 0.5, aa / p);
	h += (wv * (0.00011 + 0.00006 * rip)) * wfade;

	// --- couture plate avant (milieu) : bande de 18 mm, deux surpiqûres
	float d0 = u;
	float b0 = 1.0 - smoothstep(0.0085, 0.0110, d0);
	h += b0 * 0.0007;
	float s0 = line(d0 - 0.0062, 0.0004, aa);
	// --- couture bord de fuite : biais de 24 mm, deux surpiqûres + ourlet
	float b1 = 1.0 - smoothstep(0.011, 0.014, du_t);
	h += b1 * 0.0009;
	float s1 = line(du_t - 0.0085, 0.0004, aa) + 0.7 * line(du_t - 0.0045, 0.0004, aa);
	float sline = (s0 + s1);
	st += sline * dashes(v, aa);
	hole += sline * (1.0 - dashes(v, aa)) ;
	band += max(b0, b1);

	// --- coutures de panneaux en travers tous les 1,05 m (bande 14 mm, surpiqûre double)
	float pv = v - 0.55;
	float pk = floor(pv / 1.05 + 0.5);
	float dp = pv - pk * 1.05;
	float pm = step(0.3, v) * (1.0 - step(head_len - 0.3, v));
	float b2 = (1.0 - smoothstep(0.006, 0.009, abs(dp))) * pm;
	h += b2 * 0.0006;
	float s2 = (line(abs(dp) - 0.0045, 0.0004, aa)) * pm;
	st += s2 * dashes(u, aa);
	hole += s2 * (1.0 - dashes(u, aa));
	band += b2;

	// --- renfort de pied : triple couture en haut du renfort, ourlet bas
	float s3 = line(v - 0.105, 0.0004, aa) + line(v - 0.113, 0.0004, aa) + line(v - 0.121, 0.0004, aa)
			+ line(v - 0.012, 0.0004, aa);
	h += (1.0 - smoothstep(0.108, 0.122, v)) * 0.0004 + smoothstep(0.0, 0.01, v) * 0.0;
	st += s3 * dashes(u, aa);
	hole += s3 * (1.0 - dashes(u, aa));

	// --- renfort de tête : bande de 12 cm, couture double au bord
	float vt = head_len - v;
	float s4 = line(vt - 0.12, 0.0004, aa) + line(vt - 0.128, 0.0004, aa);
	h += (1.0 - smoothstep(0.118, 0.13, vt)) * 0.0004;
	st += s4 * dashes(u, aa);
	hole += s4 * (1.0 - dashes(u, aa));

	// --- plis souples du fourreau sur le mât : plus marqués en bas (gaine plus large), rien de dur
	float fold = vn(vec2(u * 38.0, v * 3.2)) - 0.5;
	float lowk = 1.0 - smoothstep(0.0, 1.6, v);
	h += fold * (0.0010 + 0.0014 * lowk);
	return h;
}

#include "res://shaders/foot_shift.gdshaderinc"

void vertex() {
	VERTEX = foot_shifted(VERTEX);
}

void fragment() {
	vec2 uv = UV;
	vec2 uv2 = UV2;
	float aa = max(max(fwidth(uv.x), fwidth(uv.y)), 1e-6);

	float st, hole, band;
	float h0 = height(uv, uv2, aa, st, hole, band);
	float e = max(0.00035, aa * 0.7);
	float s_, ho_, ba_;
	float hu = height(uv + vec2(e, 0.0), uv2 + vec2(0.0, 0.0), aa, s_, ho_, ba_);
	float hv = height(uv + vec2(0.0, e), uv2 + vec2(0.0, e), aa, s_, ho_, ba_);
	float gu = (hu - h0) / e;
	float gv = (hv - h0) / e;

	// repère tangent par dérivées d'écran (u, v croissants), normale lissée conservée
	vec3 N = normalize(NORMAL);
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, N);
	vec3 dp1perp = cross(N, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
	float il = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-20));
	T *= il;
	B *= il;
	float tl = length(T);
	float bl = length(B);
	vec3 Tn = tl > 0.0 ? T / tl : vec3(0.0);
	vec3 Bn = bl > 0.0 ? B / bl : vec3(0.0);
	float rk = clamp(relief, 0.0, 2.0);
	vec3 Np = normalize(N - rk * (clamp(gu, -2.0, 2.0) * Tn + clamp(gv, -2.0, 2.0) * Bn));
	NORMAL = Np;

	// --- teinte : marbrure large, variation fil à fil, salissure au pied, usure autour du wishbone
	float v = uv2.y;
	float lowmot = vn(vec2(uv.x * 14.0, v * 2.2)) * 0.6 + vn(vec2(uv.x * 40.0, v * 9.0)) * 0.4;
	float thr = h21(floor(vec2(uv.x, v) / weave_p)) - 0.5;
	float wfade = 1.0 - smoothstep(0.16, 0.5, aa / weave_p);
	float dirt = 1.0 - smoothstep(0.0, 0.7, v);
	float bw = exp(-pow((v - boom_v) / 0.16, 2.0));
	float scuff = smoothstep(0.6, 0.85, vn(vec2(uv.x * 420.0, v * 90.0))) * smoothstep(0.45, 0.7, vn(vec2(uv.x * 9.0, v * 4.0)));
	float wear = clamp((bw * 0.8 + dirt * 0.5 + (1.0 - smoothstep(head_len - 0.8, head_len, v)) * 0.0) * scuff, 0.0, 1.0) * wear_k;
	float sun = smoothstep(head_len * 0.5, head_len, v) * 0.5;    // pâlit un peu vers la tête

	vec3 col = albedo.rgb;
	col *= 1.0 + 0.16 * (lowmot - 0.5) + 0.05 * thr * wfade;
	col = mix(col, col * 0.8 + vec3(0.012, 0.011, 0.010), dirt * 0.35);
	col = mix(col, col * 1.7 + vec3(0.02), wear * 0.3);
	col = mix(col, col * 1.25 + vec3(0.012, 0.012, 0.014), sun * 0.45);
	// bandes de couture : un peu plus lisses, légèrement plus claires (tissu doublé)
	col *= 1.0 + 0.18 * band;
	// fils de couture : gris clair mat ; trous d'aiguille : sombres
	vec3 thread = max(col * 2.0, vec3(0.07)) * thread_tint + vec3(0.015);
	col = mix(col, thread, clamp(st, 0.0, 1.0) * 0.9);
	col *= 1.0 - 0.7 * clamp(hole, 0.0, 1.0);
	ALBEDO = col;

	float rough = 0.52 + 0.08 * (1.0 - band) + 0.22 * wear + 0.08 * (lowmot - 0.5);
	rough = mix(rough, 0.82, clamp(st, 0.0, 1.0));
	ROUGHNESS = clamp(rough, 0.3, 0.95);
	SPECULAR = 0.55;
	RIM = 0.25;
	RIM_TINT = 0.5;
	BACKLIGHT = vec3(0.5, 0.45, 0.4);
}
