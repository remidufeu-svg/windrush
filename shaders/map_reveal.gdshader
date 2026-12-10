shader_type canvas_item;
#include "res://shaders/transition.gdshaderinc"

// Carte : balayage d'ouverture en diagonale (bas gauche vers haut droite) avec un liseré lumineux,
// le même que pour les changements d'écran (screen_transition).
uniform float reveal = 1.0;

void fragment() {
	float k = tr_k(SCREEN_UV);
	COLOR.a *= tr_mask(k, reveal);
	COLOR.rgb += TR_GLOW * tr_glow(k, reveal) * 0.7;
}
