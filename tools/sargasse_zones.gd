extends Node
## Calcule les sargasses du Free Ride (assets/bretagne/sargasses.png), lues par scripts/world/sargassum.gd.
##   godot --headless --path . res://tools/sargasse_zones.tscn        (à relancer si la carte bouge, puis --import)
## Un recoin fermé, c'est de l'eau d'où l'on voit la terre de presque tous les côtés : le courant n'y passe pas.

const S := preload("res://scripts/world/sargassum.gd")
const REACH := 26             # cases (260 m) sondées dans 16 directions
const FOND := 0.5             # m d'eau au moins

func _ready() -> void:
	var t := Terrain.new()
	add_child(t)
	t.build()
	var r := t.depth_rect()
	var n := S.grid_size(r)
	var land := PackedByteArray()
	land.resize(n.x * n.y)
	for y in n.y:
		for x in n.x:
			var p := r.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * S.CELL
			land[y * n.x + x] = 1 if t.depth_at(p.x, p.y) < 0.0 else 0
	var dirs: Array = []
	for i in 16:
		dirs.append(Vector2.from_angle(TAU * i / 16.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 0.0035
	var img := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGB8)
	var view := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGB8)
	var tot := [0, 0]
	for y in n.y:
		for x in n.x:
			if land[y * n.x + x] == 1:
				view.set_pixel(x, y, Color(0.55, 0.5, 0.4))
				continue
			var hit := 0.0
			var close := REACH
			for d: Vector2 in dirs:
				for s in range(1, REACH + 1):
					var q := Vector2i(roundi(x + d.x * s), roundi(y + d.y * s))
					if q.x < 0 or q.y < 0 or q.x >= n.x or q.y >= n.y:
						break
					if land[q.y * n.x + q.x] == 1:
						hit += 1.0 - 0.5 * s / REACH
						close = mini(close, s)
						break
			var shut := smoothstep(0.52, 0.74, hit / 16.0)
			var zone := smoothstep(-0.05, 0.4, nz.get_noise_2d(x * S.CELL, y * S.CELL))       # des coins avec, des coins sans
			var coast := 1.0 - smoothstep(8.0, 24.0, close)
			var k := maxf(shut * (0.45 + 0.5 * zone), 0.05 * coast * zone + 0.005 * coast)
			view.set_pixel(x, y, Color(0.05, 0.15 + 0.3 * shut, 0.35))
			var j := Vector2(rng.randf(), rng.randf())
			var big := rng.randf()
			var c := r.position + (Vector2(x, y) + j) * S.CELL
			if rng.randf() >= k or x == 0 or y == 0 or x >= n.x - 2 or y >= n.y - 2 or t.depth_at(c.x, c.y) < FOND:
				continue
			S.put(img, Vector2i(x, y), j, lerpf(1.1, 2.4, big) if shut < 0.4 else lerpf(1.8, 3.7, big))
			view.set_pixel(x, y, Color(1.0, 0.6, 0.1))
			tot[1 if shut >= 0.4 else 0] += 1
	img.save_png(ProjectSettings.globalize_path(S.ZONES))
	view.save_png("/tmp/sargasses_vue.png")
	print("SARGASSES : grille %s, %d tas dans les recoins, %d ailleurs" % [n, tot[1], tot[0]])
	get_tree().quit()
