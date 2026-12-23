extends Node
## Allume le feu du phare P1 selon la hauteur du soleil (et à moitié par gros temps sombre).
## Lit le premier DirectionalLight3D visible de la scène : rien à brancher.

var forced := -1.0      # 0..1 pour imposer le feu (ciné, trailer) ; -1 = automatique
var _sun: DirectionalLight3D
var _k := -1.0
var _wait := 0.0

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	var t := forced
	if t < 0.0:
		if not is_instance_valid(_sun):
			var l := get_tree().root.find_children("*", "DirectionalLight3D", true, false)
			if l.is_empty():
				_wait = 2.0
				return
			_sun = l[0]
		var el := rad_to_deg(asin(clampf(_sun.global_transform.basis.z.y, -1.0, 1.0)))
		t = 1.0 - smoothstep(-1.0, 9.0, el)
		t = maxf(t, 0.45 * (1.0 - smoothstep(0.9, 1.15, _sun.light_energy)))
	var k := t if _k < 0.0 else move_toward(_k, t, 0.08)
	if absf(k - _k) > 0.001:
		_k = k
		load("res://scripts/world/bretagne/phare_p1.gd").set_night(get_parent(), k)
