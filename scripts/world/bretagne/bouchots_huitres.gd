extends RefCounted
## Bretagne : bouchots a moules (slalom), parc a huitres (tables, poches, pics des passes), 2 mouillages denses et 9 petits.
## Repere : carte centree (X = x - 2240, Z = y - 1360), y 0 = mer. build() se pose donc en (0, 0, 0).
## Tout est en code, un seul materiau (bouchots_huitres.gdshader) ; les bateaux viennent de boat_fleet.gd.

const BoatFleet = preload("res://scripts/world/boat_fleet.gd")
const FOOTPRINT := Vector2(300, 165)      # bouchots ; parc 500 x 160 ; mouillages 136 x 88 et 120 x 112
const FOUNDATION := 4.0                   # les pieux descendent a -4 (mer opaque), les pieds des tables 0,7 m sous le sol
const BOUCHOTS := Vector2(1701.6, 677.45)
const HUITRES := Vector2(278.8, 914.39)
const MOUILLAGE_PORT := Vector2(-376.3, 721.5)
const MOUILLAGE_CRIQUE := Vector2(-863.6, -248.2)
const ROWS := 7
const PER_ROW := 16
const STEP := 8.0                         # m entre deux pieux d'un rang
const CHALAND := Vector3(180.2, 872.95, -78.0)   # x, z, cap (deg)
const DECK := 0.62                        # hauteur des tables au-dessus du sol
const NV := 6                             # variantes de pieu
const NM := 5                             # variantes de module de tables

