class_name WaveField
extends RefCounted
## Somme de vagues de Gerstner, calculée à l'identique ici (CPU, pour la planche et les bouées)
## et dans shaders/ocean.gdshader (GPU, pour l'affichage).
## Trois familles :
##  0 = houle du large (vient du nord-ouest, s'amortit sur les petits fonds) ;
##  1 = mer du vent ou clapot (suit le vent, croît avec le carré du vent) ;
##  2 = vagues de bord (grossissent sur les petits fonds puis déferlent sur la plage).

const MAX_WAVES := 12
const G := 9.81

var a_list := PackedVector4Array()   # dir.x, dir.z, longueur d'onde, amplitude
var b_list := PackedVector4Array()   # cambrure Q, phase, famille, célérité
var terrain: Terrain
var shore_on := true
var giga := 0.0   # mode Nazaré : 0 = normal, 1 = houle géante en séries

func rebuild(wind_to: Vector2, wind_ms: float, swell_m: float) -> void:
	a_list.clear()
	b_list.clear()
	var wf := clampf(wind_ms / 10.0, 0.0, 2.5)
	var swell_dir := Vector2(0.3, 1.0).normalized()
	var sw := swell_m * (0.65 + 0.35 * wf)
	# par paliers (pas en continu, sinon toute la mer glisserait) : houle de tempête très longue
	var lm := 1.0 if swell_m < 1.8 else (1.7 if swell_m < 3.2 else 2.6)
	if giga > 0.0:
		# Nazaré : houle très longue (≈ 18 s), séries de vagues de 15 à 25 m creux-crête,
		# fronts raides (cambrure forte) ; les groupes de la famille 0 font les séries.
		_add(swell_dir, 250.0, 7.8 * giga, 2.3, 0.0, 0)
		_add(swell_dir.rotated(0.08), 175.0, 2.6 * giga, 1.4, 1.1, 0)
		_add(swell_dir.rotated(-0.2), 60.0, 0.5 + 0.25 * sw, 0.5, 2.1, 0)
	else:
		_add(swell_dir, 110.0 * lm, 0.34 * sw * (1.0 + (lm - 1.0) * 0.5), 0.3, 0.0, 0)
		_add(swell_dir.rotated(0.16), 72.0 * lm, 0.22 * sw, 0.38, 1.3, 0)
		_add(swell_dir.rotated(-0.22), 46.0 * sqrt(lm), 0.13 * sw, 0.45, 2.1, 0)
	# Mer du vent : Hs ≈ 0,0055 V² m en fetch limité (V en m/s) ; amplitude ≈ Hs / 2.
	var chop := 0.0029 * wind_ms * wind_ms
	var dirs := [0.0, 0.32, -0.38, 0.62, -0.12, 0.2]
	var lens := [19.0, 12.5, 8.7, 6.1, 4.3, 3.1]
	var amps := [0.33, 0.24, 0.17, 0.12, 0.08, 0.06]
	var qs := [0.55, 0.55, 0.5, 0.45, 0.4, 0.35]
	var phases := [0.4, 2.7, 5.1, 1.9, 3.6, 0.9]
	for i in dirs.size():
		_add(wind_to.rotated(dirs[i]), lens[i], amps[i] * chop, qs[i], phases[i], 1)
	var shore_amp := 0.3 + 0.5 * swell_m
	_add(Vector2(0.04, 1.0).normalized(), 32.0, 0.55 * shore_amp, 0.8, 0.5, 2)
	_add(Vector2(-0.1, 1.0).normalized(), 21.0, 0.3 * shore_amp, 0.75, 2.4, 2)
	while a_list.size() < MAX_WAVES:
		_add(Vector2(1.0, 0.0), 10.0, 0.0, 0.0, 0.0, 1)

func _add(d: Vector2, L: float, A: float, Q: float, ph: float, kind: int) -> void:
	var k := TAU / L
	var c := sqrt(G / k)
	var dn := d.normalized()
	a_list.append(Vector4(dn.x, dn.y, L, A))
	b_list.append(Vector4(Q, ph, float(kind), c))

