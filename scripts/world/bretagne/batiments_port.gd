extends RefCounted
## Bâtiments ordinaires d'un port breton d'après-guerre (remi 25 déc. : « pas que des vieilles maisons clichés »,
## « bâtiments moins beaux, année 50 ») : criée, conserverie, hangar en tôle, immeuble de la reconstruction,
## pavillon, café, garages, transformateur, château d'eau, poteau, fatras de quai.
## Variantes de maisons.gd : mêmes repères (façade vers -Z, sol à y = 0), même matériau, même MultiMesh.

## Emprises : Maisons.EMPRISES.
const CREPI := 11
const TOLE := 12
const BETON := 13
const FIBRO := 14
const BAS := -3.2     # les grandes emprises rattrapent la pente
const ROUILLE := Color(0.23, 0.10, 0.045)
const TOLE_VERTE := Color(0.23, 0.30, 0.27)
const TOLE_GRISE := Color(0.36, 0.38, 0.38)

static var _m: GDScript

static func dessiner(b, nom: String) -> void:
	_m = load("res://scripts/world/bretagne/maisons.gd")
	match nom:
		"criee": _criee(b)
		"conserverie": _conserverie(b)
		"hangar": _hangar(b)
		"immeuble": _immeuble(b)
		"pavillon": _pavillon(b)
		"cafe": _cafe(b)
		"garages": _garages(b)
		"transfo": _transfo(b)
		"chateau_eau": _chateau_eau(b)
		"poteau": _poteau(b)
		"fatras": _fatras(b)
	b.remap = {}


# ---------------------------------------------------------------- outils
static func _f(u: float, y: float, w: float, h: float, volets := false) -> Dictionary:
	return {"u": u, "y": y, "w": w, "h": h, "type": "f", "volets": volets, "entour": "beton"}

static func _p(u: float, w := 0.95, h := 2.1, type := "porte") -> Dictionary:
	return {"u": u, "y": 0.05, "w": w, "h": h, "type": type, "entour": "beton"}

## quatre murs L x D de hauteur H, percés ; pignons montés jusqu'au faîtage si fait > H. baies : n, s, e, w
static func _murs(b, L: float, D: float, H: float, fait: float, mat: int, baies: Dictionary) -> void:
	for k: Array in [["n", Vector3(0, 0, -D / 2), Vector3(0, 0, -1), L], ["s", Vector3(0, 0, D / 2), Vector3(0, 0, 1), L],
			["e", Vector3(L / 2, 0, 0), Vector3(1, 0, 0), D], ["w", Vector3(-L / 2, 0, 0), Vector3(-1, 0, 0), D]]:
		var W: float = k[3]
		var pignon: bool = k[0] in ["e", "w"] and fait > H
		var trous := []
		if not b.loin:
			for o: Dictionary in baies.get(k[0], []):
				trous.append([o.u - o.w / 2, o.u + o.w / 2, o.y, o.y + o.h])
		b.avec(_m._mur(k[1], k[2]), func():
			_m._paroi(b, BAS, [H, fait] if pignon else [H], func(y: float) -> Array:
				var r := maxf(y - H, 0.0) / maxf(fait - H, 0.01) * W / 2
				return [-W / 2 + r, W / 2 - r], trous, mat, H)
			for o: Dictionary in baies.get(k[0], []):
				_m._baie(b, o))

## toit à deux pentes : plaques débordantes, tranche visible
static func _deux_pentes(b, L: float, D: float, H: float, fait: float, mat: int, col: Color, deb := 0.4) -> void:
	var x := L / 2 + 0.3
	var p := (fait - H) / (D / 2)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(x * s, H - deb * p + 0.1, (D / 2 + deb) * s)
		var c := Vector3(-x * s, a.y, a.z)
		var e := Vector3(-x * s, fait + 0.1, 0)
		var f := Vector3(x * s, fait + 0.1, 0)
		b.quad(c, a, f, e, mat, col)
		var dn := Vector3(0, -0.12, 0)
		b.quad(c + dn, a + dn, a, c, mat, col * 0.7)
		b.quad(e + dn, f + dn, a + dn, c + dn, mat, col * 0.35)
		b.quad(a + dn, f + dn, f, a, mat, col * 0.8)
		b.quad(e + dn, c + dn, c, e, mat, col * 0.8)