# --- implantation calculee par outils/plan.py (repere carte centre, m) ---
## modules de tables : x, z, cap (deg)
const MODS: PackedFloat32Array = [147.9, 842.3, 7.0, 132.2, 849.7, 7.0, 148.6, 851.4, 7.0, 161.4, 851.4, 7.0, 122.2, 857.2, 7.0, 141.2, 860.0, 7.0, 162.6, 860.3, 7.0, 107.7, 863.3, 7.0, 122.6, 866.7, 7.0, 141.6, 869.3, 7.0, 163.0, 869.0, 7.0, 100.0, 871.0, 7.0, 117.9, 875.0, 7.0, 136.5, 877.6, 7.0, 153.3, 878.5, 7.0, 166.7, 877.9, 7.0, 99.3, 880.7, 7.0, 117.2, 884.0, 7.0, 135.7, 886.7, 7.0, 152.5, 887.6, 7.0, 165.7, 886.9, 7.0, 100.5, 890.3, 7.0, 118.4, 893.6, 7.0, 137.0, 895.9, 7.0, 153.9, 896.7, 7.0, 167.3, 895.8, 7.0, 95.0, 899.0, 7.0, 112.9, 902.1, 7.0, 127.9, 904.2, 7.0, 156.3, 905.7, 7.0, 170.0, 904.7, 7.0, 96.1, 908.7, 7.0, 114.1, 911.9, 7.0, 129.1, 914.0, 7.0, 157.6, 914.5, 7.0, 103.0, 919.6, 7.0, 120.9, 921.9, 7.0, 139.8, 923.5, 7.0, 157.0, 923.8, 7.0, 103.6, 929.0, 7.0, 129.1, 932.2, 7.0, 157.7, 932.6, 7.0, 114.3, 939.7, 7.0, 129.4, 941.6, 7.0, 149.0, 941.7, 7.0, 149.4, 950.8, 7.0, 150.0, 959.9, 7.0, 162.2, 968.4, 7.0, 260.5, 836.8, -4.0, 287.0, 838.5, -4.0, 196.4, 840.9, -4.0, 212.0, 842.2, -4.0, 233.8, 843.5, -4.0, 249.3, 844.8, -4.0, 271.1, 846.3, -4.0, 286.7, 847.3, -4.0, 212.2, 851.3, -4.0, 233.9, 852.9, -4.0, 260.4, 854.5, -4.0, 286.9, 856.3, -4.0, 212.1, 860.0, -4.0, 233.8, 861.8, -4.0, 249.5, 862.6, -4.0, 271.2, 864.3, -4.0, 286.8, 865.6, -4.0, 209.7, 869.0, -4.0, 231.5, 870.3, -4.0, 247.1, 871.5, -4.0, 268.9, 873.2, -4.0, 284.4, 874.1, -4.0, 209.4, 877.7, -4.0, 231.1, 879.2, -4.0, 246.7, 880.4, -4.0, 268.4, 882.0, -4.0, 284.1, 883.0, -4.0, 217.1, 887.2, -4.0, 243.6, 889.4, -4.0, 265.4, 890.5, -4.0, 280.9, 891.7, -4.0, 216.4, 896.0, -4.0, 242.8, 897.9, -4.0, 264.6, 899.4, -4.0, 290.7, 900.2, -4.0, 207.0, 904.6, -4.0, 228.7, 905.9, -4.0, 244.3, 906.9, -4.0, 265.8, 907.9, -4.0, 280.8, 907.5, -4.0, 206.0, 913.3, -4.0, 227.9, 915.1, -4.0, 243.4, 915.8, -4.0, 264.1, 915.7, -4.0, 289.8, 914.5, -4.0, 203.9, 922.0, -4.0, 225.8, 923.7, -4.0, 241.0, 924.3, -4.0, 261.0, 923.4, -4.0, 275.8, 922.0, -4.0, 298.3, 921.0, -4.0, 202.5, 931.0, -4.0, 224.3, 932.4, -4.0, 239.0, 932.7, -4.0, 258.4, 931.3, -4.0, 273.2, 930.1, -4.0, 295.9, 929.1, -4.0, 202.6, 940.1, -4.0, 224.2, 941.4, -4.0, 238.0, 940.9, -4.0, 257.1, 939.2, -4.0, 295.6, 937.5, -4.0, 313.3, 938.1, -4.0, 204.7, 949.2, -4.0, 225.6, 949.8, -4.0, 238.6, 949.2, -4.0, 257.8, 947.5, -4.0, 285.1, 946.8, -4.0, 297.6, 946.8, -4.0, 315.7, 947.8, -4.0, 200.8, 957.6, -4.0, 221.5, 958.9, -4.0, 234.2, 958.1, -4.0, 252.9, 956.8, -4.0, 268.4, 956.3, -4.0, 292.8, 956.8, -4.0, 311.1, 957.8, -4.0, 201.1, 966.5, -4.0, 233.3, 967.0, -4.0, 252.2, 966.0, -4.0, 268.1, 966.0, -4.0, 293.1, 967.6, -4.0, 187.8, 974.9, -4.0, 203.4, 975.8, -4.0, 222.1, 976.1, -4.0, 270.3, 976.3, -4.0, 283.0, 977.0, -4.0, 411.2, 846.5, -12.0, 345.8, 841.8, -12.0, 371.8, 847.0, -12.0, 393.1, 851.7, -12.0, 408.4, 854.8, -12.0, 429.8, 859.5, -12.0, 445.0, 862.9, -12.0, 466.4, 867.1, -12.0, 335.2, 848.5, -12.0, 356.5, 853.1, -12.0, 371.8, 856.1, -12.0, 393.0, 861.0, -12.0, 408.3, 864.2, -12.0, 429.8, 868.5, -12.0, 445.1, 871.6, -12.0, 466.4, 876.3, -12.0, 481.6, 879.8, -12.0, 331.8, 857.0, -12.0, 353.2, 861.2, -12.0, 368.4, 864.7, -12.0, 389.7, 869.3, -12.0, 405.0, 872.6, -12.0, 426.4, 877.3, -12.0, 441.7, 880.2, -12.0, 463.0, 884.9, -12.0, 329.4, 865.5, -12.0, 350.8, 869.9, -12.0, 365.9, 873.5, -12.0, 387.4, 877.7, -12.0, 402.6, 881.3, -12.0, 424.0, 885.5, -12.0, 439.3, 888.8, -12.0, 325.1, 873.5, -12.0, 346.5, 878.5, -12.0, 361.8, 881.4, -12.0, 383.0, 886.2, -12.0, 398.3, 889.4, -12.0, 419.7, 893.9, -12.0, 327.7, 883.5, -12.0, 349.1, 887.7, -12.0, 364.3, 891.4, -12.0, 385.7, 895.5, -12.0, 400.9, 898.8, -12.0, 422.3, 903.6, -12.0, 332.8, 892.9, -12.0, 358.9, 898.5, -12.0, 380.1, 903.7, -12.0, 395.2, 907.0, -12.0, 416.7, 911.4, -12.0, 330.5, 899.9, -12.0, 357.1, 905.4, -12.0, 378.3, 911.2, -12.0, 342.4, 909.0, -12.0, 358.3, 912.6, -12.0, 354.7, 918.9, -12.0, 356.0, 926.4, -12.0]
## pics des passes : x, z, 1 = au milieu (chicane)
const PICS: PackedFloat32Array = [173.58, 821.28, 0, 157.69, 828.65, 0, 180.28, 833.09, 0, 163.9, 842.06, 0, 186.41, 844.99, 0, 169.8, 854.04, 0, 192.69, 857.56, 0, 175.39, 865.95, 0, 197.79, 872.52, 0, 200.6, 887.4, 0, 180.71, 888.17, 0, 199.58, 903.04, 0, 180.12, 899.81, 0, 197.37, 916.81, 0, 177.82, 913.07, 0, 193.8, 930.83, 0, 175.23, 926.14, 0, 190.48, 943.84, 0, 171.71, 938.56, 0, 170.19, 830.5, 1, 173.83, 846.03, 1, 184.62, 857.74, 1, 185.98, 873.63, 1, 192.78, 887.91, 1, 187.42, 902.95, 1, 189.04, 918.77, 1, 181.22, 932.62, 1, 328.1, 822.12, 0, 309.31, 817.02, 0, 323.68, 835.12, 0, 304.98, 829.6, 0, 319.77, 847.88, 0, 301.41, 842.43, 0, 317.56, 860.62, 0, 297.67, 856.46, 0, 315.52, 872.7, 0, 296.06, 871.33, 0, 316.29, 883.83, 0, 296.56, 887.57, 0, 319.05, 894.65, 0, 300.37, 899.7, 0, 324.41, 903.34, 0, 305.48, 910.01, 0, 330.39, 912.56, 0, 311.56, 919.86, 0, 337.53, 921.97, 0, 318.24, 930.23, 0, 345.14, 933.24, 0, 325.78, 942.33, 0, 318.84, 826.45, 1, 310.0, 839.71, 1, 310.34, 855.7, 1, 303.62, 870.06, 1, 308.46, 885.1, 1, 308.12, 899.0, 1, 318.25, 908.13, 1, 321.21, 920.39, 1, 333.97, 930.65, 1]
## mouillages : bouee x, z, modele, zone. Zone 0 : le port, quelques bateaux devant la digue, la plupart derriere ; 1 : la crique ; 2 a 10 : les petits
const MOOR := [[-150.3, 639.1, "voilier", 0], [-160.9, 665.2, "voilier", 0], [-168.7, 689.9, "voilier", 0], [-155.5, 680.0, "voilier", 0], [-171.1, 645.1, "voilier", 0], [-181.1, 658.2, "deux_moteurs", 0], [-181.4, 681.1, "bouee", 0], [-334.0, 720.9, "snsm", 0], [-405.1, 743.2, "catamaran", 0], [-319.0, 695.1, "voilier", 0], [-343.1, 744.7, "voilier", 0], [-322.4, 744.3, "voilier", 0], [-468.2, 744.7, "voilier", 0], [-461.1, 721.0, "voilier", 0], [-301.5, 744.7, "voilier", 0], [-420.2, 719.3, "voilier", 0], [-297.7, 696.7, "voilier", 0], [-292.9, 720.5, "voilier", 0], [-424.2, 697.3, "voilier", 0], [-426.4, 745.8, "deux_moteurs", 0], [-440.7, 719.7, "deux_moteurs", 0], [-315.3, 721.3, "deux_moteurs", 0], [-364.6, 743.9, "deux_moteurs", 0], [-377.3, 720.0, "zodiac_a", 0], [-361.5, 696.8, "zodiac_a", 0], [-448.6, 744.5, "zodiac_b", 0], [-383.3, 696.0, "zodiac_b", 0], [-402.0, 696.3, "zodiac_b", 0], [-382.9, 743.2, "zodiac_b", 0], [-356.1, 721.4, "bouee", 0], [-339.3, 696.0, "bouee", 0], [-398.7, 720.5, "bouee", 0], [-845.5, -266.1, "catamaran", 1], [-894.6, -220.3, "catamaran", 1], [-862.3, -209.7, "voilier", 1], [-884.6, -201.0, "voilier", 1], [-857.9, -239.4, "voilier", 1], [-911.9, -262.3, "voilier", 1], [-877.8, -226.8, "voilier", 1], [-811.6, -226.8, "voilier", 1], [-851.8, -196.2, "voilier", 1], [-916.6, -233.3, "voilier", 1], [-813.6, -254.1, "voilier", 1], [-823.8, -206.4, "voilier", 1], [-895.7, -267.5, "voilier", 1], [-827.6, -227.8, "voilier", 1], [-879.6, -265.6, "deux_moteurs", 1], [-898.8, -250.2, "deux_moteurs", 1], [-843.4, -226.7, "deux_moteurs", 1], [-868.8, -255.1, "deux_moteurs", 1], [-825.8, -277.1, "zodiac_a", 1], [-877.8, -296.0, "zodiac_a", 1], [-887.9, -308.6, "zodiac_b", 1], [-884.2, -251.6, "zodiac_b", 1], [-856.4, -289.3, "zodiac_b", 1], [-882.8, -278.9, "bouee", 1], [-812.1, -271.4, "bouee", 1], [-858.0, -281.1, "bouee", 1], [-829.7, -260.2, "bouee", 1],
	# petits mouillages de 3 a 6 places, sous le vent dominant des iles
	[-1331.6, -45.9, "voilier", 2], [-1308.2, -39.1, "voilier", 2], [-1354.3, -35.8, "deux_moteurs", 2], [-1337.5, -23.1, "zodiac_a", 2], [-1289.0, -52.5, "voilier", 2], [-1332.3, -63.0, "bouee", 2],   # sud-est de l'ile du nord-ouest
	[444.6, 97.5, "voilier", 3], [405.2, 102.7, "deux_moteurs", 3], [467.7, 86.9, "zodiac_b", 3], [424.6, 83.7, "voilier", 3],   # sud de l'ilot rond
	[1812.4, 190.5, "voilier", 4], [1829.6, 209.6, "catamaran", 4], [1799.7, 210.3, "voilier", 4], [1790.5, 181.9, "zodiac_a", 4], [1819.2, 175.2, "bouee", 4],   # sud-est de l'ile de la pointe est
	[-432.3, 485.5, "deux_moteurs", 5], [-448.5, 470.6, "zodiac_b", 5], [-418.6, 466.6, "voilier", 5], [-454.1, 487.5, "zodiac_a", 5],   # sud de l'ile de sable
	[-1046.0, -141.1, "voilier", 6], [-1034.3, -120.6, "voilier", 6], [-1061.2, -119.7, "catamaran", 6], [-1023.3, -146.9, "zodiac_a", 6], [-1064.4, -156.1, "deux_moteurs", 6], [-1034.4, -157.2, "bouee", 6],   # sud de l'ile ouest
	[1361.1, -0.9, "voilier", 7], [1338.1, 2.8, "deux_moteurs", 7], [1353.8, 21.3, "voilier", 7], [1353.2, -23.3, "voilier", 7], [1378.6, 14.7, "zodiac_a", 7],   # sud de la grande ile de l'est
	[145.6, 714.8, "voilier", 8], [133.5, 734.8, "zodiac_b", 8], [155.6, 735.9, "deux_moteurs", 8], [169.8, 714.4, "voilier", 8], [128.2, 724.9, "bouee", 8],   # est de l'ile du bourg
	[1439.1, 807.0, "deux_moteurs", 9], [1417.9, 812.4, "zodiac_a", 9], [1428.2, 826.4, "zodiac_b", 9], [1431.0, 784.7, "voilier", 9],   # est de la grande plage
	[706.8, 62.1, "voilier", 10], [685.1, 70.9, "zodiac_a", 10], [710.0, 85.5, "voilier", 10]]   # sud de l'ile de la chapelle
