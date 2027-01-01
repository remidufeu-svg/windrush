extends RefCounted
## Accessoires de tête procéduraux (remi 21 déc.) :
##  - casquette trucker collector « WINDCHASERS lovers » : 6 pans (avant en sergé de coton, arrière
##    en filet), visière courbée surpiquée, bouton, ouverture snapback, écusson brodé
##    (assets/characters/custom/cap_patch_windchasers.png), tissu en shader (cap_fabric.gdshader)
##  - lunettes de soleil PAOLO (marque inventée) : monture acétate (translucide, noire, écaille...),
##    verres miroir irisés (glasses_lens.gdshader), branches qui suivent la tête et passent sur
##    l'oreille, charnières métal, logo PAOLO sur la branche
## 22 déc. : casquette et lunettes refaites de zéro aux cotes des croquis de remi (casquette v2,
## lunettes v2 : contours dans glasses_shape.gd), matières PBR, intérieur gris foncé texturé.
## Construits en code et ajustés à la tête affichée (carte de ImpactHelmet.measure), accrochés à
## l'os Head comme le casque. Pas de class_name : preload.

const GearMesh := preload("res://scripts/player/gear_mesh.gd")
const ImpactHelmet := preload("res://scripts/player/impact_helmet.gd")
const Shape := preload("res://scripts/player/glasses_shape.gd")
const Tuning := preload("res://scripts/core/tuning.gd")  # casque / gilet replacés en jeu (F4)
const CAP_SHADER := "res://shaders/cap_fabric.gdshader"
const FRAME_SHADER := "res://shaders/glasses_frame.gdshader"
const LENS_SHADER := "res://shaders/glasses_lens.gdshader"
const PATCH_TEX := "res://assets/characters/custom/cap_patch_windchasers.png"
const PAOLO_TEX := "res://assets/characters/custom/paolo_logo.png"
const ATTACH := "RiderAccAt"
const CAP_NODE := "RiderCap"
const GLASSES_NODE := "RiderGlasses"

const CAP_COLS := ["#16405a", "#101114", "#1d2c5e", "#7a1f22", "#3f4a2c", "#e9e4d6", "#c96a2b", "#5b6066"]
const CAP_MESH := ["#efe9dc", "#101114", "#d8d9d6", "#16405a", "#c96a2b"]
## Montures : id, libellé, couleur (alpha = opacité), rugosité, écaille.
const FRAMES := [
	{"id": "crystal", "label": "CRISTAL", "col": Color(0.36, 0.37, 0.39, 0.55), "rough": 0.4, "tort": 0.0},
	{"id": "black", "label": "NOIR", "col": Color(0.025, 0.025, 0.028, 1.0), "rough": 0.18, "tort": 0.0},
	{"id": "tortoise", "label": "ÉCAILLE", "col": Color(0.3, 0.15, 0.05, 0.92), "rough": 0.16, "tort": 1.0},
	{"id": "white", "label": "BLANC", "col": Color(0.9, 0.9, 0.88, 1.0), "rough": 0.3, "tort": 0.0},
	{"id": "blue", "label": "BLEU CRISTAL", "col": Color(0.2, 0.42, 0.7, 0.6), "rough": 0.25, "tort": 0.0},
]
## Verres : id, libellé, couleur haut, couleur bas, miroir (0 = fumé simple).
const LENSES := [
	{"id": "green", "label": "VERT IRISÉ", "a": Color(0.1, 0.85, 0.45), "b": Color(0.45, 0.2, 0.9), "mirror": 1.0},
	{"id": "blue", "label": "BLEU MIROIR", "a": Color(0.15, 0.55, 1.0), "b": Color(0.1, 0.2, 0.75), "mirror": 1.0},
	{"id": "gold", "label": "OR", "a": Color(1.0, 0.72, 0.2), "b": Color(0.95, 0.35, 0.12), "mirror": 1.0},
	{"id": "silver", "label": "ARGENT", "a": Color(0.85, 0.87, 0.9), "b": Color(0.6, 0.63, 0.68), "mirror": 1.0},
	{"id": "smoke", "label": "FUMÉ", "a": Color(0.05, 0.05, 0.05), "b": Color(0.03, 0.035, 0.04), "mirror": 0.0},
]
const DEFAULTS := {
	"cap": false, "cap_col": "#16405a", "cap_mesh": "#efe9dc",
	"glasses": false, "glasses_frame": "crystal", "glasses_lens": "green",
}