static func _dalle(b, L: float, D: float, y: float, deb := 0.35, ep := 0.28) -> void:
	b.boite(Vector3(-L / 2 - deb, y, -D / 2 - deb), Vector3(L / 2 + deb, y + ep, D / 2 + deb), BETON, Color.GRAY, "nsewtb")

static func _fut(b, c: Vector3, r0: float, r1: float, y0: float, y1: float, n: int, mat: int, col := Color.GRAY) -> void:
	for i in n:
		var a := TAU * i / n
		var d := TAU * (i + 1) / n
		var p := Vector3(cos(a), 0, -sin(a))
		var q := Vector3(cos(d), 0, -sin(d))
		b.quad(c + p * r0 + Vector3.UP * y0, c + q * r0 + Vector3.UP * y0, c + q * r1 + Vector3.UP * y1, c + p * r1 + Vector3.UP * y1, mat, col)

## porte coulissante de tôle ou rideau, rail au-dessus. repère de façade -Z
static func _coulissante(b, x: float, w: float, h: float, z: float, col: Color) -> void:
	b.boite(Vector3(x - w / 2, 0.05, z - 0.1), Vector3(x + w / 2, h, z), TOLE, col, "newt")
	b.boite(Vector3(x - w / 2 - 0.3, h, z - 0.16), Vector3(x + w / 2 + w * 0.6, h + 0.14, z), TOLE, ROUILLE, "newtb")

## châssis d'atelier : carreaux dans une ouverture sombre
static func _verriere(b, o: Vector3, dx: Vector3, w: float, h: float, nx: int, ny: int) -> void:
	if b.loin:
		nx = maxi(nx / 3, 1)
		ny = 1
	for i in nx:
		for j in ny:
			var a := o + dx * (w * i / nx + 0.03) + Vector3.UP * (h * j / ny + 0.03)
			var u := dx * (w / nx - 0.06)
			var v := Vector3.UP * (h / ny - 0.06)
			b.quad(a, a + u, a + u + v, a + v, 6, Color(b.r.randf(), 0.5, 0.5), 0.8, 0.0, [Vector2(0.4, 0.4), Vector2(0.6, 0.4), Vector2(0.6, 0.6), Vector2(0.4, 0.6)])


# ---------------------------------------------------------------- bâtiments
## halle à marée : ossature de béton, toit terrasse, auvent sur le quai, une travée sur deux ouverte
static func _criee(b) -> void:
	var L := 34.0; var D := 11.0; var H := 5.2
	b.avec(Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.5)), func():
		_murs(b, L, D, H, H, CREPI, {"s": [_f(-12, 2.6, 2.4, 1.1), _f(-6, 2.6, 2.4, 1.1), _p(0.0, 1.0, 2.1), _f(6, 2.6, 2.4, 1.1), _f(12, 2.6, 2.4, 1.1)]})
		_dalle(b, L, D, H)
		b.boite(Vector3(-7.0, H + 0.28, -D / 2 - 0.3), Vector3(7.0, H + 1.35, -D / 2 + 0.05), 9, Color(0.07, 0.12, 0.15))     # acrotère de l'enseigne
		b.boite(Vector3(9, H + 0.28, 0), Vector3(12.5, H + 2.3, 3.2), BETON)                                             # édicule
		for i in 8:
			var x := -L / 2 + 0.25 + (L - 0.5) * i / 7
			b.boite(Vector3(x - 0.22, BAS, -D / 2 - 0.18), Vector3(x + 0.22, H, -D / 2 + 0.02), BETON, Color.GRAY, "new")
			b.boite(Vector3(x - 0.14, BAS, -D / 2 - 2.9), Vector3(x + 0.14, 3.55, -D / 2 - 2.6), BETON, Color.GRAY, "nsew")
		b.boite(Vector3(-L / 2 - 0.3, 3.55, -D / 2 - 3.1), Vector3(L / 2 + 0.3, 3.78, -D / 2), BETON, Color.GRAY, "newtb")   # auvent
		for i in 7:
			var x := -L / 2 + 0.25 + (L - 0.5) * (i + 0.5) / 7
			if i in [1, 3, 5]:
				b.boite(Vector3(x - 1.9, 0.05, -D / 2 - 0.02), Vector3(x + 1.9, 3.1, -D / 2), 9, Color(0.035, 0.038, 0.04), "n")
				b.boite(Vector3(x - 1.9, 2.3, -D / 2 - 0.12), Vector3(x + 1.9, 3.15, -D / 2 - 0.02), TOLE, TOLE_VERTE, "newb")
			else:
				_coulissante(b, x, 3.8, 3.1, -D / 2, TOLE_VERTE if i != 4 else TOLE_GRISE)
			_verriere(b, Vector3(x + 1.9, 4.0, -D / 2 - 0.02), Vector3.LEFT, 3.8, 0.85, 6, 1))

