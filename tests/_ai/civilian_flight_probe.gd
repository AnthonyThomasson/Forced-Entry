extends RefCounted
## Shared setup and reads of the civilian flight tests (not a test itself):
## `const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")`. A shot is a puppet's real
## one, fired away from the civilian; what the civilian does is read off its body.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Spots := preload("res://scenes/ai/civilian/civilian_hide_spots.gd")
## A civilian this slow (px/s) and crouched has stopped to hide.
const STILL := 5.0


## Puppet `id` fires one round toward `toward` and returns where it left the barrel (INF when no
## round left it).
static func shot(t: TestContext, id: StringName, toward: Vector2) -> Vector2:
	var shooter := t.puppet(id)
	var gunman := t.actor(id) as Node2D
	var before := t.events_of(&"shot").size()
	shooter.aim_at(toward)
	await t.frames(4)
	shooter.shoot()
	await t.until(func() -> bool: return t.events_of(&"shot").size() > before, 1.0)
	var fired := t.events_of(&"shot")
	if fired.size() <= before:
		return Vector2.INF
	return fired[before].get("position", gunman.global_position)


## Whether `civ` has stopped, crouched.
static func hidden(civ: Node2D) -> bool:
	return civ.posture.stance() == &"crouch" and civ.movement.velocity.length() < STILL


## Whether a standing eye at `source` sees `civ` as it is now.
static func seen_from(civ: Node2D, source: Vector2) -> bool:
	return SightRay.sees(
		TwinSpace.space_of(civ),
		PlanSpace.lift(source, BodyHeights.eye(BodyHeights.STAND)),
		civ.global_position,
		BodyHeights.sight_points(civ.posture.pose()),
	)


## Watch `civ` until it has hidden (`within` s at most): `{ hidden, least, ran, entered }`, `least`
## the nearest it came to `source`, `ran` whether it ran, `entered` whether it was ever in the rect
## `keep_out`.
static func until_hidden(
	t: TestContext,
	civ: Node2D,
	source: Vector2,
	within: float,
	keep_out := Rect2(),
) -> Dictionary:
	var seen := {
		"least": civ.global_position.distance_to(source), "ran": false, "entered": false,
		"left": false,
	}
	var look := func() -> bool:
		var at := civ.global_position
		seen["least"] = minf(seen["least"], at.distance_to(source))
		seen["ran"] = seen["ran"] or civ.movement.is_running()
		seen["entered"] = seen["entered"] or keep_out.has_point(at)
		# Not crouched before it has set off.
		seen["left"] = seen["left"] or civ.movement.is_running()
		return seen["left"] and hidden(civ)
	seen["hidden"] = await t.until(look, within)
	return seen


## The rect of the rooms of the tower of block `block` of the world's district.
static func tower(t: TestContext, block: int) -> Rect2:
	for entry: Dictionary in DistrictReads.get_towers(t.world.district):
		if entry["block"] == block:
			return entry["rect"]
	return Rect2()


## The house's rect.
static func house(t: TestContext) -> Rect2:
	return tower(t, 4)


## The door of the world standing at `at`, or null.
static func door_at(t: TestContext, at: Vector2) -> Node2D:
	for door: Node2D in t.world.get_tree().get_nodes_in_group(&"doors"):
		if door.leaf_pose(0.0).origin.distance_to(at) < 30.0:
			return door
	return null


## Hand `civ` a ground to flee over in place of its own: the rooms it may hide in and the house,
## with no walkway (calm, it stands). Returns the ground.
static func hand_ground(civ: Node2D, rooms: Array, house_rect := Rect2()) -> CivilianGround:
	return hand_one_ground([civ], rooms, house_rect)


## Hand every one of `civs` the one same such ground and its hide spots, as a match hands them to
## all its civilians. Returns the ground.
static func hand_one_ground(civs: Array, rooms: Array, house_rect := Rect2()) -> CivilianGround:
	var ground := CivilianGround.new()
	ground.rooms.assign(rooms)
	ground.house = house_rect
	var spots := Spots.new()
	for civ: Node2D in civs:
		for child: Node in civ.get_children():
			if child.has_method(&"walk_on"):
				child.walk_on(ground, 1, spots)
	return ground


## A room whose only hiding spots are at `at` (2 px about it).
static func spot_room(at: Vector2) -> Rect2:
	return Rect2(at - Vector2(29, 29), Vector2(58, 58))
