class_name Wake
extends Node3D
## Sillage dessiné par la mer elle-même (shaders/ocean.gdshader, `wake_pts`) : deux traînées
## qui partent des rails, de part et d'autre de l'arrière de la planche, et s'écartent en V.
## Chacune soulève un petit bourrelet d'eau (avec un léger creux au milieu) et porte de
## l'écume qui se dissout en vieillissant. Ici on ne fait que mémoriser la trace.

const Trails := preload("res://scripts/world/rider_trails.gd")
const N := 24          # points envoyés au shader (le plus récent en premier)
const SPACING := 1.8   # 24 points -> ~40 m de traînée
const LIFE := 3.8      # 22 déc. (remi) : sillage plus court (avant 9 s)
const LIFE_FOIL := 1.5  # trace fine du foil en vol : très courte

var pts: Array = []    # [Vector2 pos MONDE, age, force, distance parcourue s, foil en vol 0/1]
var _last := Vector2(INF, INF)
var _kf := 0           # 1 : le foil vole (trace fine, sans relief) ; codé +10 dans la force envoyée
var _gap := false      # vol ou arrêt depuis le dernier point : la trace reprend au point de réception
var _axis := Vector2.ZERO   # axe de la planche vers l'arrière (début du sillage dans l'axe)
var _speed := 0.0
const AXIS_LEN := 1.2  # longueur du début du sillage tenu dans l'axe de la planche (m)
var _head := Vector2(INF, INF)   # départ (monde) : point de contact carène / eau
var _head_l := Vector2(INF, INF) # même point lissé, en repère de la coque (x, z)
const CT_N := 9         # points testés le long de la carène (nez -> poupe)
const CT_RAIL := 0.3    # demi-largeur testée (rails) pour suivre le roulis
var _r0 := 0.13         # rayon du disque de départ : demi-largeur de la poupe, là où l'eau décolle
var _tail_w := 0.13     # demi-largeur de la poupe (en foil volant, le départ se réduit à un point)
const START_IN := 0.3   # le départ est glissé sous la poupe (m) : l'écume sort de la planche, sans vide
var _len := Gear.LENGTH
var _dim_key := ""
var _hw := 0.31          # demi-largeur de la planche
var _pp := Vector2(INF, INF)    # position précédente (vitesse réelle -> angle de dérapage)
var _vdir := Vector2.ZERO       # direction de déplacement lissée
var _r0_s := 0.13               # rayon de départ lissé (surface mouillée projetée en travers de la route)

## Dimensions de la planche du planchiste (modèle + volume) : longueur et disque de départ.
func _board_dims() -> void:
	var par := get_parent()
	if par == null:
		return
	var model = par.get("_shape_model")
	var vol = par.get("board_vol")
	if model == null or vol == null:
		return
	var key := "%s|%s" % [model, vol]
	if key == _dim_key:
		return
	_dim_key = key
	var d: Dictionary = Gear._dims(String(model), float(vol))
	_len = float(d.get("len", Gear.LENGTH))
	_hw = float(d.get("hw", 0.31))
	_tail_w = float(d.get("tw", 0.13))
	_r0 = _tail_w

## Zone mouillée de la carène : la mer est prise comme le plan tangent au point de la planche
## (hauteur + pente déjà calculées par windsurfer.gd : aucun échantillonnage de vagues en plus).
## Renvoie le bord ARRIÈRE de la zone mouillée (là où l'eau quitte la planche), décalé vers le
## rail enfoncé. Repère de la coque (x, z) ; INF si rien n'est calculable.
func _contact(ht: Transform3D) -> Vector2:
	var par := get_parent()
	if par == null:
		return Vector2(INF, INF)
	var ws = par.get("_last_ws")
	var ppos = par.get("pos")
	if not (ws is Vector4) or not (ppos is Vector3):
		return Vector2(INF, INF)
	var w4: Vector4 = ws
	var o: Vector3 = ppos
	var deep := -0.15        # repli : rang le plus enfoncé (planche qui frôle l'eau)
	var deep_c := Vector2(INF, INF)
	for i in CT_N:
		# de la poupe vers le nez : le sillage naît là où l'eau QUITTE la carène (le dernier rang
		# mouillé vers l'arrière), pas au milieu de la planche sous la voile (remi, 13 déc. 22h40)
		var z := Gear.TAIL_Z - 0.04 - _len * (float(i) / float(CT_N - 1)) * 0.92
		var sum := Vector3.ZERO
		var wsum := 0.0
		for x in [-CT_RAIL, 0.0, CT_RAIL]:
			var q: Vector3 = ht * Vector3(x, 0.0, z)
			var sea := w4.x + w4.y * (q.x - o.x) + w4.z * (q.z - o.z)
			var d := sea - q.y   # > 0 : sous l'eau
			if d > deep:
				deep = d
				deep_c = Vector2(x * 0.5, z)
			if d > -0.015:
				var w := clampf((d + 0.015) / 0.05, 0.05, 1.0)
				sum += Vector3(x, 0.0, z) * w
				wsum += w
		if wsum > 0.0:
			var c := sum / wsum
			# décalage vers le rail enfoncé, mais le départ reste sous la carène
			return Vector2(c.x * 0.5, c.z)
	return deep_c

