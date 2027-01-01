extends RefCounted
## Casque IMPACT procédural (remi 21 déc. : « remodélise en code sans Meshy », personnalisable,
## plastique réfléchissant, ajusté à chaque tête). Tout est construit en code :
##  - 22 déc. : forme et cotes du croquis validé par remi (casque_impact_croquis_v1, un peu moins
##    haut et bas de coque moins rentrant) : une seule coque super-elliptique pour les 4 têtes
##  - 8 aérations percées dans le shader (helmet_shell.gdshader) dans une cuvette, matières PBR
##  - calotte intérieure en mousse 3D, oreillettes à galon, sangles en Y, passants, jugulaire
##    avec mentonnière néoprène et boucle, 4 rivets (gear_soft.gdshader)
## Le casque est rigide : il est accroché à l'os Head (BoneAttachment3D), pas skinné.
## Pas de class_name : const ImpactHelmet = preload("res://scripts/player/impact_helmet.gd").

const GearMesh := preload("res://scripts/player/gear_mesh.gd")
const SHELL_SHADER := "res://shaders/helmet_shell.gdshader"
const SOFT_SHADER := "res://shaders/gear_soft.gdshader"
const NODE := "ImpactHelmet"
const ATTACH := "ImpactHelmetAt"

## Finitions de la coque : rugosité, vernis, rugosité du vernis, métal, paillettes, carbone.
const FINISHES := [
	{"id": "gloss", "label": "BRILLANT", "p": [0.16, 1.0, 0.04, 0.0, 0.0, 0.0]},
	{"id": "satin", "label": "SATINÉ", "p": [0.30, 0.35, 0.22, 0.0, 0.0, 0.0]},
	{"id": "matte", "label": "MAT", "p": [0.52, 0.0, 0.3, 0.0, 0.0, 0.0]},
	{"id": "metal", "label": "MÉTALLISÉ", "p": [0.30, 1.0, 0.04, 0.55, 1.0, 0.0]},
	{"id": "carbon", "label": "CARBONE", "p": [0.28, 1.0, 0.05, 0.0, 0.0, 1.0]},
]
const PATTERNS := ["UNI", "BANDE", "DOUBLE", "BICOLORE"]
const STRAPS := ["#4a4b4f", "#101114", "#d8d9d6", "#d42a2a", "#1c6fd8", "#f2c21b"]
const DEFAULTS := {
	"helmet_finish": "gloss", "helmet_pat": 0, "helmet_col2": "#101114",
	"helmet_ears": true, "helmet_strap": "#4a4b4f", "helmet_logo": true,
}

# --- cotes du croquis (cm) : origine = sommet du crâne, z vers le visage, x vers la gauche ----
const CM := 0.01
const Z0 := 0.011             # centre de la boîte du crâne (axz) dans le repère du croquis (m)
const A := 10.1               # demi-largeur
const B := 12.6               # demi-longueur
const ZC := -1.2
const YEQ := -7.5             # plus grand diamètre
const YTOP := 0.6             # croquis 1,4 ; remi : « un peu moins haut »
const M_H := 2.2              # superellipse vue de dessus
const M_V := 2.1              # profil
const TUCK := 0.03            # croquis 0,06 ; remi : « moins revenir en se refermant »
const BRIM := 0.6             # avancée de la visière
const RIM := [[0.0, -9.4], [60.0, -9.4], [76.0, -11.1], [88.0, -10.5], [102.0, -10.1], [116.0, -10.6], [141.0, -15.6], [155.0, -16.0], [180.0, -16.0]]
const LINER := 1.0           # coque + mousse sur les côtés
const LINER_TOP := 0.6
## Oreillette : hauteur, z mini, z maxi.
const PAD_ROWS := [[-9.00, -10.2, 2.6], [-10.28, -10.6, 2.62], [-11.51, -10.91, 2.77], [-12.70, -10.85, 2.70], [-13.83, -10.72, 2.63], [-14.90, -10.44, 2.56], [-15.92, -9.57, 2.48], [-16.87, -8.36, 2.39], [-17.76, -7.13, 2.26], [-18.58, -6.02, 2.08], [-19.32, -5.05, 1.84], [-19.97, -4.18, 1.46], [-20.52, -3.34, 0.89], [-20.95, -2.53, 0.07], [-21.18, -1.69, -0.94]]
const PAD_X := [[-21.5, 8.0], [-20.0, 8.6], [-18.0, 9.5], [-16.0, 10.3], [-14.0, 10.6], [-12.0, 10.4], [-10.0, 9.6]]
const WEB_W := 0.015
const RIVETS := [[1.2, -9.3], [-11.2, -13.6]]
const LOGO_C := Vector3(7.5, -6.3, 0.0)
const CHIN := [Vector3(8.55, -20.9, -1.6), Vector3(7.7, -22.7, 0.5), Vector3(6.3, -24.3, 2.6), Vector3(3.7, -25.7, 4.6), Vector3(0.0, -26.1, 5.5), Vector3(-3.7, -25.7, 4.6), Vector3(-6.3, -24.3, 2.6), Vector3(-7.7, -22.7, 0.5), Vector3(-8.55, -20.9, -1.6)]
const PBR := "res://assets/textures/gear/"
const LOGO_TEX := "res://assets/characters/custom/logo_rond_windchasers.png"

