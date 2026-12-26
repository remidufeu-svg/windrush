extends Node
## Calcule les sargasses du Free Ride (assets/bretagne/sargasses.png), lues par scripts/world/sargassum.gd.
##   godot --headless --path . res://tools/sargasse_zones.tscn        (à relancer si la carte bouge, puis --import)
## Un recoin fermé, c'est de l'eau d'où l'on voit la terre de presque tous les côtés : le courant n'y passe pas.

const S := preload("res://scripts/world/sargassum.gd")
const CELL := 10.0            # m : pas de l'analyse
const REACH := 26             # cases (260 m) sondées dans 16 directions
const FOND := 0.5             # m d'eau au moins

func _ready() -> void:
	var t := Terrain.new()
	add_child(t)
	t.build()
	var r := t.depth_rect()
	var n := Vector2i((r.size / CELL).ceil())
	var land := PackedByteArray()
	land.resize(n.x * n.y)
	for y in n.y:
		for x in n.x:
			var p := r.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
			land[y * n.x + x] = 1 if t.depth_at(p.x, p.y) < 0.0 else 0
	var dirs: Array = []
	for i in 16:
		dirs.append(Vector2.from_angle(TAU * i / 16.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 0.0035
	var full := S.grid_size(r)
	var img := Image.create_empty(full.x, full.y, false, Image.FORMAT_L8)
	var wet := func(p: Vector2) -> bool:
		var w := r.position + p * S.PX
		return t.depth_at(w.x, w.y) >= FOND
	var view := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGB8)
	var tot := [0, 0]
	var wind := Settings.wind_to_dir().angle()
	for y in n.y:
		for x in n.x:
			if land[y * n.x + x] == 1:
				view.set_pixel(x, y, Color(0.55, 0.5, 0.4))
				continue
			var hit := 0.0
			var close := REACH
			var shore := 0.0          # cap de la rive la plus proche
			for d: Vector2 in dirs:
				for s in range(1, REACH + 1):
					var q := Vector2i(roundi(x + d.x * s), roundi(y + d.y * s))
					if q.x < 0 or q.y < 0 or q.x >= n.x or q.y >= n.y:
						break
					if land[q.y * n.x + q.x] == 1:
						hit += 1.0 - 0.5 * s / REACH
						if s < close:
							close = s
							shore = d.angle() + PI * 0.5
						break
			var shut := smoothstep(0.52, 0.74, hit / 16.0)
			var zone := smoothstep(-0.05, 0.4, nz.get_noise_2d(x * CELL, y * CELL))       # des coins avec, des coins sans
			var coast := 1.0 - smoothstep(8.0, 24.0, close)
			# dans un recoin, le vent plaque les algues contre la rive
			var k := maxf(shut * zone * (0.15 if close <= 3 else 0.035), 0.0025 * coast * zone + 0.0003 * coast)
			view.set_pixel(x, y, Color(0.05, 0.15 + 0.3 * shut, 0.35))
			var c := r.position + (Vector2(x, y) + Vector2(rng.randf(), rng.randf())) * CELL
			if rng.randf() >= k or x == 0 or y == 0 or x >= n.x - 2 or y >= n.y - 2 or t.depth_at(c.x, c.y) < FOND:
				continue
			var rec := shut >= 0.4
			S.amas(img, (c - r.position) / S.PX, S.amas_size(rng, 3.0, 38.0 if rec else 24.0),
				shore + rng.randfn(0.0, 0.3) if rec else wind + rng.randfn(0.0, 0.4), rng, wet)
			tot[1 if rec else 0] += 1
	img.save_png(ProjectSettings.globalize_path(S.ZONES))
	view.save_png("/tmp/sargasses_vue.png")          # terre, eau libre et recoins, pour contrôle
	print("SARGASSES : grille %s, %d amas dans les recoins, %d ailleurs" % [n, tot[1], tot[0]])
	get_tree().quit()