const PBR := "res://assets/textures/gear/"
const LOGO_TEX := "res://assets/characters/custom/logo_rond_windchasers.png"
const CM := 0.01

# --- casquette : cotes du croquis (cm), même repère que le casque (sommet du crâne) -----------
const CA := 9.25              # demi-largeur de la calotte
const CB := 11.35             # demi-longueur
const CZC := -0.95
const CNP := 2.3              # superellipse vue de dessus
const CZA := -1.6             # bouton
const CYT := 1.2              # sommet
const CYB := [[0.0, -9.2], [35.0, -9.45], [65.0, -10.1], [90.0, -10.6], [130.0, -11.3], [180.0, -11.8]]
const CMM := [[0.0, 2.9], [50.0, 2.8], [90.0, 2.7], [180.0, 2.5]]   # galbe des méridiens
const SEAM := 73.0            # couture toile / filet (degrés depuis l'avant)
const VIS_L := 6.8            # visière : avancée, demi-largeur, raccord, carrure du bout
const VIS_W := 9.45
const VIS_Z0 := 2.3
const VIS_N := 3.1
const VIS_T := 0.35
const VIS_A := 72.0
const OPEN_W := 4.6           # ouverture arrière
const CNA := 120
const CNR := 34

# --- lunettes : cotes du croquis (cm) ----------------------------------------------------------
const GS := 0.86              # échelle de la monture (remi : « bien trop grosse » à 1,0)
const GCM := CM * GS
const FD := 0.50              # épaisseur de la face
const BV := 0.055             # arête adoucie
const WRAP := 0.45 / 51.84    # flèche 0,45 aux extrémités
const TILT := 0.1405          # tangente de 8 degrés
const LCX := 3.69
const LCY := -2.33
const LENS_R := 9.5           # rayon de courbure du verre
const GTH := 0.135            # demi-épaisseur des branches
const FW := 0.0720

static var _caps := {}
static var _glasses := {}
static var _cap_shared := {}


static func _lk(look: Dictionary, key: String) -> Variant:
	return look.get(key, DEFAULTS.get(key))


# --- casquette -----------------------------------------------------------------------------

static func set_heads(_heads: Array) -> void:
	_cap_shared = {"ok": true}


## Rayon de la base depuis le bouton dans la direction phi (degrés).
static func _rb(phi: float) -> float:
	var s := sin(deg_to_rad(phi))
	var c := cos(deg_to_rad(phi))
	var lo := 0.0
	var hi := 30.0
	for i in 30:
		var k := (lo + hi) * 0.5
		if pow(absf(k * s / CA), CNP) + pow(absf((CZA + k * c - CZC) / CB), CNP) > 1.0:
			hi = k
		else:
			lo = k
	return lo


## Point de la calotte (cm) : t = azimut (rad), e = 0 au bord -> PI/2 au bouton.
static func _crown(t: float, e: float, r0: float) -> Vector3:
	var phi := absf(rad_to_deg(t))
	var yb := ImpactHelmet.curve(CYB, phi)
	var m := ImpactHelmet.curve(CMM, phi)
	var r := r0 * pow(maxf(cos(e), 0.0), 2.0 / m)
	return Vector3(r * sin(t), yb + (CYT - yb) * pow(maxf(sin(e), 0.0), 2.0 / m), CZA + r * cos(t))


static func _zbase(x: float) -> float:
	return CZC + CB * pow(maxf(1.0 - pow(minf(absf(x), CA - 0.15) / CA, CNP), 0.0), 1.0 / CNP)


