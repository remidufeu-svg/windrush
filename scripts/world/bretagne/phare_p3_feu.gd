extends Node3D
## Feu du phare P3 : fait tourner l'optique et le faisceau (un éclat blanc toutes les 5 s) et
## l'allume selon la hauteur du soleil du jeu (première DirectionalLight3D de la scène).
## Rien à brancher. force_night >= 0 impose l'état (0 éteint, 1 allumé), par exemple en tempête.

const PERIOD := 10.0          ## un tour complet ; deux faisceaux opposés, donc un éclat toutes les 5 s
var force_night := -1.0
var mats: Array[ShaderMaterial] = []   ## matériaux qui lisent l'uniform night
var beams: Array[Node3D] = []          ## cachés de jour
var _sun: DirectionalLight3D
var _wait := 0.0
var _last := -1.0

func _ready() -> void:
	_apply(maxf(force_night, 0.0))

func _process(dt: float) -> void:
	if beams.is_empty():
		return
	rotation.y = fmod(rotation.y + dt * TAU / PERIOD, TAU)
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.25
	var n := force_night
	if n < 0.0:
		if not is_instance_valid(_sun):
			_wait = 2.0
			var l := get_tree().root.find_children("*", "DirectionalLight3D", true, false)
			if l.is_empty():
				return
			_sun = l[0]
			_wait = 0.0
		# basis.z pointe vers le soleil : y = sinus de sa hauteur (allumage entre 6 et -1 degrés)
		var el := rad_to_deg(asin(clampf(_sun.global_transform.basis.z.normalized().y, -1.0, 1.0)))
		n = 1.0 - smoothstep(-1.0, 6.0, el)
	_apply(n)

func _apply(n: float) -> void:
	if absf(n - _last) < 0.004:
		return
	_last = n
	for m in mats:
		m.set_shader_parameter("night", n)
	for b in beams:
		b.visible = n > 0.01