## usine à sardines : trois sheds, crépi sale, cheminée
static func _conserverie(b) -> void:
	var L := 26.0; var D := 17.0; var H := 4.4
	_murs(b, L, D, H, H, CREPI, {"n": [_f(-10.4, 1.4, 2.6, 1.7), _f(-6.6, 1.4, 2.6, 1.7), _p(-3.2, 1.1, 2.2), _f(6.4, 1.4, 2.6, 1.7), _f(10.2, 1.4, 2.6, 1.7)],
		"s": [_f(-9, 1.6, 2.6, 1.5), _f(-3, 1.6, 2.6, 1.5), _f(3, 1.6, 2.6, 1.5), _f(9, 1.6, 2.6, 1.5)], "w": [_f(-3, 1.6, 2.6, 1.5), _f(3, 1.6, 2.6, 1.5)]})
	_coulissante(b, 1.6, 3.4, 3.2, -D / 2, TOLE_GRISE)
	for i in 4:
		var x0 := -L / 2 + L * i / 4
		var x1 := x0 + L / 4
		var top := H + 2.7
		b.quad(Vector3(x0, H, D / 2), Vector3(x1, H, D / 2), Vector3(x0, top, D / 2), Vector3(x0, top, D / 2), CREPI)
		b.quad(Vector3(x1, H, -D / 2), Vector3(x0, H, -D / 2), Vector3(x0, top, -D / 2), Vector3(x0, top, -D / 2), CREPI)
		b.quad(Vector3(x1, H + 0.05, D / 2 + 0.2), Vector3(x1, H + 0.05, -D / 2 - 0.2), Vector3(x0, top + 0.08, -D / 2 - 0.2), Vector3(x0, top + 0.08, D / 2 + 0.2), FIBRO)
		b.quad(Vector3(x0, H, -D / 2), Vector3(x0, H, D / 2), Vector3(x0, top, D / 2), Vector3(x0, top, -D / 2), BETON)
		_verriere(b, Vector3(x0 - 0.03, H + 0.7, -D / 2 + 0.6), Vector3(0, 0, 1), D - 1.2, 1.7, 15, 2)
	_fut(b, Vector3(L / 2 - 2.6, 0, D / 2 - 2.6), 0.85, 0.55, H, 17.0, 6 if b.loin else 14, BETON)
	_fut(b, Vector3(L / 2 - 2.6, 0, D / 2 - 2.6), 0.66, 0.66, 16.4, 17.1, 6 if b.loin else 14, TOLE, ROUILLE)

## hangar de coopérative : bardage de tôle rouillé, soubassement de parpaings, toit de fibrociment
static func _hangar(b) -> void:
	var L := 18.0; var D := 12.0; var H := 4.6; var F := 7.0
	_murs(b, L, D, H, F, TOLE, {})
	for q: Array in [[Vector3(-L / 2 - 0.06, BAS, -D / 2 - 0.06), Vector3(-4.6, 1.0, -D / 2 + 0.1)], [Vector3(2.6, BAS, -D / 2 - 0.06), Vector3(L / 2 + 0.06, 1.0, -D / 2 + 0.1)],
			[Vector3(-L / 2 - 0.06, BAS, D / 2 - 0.1), Vector3(L / 2 + 0.06, 1.0, D / 2 + 0.06)],
			[Vector3(-L / 2 - 0.06, BAS, -D / 2), Vector3(-L / 2 + 0.1, 1.0, D / 2)], [Vector3(L / 2 - 0.1, BAS, -D / 2), Vector3(L / 2 + 0.06, 1.0, D / 2)]]:
		b.boite(q[0], q[1], BETON)
	_deux_pentes(b, L, D, H, F, FIBRO, Color.GRAY)
	b.boite(Vector3(-4.6, 0.05, -D / 2 - 0.03), Vector3(-1.0, 3.9, -D / 2), 9, Color(0.03, 0.032, 0.034), "n")
	_coulissante(b, 0.8, 3.6, 3.9, -D / 2, Color(0.20, 0.27, 0.33))
	_verriere(b, Vector3(7.6, 2.2, -D / 2 - 0.04), Vector3.LEFT, 3.4, 1.2, 5, 2)
	_verriere(b, Vector3(-5.2, 2.2, -D / 2 - 0.04), Vector3.LEFT, 2.8, 1.2, 4, 2)

