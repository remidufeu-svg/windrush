// Image de la voile (même décor que sail.gdshader) peinte dans un petit SubViewport :
// sert au reflet de la voile dans la mer (ocean.gdshader, rf_tex). Voir SailRig.sail_texture.
shader_type canvas_item;

#include "res://shaders/sail_design.gdshaderinc"

void fragment() {
	COLOR = sail_design(UV);
}
