class_name SplashFx
extends Node3D
## Chute : pas de gerbe en particules. L'impact laisse une tache d'écume dans la mer
## elle-même (shaders/ocean.gdshader, `splashes`), qui s'ouvre puis se dissout comme le reste
## de l'écume. `burst(pos, force)` : force 0..1 (petite chute → catapulte à pleine vitesse).

func burst(p: Vector3, force: float, _water_y: float) -> void:
	var rider := get_parent()
	var main = rider.get("main") if rider else null
	if main == null or main.get("ocean") == null:
		return
	main.ocean.add_splash(p.x, p.z, clampf(force, 0.15, 1.0))