const NA := 112
const NS := 40
# carte cylindrique de la tête
const MAP_A := 72
const MAP_DY := 0.004
const MAP_H := 0.30
const HM_N := 40
const HM_D := 0.008
const HM_HALF := 0.16

static var _fits := {}
static var _meshes := {}
## Coque commune : les 4 têtes sont ramenées aux mêmes cotes de crâne par RiderLook.head_xform, la
## coque du croquis leur va à toutes. set_heads reste appelé par RiderLook.
static var _shared := {}


static func set_heads(_heads: Array) -> void:
	_shared = {"ok": true}


# --- mesure de la tête ---------------------------------------------------------------------

## verts : sommets de la tête en pose de repos (déjà normalisés). Renvoie sommet, axe, menton,
## nez et la carte rho(azimut, hauteur) = rayon horizontal maximal de la tête.
static func measure(key: String, verts: PackedVector3Array) -> Dictionary:
	if _fits.has(key):
		return _fits[key]
	var top := -1e9
	var nose := -1e9
	for p in verts:
		top = maxf(top, p.y)
		nose = maxf(nose, p.z)
	var zmin := 1e9
	var zmax := -1e9
	var chin := 1e9
	for p in verts:
		if p.y > top - 0.125 and p.y < top - 0.02:
			zmin = minf(zmin, p.z)
			zmax = maxf(zmax, p.z)
		if p.z > nose - 0.05:
			chin = minf(chin, p.y)
	var axz := (zmin + zmax) * 0.5
	var ny := int(MAP_H / MAP_DY) + 1
	var y0 := top - MAP_H
	var m := PackedFloat32Array()
	m.resize(MAP_A * ny)
	for p in verts:
		var iy := int((p.y - y0) / MAP_DY)
		if iy < 0 or iy >= ny:
			continue
		var dx := p.x
		var dz := p.z - axz
		var ia := int(fposmod(atan2(dx, dz), TAU) / TAU * MAP_A) % MAP_A
		var r := sqrt(dx * dx + dz * dz)
		if r > m[iy * MAP_A + ia]:
			m[iy * MAP_A + ia] = r
	# cases vides (maillage moins dense que la carte) : voisins en azimut puis en hauteur
	for pass_i in 3:
		var m2 := m.duplicate()
		for iy in ny:
			for ia in MAP_A:
				if m[iy * MAP_A + ia] > 0.0:
					continue
				var best := 0.0
				best = maxf(best, m[iy * MAP_A + (ia + 1) % MAP_A])
				best = maxf(best, m[iy * MAP_A + (ia + MAP_A - 1) % MAP_A])
				if iy > 0:
					best = maxf(best, m[(iy - 1) * MAP_A + ia])
				if iy < ny - 1:
					best = maxf(best, m[(iy + 1) * MAP_A + ia])
				m2[iy * MAP_A + ia] = best
		m = m2
	# carte prudente : maximum des 8 voisins (l'interpolation entre deux cases ne sous-estime
	# plus une oreille ou une mèche)
	var md := m.duplicate()
	for iy in ny:
		for ia in MAP_A:
			var best := 0.0
			for oy in [-1, 0, 1]:
				for oa in [-1, 0, 1]:
					best = maxf(best, m[clampi(iy + oy, 0, ny - 1) * MAP_A + posmod(ia + oa, MAP_A)])
			md[iy * MAP_A + ia] = best
	m = md
	# carte des hauteurs du dessus du crâne (cases de 8 mm) pour la calotte
	var hm := PackedFloat32Array()
	hm.resize(HM_N * HM_N)
	hm.fill(-1e9)
	for p in verts:
		if p.y < top - 0.09:
			continue
		var hx := int((p.x + HM_HALF) / HM_D)
		var hz := int((p.z - axz + HM_HALF) / HM_D)
		if hx < 0 or hz < 0 or hx >= HM_N or hz >= HM_N:
			continue
		for ox in [-1, 0, 1]:
			for oz in [-1, 0, 1]:
				var k := clampi(hz + oz, 0, HM_N - 1) * HM_N + clampi(hx + ox, 0, HM_N - 1)
				hm[k] = maxf(hm[k], p.y)
	var s := m.duplicate()
	for pass_i in 2:
		var s2 := s.duplicate()
		for iy in ny:
			for ia in MAP_A:
				var acc := s[iy * MAP_A + ia] * 2.0 + s[iy * MAP_A + (ia + 1) % MAP_A] + s[iy * MAP_A + (ia + MAP_A - 1) % MAP_A]
				acc += s[maxi(iy - 1, 0) * MAP_A + ia] + s[mini(iy + 1, ny - 1) * MAP_A + ia]
				s2[iy * MAP_A + ia] = acc / 6.0
		s = s2
	var fit := {"top": top, "axz": axz, "chin": chin, "nose": nose, "y0": y0, "ny": ny, "map": m, "smooth": s, "hmap": hm}
	_fits[key] = fit
	return fit