## axes des passes (x, z), pour ground_y()
const PASSES := [[Vector2(164.06, 822.14), Vector2(168.38, 831.33), Vector2(175.14, 844.02), Vector2(182.58, 858.67), Vector2(188.44, 873.97), Vector2(190.66, 889.1), Vector2(189.12, 906.52), Vector2(185.3, 925.23), Vector2(180.88, 942.48), Vector2(177.48, 955.74), Vector2(176.81, 958.79)], [Vector2(319.6, 816.0), Vector2(316.71, 825.95), Vector2(312.2, 840.05), Vector2(307.87, 856.46), Vector2(305.57, 873.38), Vector2(307.0, 889.15), Vector2(312.89, 903.54), Vector2(322.07, 917.65), Vector2(332.67, 932.92), Vector2(341.12, 946.77), Vector2(342.96, 950.22)]]

static var _mat: ShaderMaterial
static var _mat_mob: ShaderMaterial
static var _cache := {}

# ---------------------------------------------------------------- API

## Le lieu complet. ground : hauteur du terrain (Vector2 xz -> float) pour poser les tables ; sans elle, ground_y().
static func build(seed := 0, ground := Callable()) -> Node3D:
	var root := Node3D.new()
	root.name = "BouchotsHuitres"
	root.add_child(build_bouchots(seed))
	root.add_child(build_huitres(seed, ground))
	root.add_child(build_mouillages(seed))
	return root

## Obstacles fixes [a, b, demi_largeur, dessus, message]. a et b ne sont jamais confondus (windsurfer.gd divise par |ab|2).
static func obstacles() -> Array:
	var out: Array = []
	for p in pieux():
		out.append([Vector2(p.x, p.z), Vector2(p.x + 0.04, p.z), 0.3, p.y, "Dans les bouchots !"])
	for i in range(0, PICS.size(), 3):
		out.append([Vector2(PICS[i], PICS[i + 1]), Vector2(PICS[i] + 0.04, PICS[i + 1]), 0.12, 1.95, "Dans un pic du parc !"])
	for i in range(0, MODS.size(), 3):
		var c := Vector2(MODS[i], MODS[i + 1])
		var u := Vector2.from_angle(deg_to_rad(-MODS[i + 2]))
		out.append([c - u * 4.9, c + u * 4.9, 1.5, ground_y(c) + DECK + 0.12, "Dans les tables à huîtres !"])
	var f := Vector2(-sin(deg_to_rad(CHALAND.z)), -cos(deg_to_rad(CHALAND.z)))
	out.append([Vector2(CHALAND.x, CHALAND.y) - f * 3.9, Vector2(CHALAND.x, CHALAND.y) + f * 3.9, 1.5, 0.85, "Dans le chaland !"])
	return out

## Obstacles mobiles des bateaux au mouillage : a ajouter a Props.dyn_obstacles (mis a jour en place).
static func dyn_obstacles(root: Node) -> Array:
	var m := root if root is Mouillages else root.get_node_or_null("Mouillages")
	return m.obs if m != null else []

## Pieux : x, hauteur du sommet, z. Memes valeurs a chaque appel.
static func pieux() -> Array:
	var out: Array = []
	for r in ROWS:
		var x := 1603.6 + 48.0 * r
		var z := 617.45 + 32.0 * (r % 2)
		for k in PER_ROW:
			var h := _h2(r * 31 + k, 5)
			var end := k == 0 or k == PER_ROW - 1
			var pz := z + k * STEP + (_h2(r * 13 + k, 2) - 0.5) * 0.7
			out.append(Vector3(x + (_h2(r * 17 + k, 1) - 0.5) * 0.6, 2.75 + 0.25 * h if end else 1.6 + 0.8 * h, pz))
			# double file : le jumeau est a cote, la porte de 8 m reste ouverte
			out.append(Vector3(x + 1.75 + (_h2(r * 19 + k, 3) - 0.5) * 0.5, 1.5 + 0.8 * _h2(r * 37 + k, 4), pz + (_h2(r * 23 + k, 5) - 0.5) * 0.5))
	return out

## Fond conseille pour l'estran : -0,35 m sous les tables, +0,15 au fond du parc, passes a -1,5 m.
static func ground_y(p: Vector2) -> float:
	var d := 1.0e9
	for q: Array in PASSES:
		for i in q.size() - 1:
			d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, q[i], q[i + 1])))
	var flat := lerpf(-0.35, 0.15, smoothstep(900.84, 990.14, p.y))
	return lerpf(-1.5, flat, smoothstep(7.5, 12.5, d))

# ---------------------------------------------------------------- bouchots

static func build_bouchots(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Bouchots"
	var m := material()
	var l := pieux()
	for i in l.size():
		var p: Vector3 = l[i]
		var k := (i / 2) % PER_ROW
		var end := i % 2 == 0 and (k == 0 or k == PER_ROW - 1)
		var v := (NV + (1 if k == 0 else 0)) if end else (i * 7 + int(_h2(i, 9 + seed) * 5.0)) % NV
		# hauteur reglee par une legere mise a l echelle verticale
		var tilt := Vector3((_h2(i, 3) - 0.5) * 0.07, 0.0, (_h2(i, 4) - 0.5) * 0.07)
		var xf := Transform3D(Basis.from_euler(tilt) * Basis(Vector3.UP, 0.0 if end else _h2(i, 6) * TAU), Vector3(p.x, 0, p.z))
		xf.basis = xf.basis.scaled_local(Vector3(0.9 + 0.25 * _h2(i, 7), p.y / (2.85 if end else 2.0), 0.9 + 0.25 * _h2(i, 7)))
		_lods(root, "Pieu", xf, [_mesh("pieu", v, 0), _mesh("pieu", v, 1), _mesh("pieu", v, 2)], [0.0, 24.0, 120.0, 1600.0], m)
	return root

# ---------------------------------------------------------------- parc a huitres

static func build_huitres(seed := 0, ground := Callable()) -> Node3D:
	var root := Node3D.new()
	root.name = "ParcHuitres"
	var m := material()
	var gy := func(p: Vector2) -> float: return float(ground.call(p)) if ground.is_valid() else ground_y(p)
	for i in range(0, MODS.size(), 3):
		var c := Vector2(MODS[i], MODS[i + 1])
		var yaw := deg_to_rad(MODS[i + 2])
		var u := Vector2.from_angle(-yaw)
		var y0: float = gy.call(c - u * 5.0)
		var y1: float = gy.call(c + u * 5.0)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, atan2(y1 - y0, 10.0))
		if _h2(i, 8 + seed) > 0.5:
			b = b * Basis(Vector3.UP, PI)
		var v := int(_h2(i, 11 + seed) * NM) % NM
		_lods(root, "Tables", Transform3D(b, Vector3(c.x, (y0 + y1) * 0.5, c.y)),
			[_mesh("table", v, 0), _mesh("table", v, 1), _mesh("table", v, 2), _mesh("table", v, 3)], [0.0, 27.0, 75.0, 260.0, 1300.0], m)
	for i in range(0, PICS.size(), 3):
		var t := Vector3((_h2(i, 3) - 0.5) * 0.16, _h2(i, 6) * TAU, (_h2(i, 4) - 0.5) * 0.16)
		var mid := PICS[i + 2] > 0.5
		_lods(root, "Pic", Transform3D(Basis.from_euler(t), Vector3(PICS[i], 0, PICS[i + 1])),
			[_mesh("pic", (3 if mid else 0) + i % 3, 0), _mesh("pic", (3 if mid else 0) + i % 3, 1)], [0.0, 45.0, 700.0], m)
	_lods(root, "Chaland", Transform3D(Basis(Vector3.UP, deg_to_rad(CHALAND.z)), Vector3(CHALAND.x, 0, CHALAND.y)),
		[_mesh("chaland", 0, 0), _mesh("chaland", 0, 1)], [0.0, 90.0, 1200.0], m)
	return root

# ---------------------------------------------------------------- mouillages

static func build_mouillages(seed := 0) -> Node3D:
	var n := Mouillages.new()
	n.name = "Mouillages"
	n.jupe_fn = jupe_sphere
	n.setup(seed)
	return n

