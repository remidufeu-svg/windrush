extends Control
## PostGrid : support du post-traitement (shaders/post.gdshader) : une grille plein écran au lieu d'un
## simple rectangle. Les effets très doux (rayons de soleil, occultation du soleil) sont
## calculés aux sommets, un tous les CELL pixels, puis interpolés ; le reste reste par pixel.

const CELL := 8.0
var _mesh: ArrayMesh
var _sz := Vector2.ZERO

func _ready() -> void:
	resized.connect(_rebuild)
	_rebuild()

func _rebuild() -> void:
	if size.x < 1.0 or size.y < 1.0 or (size == _sz and _mesh != null):
		return
	_sz = size
	var nx := int(ceil(size.x / CELL))
	var ny := int(ceil(size.y / CELL))
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	verts.resize((nx + 1) * (ny + 1))
	uvs.resize((nx + 1) * (ny + 1))
	var k := 0
	for j in ny + 1:
		var v := float(j) / float(ny)
		for i in nx + 1:
			var u := float(i) / float(nx)
			verts[k] = Vector2(u * size.x, v * size.y)
			uvs[k] = Vector2(u, v)
			k += 1
	var idx := PackedInt32Array()
	idx.resize(nx * ny * 6)
	k = 0
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + nx + 1
			idx[k] = a
			idx[k + 1] = a + 1
			idx[k + 2] = b
			idx[k + 3] = a + 1
			idx[k + 4] = b + 1
			idx[k + 5] = b
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	queue_redraw()

func _draw() -> void:
	if _mesh != null:
		draw_mesh(_mesh, null)