static func build_cap(key: String, verts: PackedVector3Array) -> Dictionary:
	if _caps.has(key):
		return _caps[key]
	var fit := ImpactHelmet.measure(key, verts)
	var o := ImpactHelmet.org(fit)
	var ctr := o + Vector3(0.0, -6.0, CZC) * CM
	var crown := GearMesh.new()
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var rb := PackedFloat32Array()
	for c in CNA + 1:
		rb.append(_rb(absf(rad_to_deg(-PI + TAU * float(c) / float(CNA)))))
	# rangs du bord (r = CNR) vers le bouton (r = 0) ; UV = (azimut, 0 sommet -> 1 bord),
	# UV2 = (rayon horizontal, longueur depuis le bord) en mètres
	var grid := []
	for r in CNR + 1:
		var row := PackedVector3Array()
		for c in CNA + 1:
			row.append(o + _crown(-PI + TAU * float(c) / float(CNA), PI * 0.5 * (1.0 - float(r) / float(CNR)), rb[c]) * CM)
		grid.append(row)
	var acc := PackedFloat32Array()
	acc.resize(CNA + 1)
	var lens := []
	lens.resize(CNR + 1)
	for r in range(CNR, -1, -1):
		var l := PackedFloat32Array()
		for c in CNA + 1:
			if r < CNR:
				acc[c] += (grid[r][c] as Vector3).distance_to(grid[r + 1][c])
			l.append(acc[c])
		lens[r] = l
	for r in CNR + 1:
		for c in CNA + 1:
			var q: Vector3 = grid[r][c]
			pos.append(q)
			uvs.append(Vector2(-PI + TAU * float(c) / float(CNA), float(r) / float(CNR)))
			u2.append(Vector2(Vector2(q.x - o.x, q.z - o.z - CZA * CM).length(), lens[r][c]))
	crown.grid(CNR + 1, CNA + 1, pos, uvs, u2, PackedVector3Array(), ctr)

	# visière : du bas de la calotte au contour super-elliptique, précintrée, 3,5 mm d'épaisseur
	var bill := GearMesh.new()
	var nb := 72
	var nt := 16
	var tip := _zbase(0.0) + VIS_L
	var tops := PackedVector3Array()
	var bots := PackedVector3Array()
	var buv := PackedVector2Array()
	var bu2 := PackedVector2Array()
	for t_i in nt + 1:
		var t := float(t_i) / float(nt)
		for i in nb + 1:
			var u := float(i) / float(nb) * 2.0 - 1.0
			var tb := deg_to_rad(VIS_A * u)
			var bi := _crown(tb, 0.0, _rb(absf(VIS_A * u)))
			bi.x *= 0.995
			bi.z -= 0.03
			var th := PI * 0.5 * u
			var ox := VIS_W * signf(th) * pow(absf(sin(th)), 2.0 / VIS_N) * (1.0 - 0.045 * smoothstep(0.86, 1.0, absf(u)))
			var oz := VIS_Z0 + (tip - VIS_Z0) * pow(maxf(cos(th), 0.0), 2.0 / VIS_N)
			var x := lerpf(bi.x, ox, t)
			var z := lerpf(bi.z, oz, t)
			var ahead := maxf(z - _zbase(x), 0.0)
			var y := lerpf(bi.y, ImpactHelmet.curve(CYB, rad_to_deg(atan2(minf(absf(x), CA - 0.15), _zbase(x) - CZA))), minf(t * 2.0, 1.0))
			y += 0.10 - (0.14 + 0.17 * pow(absf(x) / VIS_W, 2.0)) * ahead
			# tranche arrondie : le dessus et le dessous se rejoignent au bord
			var l := Vector2(ox - bi.x, oz - bi.z).length()
			var de := (1.0 - t) * l
			var rd := 0.10 * pow(clampf(1.0 - de / 0.25, 0.0, 1.0), 2.0)
			tops.append(o + Vector3(x, y - rd, z) * CM)
			bots.append(o + Vector3(x, y - VIS_T + rd, z) * CM)
			buv.append(Vector2(u, t))
			bu2.append(Vector2(x, l * t) * CM)
	bill.grid(nt + 1, nb + 1, tops, buv, bu2, PackedVector3Array(), ctr + Vector3(0.0, -0.6, 0.12))
	var buv_b := buv.duplicate()
	for i in buv_b.size():
		buv_b[i] = Vector2(buv[i].x, -1.0 - buv[i].y)     # dessous de la visière
	bill.grid(nt + 1, nb + 1, bots, buv_b, bu2, PackedVector3Array(), ctr + Vector3(0.0, 0.6, 0.12))
	var ep := PackedVector3Array()
	var euv := PackedVector2Array()
	var eu2 := PackedVector2Array()
	for k in 3:
		for i in nb + 1:
			var j := nt * (nb + 1) + i
			var out_d := Vector3(tops[j].x - o.x, 0.0, tops[j].z - o.z - 0.05).normalized()
			ep.append(tops[j].lerp(bots[j], 0.5 * float(k)) + out_d * (0.0008 if k == 1 else 0.0))
			euv.append(Vector2(0.0, 1.0))
			eu2.append(Vector2(tops[j].x, 0.0015 * float(k)))
	bill.grid(3, nb + 1, ep, euv, eu2, PackedVector3Array(), ctr)

	# bord de la calotte (jonc de tissu), bouton recouvert
	var trim := GearMesh.new()
	var rp := PackedVector3Array()
	var half := asin(OPEN_W / _rb(170.0))
	for i in 97:
		var t := lerpf(-PI + half, PI - half, float(i) / 96.0)
		var q := _crown(t, 0.0, _rb(absf(rad_to_deg(t))))
		rp.append(o + (q + Vector3(-sin(t) * 0.08, 0.05, -cos(t) * 0.08)) * CM)
	trim.tube(rp, 0.0017, 2.0, 6)
	trim.pebble(o + Vector3(0.0, CYT + 0.05, CZA) * CM, Vector3(0.0075, 0.0, 0.0), Vector3(0.0, 0.0, 0.0075), Vector3(0.0, 0.0044, 0.0), 2.0, 2.2, 9, 24)

	# fermeture à pressions : sangle de 1,7 sous l'arche
	var snap := GearMesh.new()
	var sp := PackedVector3Array()
	var so := PackedVector3Array()
	for i in 21:
		var t := PI + (float(i) / 20.0 - 0.5) * 2.0 * (half + 0.09)
		var ph := absf(rad_to_deg(wrapf(t, -PI, PI)))
		var r := _rb(ph) - 0.06
		sp.append(o + Vector3(r * sin(t), ImpactHelmet.curve(CYB, ph) + 1.0, CZA + r * cos(t)) * CM)
		so.append(Vector3(sin(t), 0.0, cos(t)))
	snap.ribbon(sp, so, 0.017, 3.0, 0.0)
	for i in range(3, 18, 2):
		snap.pebble(sp[i] + so[i] * 0.0010, so[i].cross(Vector3.UP) * 0.0021, Vector3(0.0, 0.0021, 0.0), so[i] * 0.0013, 3.0, 2.3, 6, 12)

	var mesh := ArrayMesh.new()
	crown.commit(mesh)
	bill.commit(mesh)
	trim.commit(mesh)
	snap.commit(mesh)
	# oeillets : 2 sur le pan avant, 1 par pan de filet
	var eyes := PackedVector3Array()
	for ey in [[23.0, 0.80], [100.0, 0.76], [153.0, 0.76]]:
		eyes.append(_crown(deg_to_rad(ey[0]), ey[1], _rb(ey[0])))
	var tag := _crown(deg_to_rad(SEAM - 0.9), 0.07, _rb(SEAM))
	var out := {"mesh": mesh, "center": ctr, "org": o, "eyes": eyes, "tag": tag}
	_caps[key] = out
	return out


