shader_type sky;
render_mode use_half_res_pass;

// Ciel + nuages volumétriques, haute qualité : nuages calculés à mi-résolution.
#define TEXEL_K 0.00225
#define LOWRES_PASS AT_HALF_RES_PASS
#define LOWRES_COLOR HALF_RES_COLOR
#include "res://shaders/sky_clouds.gdshaderinc"
