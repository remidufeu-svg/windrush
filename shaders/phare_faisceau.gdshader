shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Pinceaux d'un phare, vus par la lumière que l'air (embruns, brume, pluie) renvoie vers l'oeil.
// Une bande par pinceau, toujours tournée vers la caméra : UV.x = distance 0..1, UV.y = -1..1 en travers,
// UV2.x = angle du pinceau sur l'optique. Plus clair quand le pinceau vient vers la caméra que quand il s'en va.
uniform float angle = 0.0;        // rotation de l'optique (rad)
uniform float nuit = 0.0;         // 0 plein jour (invisible), 1 nuit
uniform float brume = 0.2;        // part d'eau dans l'air 0..1
uniform float portee = 2400.0;    // visibilité (m)
uniform float longueur = 900.0;
uniform vec3 teinte : source_color = vec3(1.0, 0.92, 0.76);
varying float force;
varying vec2 travers;             // (écart à l'axe, demi-largeur) : divisés au pixel, sinon le bord zigzague
varying float dist_oeil;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float a = angle + UV2.x;
	vec3 ax = vec3(sin(a), 0.0, cos(a));
	float d = 1.0 + UV.x * UV.x * longueur;
	vec3 p = c + ax * d;
	vec3 to = CAMERA_POSITION_WORLD - p;
	dist_oeil = length(to);
	to /= max(dist_oeil, 0.01);
	vec3 cr = cross(ax, to);
	float st = max(length(cr), 0.02);
	float w = 0.7 + d * 0.02;
	p += cr / st * UV.y * w * 2.6;
	// diffusion vers l'avant (Henyey-Greenstein), dilution du pinceau, épaisseur traversée, extinction
	float g = 0.35;   // peu marquée : les deux pinceaux opposés se lisent en même temps
	float hg = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * dot(ax, to), 1.5);
	force = 1.7 * min(hg, 5.0) / max(st, 0.18) * pow(w, -0.5);
	force *= exp(-1.3 * (d + dist_oeil * 0.6) / portee) * (1.0 - UV.x * UV.x);
	// presque dans l'axe : on voit l'éclat, pas une colonne de brume
	force *= smoothstep(4.0, 40.0, dist_oeil) * mix(0.05, 1.0, smoothstep(0.08, 0.7, st));
	travers = vec2(UV.y * w, w);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}
void fragment() {
	// coeur net et voile large autour
	float bord = travers.x / travers.y;
	float b2 = bord * bord;
	float t = (exp(-b2 * 20.0) + 0.3 * exp(-b2 * 4.5)) * (1.0 - smoothstep(0.7, 1.0, abs(bord)));
	ALBEDO = teinte * nuit * force * t * mix(0.3, 0.6, brume);
}