static func _rho(fit: Dictionary, a: float, y: float, smooth: bool) -> float:
	var m: PackedFloat32Array = fit.smooth if smooth else fit.map
	var ny: int = fit.ny
	var fy := clampf((y - float(fit.y0)) / MAP_DY - 0.5, 0.0, float(ny - 1) - 0.001)
	var fa := fposmod(a, TAU) / TAU * MAP_A - 0.5
	var iy := int(fy)
	var ia := int(floor(fa))
	var ty: float = fy - float(iy)
	var ta: float = fa - floor(fa)
	var a0 := posmod(ia, MAP_A)
	var a1 := (a0 + 1) % MAP_A
	var y1 := mini(iy + 1, ny - 1)
	return lerpf(lerpf(m[iy * MAP_A + a0], m[iy * MAP_A + a1], ta), lerpf(m[y1 * MAP_A + a0], m[y1 * MAP_A + a1], ta), ty)


# --- forme de la coque ---------------------------------------------------------------------

## Repère du croquis -> repère de repos de la tête (m).
static func org(fit: Dictionary) -> Vector3:
	return Vector3(0.0, fit.top, float(fit.axz) + Z0)


## Courbe douce monotone par points (Hermite, pentes limitées) : même allure que le croquis.
static func curve(tab: Array, x: float) -> float:
	var n := tab.size()
	if x <= float(tab[0][0]):
		return tab[0][1]
	if x >= float(tab[n - 1][0]):
		return tab[n - 1][1]
	var i := 0
	while x > float(tab[i + 1][0]):
		i += 1
	var h := float(tab[i + 1][0]) - float(tab[i][0])
	var d := (float(tab[i + 1][1]) - float(tab[i][1])) / h
	var m0 := 0.0
	var m1 := 0.0
	if i > 0:
		var dp := (float(tab[i][1]) - float(tab[i - 1][1])) / (float(tab[i][0]) - float(tab[i - 1][0]))
		m0 = 2.0 * d * dp / (d + dp) if d * dp > 0.0 else 0.0
	if i < n - 2:
		var dn := (float(tab[i + 2][1]) - float(tab[i + 1][1])) / (float(tab[i + 2][0]) - float(tab[i + 1][0]))
		m1 = 2.0 * d * dn / (d + dn) if d * dn > 0.0 else 0.0
	var t := (x - float(tab[i][0])) / h
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * float(tab[i][1]) + (t3 - 2.0 * t2 + t) * h * m0 \
			+ (3.0 * t2 - 2.0 * t3) * float(tab[i + 1][1]) + (t3 - t2) * h * m1