## petit immeuble de la reconstruction : trois niveaux d'enduit, balcons de béton, volets de fer
static func _immeuble(b) -> void:
	var L := 18.0; var D := 9.0
	var av := [_p(0.0, 1.3, 2.3)]
	var ar := []
	for n in 3:
		for u: float in [-7.2, -4.4, 4.4, 7.2]:
			av.append(_f(u, 0.95 + 2.85 * n, 1.25, 1.35, true))
			ar.append(_f(u * 0.95, 0.95 + 2.85 * n, 1.1, 1.25))
		if n > 0:
			av.append(_f(0.0, 2.0 + 2.85 * n - 1.2, 0.9, 1.7))
	b.remap = {_m.MUR: CREPI, _m.TAILLE: BETON, _m.ENDUIT: CREPI}
	_m._corps(b, {"L": L, "D": D, "H": 8.7, "pente": 36.0, "chaines": false, "entour": "beton", "faitage": "zinc", "fleche": 0.0, "corniche": true,
		"av": av, "ar": ar, "pe": [_f(0, 4.0, 0.7, 1.0), _f(0, 6.8, 0.7, 1.0)], "po": [],
		"chem": [[5.4, 1.5, 0.7, 4], [-5.4, 1.5, 0.7, 4]]})
	b.remap = {}
	b.boite(Vector3(-1.5, 2.55, -D / 2 - 0.95), Vector3(1.5, 2.68, -D / 2), BETON, Color.GRAY, "newtb")
	for n: int in [1, 2]:
		for u: float in [-4.4, 4.4]:
			var y := 0.72 + 2.85 * n
			b.boite(Vector3(u - 1.2, y - 0.14, -D / 2 - 0.95), Vector3(u + 1.2, y, -D / 2), BETON, Color.GRAY, "newtb")
			if b.loin:
				b.boite(Vector3(u - 1.2, y, -D / 2 - 0.95), Vector3(u + 1.2, y + 0.9, -D / 2 - 0.9), 8, Color(0.2, 0.22, 0.23), "ns")
				continue
			for i in 13:
				var x := u - 1.17 + 2.34 * i / 12
				b.boite(Vector3(x - 0.012, y, -D / 2 - 0.92), Vector3(x + 0.012, y + 0.92, -D / 2 - 0.896), 8, Color(0.12, 0.13, 0.13), "nsew")
			b.boite(Vector3(u - 1.2, y + 0.92, -D / 2 - 0.94), Vector3(u + 1.2, y + 0.97, -D / 2 - 0.88), 8, Color(0.12, 0.13, 0.13), "nsewtb")
			for s: float in [-1.19, 1.17]:
				b.boite(Vector3(u + s, y + 0.92, -D / 2 - 0.9), Vector3(u + s + 0.02, y + 0.97, -D / 2), 8, Color(0.12, 0.13, 0.13), "ewtb")