class Mouillages extends Node3D:
	## Direction d'ou vient le vent (x, z). Brancher : mouillages.wind_fn = Settings.wind_from_dir
	var wind_fn := Callable()
	var wind_from := Vector2(-0.866, -0.5)      # 300 deg, vent dominant
	## Hauteur de l'eau (x, z) -> y, facultatif : les bateaux montent et descendent avec la houle.
	var height_fn := Callable()
	var jupe_fn := Callable()                   # posee par build_mouillages (une classe interne ne voit pas les fonctions du script)
	var boats: Array = []
	var obs: Array = []
	var _t := 0.0
	var _turn := 0

	func setup(sd: int) -> void:
		for i in MOOR.size():
			var e: Array = MOOR[i]
			var bp := Vector2(e[0], e[1])
			if e[2] == "bouee":
				_buoy(bp, i)
				continue
			var yaw := atan2(-wind_from.x, -wind_from.y)
			var d: float = float(BoatFleet.MODELS[e[2]].L) * 0.5 + BoatFleet.BUOY_GAP
			var b: Dictionary = BoatFleet.place(self, e[2], bp + Vector2(sin(yaw), cos(yaw)) * d, yaw, 900 + i * 13 + sd)
			var hb := float(b.B) * 0.5
			b["obs"] = [Vector2.ZERO, Vector2.ONE, hb, 0.8 + float(b.B) * 0.2, "Dans un bateau !"]
			b["obs_hl"] = maxf(float(b.L) * 0.5 - hb, 0.05)
			boats.append(b)
			b.buoy.add_child(jupe_fn.call(0.42, i))
			obs.append(b.obs)
			BoatFleet.swing(b, wind_from, 0.0, 0.0, true)
			_sync(b)

	func _buoy(p: Vector2, i: int) -> void:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.36
		s.height = 0.72
		s.radial_segments = 14
		s.rings = 7
		mi.mesh = s
		var m := StandardMaterial3D.new()
		m.albedo_color = BoatFleet.BUOY_COLORS[i % BoatFleet.BUOY_COLORS.size()]
		m.roughness = 0.55
		mi.material_override = m
		mi.position = Vector3(p.x, 0.02, p.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 700.0
		add_child(mi)
		mi.add_child(jupe_fn.call(0.36, i))

	func _sync(b: Dictionary) -> void:
		var r: Node3D = b.root
		var a := r.rotation.y
		var c := Vector2(r.position.x + sin(a) * b.d, r.position.z + cos(a) * b.d)
		var f := Vector2(-sin(a), -cos(a)) * float(b.obs_hl)
		b.obs[0] = c - f
		b.obs[1] = c + f

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		_t += dt
		if wind_fn.is_valid():
			wind_from = wind_fn.call()
		var cam := get_viewport().get_camera_3d()
		for b in boats:
			var r: Node3D = b.root
			# au loin : rien a animer
			if cam != null and cam.global_position.distance_squared_to(r.global_position) > 490000.0:
				continue
			BoatFleet.swing(b, wind_from, _t, dt)
			BoatFleet.roll(b, _t)
			# bateau, bouee et aussiere montent ensemble avec l'eau : une seule mesure de la mer par image, a tour de role
			r.position.y = lerpf(r.position.y, float(b.get("to", 0.0)), 1.0 - exp(-3.5 * dt))
			_sync(b)
		if height_fn.is_valid() and cam != null:
			for k in boats.size():
				_turn = (_turn + 1) % boats.size()
				var b: Dictionary = boats[_turn]
				if cam.global_position.distance_squared_to((b.root as Node3D).global_position) < 90000.0:
					b["to"] = height_fn.call(b.obs[0].lerp(b.obs[1], 0.5))
					break

## Moules sous une bouee de mouillage spherique (centre a la flottaison), 3 variantes.
static func jupe_sphere(r: float, i: int) -> MeshInstance3D:
	var key := "sphere%.2f_%d" % [r, i % 3]
	if not _cache.has(key):
		var g := Geo.new()
		g.rng.seed = 40 + i % 3
		_jupe(g, func(y: float) -> float: return sqrt(maxf(r * r - y * y, 0.0004)), func(y: float) -> Vector3: return Vector3(0, y, 0), -r * 0.93, 0.0, 0.07, 0.045, 22, 7, 110, 5)
		_cache[key] = g.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Moules"
	mi.mesh = _cache[key]
	mi.material_override = moules_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	return mi

## Meme shader, hasard fige : un support mobile ne doit pas changer de teinte en se deplacant.
static func moules_mat() -> ShaderMaterial:
	if _mat_mob == null:
		_mat_mob = material().duplicate()
		_mat_mob.set_shader_parameter("inst_fixe", 0.37)
	return _mat_mob

# ---------------------------------------------------------------- outils

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/bouchots_huitres.gdshader")
		_mat.set_shader_parameter("tex_bois", load("res://assets/textures/bretagne/pieu_l.jpg"))
		_mat.set_shader_parameter("nrm_bois", load("res://assets/textures/bretagne/pieu_n.jpg"))
	return _mat

static func _h2(a: int, b: int) -> float:
	var x := sin(float(a) * 12.9898 + float(b) * 78.233) * 43758.5453
	return x - floorf(x)

## Un noeud par niveau, limites nettes (marge 0, sinon trou quand la camera saute) et meme AABB pour tous.
static func _lods(root: Node3D, nm: String, xf: Transform3D, meshes: Array, lim: Array, m: Material) -> void:
	var bb: AABB = meshes[0].get_aabb()
	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.name = "%s_L%d" % [nm, i]
		mi.mesh = meshes[i]
		mi.material_override = m
		mi.transform = xf
		mi.custom_aabb = bb
		mi.visibility_range_begin = lim[i]
		mi.visibility_range_end = lim[i + 1]
		if lim[i] >= 75.0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi, true)

static func _mesh(kind: String, v: int, lod: int) -> ArrayMesh:
	var key := "%s%d_%d" % [kind, v, lod]
	if not _cache.has(key):
		var g := Geo.new()
		g.rng.seed = hash(kind) + v * 101
		match kind:
			"pieu": _pieu(g, v, lod)
			"pic": _pic(g, v, lod)
			"table": _table(g, v, lod)
			"chaland": _chaland(g, lod)
		_cache[key] = g.commit()
	return _cache[key]

class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var rng := RandomNumberGenerator.new()

	func add(p: Vector3, nn: Vector3, t: Vector2, kind: float, r: float, col: Color) -> int:
		v.append(p); n.append(nn); uv.append(t); uv2.append(Vector2(kind, r)); c.append(col)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		ix.append(a); ix.append(b); ix.append(d)

	## quad a b d e dans le sens du perimetre, face visible du cote de nn
	func quad(p: Array, nn: Vector3, kind: float, r: float, col: Color, t := []) -> void:
		var q := p
		if (p[1] - p[0]).cross(p[2] - p[0]).dot(nn) > 0.0:
			q = [p[3], p[2], p[1], p[0]]
			if t.size() == 4: t = [t[3], t[2], t[1], t[0]]
		var u: Vector3 = (q[1] - q[0]).normalized()
		var w := nn.cross(u)
		var i0 := v.size()
		for i in 4:
			add(q[i], nn, t[i] if t.size() == 4 else Vector2(q[i].dot(u), q[i].dot(w)), kind, r, col)
		tri(i0, i0 + 1, i0 + 2); tri(i0, i0 + 2, i0 + 3)

	func box(o: Vector3, s: Vector3, kind: float, r: float, col: Color, b := Basis.IDENTITY, bottom := true) -> void:
		var h := s * 0.5
		for a in 3:
			for sg in [-1.0, 1.0]:
				if a == 1 and sg < 0.0 and not bottom: continue
				var nn := Vector3.ZERO; nn[a] = sg
				var e1 := Vector3.ZERO; e1[(a + 1) % 3] = h[(a + 1) % 3]
				var e2 := Vector3.ZERO; e2[(a + 2) % 3] = h[(a + 2) % 3]
				var f := nn * h[a]
				quad([o + b * (f - e1 - e2), o + b * (f + e1 - e2), o + b * (f + e1 + e2), o + b * (f - e1 + e2)], b * nn, kind, r, col)

	## barre le long de a -> b, k cotes, normales lisses, sans bouts
	func bar(a: Vector3, b: Vector3, ra: float, rb: float, k: int, kind: float, r: float, col: Color) -> void:
		tube([a, b], [ra, rb], k, kind, r, col)

	func tube(pts: Array, rad: Array, k: int, kind: float, r: float, col: Color) -> void:
		var i0 := v.size()
		var len := 0.0
		var ref := Vector3.UP if absf((pts[1] - pts[0]).normalized().y) < 0.8 else Vector3.RIGHT
		for i in pts.size():
			var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var e := t.cross(ref).normalized()
			var f := e.cross(t)
			if i > 0: len += pts[i].distance_to(pts[i - 1])
			for j in k + 1:
				var a := TAU * j / k
				var d := e * cos(a) + f * sin(a)
				add(pts[i] + d * rad[i], d, Vector2(a * rad[i], len), kind, r, col)
		for i in pts.size() - 1:
			for j in k:
				var q := i0 + i * (k + 1) + j
				tri(q, q + k + 1, q + 1); tri(q + 1, q + k + 1, q + k + 2)

	func commit() -> ArrayMesh:
		# faces remises dans le sens des normales (horaire = visible)
		for i in range(0, ix.size(), 3):
			var p := v[ix[i]]
			if (v[ix[i + 1]] - p).cross(v[ix[i + 2]] - p).dot(n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]) > 0.0:
				var q := ix[i + 1]
				ix[i + 1] = ix[i + 2]
				ix[i + 2] = q
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = ix
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		st.generate_tangents()
		return st.commit()

