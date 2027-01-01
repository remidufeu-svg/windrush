// Vague de surf du mode trailer (scripts/world/surf_wave.gd). Inclus dans ocean.gdshader seulement quand VAGUE_SURF
// est défini : la mer normale ne paie rien. La forme (vs_h) est IDENTIQUE à SurfWave.height : toute retouche se fait des
// deux côtés. La lèvre et le bouillon sont dessinés en plus ; la planche ne les connaît pas.
// Repère d'une crête : x = m devant elle (sens de la marche), q = m après le point de cassure le long de la crête
// (< 0 : épaule encore lisse, 0 : la lèvre part, > 0 : cassée).
uniform float vs_H = 4.0;                 // hauteur (m)
uniform vec2 vs_o = vec2(0.0);            // point de cassure de la vague 0 à l'instant vs_p.w
uniform vec2 vs_d = vec2(0.0, 1.0);       // sens de la marche
uniform vec2 vs_s = vec2(1.0, 0.0);       // sens où elle déroule
uniform vec4 vs_p = vec4(8.0, 8.0, 85.0, 0.0);   // vitesse, vitesse de déroulement, écart entre deux vagues, instant
instance uniform float vs_n = 0.0;        // maillage fin : numéro de sa vague
const vec4 VS_BOX = vec4(-85.0, 75.0, -15.0, 17.0);   // maillage fin : q min, q max, x min, x max
const float VS_LAND = 10.0;               // m de déroulement entre le départ de la lèvre et sa chute

#ifdef VAGUE_SURF
varying vec3 v_ln;      // normale de la lèvre
varying vec3 v_lp;      // lèvre : place dans la nappe (0 racine dessous, 0,5 bout, 1 racine dessus), q, 1 = lèvre
#endif

float vs_off(float q, float a, float n) {
	float sh = min(q, 0.0) / 55.0;
	return -6.0 * (1.0 - exp(-sh * sh)) + 0.9 * sin(a * 0.041 + n * 2.1) + 0.35 * sin(a * 0.103 + n * 4.3);
}
// x, q, numéro de crête, a
vec4 vs_loc(vec2 w) {
	vec2 r = w - vs_o;
	float a = dot(r, vs_s);
	float ct = vs_p.x * (time_s - vs_p.w);
	float f = dot(r, vs_d) - ct;
	float n = floor(f / vs_p.z + 0.5);
	float q = (ct + n * vs_p.z) * vs_p.y / vs_p.x - a;
	return vec4(f - n * vs_p.z - vs_off(q, a, n), q, n, a);
}
// hauteur de la crête au point q
float vs_amp(float q, float n, float a) {
	float k = n > 0.5 ? 0.0 : (n > -0.5 ? 1.0 : 0.86);
	float s = smoothstep(-130.0, -8.0, q);
	return vs_H * k * s * (1.0 + 0.05 * sin(a * 0.083 + n * 1.7) + 0.03 * sin(a * 0.21 + n * 3.1)) * (1.0 - 0.5 * smoothstep(7.0, 42.0, q)) * (1.0 - smoothstep(60.0, 190.0, q));
}
float vs_steep(float q) {
	return smoothstep(-34.0, 1.0, q) * (1.0 - 0.45 * smoothstep(12.0, 30.0, q));
}
float vs_shape(float x, float q, float A) {
	float st = vs_steep(q);
	float e = mix(3.0, 0.3, st);
	float ax = sqrt(x * x + e * e) - e;
	if (x < 0.0) {
		float b = ax / mix(13.0, 10.0, st);
		return A * exp(-b * sqrt(b + 0.05) * 1.1);
	}
	float s = ax / 9.0;
	float c = ax / 2.55;
	float t = (x - 7.0) / 4.5;
	float bo = (x - 2.0) / 2.6;
	return A * (mix(exp(-s * s), exp(-c), st) - 0.13 * st * exp(-t * t) + 0.16 * smoothstep(7.0, 16.0, q) * exp(-bo * bo));
}
float vs_h(vec2 w) {
	vec4 l = vs_loc(w);
	return vs_shape(l.x, l.y, vs_amp(l.y, l.z, l.w));
}
// part gardée du clapot et de la houle : le vent de terre lisse la face
float vs_calm(vec2 w) {
	vec4 l = vs_loc(w);
	return 1.0 - 0.6 * smoothstep(-14.0, -3.0, l.x) * (1.0 - smoothstep(14.0, 32.0, l.x)) * smoothstep(-120.0, -60.0, l.y);
}