## pavillon modeste : garage en rez-de-chaussée, perron sur le côté, crépi, toit de fibrociment
static func _pavillon(b) -> void:
	var L := 9.4; var D := 7.8
	b.remap = {_m.MUR: CREPI, _m.TAILLE: BETON, _m.ENDUIT: CREPI, _m.ARDOISE: FIBRO}
	_m._corps(b, {"L": L, "D": D, "H": 5.0, "pente": 38.0, "chaines": false, "entour": "beton", "faitage": "zinc", "fleche": 0.0,
		"av": [_f(-2.6, 3.1, 1.7, 1.25, true), _f(2.7, 3.1, 1.15, 1.25, true), _p(3.4, 0.9, 2.0), {"u": -2.6, "y": 0.05, "w": 2.5, "h": 2.05, "type": "grange", "entour": "beton"}],
		"ar": [_f(-2.5, 3.1, 1.1, 1.25), _f(2.5, 3.1, 0.7, 0.9), _f(2.5, 1.2, 0.7, 0.6)], "pe": [_f(0, 5.7, 0.9, 1.0), _f(-1.5, 3.1, 1.0, 1.2)], "po": [_f(0, 5.7, 0.9, 1.0)],
		"chem": [[1.2, 0.8, 0.6, 2]]})
	b.remap = {}
	b.boite(Vector3(-L / 2 - 0.04, 2.5, -D / 2 - 0.05), Vector3(L / 2 + 0.04, 2.66, -D / 2), BETON, Color.GRAY, "newtb")
	b.boite(Vector3(-4.2, 2.24, -D / 2 - 0.7), Vector3(4.2, 2.34, -D / 2), BETON, Color.GRAY, "newtb")

## café du port : vitrine, store délavé, deux étages d'enduit
static func _cafe(b) -> void:
	var L := 11.0; var D := 8.0
	b.remap = {_m.MUR: CREPI, _m.TAILLE: BETON, _m.ENDUIT: CREPI}
	_m._corps(b, {"L": L, "D": D, "H": 5.9, "pente": 40.0, "chaines": false, "entour": "beton", "faitage": "zinc", "fleche": 0.04,
		"av": [_f(-3.4, 0.75, 2.5, 1.65), _p(-0.9, 1.0, 2.25), _f(1.9, 0.75, 2.5, 1.65), _p(4.6, 0.85, 2.1), _f(-3.4, 3.75, 1.1, 1.35, true), _f(0.0, 3.75, 1.1, 1.35, true), _f(3.4, 3.75, 1.1, 1.35, true)],
		"ar": [_f(-3, 3.75, 0.9, 1.2), _f(3, 3.75, 0.9, 1.2), _p(0, 0.9, 2.0)], "pe": [], "po": [_f(0, 6.6, 0.8, 1.0)],
		"chem": [[4.9, 1.2, 0.8, 3]]})
	b.remap = {}
	var z := -D / 2
	b.boite(Vector3(-5.1, 2.62, z - 0.1), Vector3(3.9, 3.2, z), 9, Color(0.13, 0.17, 0.19), "newtb")      # bandeau de l'enseigne
	var n := 2 if b.loin else 14
	for i in n:
		var a := -4.9 + 8.4 * i / n
		var c := -4.9 + 8.4 * (i + 1) / n
		var col := Color(0.27, 0.12, 0.10) if i % 2 == 0 else Color(0.40, 0.37, 0.31)
		var h0 := Vector3(0, 2.6, z - 0.08)
		var h1 := Vector3(0, 2.12, z - 1.35)
		var X := Vector3.RIGHT
		b.quad(h0 + X * a, h0 + X * c, h1 + X * c, h1 + X * a, 9, col * 0.5)
		b.quad(h0 + X * c, h0 + X * a, h1 + X * a, h1 + X * c, 9, col)
		b.quad(h1 + X * c - Vector3.UP * 0.2, h1 + X * a - Vector3.UP * 0.2, h1 + X * a, h1 + X * c, 9, col * 0.9)

static func _garages(b) -> void:
	var L := 9.6; var D := 5.6
	_murs(b, L, D, 2.5, 2.5, CREPI, {})
	_dalle(b, L, D, 2.5, 0.2, 0.18)
	for i in 3:
		var x := -3.1 + 3.1 * i
		var col: Color = [TOLE_VERTE, Color(0.40, 0.39, 0.34), Color(0.20, 0.27, 0.33)][i]
		b.boite(Vector3(x - 1.2, 0.05, -D / 2 - 0.05), Vector3(x + 1.2, 2.1, -D / 2), TOLE, col, "newt")

