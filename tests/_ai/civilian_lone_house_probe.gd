extends RefCounted
## Shared run of the lone-house civilian tests (not a test itself): a civilian before the open
## front door of a lone house, shot at from further out, so that straight away is into the house.
## `const Lone := preload("res://tests/_ai/civilian_lone_house_probe.gd")`.

## How far (px) out of the front door the civilian stands, and the shot is fired.
const STANDS := 90.0
const SHOT := 400.0


## Put `civ` out of the front door, open it, post a shot beyond, and check the civilian runs and
## is never in a room for `watch` s.
static func run(t: TestContext, civ: Node2D, watch := 8.0) -> void:
	var front: Dictionary = t.world.openings.filter(
		func(o: Dictionary) -> bool: return o["front"],
	)[0]
	var door: Vector2 = front["pos"]
	var out: Vector2 = front["outward"][0]
	for leaf: Node2D in t.world.get_tree().get_nodes_in_group(&"doors"):
		if leaf.leaf_pose(0.0).origin.distance_to(door) < 30.0:
			leaf.open_fully(null)
	civ.global_position = door + out * STANDS
	await t.seconds(1.5)
	var rooms: Array = t.world.rooms
	var indoors := func() -> bool:
		return rooms.any(
			func(room: Dictionary) -> bool:
				return (room["rect"] as Rect2).has_point(civ.global_position),
		)
	if not t.require(not indoors.call(), "premise: it stands outside (%s)" % civ.global_position):
		return
	EventBus.post(&"shot", {
		"position": door + out * SHOT, "gun": &"pistol", "attacker": null, "power": 1.0,
	})
	var seen := { "ran": false }
	var look := func() -> bool:
		seen["ran"] = seen["ran"] or civ.movement.is_running()
		return indoors.call()
	var entered: bool = await t.until(look, watch)
	t.check(seen["ran"], "it runs")
	t.check(not entered, "it never goes into the house (at %s)" % civ.global_position.round())