#ifdef VAGUE_SURF
// Lèvre : nappe lancée de la crête. L'eau part à l'horizontale et tombe ; elle dessine donc une parabole.
// v : 0 racine (dessous), 0,5 bout, 1 racine (dessus). Rend (m devant la crête, hauteur sur l'eau au repos).
vec2 vs_lip(float v, float q, float A, float n, float a) {
	float u = 1.0 - abs(v * 2.0 - 1.0);                 // 0 à la racine, 1 au bout
	float torn = tsm(vec2(a * 0.11 + n * 0.3, time_s * 0.05), 0.11, 1.0) * 0.6 + tsm(vec2(a * 0.43, time_s * 0.13 + n * 0.17), 0.43, 1.0) * 0.4;
	float go = clamp((q + (torn - 0.5) * 3.0) / VS_LAND, 0.0, 1.35);
	float tf = sqrt(2.0 * A / 9.81);                    // durée de la chute
	float ta = go * tf * u;                            // âge de l'eau de ce point
	float vx = 3.1 * sqrt(A / 4.0);
	vec2 o = vec2(vx * ta, A + 0.55 * ta - 4.905 * ta * ta);
	float th = (0.08 + 0.34 * (1.0 - u)) * smoothstep(0.0, 1.0, go) * step(0.5, v) * smoothstep(0.0, 0.25, 1.0 - u + 0.02);
	o += th * normalize(vec2(4.905 * ta * 0.8 + 0.2, vx));
	// le dessus rejoint le dos de la crête
	o.x -= smoothstep(0.5, 1.0, v) * (1.0 - u) * 0.9;
	// elle ne passe pas sous l'eau
	float w = vs_shape(o.x, q, A);
	o.y = max(o.y, w - 0.12 + 0.1 * step(0.5, v));
	return o;
}
// Bouillon après la cassure : épaisseur (m). x, q, a comme plus haut
float vs_boil(float x, float q, float a, float n, float fw) {
	float on = smoothstep(VS_LAND - 1.5, VS_LAND + 7.0, q) * (1.0 - smoothstep(60.0, 150.0, q));
	if (on <= 0.0 || x > 9.0 || x < -12.0) return 0.0;
	// paquets ronds qui roulent vers l'avant (choux-fleurs) : des bosses, jamais des pointes
	vec2 g = vec2(a, x - time_s * 2.2 + n * 7.0);
	float l0 = tsm(g * 0.045 + 0.2, 0.045, fw);
	float l1 = tsm(g.yx * 0.085 + n * 0.3, 0.085, fw) * 2.0 - 1.0;
	l1 = 1.0 - min(l1 * l1 * 1.6, 1.0);
	float l2 = tsm(g * 0.21 + 0.6, 0.21, fw) * 2.0 - 1.0;
	l2 = 1.0 - min(l2 * l2 * 1.6, 1.0);
	float foot = mix(3.0, 5.6, smoothstep(VS_LAND, VS_LAND + 16.0, q)) + (l0 - 0.5) * 6.0 + (l1 - 0.5) * 1.2;
	float f = clamp((foot - x) / 2.4, 0.0, 1.0);
	float back = exp(-max(foot - 3.4 - x, 0.0) / 3.2);
	float splash = exp(-pow((q - VS_LAND - 5.0) / 6.0, 2.0));      // l'eau rebondit là où la lèvre s'écrase
	return on * sqrt(f * (2.0 - f)) * back * (0.45 + 0.6 * l1 + 0.25 * l2) * (0.75 + 0.6 * splash) * vs_H / 4.0;
}
#endif
