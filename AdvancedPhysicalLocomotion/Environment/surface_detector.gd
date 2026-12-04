class_name APLSurfaceDetector
extends RefCounted

static func analyze(world: World3D, origin: Vector3, direction: Vector3,
		excluded_rid: RID, ray_length: float) -> Dictionary:
	if world == null:
		return {"hit": false, "kind": "none"}
	var state := world.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction.normalized() * ray_length)
	query.exclude = [excluded_rid]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := state.intersect_ray(query)
	if hit.is_empty():
		return {"hit": false, "kind": "none"}
	var normal: Vector3 = hit.normal
	var kind := "wall" if absf(normal.y) < 0.55 else "ground"
	if normal.y > 0.55:
		kind = "slope" if normal.dot(Vector3.UP) < 0.94 else "ground"
	return {
		"hit": true,
		"kind": kind,
		"point": hit.position,
		"normal": normal,
		"distance": origin.distance_to(hit.position),
		"collider": hit.collider,
	}
