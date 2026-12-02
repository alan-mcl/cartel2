class_name IcosphereMesh
extends RefCounted

## Shared unit icosphere for irregular comet and KBO globes ([PlanetBackdrop]).
const DEFAULT_SUBDIVISIONS := 4


static func build(radius: float, subdivisions: int = DEFAULT_SUBDIVISIONS) -> ArrayMesh:
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var verts: Array[Vector3] = [
		Vector3(-1.0, phi, 0.0),
		Vector3(1.0, phi, 0.0),
		Vector3(-1.0, -phi, 0.0),
		Vector3(1.0, -phi, 0.0),
		Vector3(0.0, -1.0, phi),
		Vector3(0.0, 1.0, phi),
		Vector3(0.0, -1.0, -phi),
		Vector3(0.0, 1.0, -phi),
		Vector3(phi, 0.0, -1.0),
		Vector3(phi, 0.0, 1.0),
		Vector3(-phi, 0.0, -1.0),
		Vector3(-phi, 0.0, 1.0),
	]
	var faces: Array[PackedInt32Array] = [
		PackedInt32Array([0, 11, 5]),
		PackedInt32Array([0, 5, 1]),
		PackedInt32Array([0, 1, 7]),
		PackedInt32Array([0, 7, 10]),
		PackedInt32Array([0, 10, 11]),
		PackedInt32Array([1, 5, 9]),
		PackedInt32Array([5, 11, 4]),
		PackedInt32Array([11, 10, 2]),
		PackedInt32Array([10, 7, 6]),
		PackedInt32Array([7, 1, 8]),
		PackedInt32Array([3, 9, 4]),
		PackedInt32Array([3, 4, 2]),
		PackedInt32Array([3, 2, 6]),
		PackedInt32Array([3, 6, 8]),
		PackedInt32Array([3, 8, 9]),
		PackedInt32Array([4, 9, 5]),
		PackedInt32Array([2, 4, 11]),
		PackedInt32Array([6, 2, 10]),
		PackedInt32Array([8, 6, 7]),
		PackedInt32Array([9, 8, 1]),
	]

	for i in verts.size():
		verts[i] = verts[i].normalized() * radius

	var midpoint_cache: Dictionary = {}
	for _sub in subdivisions:
		var next_faces: Array[PackedInt32Array] = []
		for tri in faces:
			var a := tri[0]
			var b := tri[1]
			var c := tri[2]
			var ab := _midpoint(a, b, verts, midpoint_cache, radius)
			var bc := _midpoint(b, c, verts, midpoint_cache, radius)
			var ca := _midpoint(c, a, verts, midpoint_cache, radius)
			next_faces.append_array([
				PackedInt32Array([a, ab, ca]),
				PackedInt32Array([b, bc, ab]),
				PackedInt32Array([c, ca, bc]),
				PackedInt32Array([ab, bc, ca]),
			])
		faces = next_faces

	var built_vertices := PackedVector3Array()
	var built_uvs := PackedVector2Array()
	var built_indices := PackedInt32Array()
	built_vertices.resize(verts.size())
	built_uvs.resize(verts.size())
	for i in verts.size():
		built_vertices[i] = verts[i]
		built_uvs[i] = _equirect_uv(verts[i].normalized())
	for tri in faces:
		for vi in tri:
			built_indices.append(vi)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = built_vertices
	arrays[Mesh.ARRAY_TEX_UV] = built_uvs
	arrays[Mesh.ARRAY_INDEX] = built_indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _midpoint(
	i0: int,
	i1: int,
	verts: Array[Vector3],
	cache: Dictionary,
	radius: float
) -> int:
	var lo := mini(i0, i1)
	var hi := maxi(i0, i1)
	var key := "%d_%d" % [lo, hi]
	if cache.has(key):
		return int(cache[key])
	var mid := (verts[i0] + verts[i1]) * 0.5
	mid = mid.normalized() * radius
	var index := verts.size()
	verts.append(mid)
	cache[key] = index
	return index


static func _equirect_uv(dir: Vector3) -> Vector2:
	var u := atan2(dir.z, dir.x) / TAU + 0.5
	var v := asin(clampf(dir.y, -1.0, 1.0)) / PI + 0.5
	return Vector2(u, v)