static func _sp(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


## Point du plan de la coque (rayon 1) dans la direction t.
static func _plan(t: float, off: float) -> Vector2:
	var c := cos(t)
	var s := sin(t)
	var k := pow(pow(absf(c), M_H) + pow(absf(s), M_H), -1.0 / M_H)
	return Vector2((A - off) * s * k, (B - off) * c * k)


static func _phi(t: float) -> float:
	var q := _plan(t, 0.0)
	return absf(rad_to_deg(atan2(q.x, q.y)))


## Point de la coque (cm, repère du croquis) : t = azimut, s = 0 au sommet, 1 au bord. off : retrait.
static func _pt(t: float, s: float, off := 0.0, off_top := 0.0) -> Vector3:
	var ph := _phi(t)
	var yr := curve(RIM, ph)
	var y: float
	var f: float
	const SD := 0.72
	if s <= SD:
		var e := PI * 0.5 * (1.0 - s / SD)
		y = YEQ + (YTOP - off_top - YEQ) * pow(sin(e), 2.0 / M_V)
		f = pow(maxf(cos(e), 0.0), 2.0 / M_V)
	else:
		y = lerpf(YEQ, yr, (s - SD) / (1.0 - SD))
		var dn := (YEQ - y) / 8.5
		f = 1.0 - TUCK * dn * dn
	var q := _plan(t, off)
	var x := q.x * f
	var z := q.y * f
	# visière : le bas du front avance un peu
	var w := smoothstep(0.0, 1.0, clampf((60.0 - ph) / 25.0, 0.0, 1.0))
	var b := clampf(1.0 - (y - yr) / 2.4, 0.0, 1.0)
	var k := BRIM * w * b * b * (1.0 if off < 0.5 else 0.3)
	var r := sqrt(x * x + z * z) + 1e-6
	return Vector3(x + k * x / r * 0.35, y, ZC + z + k * (0.65 + 0.35 * z / r))


static func _nrm(t: float, s: float) -> Vector3:
	if s < 0.004:
		return Vector3.UP
	var du := _pt(t + 0.01, s) - _pt(t - 0.01, s)
	var dv := _pt(t, minf(s + 0.004, 1.0)) - _pt(t, maxf(s - 0.004, 0.0))
	var nn := du.cross(dv).normalized()
	return nn if nn.dot(_pt(t, s) - Vector3(0.0, YEQ, ZC)) >= 0.0 else -nn


static func _xpad(y: float, z: float) -> float:
	var x := float(PAD_X[0][1])
	for i in PAD_X.size() - 1:
		if y >= float(PAD_X[i][0]):
			x = lerpf(PAD_X[i][1], PAD_X[i + 1][1], clampf((y - float(PAD_X[i][0])) / (float(PAD_X[i + 1][0]) - float(PAD_X[i][0])), 0.0, 1.0))
	var g := func(zz: float) -> float:
		return pow(clampf(1.0 - pow(absf(zz - ZC) / 12.2, 2.2), 0.02, 1.0), 1.0 / 2.2)
	x = x * float(g.call(z)) / float(g.call(-2.5))
	# sous la coque : l'oreillette et les sangles restent à l'intérieur
	var f := 1.0 - TUCK * pow((YEQ - y) / 8.5, 2.0)
	var sx := A * f * pow(maxf(1.0 - pow(absf(z - ZC) / (B * f), M_H), 0.0), 1.0 / M_H)
	var rim := curve(RIM, rad_to_deg(atan2(sx, z - ZC)))
	return lerpf(x, minf(x, sx - 0.35), smoothstep(rim - 1.0, rim - 0.1, y))


## Maillage du casque pour une tête (cache). Renvoie {mesh, org, center, bicolor}.
static func build(key: String, verts: PackedVector3Array, ears: bool) -> Dictionary:
	var ck := key + ("_e" if ears else "_n")
	if _meshes.has(ck):
		return _meshes[ck]
	var fit := measure(key, verts)
	var o := org(fit)
	var ctr := o + Vector3(0.0, YEQ, ZC) * CM
	var sh := GearMesh.new()
	var so := GearMesh.new()
	var down := Vector3.DOWN
	# coque : NS rangs du sommet au bord + lèvre arrondie de 3 mm (2 rangs)
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var nr := PackedVector3Array()
	var lip := PackedVector3Array()
	var arcs := PackedFloat32Array()
	arcs.resize(NA + 1)
	for r in NS + 3:
		for c in NA + 1:
			var a := -PI + TAU * float(c) / float(NA)
			var s := minf(float(r) / float(NS - 1), 1.0)
			var q := o + _pt(a, s) * CM
			var nn := _nrm(a, s)
			if r >= NS:
				var nh := Vector3(nn.x, 0.0, nn.z).normalized()
				if r == NS:
					q += down * 0.0011 - nh * 0.0005
					nn = (nh * 0.7 + down * 0.7).normalized()
				elif r == NS + 1:
					q += down * 0.0016 - nh * 0.0016
					nn = down
				else:
					q += down * 0.0012 - nh * 0.0046
					nn = down
					lip.append(q)
			if r > 0 and r < NS:
				arcs[c] += q.distance_to(pos[(r - 1) * (NA + 1) + c])
			pos.append(q)
			nr.append(nn)
			uvs.append(Vector2(a, s + (0.02 * float(r - NS + 1) if r >= NS else 0.0)))
			u2.append(Vector2(Vector2(q.x - o.x, q.z - ctr.z).length(), arcs[c]))
	sh.grid(NS + 3, NA + 1, pos, uvs, u2, nr, ctr)

	# calotte en mousse (vue par les aérations et par-dessous), bandeau qui dépasse de 6 mm devant
	var lc := NA / 2
	var lr := 18
	pos = PackedVector3Array()
	uvs = PackedVector2Array()
	u2 = PackedVector2Array()
	nr = PackedVector3Array()
	for r in lr + 2:
		for c in lc + 1:
			var a := -PI + TAU * float(c) / float(lc)
			var s := minf(float(r) / float(lr - 1), 1.0)
			var q := o + _pt(a, s, lerpf(LINER_TOP, LINER, smoothstep(0.2, 0.7, s)), LINER_TOP) * CM
			var nn := _nrm(a, s)
			if r >= lr:
				# bourrelet : descend sous le bord devant, rejoint la lèvre de la coque
				var fr := smoothstep(0.0, 1.0, clampf((66.0 - _phi(a)) / 12.0, 0.0, 1.0))
				if r == lr:
					q += down * (0.0012 + 0.006 * fr)
					nn = (nn + down * 0.6).normalized()
				else:
					q = lip[c * 2]
					nn = down
			pos.append(q)
			uvs.append(Vector2(a * 0.10, s * 0.22 + 0.01 * float(maxi(r - lr + 1, 0))))
			u2.append(Vector2(GearMesh.T_TRIM if r >= lr - 1 else GearMesh.T_MESH, 0.0))
			nr.append(nn)
	so.grid(lr + 2, lc + 1, pos, uvs, u2, nr, ctr)

	for sgn in [1.0, -1.0]:
		# rivets bombés de la coque
		for rv in RIVETS:
			var yy: float = rv[1]
			var zz: float = rv[0]
			var f := 1.0 - TUCK * pow((YEQ - yy) / 8.5, 2.0)
			var xx := A * f * pow(maxf(1.0 - pow(absf(zz - ZC) / (B * f), M_H), 0.0), 1.0 / M_H)
			var nn := Vector3(sgn * pow(xx / A, M_H - 1.0) / A, 0.0, signf(zz - ZC) * pow(absf(zz - ZC) / B, M_H - 1.0) / B).normalized()
			var tx := nn.cross(Vector3.UP).normalized()
			so.pebble(o + Vector3(sgn * xx, yy, zz) * CM, tx * 0.006, Vector3.UP * 0.006, nn * 0.0026, GearMesh.T_HARD, 2.0, 7, 18)
		if ears:
			_ear(so, o, sgn, ctr)
		# sangles en Y jusqu'au passant
		for st in [[1.3, -10.2], [-9.3, -14.5]]:
			var path := PackedVector3Array()
			var outs := PackedVector3Array()
			for i in 15:
				var t := float(i) / 14.0
				var zz := lerpf(st[0], -1.6, t)
				var yy := lerpf(st[1], -20.0, t)
				path.append(o + Vector3(sgn * (_xpad(yy, zz) + 0.16 - 0.9 * smoothstep(0.20, 0.0, t)), yy, zz) * CM)
				outs.append(Vector3(sgn, 0.12, 0.0).normalized())
			so.ribbon(path, outs, WEB_W, GearMesh.T_WEB)
		var jx := _xpad(-20.3, -1.6)
		var jo := Vector3(sgn, -0.25, 0.0).normalized()
		var jt := Vector3(0.0, 0.0, 1.0)
		so.pebble(o + Vector3(sgn * (jx + 0.22), -20.3, -1.6) * CM, jt * 0.0115, jt.cross(jo).normalized() * 0.008, jo * 0.0030, GearMesh.T_HARD, 4.0, 9, 20)

	# jugulaire : passe sous le menton d'un passant à l'autre, mentonnière néoprène, boucle à gauche
	var path := PackedVector3Array()
	var outs := PackedVector3Array()
	var n_ch := 64
	for i in n_ch + 1:
		var u := float(i) / float(n_ch) * float(CHIN.size() - 1)
		var k := mini(int(u), CHIN.size() - 2)
		var t := u - float(k)
		var q: Vector3 = (CHIN[k] as Vector3).cubic_interpolate(CHIN[k + 1], CHIN[maxi(k - 1, 0)], CHIN[mini(k + 2, CHIN.size() - 1)], t)
		path.append(o + q * CM)
		outs.append((q - Vector3(0.0, -17.0, 1.0)).normalized())
	so.ribbon(path, outs, WEB_W, GearMesh.T_WEB)
	var al := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		al.append(al[i - 1] + path[i].distance_to(path[i - 1]))
	var mid := al[al.size() - 1] * 0.5
	var cup := PackedVector3Array()
	var cup_o := PackedVector3Array()
	var bi := 1
	for i in path.size():
		if absf(al[i] - mid) < 0.041:
			cup.append(path[i])
			cup_o.append(outs[i])
		if absf(al[i] - (mid - 0.064)) < absf(al[bi] - (mid - 0.064)):
			bi = i
	so.ribbon(cup, cup_o, 0.024, GearMesh.T_TRIM, 0.0016)
	so.ribbon(cup, cup_o, 0.024, GearMesh.T_TRIM, -0.0012)
	var bt := (path[bi + 1] - path[bi - 1]).normalized()
	var bo := outs[bi]
	so.pebble(path[bi] + bo * 0.0030, bt * 0.0145, bt.cross(bo).normalized() * 0.0098, bo * 0.0042, GearMesh.T_HARD, 4.0, 9, 20)
	so.pebble(path[bi] + bo * 0.0066, bt * 0.0060, bt.cross(bo).normalized() * 0.0058, bo * 0.0014, GearMesh.T_HARD, 4.0, 7, 16)

	var mesh := ArrayMesh.new()
	sh.commit(mesh)
	so.commit(mesh)
	var out := {"mesh": mesh, "org": o, "center": ctr, "bicolor": arcs[NA / 2] - 0.03}
	_meshes[ck] = out
	return out


## Oreillette en mousse de 9 mm : face bombée, bord arrondi, galon cousu.
static func _ear(so: GearMesh, o: Vector3, sgn: float, ctr: Vector3) -> void:
	var rows := PAD_ROWS.size()
	var cols := 13
	var pos := PackedVector3Array()
	var inn := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var ea := PackedVector3Array()
	var eb := PackedVector3Array()
	for r in rows:
		var yy: float = PAD_ROWS[r][0]
		for c in cols:
			var uu := float(c) / float(cols - 1)
			var zz := lerpf(float(PAD_ROWS[r][1]) * 0.93, PAD_ROWS[r][2], uu)
			var edge := pow(absf(uu * 2.0 - 1.0), 6.0)
			edge = maxf(edge, pow(float(r) / float(rows - 1), 8.0))
			var x := _xpad(yy, zz)
			var q := o + Vector3(sgn * (x - 0.30 * edge), yy, zz) * CM
			pos.append(q)
			inn.append(o + Vector3(sgn * (x - 0.9 + 0.25 * edge), yy, zz) * CM)
			uvs.append(Vector2(zz, yy) * CM)
			u2.append(Vector2(GearMesh.T_MESH, 0.0))
			var eg := o + Vector3(sgn * (x - 0.40), yy, zz) * CM
			if r >= 1 and c == 0:
				ea.append(eg)
			if r >= 1 and c == cols - 1:
				eb.append(eg)
	so.grid(rows, cols, pos, uvs, u2, PackedVector3Array(), ctr)
	so.grid(rows, cols, inn, uvs, u2, PackedVector3Array(), ctr + Vector3(sgn * 0.5, 0.0, 0.0))
	for i in range(eb.size() - 1, -1, -1):
		ea.append(eb[i])
	so.tube(ea, 0.0036, GearMesh.T_TRIM, 8)


# --- matériaux -----------------------------------------------------------------------------

static func _lk(look: Dictionary, key: String) -> Variant:
	return look.get(key, DEFAULTS.get(key))


## Règle les deux matériaux du casque selon le look (couleur, finition, motif, sangles, logo).
static func apply_look(mi: MeshInstance3D, data: Dictionary, look: Dictionary) -> void:
	var shell := mi.get_surface_override_material(0) as ShaderMaterial
	if shell == null:
		shell = ShaderMaterial.new()
		shell.shader = load(SHELL_SHADER)
		shell.set_shader_parameter("tex_n", load(PBR + "plastic_n.jpg"))
		shell.set_shader_parameter("tex_r", load(PBR + "plastic_r.jpg"))
		shell.set_shader_parameter("logo_tex", load(LOGO_TEX))
		mi.set_surface_override_material(0, shell)
	var soft := mi.get_surface_override_material(1) as ShaderMaterial
	if soft == null:
		soft = ShaderMaterial.new()
		soft.shader = load(SOFT_SHADER)
		soft.set_shader_parameter("rubber_n", load(PBR + "rubber_n.jpg"))
		soft.set_shader_parameter("rubber_r", load(PBR + "rubber_r.jpg"))
		soft.set_shader_parameter("plastic_n", load(PBR + "plastic_n.jpg"))
		mi.set_surface_override_material(1, soft)
	var col := Color.html(str(look.get("helmet_col", "#f1f1ee")))
	var col2 := Color.html(str(_lk(look, "helmet_col2")))
	var fin: Array = FINISHES[0].p
	for f in FINISHES:
		if f.id == str(_lk(look, "helmet_finish")):
			fin = f.p
	shell.set_shader_parameter("base_col", col)
	shell.set_shader_parameter("col2", col2)
	shell.set_shader_parameter("pattern", int(_lk(look, "helmet_pat")))
	shell.set_shader_parameter("rough", fin[0])
	shell.set_shader_parameter("coat", fin[1])
	shell.set_shader_parameter("coat_rough", fin[2])
	shell.set_shader_parameter("metal", fin[3])
	shell.set_shader_parameter("flake", fin[4])
	shell.set_shader_parameter("carbon", fin[5])
	shell.set_shader_parameter("org", data.org)
	shell.set_shader_parameter("logo_c", Vector3(LOGO_C.x, LOGO_C.y, 0.0))
	shell.set_shader_parameter("bicolor_s", data.bicolor)
	# pastille ronde du jeu, côté gauche seulement (croquis validé)
	shell.set_shader_parameter("logo_on", 1.0 if bool(_lk(look, "helmet_logo")) else 0.0)
	var lum := col.get_luminance() if int(_lk(look, "helmet_pat")) != 3 else col2.get_luminance()
	shell.set_shader_parameter("logo_col", Color(0.05, 0.05, 0.06) if lum > 0.55 else Color(0.93, 0.93, 0.91))
	shell.set_shader_parameter("logo_ink", Color(0.93, 0.93, 0.91) if lum > 0.55 else Color(0.05, 0.05, 0.06))
	soft.set_shader_parameter("strap_col", Color.html(str(_lk(look, "helmet_strap"))))


## Pose (ou retire) le casque sur le squelette sk, ajusté à la tête head_mi.
## head_xf : normalisation déjà appliquée à la tête (repère de repos).
static func ensure(sk: Skeleton3D, head_mi: MeshInstance3D, head_xf: Transform3D, look: Dictionary, show: bool, _logo_tex: Texture2D) -> MeshInstance3D:
	var at := sk.get_node_or_null(ATTACH) as BoneAttachment3D
	if not show or head_mi == null or head_mi.mesh == null:
		if at != null:
			at.visible = false
		return null
	if at == null:
		at = BoneAttachment3D.new()
		at.name = ATTACH
		sk.add_child(at)
		at.bone_name = "Head"
		var m0 := MeshInstance3D.new()
		m0.name = NODE
		at.add_child(m0)
	at.visible = true
	var mi := at.get_node(NODE) as MeshInstance3D
	var ears := bool(_lk(look, "helmet_ears"))
	var key := str(head_mi.name)
	var ck := key + ("_e" if ears else "_n")
	if not _meshes.has(ck):
		var verts: PackedVector3Array = head_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if head_xf != Transform3D.IDENTITY:
			var v2 := PackedVector3Array()
			v2.resize(verts.size())
			for i in verts.size():
				v2[i] = head_xf * verts[i]
			verts = v2
		build(key, verts, ears)
	var data: Dictionary = _meshes[ck]
	if mi.mesh != data.mesh:
		mi.mesh = data.mesh
		mi.set_surface_override_material(0, null)
		mi.set_surface_override_material(1, null)
	var bi := sk.find_bone("Head")
	var xf0 := sk.get_bone_global_rest(bi).affine_inverse() if bi >= 0 else Transform3D.IDENTITY
	if not mi.has_meta("xf0"):
		mi.transform = xf0
	mi.set_meta("xf0", xf0)   # RiderLook.apply_gear_tune ajoute le réglage F4 par-dessus
	apply_look(mi, data, look)
	return mi


## Casque seul pour la boutique : maillage centré, posé sur une tête de référence.
static func center_of(mi: MeshInstance3D) -> Vector3:
	return mi.mesh.get_aabb().get_center() if mi != null and mi.mesh != null else Vector3.ZERO