## Fut de bois : anneaux ondules, legere courbure, sommet chanfreine et fendu. Renvoie l'axe (fonction y -> Vector3).
static func _fut(g: Geo, y0: float, top: float, r0: float, r1: float, k: int, rings: int, bend: Vector2, col: Color, cap := true) -> Callable:
	var sy := y0
	var axis := func(y: float) -> Vector3:
		var t := (y - sy) / (top - sy)
		return Vector3(bend.x * t * t, y, bend.y * t * t)
	var ph := g.rng.randf() * TAU
	var lob := func(a: float, y: float) -> float:
		return 1.0 + 0.055 * sin(a * 2.0 + ph + y * 0.7) + 0.035 * sin(a * 3.0 - ph * 2.0 + y * 1.9) + 0.02 * sin(a * 7.0 + ph * 3.0)
	var ys: Array = []
	for i in rings: ys.append(lerpf(y0, top - 0.035, pow(float(i) / (rings - 1), 0.75)))
	if k > 6: ys.append(top)
	var i0 := g.v.size()
	var cut := Vector2.from_angle(ph) * 0.16      # coupe un peu de biais
	for i in ys.size():
		var y: float = ys[i]
		var t := (y - y0) / (top - y0)
		var rr := lerpf(r0, r1, t) * (0.86 if k > 6 and i == ys.size() - 1 else 1.0)
		for j in k + 1:
			var a := TAU * j / k
			var d := Vector3(cos(a), 0, sin(a))
			var p: Vector3 = axis.call(y) + d * rr * float(lob.call(a, y))
			if t > 0.97: p.y += (d.x * cut.x + d.z * cut.y) * rr
			g.add(p, (d + Vector3(0, 0.5 if k > 6 and i == ys.size() - 1 else 0.0, 0)).normalized(), Vector2(a * r0, y), 0.0, t, Color(col, 1.0))
	for i in ys.size() - 1:
		for j in k:
			var q := i0 + i * (k + 1) + j
			g.tri(q, q + k + 1, q + 1); g.tri(q + 1, q + k + 1, q + k + 2)
	if cap:
		var ce: Vector3 = axis.call(top)
		var c0 := g.add(ce + Vector3(0, -0.012, 0), Vector3.UP, Vector2.ZERO, 1.0, 1.0, Color(col, 0.8))
		var b := i0 + (ys.size() - 1) * (k + 1)
		var f := g.v.size()
		for j in k + 1:
			var p := g.v[b + j]
			g.add(p, Vector3.UP, Vector2(p.x - ce.x, p.z - ce.z), 1.0, 1.0, Color(col, 1.0))
		for j in k: g.tri(c0, f + j, f + j + 1)
	return axis

## Pieu de bouchot. v < NV : pieu courant (sommet 2 m) ; NV et NV + 1 : bouts de rang avec perche jaune et fanion (sommet 2,85).
static func _pieu(g: Geo, v: int, lod: int) -> void:
	var end := v >= NV
	var top := 2.85 if end else 2.0
	var r0 := g.rng.randf_range(0.135, 0.165)
	var r1 := r0 * g.rng.randf_range(0.78, 0.92)
	var bend := Vector2(g.rng.randf_range(-0.07, 0.07), g.rng.randf_range(-0.07, 0.07))
	var col := Color(0.30, 0.255, 0.20).lerp(Color(0.36, 0.33, 0.28), g.rng.randf())
	var ytop := g.rng.randf_range(0.55, 1.05)       # haut des moules
	var thick := g.rng.randf_range(0.07, 0.13)
	var k: int = [14, 7, 4][lod]
	var ax := _fut(g, -4.0, top, r0, r1, k, [9, 4, 2][lod], bend, col, lod < 2)
	# manchon de moules, en paquets
	var ph := g.rng.randf() * TAU
	var rad := func(a: float, y: float) -> float:
		var t := clampf((ytop - y) / 0.22, 0.0, 1.0)
		var lump := 1.0 + 0.32 * sin(a * 2.0 + ph + y * 3.1) + 0.22 * sin(a * 3.0 - ph + y * 7.0) + 0.15 * sin(a * 5.0 + y * 11.0 + ph)
		return r0 * 0.97 + thick * sqrt(t) * maxf(lump, 0.25)
	var ks: int = [18, 9, 5][lod]
	var ny: int = [15, 6, 2][lod]
	var i0 := g.v.size()
	for i in ny + 1:
		var y := lerpf(ytop + 0.02, -1.2, pow(float(i) / ny, 1.15))
		var cp: Vector3 = ax.call(y)
		for j in ks + 1:
			var a := TAU * j / ks
			var d := Vector3(cos(a), 0, sin(a))
			var e := 0.03
			var ra: float = rad.call(a, y)
			var ga: float = (float(rad.call(a + 0.1, y)) - float(rad.call(a - 0.1, y))) / 0.2 / ra
			var gy: float = (float(rad.call(a, y + e)) - float(rad.call(a, y - e))) / (2.0 * e)
			var nn := (d - Vector3(-sin(a), 0, cos(a)) * ga - Vector3.UP * clampf(gy, -1.5, 1.5)).normalized()
			g.add(cp + d * ra, nn, Vector2(a * 0.24, y), 2.0, 0.5, Color(0.04, 0.042, 0.05, clampf(0.55 + (ra - r0) / thick * 0.4, 0.4, 1.0)))
	for i in ny:
		for j in ks:
			var q := i0 + i * (ks + 1) + j
			g.tri(q, q + 1, q + ks + 1); g.tri(q + 1, q + ks + 2, q + ks + 1)
	if lod == 0:
		# coquilles en relief
		for s in 400:
			var a := g.rng.randf() * TAU
			var y := lerpf(ytop + 0.03, -0.45, pow(g.rng.randf(), 1.1))
			var d := Vector3(cos(a), 0, sin(a))
			var p: Vector3 = ax.call(y) + d * (float(rad.call(a, y)) - 0.016)
			var tg := Vector3(-sin(a), 0, cos(a))
			var dir := (d * g.rng.randf_range(0.1, 0.55) + tg * g.rng.randf_range(-1, 1) + Vector3.UP * g.rng.randf_range(-1, 0.8)).normalized()
			_moule(g, p, dir, d, g.rng.randf_range(0.05, 0.085))
		# corde a naissain enroulee, visible au-dessus des moules, et sa ligature
		var pts: Array = []
		var rs: Array = []
		var turns := g.rng.randf_range(2.2, 3.4)
		var yt := minf(top - 0.16, ytop + g.rng.randf_range(0.3, 0.5))
		for i in 45:
			var t := i / 44.0
			var a := ph + turns * TAU * t
			var y := lerpf(yt, ytop - 0.1, t)
			var rr := lerpf(r0, r1, (y + 4.0) / (top + 4.0)) * 1.05 + 0.012
			pts.append(ax.call(y) + Vector3(cos(a), 0, sin(a)) * rr)
			rs.append(0.0125 * (1.0 + 0.6 * smoothstep(0.6, 1.0, t)))
		g.tube(pts, rs, 5, 4.0, 0.3, Color(0.23, 0.19, 0.12, 1.0))
		for q in 2:
			var pr: Array = []
			var rq: Array = []
			for i in 13:
				var a := TAU * i / 12.0
				var y := yt + 0.02 + q * 0.026
				pr.append(ax.call(y) + Vector3(cos(a), sin(a + q) * 0.012, sin(a)) * (lerpf(r0, r1, (y + 4.0) / (top + 4.0)) * 1.06 + 0.008))
				rq.append(0.011)
			g.tube(pr, rq, 4, 4.0, 0.3, Color(0.10, 0.22, 0.27, 1.0) if v % 2 == 0 else Color(0.33, 0.16, 0.07, 1.0))
		# goemon accroche
		for s in 12:
			var a := g.rng.randf() * TAU
			var y := g.rng.randf_range(-0.05, ytop)
			var d := Vector3(cos(a), 0, sin(a))
			var p: Vector3 = ax.call(y) + d * (float(rad.call(a, y)) + 0.01)
			_algue(g, p, d, g.rng.randf_range(0.18, 0.42))
	if end:
		# perche de balisage ligaturee au pieu
		var o := Vector3(r0 + 0.03, 0, 0)
		var pt := 3.9
		var kk := 7 if lod == 0 else 4
		var a0 := o + Vector3(bend.x * 0.3, -0.6, 0)
		var a1 := o + Vector3(bend.x + 0.02, 2.3, bend.y)
		var a2 := a1 + Vector3(0.03, pt - 2.3, 0.02)
		g.tube([a0, a1.lerp(a0, 0.5), a1], [0.036, 0.034, 0.031], kk, 0.0, 0.5, Color(0.33, 0.29, 0.22, 1.0))
		g.tube([a1, a2], [0.031, 0.024], kk, 7.0, 0.5, Color(0.44, 0.25, 0.02, 1.0))
		if lod < 2:
			for y in [1.25, 2.05]:
				var rr := r0 * 1.02
				for q in (4 if lod == 0 else 1):
					var pr: Array = []
					var rq: Array = []
					for i in 17:
						var a := TAU * i / 16.0
						pr.append(ax.call(y + q * 0.022) + Vector3(cos(a) * (rr + 0.045) + 0.045, 0, sin(a) * (rr + 0.012)))
						rq.append(0.011)
					g.tube(pr, rq, 4 if lod == 0 else 3, 4.0, 0.3, Color(0.30, 0.27, 0.20, 1.0))
		# fanion jaune : double face
		var w := Vector3(0.866, 0, 0.5)
		var nn := Vector3(-0.5, 0, 0.866)
		var nx := 6 if lod == 0 else 2
		for sd in [1.0, -1.0]:
			for i in nx:
				var x0 := 0.55 * i / nx
				var x1 := 0.55 * (i + 1) / nx
				var h0 := 0.19 * (1.0 - x0 / 0.55 * 0.35)
				var h1 := 0.19 * (1.0 - x1 / 0.55 * 0.35)
				var q0: Vector3 = a2 - Vector3(0, 0.22, 0) + nn * 0.002 * sd
				g.quad([q0 + w * x0 + Vector3(0, -h0, 0), q0 + w * x1 + Vector3(0, -h1, 0), q0 + w * x1 + Vector3(0, h1, 0), q0 + w * x0 + Vector3(0, h0, 0)],
					nn * sd, 8.0, 0.5, Color(0.42, 0.225, 0.015, 1.0), [Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, 0.3), Vector2(x0, 0.3)])

