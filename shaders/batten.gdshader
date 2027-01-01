shader_type spatial;
// Lattes de la voile : couleur de sommet, même déplacement du bas que la toile.

#include "res://shaders/foot_shift.gdshaderinc"

void vertex() {
	VERTEX = foot_shifted(VERTEX);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.45;
	SPECULAR = 0.5;
}
