extends RefCounted
## Ceinture de moules et de goemon au pied du balisage (bouees et perches), remi 23 dec.
## Appele par props.gd (_danger_buoys) : BeaconMussels.add_to(root, variant, mark). Suit la bouee (noeud enfant).
## Les tourelles sur rocher n'en ont pas (leur pied est l'amas de rochers).

const BH := preload("res://scripts/world/bretagne/bouchots_huitres.gd")
const BeaconKit := preload("res://scripts/world/beacon_kit.gd")
const NEAR := 26.0       # m : coquilles en relief en deca
const FAR := 170.0       # m : au-dela, seule reste la bande sombre du shader de balise
const NV := 3            # variantes par forme

static var _cache := {}

## Cote du boudin de defense : [rayon, epaisseur, hauteur], copie de beacon_kit.gd.
static func _forme(variant: int, mark: int) -> String:
	if mark == BeaconKit.Mark.EAUX_SAINES: return "saines"
	if mark == BeaconKit.Mark.SPECIALE: return "speciale"
	match variant:
		BeaconKit.Variant.PERCHE: return "perche"
		BeaconKit.Variant.GROSSE: return "grosse"
		BeaconKit.Variant.ROCHER: return ""
	return "petite"

## Rayon exterieur du corps a la hauteur y (0 = flottaison).
static func rayon(forme: String, y: float) -> float:
	match forme:
		"perche":
			var r := 0.17
			if y > 0.12 and y <= 0.33: r = lerpf(0.17, 0.42, smoothstep(0.12, 0.33, y))   # dessous de la collerette comble
			if y > 0.33 and y < 0.61: r = lerpf(0.42, 0.18, (y - 0.33) / 0.28)
			return r
		"petite": return maxf(lerpf(1.0, 1.15, clampf((y + 0.95) / 1.3, 0.0, 1.0)), _boudin(y, 1.21, 0.11, 0.18))
		"grosse": return maxf(lerpf(1.45, 1.6, clampf((y + 1.5) / 1.2, 0.0, 1.0)), _boudin(y, 1.66, 0.13, 0.1))
		"saines": return maxf(1.35 * sqrt(maxf(1.0 - pow((y - 0.25) / 1.3, 2.0), 0.0)), _boudin(y, 1.38, 0.1, 0.25))
		"speciale": return maxf(lerpf(0.9, 1.0, clampf((y + 0.85) / 1.2, 0.0, 1.0)), _boudin(y, 1.05, 0.1, 0.15))
	return 0.3

static func _boudin(y: float, r: float, e: float, h: float) -> float:
	var d := e * e - (y - h) * (y - h)
	return r + sqrt(d) if d > 0.0 else 0.0

static func add_to(root: Node3D, variant: int, mark: int) -> void:
	var f := _forme(variant, mark)
	if f == "":
		return
	var v := posmod(root.get_index(), NV)
	var bb := AABB()
	for lod in 2:
		var mi := MeshInstance3D.new()
		mi.name = "Moules_L%d" % lod
		mi.mesh = _mesh(f, v, lod)
		if lod == 0: bb = mi.mesh.get_aabb()
		mi.custom_aabb = bb
		mi.material_override = BH.moules_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = 0.0 if lod == 0 else NEAR
		mi.visibility_range_end = NEAR if lod == 0 else FAR
		root.add_child(mi)

static func _mesh(f: String, v: int, lod: int) -> ArrayMesh:
	var key := "%s/%d/%d" % [f, v, lod]
	if not _cache.has(key):
		var g := BH.Geo.new()
		g.rng.seed = hash(f) + v * 77
		var prof := func(y: float) -> float: return rayon(f, y)
		var axe := func(y: float) -> Vector3: return Vector3(0, y, 0)
		var n := lod == 0
		if f == "perche":
			BH._jupe(g, prof, axe, -1.6, 0.66, 0.13, 0.12, 24 if n else 10, 22 if n else 8, 380 if n else 0, 10 if n else 0)
		else:
			var top: float = {"petite": 0.2, "grosse": 0.17, "saines": 0.24, "speciale": 0.17}[f]
			BH._jupe(g, prof, axe, -0.8, top, 0.16, 0.105, 72 if n else 28, 16 if n else 6, 760 if n else 0, 26 if n else 0)
		_cache[key] = g.commit()
	return _cache[key]