## Ceinture de moules autour d'un corps de revolution. prof(y) -> rayon du support, axe(y) -> centre ; top +- amp = bord haut dechiquete.
static func _jupe(g: Geo, prof: Callable, axe: Callable, yb: float, top: float, amp: float, thick: float, ks: int, ny: int, shells: int, weeds: int) -> void:
	var ph := g.rng.randf() * TAU
	var r0: float = prof.call(0.0)
	var ru: float = prof.call(top * 0.5)          # echelle des moules
	var f1 := maxi(2, roundi(r0 * 5.0))
	var f2 := maxi(3, roundi(r0 * 13.0))
	var bord := func(a: float) -> float:
		return top + amp * (0.55 * sin(a * 2.0 + ph) + 0.4 * sin(a * f1 * 1.0 - ph * 2.0 + 1.0) + 0.3 * sin(a * f2 + ph))
	var pt := func(a: float, y: float) -> Vector3:
		var t := clampf((float(bord.call(a)) - y) / 0.16, 0.0, 1.0)
		var lump := 1.0 + 0.34 * sin(a * f1 + ph + y * 5.0) + 0.24 * sin(a * f2 - ph + y * 9.0) + 0.16 * sin(a * (f2 + f1) + y * 14.0 + ph)
		return axe.call(y) + Vector3(cos(a), 0, sin(a)) * (float(prof.call(y)) - 0.012 + thick * sqrt(t) * maxf(lump, 0.3))
	var i0 := g.v.size()
	for i in ny + 1:
		for j in ks + 1:
			var a := TAU * j / ks
			var y := lerpf(float(bord.call(a)) + 0.012, yb, pow(float(i) / ny, 1.2))
			var p: Vector3 = pt.call(a, y)
			var ta: Vector3 = pt.call(a + 0.03, y) - pt.call(a - 0.03, y)
			var ty: Vector3 = pt.call(a, y + 0.015) - pt.call(a, y - 0.015)
			var nn := ty.cross(ta).normalized()
			g.add(p, nn, Vector2(a * ru, y), 2.0, 0.5, Color(0.04, 0.042, 0.05, 0.9 if i > 0 else 0.5))
	for i in ny:
		for j in ks:
			var q := i0 + i * (ks + 1) + j
			g.tri(q, q + 1, q + ks + 1); g.tri(q + 1, q + ks + 2, q + ks + 1)
	for s in shells:
		var a := g.rng.randf() * TAU
		var b: float = bord.call(a)
		var y := b + 0.02 - 0.6 * pow(g.rng.randf(), 1.4)
		var d := Vector3(cos(a), 0, sin(a))
		var tg := Vector3(-sin(a), 0, cos(a))
		var dir := (d * g.rng.randf_range(0.05, 0.5) + tg * g.rng.randf_range(-1, 1) + Vector3.UP * g.rng.randf_range(-1, 0.7)).normalized()
		_moule(g, pt.call(a, y) - d * 0.012, dir, d, g.rng.randf_range(0.05, 0.085))
	# moules isolees au-dessus du bord : la ceinture ne s'arrete pas net
	for s in shells / 7:
		var a := g.rng.randf() * TAU
		var y: float = float(bord.call(a)) + 0.13 * pow(g.rng.randf(), 2.0)
		var d := Vector3(cos(a), 0, sin(a))
		var tg := Vector3(-sin(a), 0, cos(a))
		_moule(g, axe.call(y) + d * (float(prof.call(y)) + 0.004), (tg * g.rng.randf_range(-1, 1) + Vector3.UP * g.rng.randf_range(-1, 1)).normalized(), d, g.rng.randf_range(0.035, 0.06))
	for s in weeds:
		var a := g.rng.randf() * TAU
		var y: float = float(bord.call(a)) - g.rng.randf_range(0.02, 0.25)
		var d := Vector3(cos(a), 0, sin(a))
		_algue(g, pt.call(a, y) + d * 0.012, d, g.rng.randf_range(0.2, 0.5))

## Coquille : octaedre etire a normales lisses, pointe plantee dans le paquet.
static func _moule(g: Geo, p: Vector3, dir: Vector3, up: Vector3, l: float) -> void:
	var s := dir.cross(up).normalized()
	var u := s.cross(dir).normalized()
	var r := g.rng.randf()
	var i0 := g.v.size()
	var m := p + dir * l * 0.58
	var col := Color(0.04, 0.045, 0.07, 1.0)
	g.add(p - dir * l * 0.1, -dir, Vector2(0, 1.0), 3.0, r, Color(col, 0.5))
	g.add(m + s * l * 0.29, s, Vector2(0, 0.45), 3.0, r, col)
	g.add(m + u * l * 0.19, u, Vector2(0, 0.45), 3.0, r, col)
	g.add(m - s * l * 0.29, -s, Vector2(0, 0.45), 3.0, r, col)
	g.add(m - u * l * 0.19, -u, Vector2(0, 0.45), 3.0, r, col)
	g.add(p + dir * l, dir, Vector2(0, 0.0), 3.0, r, col)
	for i in 4:
		var a := i0 + 1 + i
		var b := i0 + 1 + (i + 1) % 4
		g.tri(i0, a, b); g.tri(i0 + 5, b, a)

