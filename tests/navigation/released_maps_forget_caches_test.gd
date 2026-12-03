extends GameTest
## A map the navigation domain made and released keeps nothing learned of it (#280): a district's
## steering map, an avoid map and its planning ring map are each asked a snap and a route while they
## stand, then the planning region is freed, which releases all three. A freed map's id is never
## used again and a query of it is an engine error, so what is asserted is that the server no longer
## lists it and the caches no longer hold it.

const SEED := 7
## How long (sim s) a map may take to answer: it is baked and taken in on the server's threads.
const WAIT := 12.0
## The radius (px) of the hole the avoid map is asked to carve.
const HOLE := 20.0


func describe() -> Dictionary:
	return {
		"name": "A released map keeps no snap or route",
		"description": "A district's steering, avoid and ring maps are each asked a snap and a "
			+ "route, then freed with the planning region; neither answer is kept.",
		"tags": ["navigation", "district", "path"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	var map := NavWorld.map_of(t.world.house)
	var nav := NavWorld.on(map)
	if not t.require(nav != null, "premise: the district has a planning region"):
		return
	var region := nav.region
	var state := nav.state
	var rooms := WorldGen.get_rooms(t.world.house)
	var from := (rooms[0]["rect"] as Rect2).get_center()
	var to := (rooms[1]["rect"] as Rect2).get_center()
	var avoid := await _avoid_map(t, map, from, to)
	if not t.require(avoid.is_valid(), "premise: an avoid map answers"):
		return
	var maps := {
		"steering": NavBuilder.steering_map(map),
		"avoid": avoid,
		"ring": NavRing.map_of(map),
	}
	for kind: String in maps:
		var made: RID = maps[kind]
		if not t.require(
			await t.until(func() -> bool: return NavBuilder.ready(made), WAIT),
			"premise: the %s map answers" % kind,
		):
			return
		NavBuilder.snap(made, from)
		NavBuilder.route(made, from, to)
		if not t.require(
			state.snaps.holds(made) and state.routes.holds(made),
			"premise: the %s map's snap and route are remembered" % kind,
		):
			return
	NavBuilder.route(map, from, to)
	if not t.require(state.routes.holds(map), "premise: the planning map's route is remembered"):
		return
	region.queue_free()
	await t.frames(2)
	if not t.require(not is_instance_valid(region), "premise: the planning region is freed"):
		return
	await _check_released(t, state, maps, map)


## Every map of `maps` is freed and `state` keeps nothing of it, nor a route of the planning map
## `map`.
func _check_released(t: TestContext, state: NavState, maps: Dictionary, map: RID) -> void:
	for kind: String in maps:
		var made: RID = maps[kind]
		t.check(
			await t.until(
				func() -> bool: return not NavigationServer3D.get_maps().has(made),
				WAIT,
			),
			"the released %s map is freed" % kind,
		)
		t.check(not state.snaps.holds(made), "no snap of the released %s map is kept" % kind)
		t.check(not state.routes.holds(made), "no route of the released %s map is kept" % kind)
	t.check(not state.routes.holds(map), "nor a route of the planning map")


## The avoid map that carves a body's hole at `from` out of `map`'s world, once it answers; invalid
## when none does in time.
func _avoid_map(t: TestContext, map: RID, from: Vector2, to: Vector2) -> RID:
	var carve := { "key": "released", "holes": [NavBuilder.body_hole(from, HOLE)] }
	var answer := {}
	await t.until(
		func() -> bool:
			answer.merge(NavBuilder.avoid_route(map, carve, from, to), true)
			return answer.has("map"),
		WAIT,
	)
	return answer.get("map", RID())