static func _cap_look(mi: MeshInstance3D, look: Dictionary, data: Dictionary) -> void:
	var col := Color.html(str(_lk(look, "cap_col")))
	var mesh_col := Color.html(str(_lk(look, "cap_mesh")))
	for i in 4:
		var m := mi.get_surface_override_material(i) as ShaderMaterial
		if m == null:
			m = ShaderMaterial.new()
			m.shader = load(CAP_SHADER)
			m.set_shader_parameter("part", i)
			m.set_shader_parameter("patch_tex", load(PATCH_TEX))
			m.set_shader_parameter("logo_tex", load(LOGO_TEX))
			for nm in ["twill_n", "twill_a", "knit_n", "knit_a", "plastic_n"]:
				m.set_shader_parameter(nm, load(PBR + nm + ".jpg"))
			mi.set_surface_override_material(i, m)
		m.set_shader_parameter("base_col", col)
		m.set_shader_parameter("mesh_col", mesh_col)
		m.set_shader_parameter("org", data.org)
		m.set_shader_parameter("eyes", data.eyes)
		m.set_shader_parameter("tag_c", data.tag)


# --- lunettes ------------------------------------------------------------------------------

## Point de la face (cm, repère de la monture : x depuis l'axe, y sous le haut, z vers l'avant).
static func _gp(p: Vector2, z: float, o: Vector3) -> Vector3:
	return o + Vector3(p.x, p.y, z - WRAP * p.x * p.x + p.y * TILT) * GCM