static func _algue(g: Geo, p: Vector3, d: Vector3, l: float) -> void:
	var tg := d.cross(Vector3.UP).normalized() * g.rng.randf_range(0.012, 0.028)
	var col := Color(0.055, 0.04, 0.012, 1.0).lerp(Color(0.04, 0.06, 0.012, 1.0), g.rng.randf())
	var sw := g.rng.randf_range(-0.09, 0.09)
	for sd in [1.0, -1.0]:
		for i in 3:
			var t0 := i / 3.0
			var t1 := (i + 1) / 3.0
			var c0 := p + Vector3.DOWN * l * t0 + d * 0.035 * sin(t0 * 3.0) + tg.normalized() * sw * t0
			var c1 := p + Vector3.DOWN * l * t1 + d * 0.035 * sin(t1 * 3.0) + tg.normalized() * sw * t1
			var w0 := tg * (0.6 + 0.8 * sin(t0 * PI))
			var w1 := tg * (0.6 + 0.8 * sin(t1 * PI) - (0.5 if i == 2 else 0.0))
			g.quad([c0 - w0, c0 + w0, c1 + w1, c1 - w1], d * sd, 10.0, 0.5, col)

## Pic : perche de chataignier plantee dans la vase. v 0-2 : bord de passe, 3-5 : chicane, tete jaune.
static func _pic(g: Geo, v: int, lod: int) -> void:
	var top: float = [1.95, 2.25, 1.75][v % 3] + (0.35 if v > 2 else 0.0)
	var k := 9 if lod == 0 else 4
	var bend := Vector2(g.rng.randf_range(-0.16, 0.16), g.rng.randf_range(-0.16, 0.16))
	var r0 := 0.062
	var ax := _fut(g, -2.6, top, r0, 0.045, k, 8 if lod == 0 else 3, bend, Color(0.31, 0.26, 0.19), true)
	if v > 2:
		var y0 := top - 0.42
		g.tube([ax.call(y0), ax.call(top - 0.16), ax.call(top + 0.004)], [0.056, 0.0545, 0.053], k, 7.0, 0.5, Color(0.44, 0.25, 0.02, 1.0))
	if lod == 0:
		for q in 3:
			var pr: Array = []
			var rq: Array = []
			for i in 11:
				var a := TAU * i / 10.0
				pr.append(ax.call(top - 0.55 + q * 0.018) + Vector3(cos(a), 0, sin(a)) * 0.062)
				rq.append(0.008)
			g.tube(pr, rq, 4, 4.0, 0.3, Color(0.08, 0.20, 0.27, 1.0))
		for s in 9:
			var a := g.rng.randf() * TAU
			var d := Vector3(cos(a), 0, sin(a))
			_algue(g, ax.call(g.rng.randf_range(0.1, 0.55)) + d * 0.066, d, g.rng.randf_range(0.2, 0.5))
	_jupe(g, func(_y: float) -> float: return 0.06, ax, -1.0, 0.5, 0.12, 0.065, 12 if lod == 0 else 6, 10 if lod == 0 else 3, 130 if lod == 0 else 0, 4 if lod == 0 else 0)

## Module : 2 rangs de 4 tables de 3 m, allee de 0,9 m au milieu. y 0 = sol.
static func _table(g: Geo, v: int, lod: int) -> void:
	var fer := Color(0.2, 0.1, 0.05, 1.0)
	for row in 2:
		var z0 := -0.95 if row == 0 else 0.95
		if lod == 3:
			g.box(Vector3(0, DECK, z0), Vector3(12.4, 0.12, 0.92), 6.0, 0.4, Color(0.05, 0.05, 0.045, 1.0), Basis.IDENTITY, false)
			continue
		for t in 4:
			var o := Vector3((t - 1.5) * 3.15 + g.rng.randf_range(-0.04, 0.04), g.rng.randf_range(-0.05, 0.04), z0 + g.rng.randf_range(-0.05, 0.05))
			var b := Basis.from_euler(Vector3(g.rng.randf_range(-0.03, 0.03), g.rng.randf_range(-0.015, 0.015), g.rng.randf_range(-0.012, 0.012)))
			var vide := (v == 1 and t == 2 and row == 0) or (v == 3 and t == 0 and row == 1)
			var miss := g.rng.randi() % 14
			if lod == 2:
				if vide: continue
				g.box(o + Vector3(0, DECK, 0), Vector3(2.8, 0.11, 0.95), 6.0, g.rng.randf(), Color(0.05, 0.05, 0.045, 1.0), b, false)
				continue
			var at := func(x: float, y: float, z: float) -> Vector3: return o + b * Vector3(x, y, z)
			var y := DECK - 0.06
			if lod == 0:
				for z in [-0.3, 0.3]:
					g.bar(at.call(-1.5, y, z), at.call(1.5, y, z), 0.011, 0.011, 4, 5.0, 0.5, fer)
				for x in [-1.35, -0.45, 0.45, 1.35]:
					# etrier : jambe, traverse, jambe
					g.tube([at.call(x, -0.7, -0.33), at.call(x, y - 0.03, -0.31), at.call(x, y - 0.012, -0.28), at.call(x, y - 0.012, 0.28), at.call(x, y - 0.03, 0.31), at.call(x, -0.7, 0.33)],
						[0.011, 0.011, 0.011, 0.011, 0.011, 0.011], 4, 5.0, 0.5, fer)
			else:
				for x in [-1.35, 1.35]:
					for z in [-0.31, 0.31]:
						g.bar(at.call(x, -0.7, z), at.call(x, y, z), 0.013, 0.013, 3, 5.0, 0.5, fer)
			if vide:
				continue
			for q in 6:
				var r := g.rng.randf()
				var x := (q - 2.5) * 0.485 + g.rng.randf_range(-0.02, 0.02)
				var yaw := g.rng.randf_range(-0.06, 0.06)
				if q == miss: continue
				_poche(g, at.call(x, y + 0.015, g.rng.randf_range(-0.04, 0.04)), b * Basis(Vector3.UP, yaw), r, lod)
			if lod == 0:
				# elastiques noirs qui tiennent les poches
				for z in [-0.27, 0.27]:
					var pe: Array = []
					for i in 7: pe.append(at.call(-1.45 + i * 0.4833, y + 0.012 + (0.112 if i > 0 and i < 6 else 0.0), z))
					g.tube(pe, [0.007, 0.007, 0.007, 0.007, 0.007, 0.007, 0.007], 3, 11.0, 0.5, Color(0.03, 0.03, 0.03, 1.0))

## Poche a huitres 0,45 x 1 m : coussin bossele, bouts pinces.
static func _poche(g: Geo, o: Vector3, b: Basis, r: float, lod: int) -> void:
	var col := Color(0.05, 0.05, 0.05, 1.0)
	if lod > 0:
		g.box(o + b * Vector3(0, 0.05, 0), Vector3(0.44, 0.1, 0.98), 6.0, r, col, b, false)
		return
	var nx := 4
	var nz := 5
	var hs: Array = []
	for j in nz + 1:
		for i in nx + 1:
			var fx := float(i) / nx * 2.0 - 1.0
			var fz := float(j) / nz * 2.0 - 1.0
			var h := 0.105 * pow(maxf(1.0 - pow(absf(fx), 3.0), 0.0), 0.6) * pow(maxf(1.0 - pow(absf(fz), 4.0), 0.0), 0.7)
			hs.append(maxf(h * g.rng.randf_range(0.82, 1.12), 0.012))
	var i0 := g.v.size()
	for j in nz + 1:
		for i in nx + 1:
			var x := (float(i) / nx - 0.5) * 0.47
			var z := (float(j) / nz - 0.5) * 1.02
			var hx: float = hs[j * (nx + 1) + mini(i + 1, nx)] - hs[j * (nx + 1) + maxi(i - 1, 0)]
			var hz: float = hs[mini(j + 1, nz) * (nx + 1) + i] - hs[maxi(j - 1, 0) * (nx + 1) + i]
			var edge := i == 0 or i == nx or j == 0 or j == nz
			g.add(o + b * Vector3(x, hs[j * (nx + 1) + i], z), b * Vector3(-hx / 0.235, 1.0, -hz / 0.41).normalized(), Vector2(x, z), 6.0, r, Color(col, 0.6 if edge else 1.0))
	for j in nz:
		for i in nx:
			var q := i0 + j * (nx + 1) + i
			g.tri(q, q + 1, q + nx + 1); g.tri(q + 1, q + nx + 2, q + nx + 1)
	# dessous, visible au ras de l'eau
	g.quad([o + b * Vector3(-0.22, 0.0, -0.49), o + b * Vector3(0.22, 0.0, -0.49), o + b * Vector3(0.22, 0.0, 0.49), o + b * Vector3(-0.22, 0.0, 0.49)], b * Vector3.DOWN, 6.0, r, Color(col, 0.4))

