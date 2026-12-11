class_name Wake
extends Node3D
## Sillage dessiné par la mer elle-même (shaders/ocean.gdshader, `wake_pts`) : deux traînées
## qui partent des rails, de part et d'autre de l'arrière de la planche, et s'écartent en V.
## Chacune soulève un petit bourrelet d'eau (avec un léger creux au milieu) et porte de
## l'écume qui se dissout en vieillissant. Ici on ne fait que mémoriser la trace.

const N := 24          # points envoyés au shader (le plus récent en premier)
const SPACING := 1.8   # 24 points -> ~40 m de traînée
const LIFE := 9.0

var pts: Array = []    # [Vector2 pos, age, force]
var _last := Vector2(INF, INF)
var _tw := 0.0
var _gw := 1.0
var _gap := false      # vol ou arrêt depuis le dernier point : la trace reprend au point de réception

func clear() -> void:
	pts.clear()
	_last = Vector2(INF, INF)
	_gap = false
	_send()

func track(p: Vector3, back: Vector3, speed: float, active: bool, dt: float) -> void:
	for e in pts:
		e[1] += dt
	while pts.size() > 0 and pts[0][1] > LIFE:
		pts.pop_front()
	# point de départ sous la carène (milieu arrière) : le V sort déjà formé de la poupe,
	# collé aux rails, au lieu de naître un mètre derrière
	var tail := Vector2(p.x + back.x * 0.35, p.z + back.z * 0.35)
	# lancé à fond le sillage creuse et blanchit plus (jusqu'à x1,5 vers 30 nœuds)
	var force := clampf((speed - 0.5) / 6.0, 0.0, 1.0) * (1.0 + 0.5 * smoothstep(8.0, 16.0, speed))
	if not active:
		_gap = true
	if active and force > 0.0 and tail.distance_to(_last) > SPACING:
		_tw += SPACING
		# intensité qui varie un peu au rythme des chocs sur le clapot
		var g := 0.5 + 0.5 * sin(_tw * 0.37) * sin(_tw * 0.11 + 1.0)
		_gw = lerpf(_gw, 0.65 + 0.35 * g, 0.5)
		# force négative = pas de trace entre ce point et le précédent (saut, chute) :
		# le sillage s'arrête au décollage et repart exactement là où la planche se repose
		var f := force * _gw
		if pts.size() > 0 and (_gap or tail.distance_to(_last) > SPACING * 3.0):
			f = -maxf(f, 0.01)
		_gap = false
		pts.append([tail, 0.0, f])
		_last = tail
		while pts.size() > N:
			pts.pop_front()
	# le point de tête suit la planche en continu (pas de saut tous les mètres)
	_send(tail if active else Vector2(INF, INF), force)

func _send(head := Vector2(INF, INF), head_force := 0.0) -> void:
	var main = get_parent().get("main") if get_parent() else null
	if main == null or main.get("ocean") == null:
		return
	var arr := PackedVector4Array()
	if visible:
		if head.x < INF and pts.size() > 0:
			arr.append(Vector4(head.x, head.y, 0.0, head_force))
		for i in range(pts.size() - 1, -1, -1):
			var e = pts[i]
			arr.append(Vector4(e[0].x, e[0].y, e[1], e[2]))
			if arr.size() >= N:
				break
	main.ocean.set_wake(arr)
