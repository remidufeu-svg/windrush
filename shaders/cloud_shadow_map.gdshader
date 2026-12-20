shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Carte d'ombres des nuages au sol : pour chaque texel (point du sol dans le rectangle
// map_rect, en m), épaisseur optique du rayon vers le soleil à travers la couche de nuages
// (même champ que le ciel : cloud_field.gdshaderinc). Rouge = occultation 0..1.
// Rendue dans un petit SubViewport par scripts/world/cloud_shadow.gd, lue par
// cloud_shadow.gdshaderinc (mer, terrains, rochers) via des uniforms globaux.

#include "res://shaders/cloud_field.gdshaderinc"

uniform vec4 map_rect = vec4(-1500.0, -1500.0, 3000.0, 3000.0);   // x0, z0, largeur, hauteur (m)
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.5);                       // vers le soleil

void fragment() {
	vec2 g = map_rect.xy + UV * map_rect.zw;
	vec3 ld = normalize(sun_dir);
	float ly = max(ld.y, 0.12);
	vec3 drift = cloud_drift();
	// entrée dans la couche au-dessus du point, puis 6 échantillons jusqu'au sommet
	float lay = max(cloud_top - cloud_base, 0.05);
	float len = lay / ly;                // longueur du rayon dans la couche (km)
	vec3 p0 = vec3(g.x * 0.001, 0.0, g.y * 0.001) + ld * (cloud_base / ly);
	float od = 0.0;
	for (int i = 0; i < 6; i++) {
		float s = (float(i) + 0.5) / 6.0;
		od += cloud_density(p0 + ld * (s * len), drift, i < 2) * (len / 6.0);
	}
	float sh = 1.0 - exp(-od * SIGMA);
	COLOR = vec4(sh, sh, sh, 1.0);
}