## Chaland ostreicole en aluminium, 9,2 x 2,9 m, proue vers -Z, porte rabattable, poches empilees, moteur hors-bord.
static func _chaland(g: Geo, lod: int) -> void:
	var alu := Color(0.27, 0.285, 0.29, 1.0)
	var hw := 1.45
	var hl := 4.6
	# fond et murailles : profil (z, y du fond)
	var prof := [Vector2(-hl, 0.42), Vector2(-3.3, -0.32), Vector2(hl, -0.32)]
	for i in 2:
		var p0: Vector2 = prof[i]
		var p1: Vector2 = prof[i + 1]
		for s in [-1.0, 1.0]:
			g.quad([Vector3(s * hw, p0.y, p0.x), Vector3(s * hw, p1.y, p1.x), Vector3(s * hw, 0.78, p1.x), Vector3(s * hw, 0.78, p0.x)], Vector3(s, 0, 0), 9.0, 0.5, alu)
			g.quad([Vector3(s * (hw - 0.07), 0.2, p0.x), Vector3(s * (hw - 0.07), 0.2, p1.x), Vector3(s * (hw - 0.07), 0.78, p1.x), Vector3(s * (hw - 0.07), 0.78, p0.x)], Vector3(-s, 0, 0), 9.0, 0.5, alu.darkened(0.15))
		g.quad([Vector3(-hw, p0.y, p0.x), Vector3(hw, p0.y, p0.x), Vector3(hw, p1.y, p1.x), Vector3(-hw, p1.y, p1.x)], Vector3(0, -(p1.x - p0.x), -absf(p1.y - p0.y)).normalized(), 9.0, 0.5, alu)
	g.quad([Vector3(-hw, 0.24, -hl), Vector3(hw, 0.24, -hl), Vector3(hw, 0.24, hl), Vector3(-hw, 0.24, hl)], Vector3.UP, 9.0, 0.5, Color(alu.darkened(0.25), 0.8))
	g.quad([Vector3(-hw, -0.32, hl), Vector3(hw, -0.32, hl), Vector3(hw, 0.78, hl), Vector3(-hw, 0.78, hl)], Vector3.BACK, 9.0, 0.5, alu)
	g.quad([Vector3(-hw, 0.24, hl - 0.06), Vector3(hw, 0.24, hl - 0.06), Vector3(hw, 0.78, hl - 0.06), Vector3(-hw, 0.78, hl - 0.06)], Vector3.FORWARD, 9.0, 0.5, alu.darkened(0.15))
	# plats-bords, porte avant
	for s in [-1.0, 1.0]:
		g.box(Vector3(s * (hw - 0.03), 0.8, 0), Vector3(0.13, 0.06, hl * 2.0), 9.0, 0.5, alu.lightened(0.15))
	g.box(Vector3(0, 0.8, hl - 0.03), Vector3(hw * 2.0, 0.06, 0.13), 9.0, 0.5, alu.lightened(0.15))
	g.box(Vector3(0, 0.76, -hl - 0.05), Vector3(hw * 2.0, 0.84, 0.06), 9.0, 0.5, alu, Basis(Vector3.RIGHT, 0.1))
	if lod == 0:
		# membrures exterieures, lisse, ecubiers
		for s in [-1.0, 1.0]:
			for i in 9:
				g.box(Vector3(s * (hw + 0.025), 0.38, -3.1 + i * 0.92), Vector3(0.05, 0.76, 0.07), 9.0, 0.5, alu.darkened(0.4))
			g.box(Vector3(s * (hw + 0.03), 0.34, 0.65), Vector3(0.06, 0.05, hl * 2.0 - 1.4), 9.0, 0.5, alu.darkened(0.45))
		for i in 4:
			g.box(Vector3((i - 1.5) * 0.7, 0.76, -hl - 0.1), Vector3(0.06, 0.78, 0.06), 9.0, 0.5, alu.darkened(0.15), Basis(Vector3.RIGHT, 0.1))
	# poches empilees
	for i in 5:
		for j in 2:
			var n := 4 + (i * 3 + j * 2) % 3
			for h in (n if lod == 0 else 1):
				var o := Vector3((j - 0.5) * 1.08, 0.25 + h * 0.1, -3.3 + i * 0.62)
				var bb := Basis(Vector3.UP, PI * 0.5 + g.rng.randf_range(-0.08, 0.08))
				if lod == 0: _poche(g, o, bb, g.rng.randf(), 0)
				else: g.box(o + Vector3(0, n * 0.05, 0), Vector3(1.0, n * 0.1, 0.5), 6.0, 0.4, Color(0.05, 0.05, 0.05, 1.0))
	# potence, console et moteur
	g.box(Vector3(0.75, 0.75, 2.2), Vector3(0.6, 1.02, 0.5), 11.0, 0.5, Color(0.32, 0.34, 0.34, 1.0))
	g.box(Vector3(0.75, 1.33, 2.06), Vector3(0.56, 0.22, 0.04), 11.0, 0.5, Color(0.06, 0.07, 0.08, 1.0), Basis(Vector3.RIGHT, -0.4))
	g.box(Vector3(0, 0.98, hl + 0.28), Vector3(0.36, 0.52, 0.56), 11.0, 0.5, Color(0.07, 0.075, 0.08, 1.0), Basis(Vector3.RIGHT, 0.06))
	g.box(Vector3(0, 0.3, hl + 0.3), Vector3(0.15, 1.3, 0.26), 11.0, 0.5, Color(0.07, 0.075, 0.08, 1.0))
	var kk := 8 if lod == 0 else 4
	g.tube([Vector3(-1.2, 0.24, 0.35), Vector3(-1.2, 2.2, 0.35), Vector3(-1.0, 2.5, 0.35), Vector3(0.1, 2.75, 0.35)], [0.06, 0.055, 0.05, 0.04], kk, 9.0, 0.5, alu)
	if lod == 0:
		g.bar(Vector3(0.05, 2.74, 0.35), Vector3(0.05, 1.7, 0.35), 0.008, 0.008, 4, 4.0, 0.3, Color(0.25, 0.22, 0.16, 1.0))
		# caisses a huitres et volant
		for i in 3:
			var o := Vector3(-0.85 + (i % 2) * 0.05, 0.42 + 0.33 * float(i / 2), 2.1 + (i % 2) * 0.75)
			var cc := Color(0.10, 0.2, 0.33, 1.0) if i != 1 else Color(0.42, 0.13, 0.06, 1.0)
			g.box(o, Vector3(0.6, 0.32, 0.42), 11.0, 0.5, cc)
			g.box(o + Vector3(0, 0.161, 0), Vector3(0.54, 0.02, 0.36), 6.0, 0.4, Color(0.05, 0.05, 0.05, 1.0))
		var pw: Array = []
		var rw: Array = []
		for i in 17:
			var a := TAU * i / 16.0
			pw.append(Vector3(0.75 + cos(a) * 0.18, 1.12 + sin(a) * 0.18, 2.5 + sin(a) * 0.05))
			rw.append(0.013)
		g.tube(pw, rw, 5, 11.0, 0.5, Color(0.03, 0.03, 0.03, 1.0))
		# pare-battage en pneus
		for z in [-2.4, 0.2, 2.6]:
			for s in [-1.0, 1.0]:
				var pt: Array = []
				var rt: Array = []
				for i in 13:
					var a := TAU * i / 12.0
					pt.append(Vector3(s * (hw + 0.07), 0.45 + cos(a) * 0.2, z + sin(a) * 0.2))
					rt.append(0.075)
				g.tube(pt, rt, 6, 11.0, 0.5, Color(0.035, 0.035, 0.035, 1.0))
	# ancre a l'avant : bout vers le fond
	g.bar(Vector3(0.6, 0.75, -hl), Vector3(1.4, -1.2, -hl - 2.6), 0.012, 0.012, 3, 4.0, 0.3, Color(0.25, 0.22, 0.16, 1.0))
