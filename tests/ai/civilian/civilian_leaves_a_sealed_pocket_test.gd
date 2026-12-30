extends GameTest
## #270, docs/civilians.md CV12: a civilian whose hiding place the map has since sealed, by the
## door it opened (its leaf carved at its open stop) and the crates beside it, still comes out
## after the quiet spell, back the way it went in. Twenty civilians of a district and a volley of
## shots about them put one there.
## Re-pinned for #343: block 8 lies 140 px further east and south (340 px roads), the pocket and
## `out` with it. The civilians start from other places on the wider district, so the volley's seed
## is one that puts a civilian in the pocket (47, was 5).

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const SEED := 23
## The block whose tower holds the pocket, and the spot in it.
const BLOCK := 8
const POCKET := Vector2(1698, 950)
const SHOTS := 14
## The seed of the volley's shots.
const VOLLEY := 47


func describe() -> Dictionary:
	return {
		"name": "A civilian sealed in by the door it opened comes out after the quiet spell",
		"description": "Of twenty civilians fleeing a volley, one hides where the door it opened "
			+ "seals the way on the map; once all is quiet it walks out all the same.",
		"tags": ["ai", "civilian", "district", "flight", "door", "navigation"],
		"timeout": 220.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED, Walk.PLAN)
	# BLOCK and POCKET are a place in the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.declared_match({ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": 20 })


func run(t: TestContext) -> void:
	var civs: Array = t.world.match_handle.crowd.civilians
	await t.seconds(3.0)
	await _volley(t, civs)
	var tower := Flight.tower(t, BLOCK)
	await t.seconds(15.0)
	var there := civs.filter(
		func(c: Node2D) -> bool: return c.global_position.distance_to(POCKET) < 12.0,
	)
	if not t.require(there.size() == 1, "premise: a civilian hides in the pocket"):
		return
	var civ := there[0] as Node2D
	var map := NavWorld.map_of(civ)
	var out := Vector2(1780, 950)
	var way := NavBuilder.route(map, civ.global_position, out)
	t.require(way[way.size() - 1].distance_to(out) > 40.0, "premise: the map seals it in")
	var left := func() -> bool: return not tower.has_point(civ.global_position)
	var came: bool = await t.until(left, CivilianFlightTuning.quiet_time + 30.0)
	if not t.require(came, "it comes out (at %s)" % civ.global_position.round()):
		return
	var from := civ.global_position
	await t.seconds(8.0)
	t.check(civ.global_position.distance_to(from) > 80.0, "and walks on (%s)" % civ.position)


## `SHOTS` shots about the civilians, one every 1.5 s.
func _volley(t: TestContext, civs: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = VOLLEY
	for i in SHOTS:
		var near: Node2D = civs[rng.randi() % civs.size()]
		var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(60.0, 500.0)
		EventBus.post(&"shot", {
			"position": near.global_position + off, "gun": &"pistol", "attacker": null,
			"power": 1.0,
		})
		await t.seconds(1.5)