func clear() -> void:
	pts.clear()
	_last = Vector2(INF, INF)
	_head = Vector2(INF, INF)
	_head_l = Vector2(INF, INF)
	_gap = false
	_send()

func track(p: Vector3, back: Vector3, speed: float, active: bool, dt: float) -> void:
	_board_dims()
	for e in pts:
		e[1] += dt
	while pts.size() > 0 and pts[0][1] > (LIFE_FOIL if pts[0][4] == 1 else LIFE):
		pts.pop_front()
	# départ du sillage = là où la carène touche l'eau À L'INSTANT T (13 déc. soir, remi) :
	# avant, un point fixe aux 2/3 de la planche, qui se décalait avec les vagues et le tangage.
	# Planche : poupe à z = TAIL_Z, nez à TAIL_Z - LENGTH (repère de la coque, +z vers l'arrière).
	var hz := Gear.TAIL_Z - Gear.LENGTH / 3.0
	var tail := Vector2(p.x + back.x * hz, p.z + back.z * hz)
	var hull = get_parent().get("hull") if get_parent() else null
	if hull is Node3D and hull.is_inside_tree():
		var ht: Transform3D = hull.global_transform
		var bz := Vector3(ht.basis.z.x, 0.0, ht.basis.z.z)
		if bz.length_squared() > 0.01:
			back = bz.normalized()
		var c := _contact(ht)
		if not (active and c.x < INF):
			c = Vector2(0.0, Gear.TAIL_Z - START_IN)   # planche hors de l'eau : repli sur la poupe
		# foil en vol (remi 14 déc.) : la coque est hors de l'eau, le sillage part d'un POINT,
		# là où le mât du foil coupe la surface (pas du disque de la carène)
		var ff := 0.0
		if bool(get_parent().get("foil")):
			ff = clampf(float(get_parent().get("foil_fly")), 0.0, 1.0)
		_kf = 1 if ff > 0.5 else 0
		if ff > 0.0:
			var mz := Gear.WFOIL_Z if str(get_parent().get("_shape_model")) == "wingfoil" else Gear.FOIL_Z
			c = c.lerp(Vector2(0.0, mz), ff)
		# surface mouillée projetée en travers de la route : en dérapage (planche pas dans l'axe de
		# la trajectoire) la trace s'élargit (largeur x cos + longueur mouillée x sin)
		var v2 := Vector2(p.x, p.z)
		if _pp.x < INF and dt > 0.0001:
			var vv := (v2 - _pp) / dt
			if vv.length() > 1.5:
				_vdir = _vdir.lerp(vv.normalized(), clampf(dt * 6.0, 0.0, 1.0)) if _vdir != Vector2.ZERO else vv.normalized()
		_pp = v2
		var ax2 := Vector2(back.x, back.z)
		var sn := 0.0
		if _vdir != Vector2.ZERO and ax2.length_squared() > 0.01:
			sn = clampf(absf(ax2.normalized().cross(_vdir.normalized())), 0.0, 1.0)
		var lw := lerpf(_len * 0.8, _len * 0.4, smoothstep(3.0, 8.0, speed))
		# 26 déc. (remi : départ trop large) : largeur de la poupe, plus un peu en dérapage, jamais plus
		# que la planche (avant : 80 % de la planche, soit plus du double de la poupe)
		var r0t := minf(_tail_w + 0.3 * lw * sn, maxf(_hw, _tail_w))
		_r0_s = lerpf(_r0_s, r0t, clampf(dt * 5.0, 0.0, 1.0))
		_r0 = lerpf(_r0_s, 0.0, ff)
		# lissage court en repère de la coque (suit la planche sans retard, filtre le clapot)
		# 19 déc. (remi) : le départ n'avance/recule plus. Au planing la carène est mouillée jusqu'au
		# tableau : le bord arrière suit la poupe (le contact par rangs sautait d'un rang à l'autre).
		# Lissage plus lent en repère de la coque + vitesse de déplacement limitée (1,2 m/s).
		var plan := smoothstep(4.0, 9.0, speed)
		c.y = lerpf(c.y, Gear.TAIL_Z - START_IN, 0.75 * plan)
		if _head_l.x == INF:
			_head_l = c
		else:
			var kk := clampf(dt * 4.0, 0.0, 1.0)
			var nx := lerpf(_head_l.x, c.x, kk)
			var nz := lerpf(_head_l.y, c.y, kk)
			nz = clampf(nz, _head_l.y - 1.2 * dt, _head_l.y + 1.2 * dt)
			_head_l = Vector2(nx, nz)
		var hp: Vector3 = ht * Vector3(_head_l.x, 0.0, _head_l.y)
		_head = Vector2(hp.x, hp.z)
		tail = _head
	if not active:
		_head_l = Vector2(INF, INF)
		_pp = Vector2(INF, INF)
	_axis = Vector2(back.x, back.z)
	# les points sont en position MONDE : le shader compare la position réelle de l'eau (déplacée par la
	# houle) à la trace, à chaque image et à chaque pixel. Avant, ils étaient convertis ici en point de
	# repos des vagues, une image sur 2 à 4 : le sillage tremblait et se décalait de la planche.
	_speed = speed
	# lancé à fond le sillage creuse et blanchit plus (jusqu'à x1,5 vers 30 nœuds)
	var force := clampf((speed - 0.5) / 6.0, 0.0, 1.0) * (1.0 + 0.5 * smoothstep(8.0, 16.0, speed))
	if not active:
		# décollage : dernier point là où la poupe quitte l'eau (avant : jusqu'à 1,8 m en arrière)
		if not _gap and not pts.is_empty() and force > 0.0 and tail.distance_to(_last) < SPACING * 1.5:
			var se := _head_s(tail)
			pts.append([tail, 0.0, force * Trails.breath(se), se, _kf])
			if pts.size() > N:
				pts.pop_front()
			_last = tail
		_gap = true
	# reprise après un saut ou un arrêt : un point tout de suite là où la planche se repose
	# (avant : il fallait 1,8 m depuis le dernier point, et un petit saut ne coupait rien)
	if active and force > 0.0 and (tail.distance_to(_last) > SPACING or (_gap and pts.size() > 0)):
		# force négative = pas de trace entre ce point et le précédent (saut, chute) :
		# le sillage s'arrête au décollage et repart exactement là où la planche se repose
		# même loi de force que la tête (_send) : poser un point ne change rien à l'image
		var s := _head_s(tail)
		var f := force * Trails.breath(s)
		if pts.size() > 0 and (_gap or tail.distance_to(_last) > SPACING * 3.0):
			f = -maxf(f, 0.01)
		_gap = false
		pts.append([tail, 0.0, f, s, _kf])
		_last = tail
		while pts.size() > N:
			pts.pop_front()
	# le point de tête suit la planche en continu (pas de saut tous les mètres)
	_send(tail if active else Vector2(INF, INF), force)