static func _gn(x: float) -> Vector3:
	return Vector3(2.0 * WRAP * x, -TILT, 1.0).normalized()


## Tour d'un contour (ferme) : arêtes adoucies devant et derrière. inner : le bord regarde le verre.
static func _wall(g: GearMesh, big: PackedVector2Array, small: PackedVector2Array, o: Vector3, mir: float, away: Vector3) -> void:
	var n := big.size()
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var nr := PackedVector3Array()
	# big = contour de la tranche, small = même contour décalé dans la matière
	for row in 6:
		var z: float = [0.0, -BV * 0.35, -BV, -FD + BV, -FD + BV * 0.35, -FD][row]
		var k: float = [0.0, 0.7, 1.0, 1.0, 0.7, 0.0][row]
		var nz: float = [1.0, 0.75, 0.0, 0.0, -0.75, -1.0][row]
		for i in n + 1:
			var a := small[i % n].lerp(big[i % n], k)
			var d := (big[i % n] - small[i % n]).normalized()
			pos.append(_gp(Vector2(a.x * mir, a.y), z, o))
			nr.append((Vector3(d.x * mir, d.y, 0.0) * sqrt(1.0 - nz * nz) + _gn(a.x * mir) * nz).normalized())
			uvs.append(Vector2(float(i) / float(n), float(row) / 5.0))
			u2.append(Vector2(0.0, 0.0))
	g.grid(6, n + 1, pos, uvs, u2, nr, away)


