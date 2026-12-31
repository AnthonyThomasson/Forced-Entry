extends RefCounted
## Testing helper (ticket #344, not a test): the real checkpoint records of a district (all eight
## places, on the four sides), built one by one into a test world, and the reads the far end's,
## sign's and floodlights' tests share. A test sets `WorldGenCheckpointConfig.count` to 8.
## `const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")`.

## The longest vehicle (px): a van, its length and width.
const VAN := Vector2(110.0, 260.0)


## The records of the district of `district_seed` (in the layout's own frame; `link` and `points`
## are in that frame too).
static func records(district_seed := 1) -> Array:
	return DistrictLayout.compute(district_seed, "")["checkpoints"]


## Build the moving parts and dressing of `record` in the world of `t`, and twin them.
static func spawn(t: TestContext, record: Dictionary) -> Checkpoint:
	var checkpoint := CheckpointFactory.spawn(record, t.world.house)
	await t.frames(3)
	return checkpoint


## The world point of the record's own-frame (x, y): y negative is out of the district.
static func at(record: Dictionary, x: float, y: float) -> Vector2:
	return (record["frame"] as Transform2D) * Vector2(x, y)


## The record's own-frame point of the world point `p`.
static func own(record: Dictionary, p: Vector2) -> Vector2:
	return (record["frame"] as Transform2D).affine_inverse() * p


## What a line from `height` px above world point `p` straight down meets first among `mask`:
## `{}` or `{ owner, height }`.
static func under(t: TestContext, p: Vector2, mask: int, height := 800.0) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		PlanSpace.lift(p, height), PlanSpace.lift(p, 0.0), mask
	)
	var hit := TwinSpace.space_of(t.world.house).intersect_ray(query)
	if hit.is_empty():
		return {}
	return { "owner": TwinSpace.owner_of(hit["collider"]), "height": PlanSpace.height_of(
			hit["position"]) }


## What a level line `height` px up from `from` to `to` meets first: `{}` or `{ owner, at }`.
static func along(t: TestContext, from: Vector2, to: Vector2, height: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		PlanSpace.lift(from, height), PlanSpace.lift(to, height), PhysicsLayers.TWIN_WORLD
	)
	var hit := TwinSpace.space_of(t.world.house).intersect_ray(query)
	if hit.is_empty():
		return {}
	return { "owner": TwinSpace.owner_of(hit["collider"]),
			"at": PlanSpace.plan_of(hit["position"]) }


## The still pieces of the far end, sign and floodlights under `checkpoint` whose `part` is `part`
## (any, when &"").
static func pieces(checkpoint: Checkpoint, part := &"") -> Array:
	return checkpoint.get_children().filter(
		func(n: Node) -> bool:
			return n is CheckpointTunnelPiece and (part == &"" or n.part == part)
	)


## The pieces whose solid body comes within `radius` px of world point `p`, between the floor and
## `height`.
static func standing(t: TestContext, p: Vector2, radius: float, height := 90.0) -> Array:
	var shape := CylinderShape3D.new()
	shape.radius = radius * RenderConfig.unit
	shape.height = (height - 1.0) * RenderConfig.unit
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = PhysicsLayers.TWIN_WORLD
	query.transform = Transform3D(Basis.IDENTITY, PlanSpace.lift(p, (height + 1.0) * 0.5))
	var out: Array = []
	for found: Dictionary in TwinSpace.space_of(t.world.house).intersect_shape(query, 16):
		var owner := TwinSpace.owner_of(found["collider"])
		if owner is CheckpointTunnelPiece and not out.has(owner):
			out.append(owner)
	return out