## Atténuation selon la profondeur, identique au shader.
func kind_mask(kind: float, depth: float) -> float:
	if kind < 0.5:
		if giga > 0.0:
			# houle géante : il faut du fond ; elle s'éteint avant que le creux ne touche le sol
			return smoothstep(5.0, 27.0, depth) * 0.97 + 0.03
		return clampf(depth / 10.0, 0.18, 1.0)
	if kind < 1.5:
		return clampf(depth / 6.0, 0.25, 1.0)
	if not shore_on:
		return 0.0
	return smoothstep(0.3, 1.4, depth) * (1.0 - smoothstep(4.5, 11.0, depth))

## Groupes de vagues (identique au shader de la mer).
func grp(p: Vector2, kind: float, t: float) -> float:
	if kind < 0.5:
		return 0.55 + 0.9 * (0.5 + 0.5 * sin(0.0045 * p.x + 0.0065 * p.y - 0.05 * t))
	if kind < 1.5:
		var e1 := 0.5 + 0.5 * sin(0.019 * p.x + 0.011 * p.y - 0.13 * t)
		var e2 := 0.5 + 0.5 * sin(-0.008 * p.x + 0.017 * p.y + 0.07 * t + 1.3)
		var e3 := 0.5 + 0.5 * sin(0.041 * p.x - 0.029 * p.y - 0.21 * t + 4.1)
		return 0.35 + 1.3 * e1 * e2 + 0.35 * e3
	return 1.0

func _depth(x: float, z: float) -> float:
	return terrain.depth_at(x, z) if terrain else 30.0

func _disp(p: Vector2, t: float) -> Vector2:
	var depth := _depth(p.x, p.y)
	var d := Vector2.ZERO
	for i in MAX_WAVES:
		var a := a_list[i]
		if a.w <= 0.0:
			continue
		var b := b_list[i]
		var k := TAU / a.z
		var A := a.w * kind_mask(b.z, depth) * grp(p, b.z, t)
		var th := k * (a.x * p.x + a.y * p.y) - b.w * k * t + b.y
		var c := cos(th) * b.x * A
		d += Vector2(a.x * c, a.y * c)
	return d

## Vector4(hauteur, dh/dx, dh/dz, crête 0..1)
func sample(x: float, z: float, t: float) -> Vector4:
	var p := Vector2(x, z)
	p -= _disp(p, t)
	var depth := _depth(p.x, p.y)
	var h := 0.0
	var gx := 0.0
	var gz := 0.0
	var crest := 0.0
	for i in MAX_WAVES:
		var a := a_list[i]
		if a.w <= 0.0:
			continue
		var b := b_list[i]
		var k := TAU / a.z
		var A := a.w * kind_mask(b.z, depth) * grp(p, b.z, t)
		var th := k * (a.x * p.x + a.y * p.y) - b.w * k * t + b.y
		var s := sin(th)
		var c := cos(th)
		h += A * s
		gx += A * k * a.x * c
		gz += A * k * a.y * c
		crest += b.x * A * k * s
	return Vector4(h, gx, gz, crest)

func height(x: float, z: float, t: float) -> float:
	return sample(x, z, t).x

## Phase de la plus grande vague d'une famille au point (x, z) : Vector4(sin, cos, amplitude locale, groupe).
## Sert aux gerbes des déferlantes (récifs, houle géante, bord) ; même calcul que le shader.
func phase_of(kind: int, x: float, z: float, t: float) -> Vector4:
	var best := -1
	var ba := 0.0
	for i in MAX_WAVES:
		var b := b_list[i]
		if int(b.z + 0.5) == kind and a_list[i].w > ba:
			ba = a_list[i].w
			best = i
	if best < 0:
		return Vector4.ZERO
	var a := a_list[best]
	var b2 := b_list[best]
	var p := Vector2(x, z)
	var k := TAU / a.z
	var th := k * (a.x * p.x + a.y * p.y) - b2.w * k * t + b2.y
	var g := grp(p, b2.z, t)
	return Vector4(sin(th), cos(th), a.w * kind_mask(b2.z, _depth(x, z)) * g, g)

## Sens de déplacement de la plus grande vague d'une famille.
func dir_of(kind: int) -> Vector2:
	var ba := 0.0
	var d := Vector2(0, 1)
	for i in MAX_WAVES:
		if int(b_list[i].z + 0.5) == kind and a_list[i].w > ba:
			ba = a_list[i].w
			d = Vector2(a_list[i].x, a_list[i].y)
	return d

func depth(x: float, z: float) -> float:
	return _depth(x, z)