static func build_glasses(key: String, verts: PackedVector3Array) -> Dictionary:
	if _glasses.has(key):
		return _glasses[key]
	var fit := ImpactHelmet.measure(key, verts)
	var axz: float = fit.axz
	# bout du nez puis ligne des yeux
	var nose := Vector3(0.0, 0.0, -1e9)
	for p in verts:
		if absf(p.x) < 0.02 and p.z > nose.z and p.y < float(fit.top) - 0.09:
			nose = p
	var ey := nose.y + 0.036
	var oy := ey + 0.0195 * GS          # haut de la monture : les yeux tombent au centre des verres
	# face au plus près du visage sans toucher sourcils, cils ni arête du nez
	# (seule la matière compte : le nez passe librement dans l'échancrure du pont)
	var z0 := -1e9
	for p in verts:
		var q := Vector2(p.x / GCM, (p.y - oy) / GCM)
		if absf(q.x) > 7.0 or q.y > 0.05 or q.y < -5.0 or p.z < axz or not Geometry2D.is_point_in_polygon(q, Shape.OUT):
			continue
		var lens := Geometry2D.is_point_in_polygon(Vector2(absf(q.x), q.y), Shape.LENS)
		var need := p.z + ((0.22 if lens else FD) + WRAP * q.x * q.x - q.y * TILT) * GCM
		# appuis du nez : la peau s'écrase un peu ; ailleurs 1,5 mm de jour
		need += -0.0050 if absf(q.x) < 1.9 else (0.0010 if lens else -0.0010)
		z0 = maxf(z0, need)
	var o := Vector3(0.0, oy, z0)
	var fr := GearMesh.new()
	var ln := GearMesh.new()
	var no := Shape.OUT.size()
	var nl := Shape.LENS.size()
	# faces avant et arrière (triangles précalculés)
	for side in 2:
		var base := fr.v.size()
		var z := 0.0 if side == 0 else -FD
		for k in no + 2 * nl:
			var q: Vector2 = Shape.OUT_IN[k] if k < no else Shape.LENS_OUT[(k - no) % nl]
			if k >= no + nl:
				q.x = -q.x
			fr.v.append(_gp(q, z, o))
			var nn := _gn(q.x) * (1.0 if side == 0 else -1.0)
			fr.n.append(nn)
			fr.t.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
			fr.uv.append(q)
			fr.uv2.append(Vector2(0.0, 0.0))
		for i in range(0, Shape.FACE_IDX.size(), 3):
			var a := base + Shape.FACE_IDX[i]
			var b := base + Shape.FACE_IDX[i + 1]
			var c := base + Shape.FACE_IDX[i + 2]
			var gnn := (fr.v[b] - fr.v[a]).cross(fr.v[c] - fr.v[a])
			if gnn.dot(fr.n[a]) > 0.0:
				fr.idx.append_array(PackedInt32Array([a, c, b]))
			else:
				fr.idx.append_array(PackedInt32Array([a, b, c]))
	_wall(fr, Shape.OUT, Shape.OUT_IN, o, 1.0, o)
	for sgn in [1.0, -1.0]:
		_wall(fr, Shape.LENS, Shape.LENS_OUT, o, sgn, o)
		# verre galbé, enchâssé 1,2 mm derrière la face
		var cc := Vector2(LCX, LCY)
		var pos := PackedVector3Array()
		var uvs := PackedVector2Array()
		var u2 := PackedVector2Array()
		var nr := PackedVector3Array()
		var lr := 10
		for r in lr + 1:
			var k := float(r) / float(lr)
			for i in nl + 1:
				var e := Shape.LENS[i % nl] + (Shape.LENS_OUT[i % nl] - Shape.LENS[i % nl]) * 0.4
				var p := cc + (e - cc) * k
				var d := p - cc
				var bulge := 0.10 * (1.0 - k * k)
				pos.append(_gp(Vector2(p.x * sgn, p.y), -0.17 + bulge, o))
				nr.append((_gn(p.x * sgn) + Vector3(d.x * sgn, d.y, 0.0) / LENS_R).normalized())
				uvs.append(Vector2((p.x - 0.98) / 5.24, (p.y + 4.63) / 4.33))
				u2.append(Vector2(k, sgn))
		ln.grid(lr + 1, nl + 1, pos, uvs, u2, nr, Vector3(sgn * LCX * GCM, oy - 0.023, z0 - 0.3))
		# 2 rivets métal sur le tenon
		for py in [-0.72, -1.10]:
			fr.pebble(_gp(Vector2(sgn * 6.74, py), 0.005, o), Vector3(0.0008, 0.0, 0.0), Vector3(0.0, 0.0008, 0.0), Vector3(0.0, 0.0, 0.00045), 2.0, 2.0, 6, 14)
		# branche : droite de la charnière à l'oreille, puis spatule qui plonge derrière
		var h0 := _gp(Vector2(sgn * 6.98, -0.98), -FD + 0.06, o)
		var x0 := absf(h0.x)
		var zf := h0.z
		var y_ear := _ear_top(verts, sgn, axz, ey)
		var y_rest := minf(y_ear, ey - 0.001) + 0.003
		var z_ear := axz + 0.004
		var span := zf - z_ear
		var xe := x0 - 0.012
		var zs := zf - 0.012
		while zs > z_ear - 0.004:
			var yy := lerpf(h0.y, y_rest, clampf((zf - zs) / span, 0.0, 1.0))
			var sx := _side_x(verts, sgn, yy - 0.003, yy + 0.008, zs)
			if sx > 0.0:
				var tt := (zf - zs) / span
				xe = maxf(xe, (sx + 0.0024 - x0 * (1.0 - tt)) / tt)
			zs -= 0.003
		var path := PackedVector3Array([h0])
		var hs := PackedFloat32Array([0.0106])
		for j in range(1, 21):
			var tt := float(j) / 20.0
			path.append(Vector3(sgn * lerpf(x0, xe, tt), lerpf(h0.y, y_rest, tt), lerpf(zf, z_ear, tt)))
			hs.append(lerpf(0.0106, 0.0072, smoothstep(0.1, 0.95, tt)))
		var p1 := path[path.size() - 1]
		var dir := (p1 - path[path.size() - 4]).normalized()
		var p2 := Vector3(p1.x - sgn * 0.016, p1.y - 0.020, p1.z - 0.036)
		var pc := p1 + dir * 0.016
		for j in range(1, 25):
			var tt := float(j) / 24.0
			path.append(p1 * (1.0 - tt) * (1.0 - tt) + pc * 2.0 * tt * (1.0 - tt) + p2 * tt * tt)
			hs.append(lerpf(0.0072, 0.0090, smoothstep(0.2, 0.75, tt)) * sqrt(maxf(1.0 - pow(clampf((tt - 0.80) / 0.20, 0.0, 1.0), 2.4) * 0.86, 0.0)))
		_temple(fr, path, hs, sgn)
		# charnière métal visible à la jonction
		var hp := path[1].lerp(path[2], 0.3)
		fr.pebble(hp - Vector3(sgn * 0.0016, 0.0, 0.0), Vector3(0.0012, 0.0, 0.0), Vector3(0.0, 0.0030, 0.0), Vector3(0.0, 0.0, 0.0026), 2.0, 4.0, 6, 12)
	var mesh := ArrayMesh.new()
	fr.commit(mesh)
	ln.commit(mesh)
	var out := {"mesh": mesh, "pivot": Vector3(0.0, oy - 0.012, z0)}   # pivot F4 : le pont
	_glasses[key] = out
	return out


