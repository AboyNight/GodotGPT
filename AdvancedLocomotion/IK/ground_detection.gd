class_name GroundDetection
extends RefCounted
## Ray based ground queries used by the foot layer.
##
## The character mesh has no collision shape per bone, so the terrain under a
## foot is found with a ray from above the ankle down past it. One ray per foot
## and one per toe is enough for flat ground, ramps and stair edges.

var _space: PhysicsDirectSpaceState3D
var _exclude: Array[RID] = []


func setup(space: PhysicsDirectSpaceState3D, body: RID) -> void:
	_space = space
	_exclude = []
	if body.is_valid():
		_exclude.append(body)


## Refreshes the queried space without losing the exclusion list. The direct
## space state is only guaranteed during a physics step, so the character
## passes it again every frame.
func set_space(space: PhysicsDirectSpaceState3D) -> void:
	_space = space


## Casts from [param from] upward by [param up] then down by [param down].
func probe(from: Vector3, up: float, down: float) -> Dictionary:
	if _space == null:
		return {"hit": false, "position": Vector3.ZERO, "normal": Vector3.UP}
	var query := PhysicsRayQueryParameters3D.create(
		from + Vector3.UP * up, from - Vector3.UP * down, 0xFFFFFFFF, _exclude)
	var hit := _space.intersect_ray(query)
	if hit.is_empty():
		return {"hit": false, "position": Vector3.ZERO, "normal": Vector3.UP}
	var normal: Vector3 = hit["normal"]
	if normal.dot(Vector3.UP) < 0.0:
		normal = -normal
	return {
		"hit": true,
		"position": hit["position"],
		"normal": normal.normalized(),
	}
