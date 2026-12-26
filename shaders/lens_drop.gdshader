shader_type canvas_item;
render_mode blend_mix, unshaded;

// Une goutte d'eau de la carte d'eau (scripts/world/lens_rain.gd), dessinée dans un carré :
//   R, G = pente de la surface (0,5 = à plat), B = épaisseur, A = présence.
// La présence décroît en douceur jusqu'au bord : deux gouttes voisines s'additionnent et le seuil
// posé dans post.gdshader les fait se rejoindre, comme de l'eau.
// COLOR.r = graine de la forme, COLOR.g = affaissement (grosses gouttes), COLOR.a = opacité.

varying vec4 v_par;

void vertex() {
	v_par = COLOR;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float s = v_par.r * 40.0;
	// l'eau pèse : le bas est plus large que le haut
	p.x *= 1.0 - 0.28 * v_par.g * p.y;
	float a = atan(p.y, p.x);
	// contour irrégulier : jamais un rond parfait
	float rad = 0.84 + 0.075 * sin(a * 2.0 + s) + 0.05 * sin(a * 3.0 + s * 1.7) + 0.025 * sin(a * 5.0 + s * 2.3);
	float q = length(p) / rad;
	float h = sqrt(max(1.0 - q * q, 0.0));
	float al = smoothstep(1.0, 0.55, q) * v_par.a;
	COLOR = vec4(clamp(p / rad, vec2(-1.0), vec2(1.0)) * 0.5 + 0.5, h, al);
}