## Plus grand |x| de la tête (côté sgn) dans la tranche de hauteur [y0, y1] autour de z.
static func _side_x(verts: PackedVector3Array, sgn: float, y0: float, y1: float, z: float) -> float:
	var sx := 0.0
	for p in verts:
		if p.x * sgn > 0.0 and p.y > y0 and p.y < y1 and absf(p.z - z) < 0.006:
			sx = maxf(sx, absf(p.x))
	return sx


## Haut de l'oreille : première hauteur (en descendant) où la tête s'élargit d'un coup.
static func _ear_top(verts: PackedVector3Array, sgn: float, axz: float, ey: float) -> float:
	var prof := []
	var y := ey + 0.035
	while y > ey - 0.03:
		var mx := 0.0
		for p in verts:
			if p.x * sgn > 0.0 and absf(p.y - y) < 0.0025 and p.z < axz + 0.025 and p.z > axz - 0.06:
				mx = maxf(mx, absf(p.x))
		prof.append([y, mx])
		y -= 0.003
	for i in range(4, prof.size()):
		if float(prof[i][1]) - float(prof[i - 4][1]) > 0.006:
			return float(prof[i][0])
	return ey + 0.004


## Branche : section rectangulaire à arêtes chanfreinées (3,2 mm x hs) le long du chemin.
## UV2.x = 1 sur la face extérieure (logo PAOLO), UV.x = distance depuis la face, UV2.y = côté.
static func _temple(g: GearMesh, path: PackedVector3Array, hs: PackedFloat32Array, sgn: float) -> void:
	var cnt := path.size()
	var th := GTH * CM
	var cb := 0.0005
	var along := PackedFloat32Array()
	along.resize(cnt)
	for i in range(1, cnt):
		along[i] = along[i - 1] + path[i].distance_to(path[i - 1])
	# (côté, haut) des 8 arêtes, puis une bande par face avec sa normale propre
	for f in 8:
		var pos := PackedVector3Array()
		var uvs := PackedVector2Array()
		var u2 := PackedVector2Array()
		var nr := PackedVector3Array()
		for k in 2:
			for i in cnt:
				var tg := (path[mini(i + 1, cnt - 1)] - path[maxi(i - 1, 0)]).normalized()
				var side := tg.cross(Vector3.UP).normalized()
				if side.x * sgn < 0.0:
					side = -side
				var up := side.cross(tg).normalized()
				if up.y < 0.0:
					up = -up
				var hh := hs[i] * 0.5
				var ring := [Vector2(th, hh - cb), Vector2(th, -hh + cb), Vector2(th - cb, -hh), Vector2(-th + cb, -hh),
						Vector2(-th, -hh + cb), Vector2(-th, hh - cb), Vector2(-th + cb, hh), Vector2(th - cb, hh)]
				var a: Vector2 = ring[f]
				var b: Vector2 = ring[(f + 1) % 8]
				var q := a if k == 0 else b
				var d := b - a
				var n2 := Vector2(-d.y, d.x).normalized()
				if n2.dot(a + b) < 0.0:
					n2 = -n2
				pos.append(path[i] + side * q.x + up * q.y)
				nr.append((side * n2.x + up * n2.y).normalized())
				uvs.append(Vector2(along[i], float(k)))
				u2.append(Vector2(1.0 if f == 0 else 0.0, sgn))
		g.grid(2, cnt, pos, uvs, u2, nr, path[cnt / 2] - Vector3(sgn * 0.05, 0.0, 0.0))
	var e := path[cnt - 1]
	g.pebble(e, Vector3(th * 0.96, 0.0, 0.0), Vector3(0.0, 0.0011, -0.0011) * (hs[cnt - 1] / 0.0031), Vector3(0.0, -0.0004, -0.0007), 0.0, 2.4, 7, 14)