static func _transfo(b) -> void:
	_murs(b, 2.6, 2.6, 6.2, 6.2, CREPI, {})
	b.quad(Vector3(-1.55, 6.15, 1.55), Vector3(1.55, 6.15, 1.55), Vector3(1.55, 7.1, 0), Vector3(-1.55, 7.1, 0), FIBRO)
	b.quad(Vector3(1.55, 6.15, -1.55), Vector3(-1.55, 6.15, -1.55), Vector3(-1.55, 7.1, 0), Vector3(1.55, 7.1, 0), FIBRO)
	for s: float in [-1.3, 1.3]:
		var a := Vector3(s, 6.15, 1.3)
		var c := Vector3(s, 6.15, -1.3)
		var t := Vector3(s, 6.98, 0)
		if s > 0: b.quad(a, c, t, t, CREPI)
		else: b.quad(c, a, t, t, CREPI)
	b.boite(Vector3(-0.5, 0.05, -1.36), Vector3(0.5, 2.0, -1.3), TOLE, TOLE_GRISE, "newt")
	b.boite(Vector3(-0.8, 5.3, -1.5), Vector3(0.8, 5.42, -1.3), 8, Color(0.15, 0.16, 0.16), "newtb")

static func _chateau_eau(b) -> void:
	var n := 10 if b.loin else 28
	for q: Array in [[2.5, 2.1, BAS, 16.0], [2.1, 5.4, 16.0, 18.6], [5.4, 5.4, 18.6, 22.6], [5.6, 5.6, 22.6, 22.9], [5.6, 0.0, 22.9, 23.9]]:
		_fut(b, Vector3.ZERO, q[0], q[1], q[2], q[3], n, BETON)
	b.boite(Vector3(-0.55, 0.05, -2.56), Vector3(0.55, 2.1, -2.2), TOLE, TOLE_GRISE, "newt")

static func _poteau(b) -> void:
	_fut(b, Vector3.ZERO, 0.17, 0.10, BAS, 8.6, 4 if b.loin else 6, BETON)
	b.boite(Vector3(-0.85, 7.95, -0.05), Vector3(0.85, 8.05, 0.05), 8, Color(0.16, 0.16, 0.16), "nsewtb")

## palettes, fûts, bâche, pneus : ce qui traîne derrière une criée
static func _fatras(b) -> void:
	for i in 5:
		b.boite(Vector3(-2.7, 0.16 * i, -0.6), Vector3(-1.5, 0.16 * i + 0.11, 0.6), 9, Color(0.27, 0.22, 0.16) * b.r.randf_range(0.75, 1.15), "nsewtb")
	for q: Array in [[-0.8, -0.4, Color(0.10, 0.19, 0.27)], [-0.15, -0.55, ROUILLE], [-0.45, 0.2, Color(0.30, 0.10, 0.06)]]:
		_fut(b, Vector3(q[0], 0, q[1]), 0.29, 0.29, -0.4, 0.88, 10, TOLE, q[2])
		_fut(b, Vector3(q[0], 0, q[1]), 0.29, 0.0, 0.86, 0.87, 10, TOLE, (q[2] as Color) * 0.8)
	b.boite(Vector3(0.7, -0.3, -0.8), Vector3(2.7, 0.75, 0.7), 9, Color(0.10, 0.20, 0.17), "nsew")
	b.quad(Vector3(0.7, 0.75, 0.7), Vector3(2.7, 0.75, 0.7), Vector3(2.5, 1.25, 0), Vector3(0.9, 1.25, 0), 9, Color(0.11, 0.22, 0.19))
	b.quad(Vector3(2.7, 0.75, -0.8), Vector3(0.7, 0.75, -0.8), Vector3(0.9, 1.25, 0), Vector3(2.5, 1.25, 0), 9, Color(0.10, 0.20, 0.17))
	b.quad(Vector3(2.7, 0.75, 0.7), Vector3(2.7, 0.75, -0.8), Vector3(2.5, 1.25, 0), Vector3(2.5, 1.25, 0), 9, Color(0.10, 0.20, 0.17))
	b.quad(Vector3(0.7, 0.75, -0.8), Vector3(0.7, 0.75, 0.7), Vector3(0.9, 1.25, 0), Vector3(0.9, 1.25, 0), 9, Color(0.10, 0.20, 0.17))