## Force envoyée au shader : le signe marque une coupure, +10 marque un point posé foil en vol.
func _enc(f: float, k: float) -> float:
	return (-1.0 if f < 0.0 else 1.0) * (absf(f) + k)

## Distance parcourue au point p : motif d'écume et force y sont accrochés (voir rider_trails.gd).
func _head_s(p: Vector2) -> float:
	if pts.is_empty():
		return 0.0
	var last: Array = pts[pts.size() - 1]
	return float(last[3]) + p.distance_to(last[0])

func _send(head := Vector2(INF, INF), head_force := 0.0) -> void:
	var main = get_parent().get("main") if get_parent() else null
	if main == null or main.get("ocean") == null:
		return
	var arr := PackedVector4Array()
	var sa := PackedFloat32Array()
	if visible:
		var base := floorf(float(pts[0][3]) / Trails.WRAP) * Trails.WRAP if pts.size() > 0 else 0.0
		var skip := -1
		var kh := 10.0 * _kf
		if head.x < INF and pts.size() > 0:
			var hs := _head_s(head)
			arr.append(Vector4(head.x, head.y, 0.0, _enc(head_force * Trails.breath(hs), kh)))
			sa.append(hs - base)
			# point virtuel dans l'axe de la planche, juste derrière la poupe : le début du
			# sillage est toujours directionnel (aligné sur la planche), puis il rejoint la trace
			if _axis != Vector2.ZERO:
				var cut := false
				if head.distance_to(pts[pts.size() - 1][0]) < AXIS_LEN + 0.3:
					skip = pts.size() - 1
					# le point sauté marquait la reprise après un saut : la coupure passe au
					# point virtuel, sinon un trait reliait la réception au décollage
					cut = pts[skip][2] < 0.0
				if skip < 0 or pts.size() > 1:
					var vp := head + _axis * AXIS_LEN
					var vs := hs - AXIS_LEN
					var vf := head_force * Trails.breath(vs)
					arr.append(Vector4(vp.x, vp.y, AXIS_LEN / maxf(_speed, 1.0), _enc(-maxf(vf, 0.01) if cut else vf, kh)))
					sa.append(vs - base)
		for i in range(pts.size() - 1, -1, -1):
			if i == skip:
				continue
			var e: Array = pts[i]
			arr.append(Vector4(e[0].x, e[0].y, e[1], _enc(e[2], 10.0 * e[4])))
			sa.append(float(e[3]) - base)
			if arr.size() >= N:
				break
	# 2e joueur en écran partagé : sa propre mer (Windsurfer.ocean_over)
	var oc = get_parent().get("ocean_over")
	if oc == null:
		oc = main.ocean
	oc.set_wake(arr, sa)
	oc.mat.set_shader_parameter("wake_r0", _r0)
	# empreinte de la carène (longueur, demi-largeur, centre en x avant) : eau assombrie et filet d'écume au contact
	var fl := 0.0 if bool(get_parent().get("foil")) and float(get_parent().get("foil_fly")) > 0.5 else 1.0
	oc.mat.set_shader_parameter("board_hull", Vector4(_len, _hw, _len * 0.5 - Gear.TAIL_Z, fl))