static func _glasses_look(mi: MeshInstance3D, look: Dictionary) -> void:
	var fm := mi.get_surface_override_material(0) as ShaderMaterial
	if fm == null:
		fm = ShaderMaterial.new()
		fm.shader = load(FRAME_SHADER)
		fm.set_shader_parameter("logo_tex", load(PAOLO_TEX))
		mi.set_surface_override_material(0, fm)
	var lm := mi.get_surface_override_material(1) as ShaderMaterial
	if lm == null:
		lm = ShaderMaterial.new()
		lm.shader = load(LENS_SHADER)
		mi.set_surface_override_material(1, lm)
	var f: Dictionary = FRAMES[0]
	for x in FRAMES:
		if x.id == str(_lk(look, "glasses_frame")):
			f = x
	var l: Dictionary = LENSES[0]
	for x in LENSES:
		if x.id == str(_lk(look, "glasses_lens")):
			l = x
	fm.set_shader_parameter("frame_col", f.col)
	fm.set_shader_parameter("rough", f.rough)
	fm.set_shader_parameter("tortoise", f.tort)
	var c: Color = f.col
	fm.set_shader_parameter("logo_col", Color(0.05, 0.05, 0.06) if c.get_luminance() > 0.5 and c.a > 0.9 else Color(0.92, 0.92, 0.9))
	lm.set_shader_parameter("col_a", l.a)
	lm.set_shader_parameter("col_b", l.b)
	lm.set_shader_parameter("mirror", l.mirror)


# --- pose sur le squelette -----------------------------------------------------------------

static func _head_verts(head_mi: MeshInstance3D, head_xf: Transform3D) -> PackedVector3Array:
	var verts: PackedVector3Array = head_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if head_xf == Transform3D.IDENTITY:
		return verts
	var v2 := PackedVector3Array()
	v2.resize(verts.size())
	for i in verts.size():
		v2[i] = head_xf * verts[i]
	return v2


## Réglage F4 (PERSONNAGE > ÉQUIPEMENT) : position, rotation, taille autour du pont ou de la calotte.
static func apply_tune(mi: MeshInstance3D) -> void:
	if mi.has_meta("xf0"):
		mi.transform = (mi.get_meta("xf0") as Transform3D) * Tuning.gear_xform("cap" if mi.name == CAP_NODE else "glasses", mi.get_meta("pivot"))


## Pose (ou retire) casquette et lunettes sur le squelette sk, ajustées à la tête head_mi.
static func ensure(sk: Skeleton3D, head_mi: MeshInstance3D, head_xf: Transform3D, look: Dictionary,
		show_cap: bool, show_glasses: bool) -> void:
	var at := sk.get_node_or_null(ATTACH) as BoneAttachment3D
	if (not show_cap and not show_glasses) or head_mi == null or head_mi.mesh == null:
		if at != null:
			at.visible = false
		return
	if at == null:
		at = BoneAttachment3D.new()
		at.name = ATTACH
		sk.add_child(at)
		at.bone_name = "Head"
		for nm in [CAP_NODE, GLASSES_NODE]:
			var m0 := MeshInstance3D.new()
			m0.name = nm
			at.add_child(m0)
	at.visible = true
	var bi := sk.find_bone("Head")
	var xf0 := sk.get_bone_global_rest(bi).affine_inverse() if bi >= 0 else Transform3D.IDENTITY
	var key := str(head_mi.name)
	var verts := PackedVector3Array()
	if (show_cap and not _caps.has(key)) or (show_glasses and not _glasses.has(key)):
		verts = _head_verts(head_mi, head_xf)
	var cap := at.get_node(CAP_NODE) as MeshInstance3D
	cap.visible = show_cap
	if show_cap:
		var d := build_cap(key, verts)
		if cap.mesh != d.mesh:
			cap.mesh = d.mesh
		cap.set_meta("xf0", xf0)
		cap.set_meta("pivot", d.center)
		apply_tune(cap)
		_cap_look(cap, look, d)
	var gl := at.get_node(GLASSES_NODE) as MeshInstance3D
	gl.visible = show_glasses
	if show_glasses:
		var d := build_glasses(key, verts)
		if gl.mesh != d.mesh:
			gl.mesh = d.mesh
		gl.set_meta("xf0", xf0)
		gl.set_meta("pivot", d.pivot)
		apply_tune(gl)
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_glasses_look(gl, look)
