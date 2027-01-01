extends GameTest
## Ticket #360 with #344's hardware (`docs/vehicles.md` V13): a checkpoint's hardware is no floor.
## A wheel over a jersey barrier, over a shut arm's boom and over the rest post between the lanes
## reads the floor under it, never the solid's top.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## A floor put under each, and the height (px) of a wheel over it: high enough to feel from above
## every solid, low enough to reach that floor.
const FLOOR := 20.0
const WHEEL := 32.0
## Where each stands, own frame.
const OVER := {
	"a barrier": Vector2(-166, -106),
	"the shut arm's boom": Vector2(75, Maps.ARM_Y),
	"the rest post": Vector2(0, Maps.ARM_Y),
}


func describe() -> Dictionary:
	return {
		"name": "A wheel over a checkpoint's hardware reads the floor",
		"description": "The ground under a wheel over a barrier, a boom or the rest post is the "
			+ "floor, not the solid.",
		"tags": ["checkpoint", "vehicle", "suspension", "3d"],
		"timeout": 5.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	var ground := VehicleGround.new()
	var space: PhysicsDirectSpaceState3D = t.world.twin_space().space()
	for what: String in OVER:
		var at := Maps.at(OVER[what].x, OVER[what].y)
		var slab := Street.raise(t, Rect2(at - Vector2(30, 30), Vector2(60, 60)), FLOOR)
		await t.frames(2)
		var down := PhysicsRayQueryParameters3D.create(
			PlanSpace.lift(at, WHEEL + 12.0),
			PlanSpace.lift(at, 0.0),
			PhysicsLayers.TWIN_WORLD | PhysicsLayers.TWIN_WALKOVER,
		)
		var hit: Dictionary = space.intersect_ray(down)
		var top := PlanSpace.height_of(hit["position"]) if not hit.is_empty() else 0.0
		t.check(top > FLOOR + 2.0, "premise: %s stands under the wheel (%.1f)" % [what, top])
		var read := ground.floor_under(space, at, WHEEL)
		t.check(
			absf(read - FLOOR) < 0.1, "over %s the wheel reads the floor (%.1f)" % [what, read]
		)
		slab.queue_free()
		await t.frames(2)
