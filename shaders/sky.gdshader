shader_type sky;
render_mode use_quarter_res_pass;

// Ciel + nuages volumétriques, qualité normale : nuages calculés au quart de résolution.
#define LOWRES_PASS AT_QUARTER_RES_PASS
#define LOWRES_COLOR QUARTER_RES_COLOR
#include "res://shaders/sky_clouds.gdshaderinc"
