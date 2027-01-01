extends GameTest
## Security checkpoints (#344): the baked area still ends at the outer street. With all eight ends
## of the roads between blocks open, a route asked from the street toward any point a checkpoint
## publishes past that street stops short of the street's edge, so no NPC plans its way into a
## checkpoint; the street right before each opening is on the map.

const SEED := 2
const CHECKPOINTS := 8
## How far past the street's edge a route's end may lie (px): a rounding.
const SLACK := 1.0
## How near its goal a route that arrives ends, and how near the street in front of an opening is
## to the map (px).
const REACHED := 30.0


func describe() -> Dictionary:
	return {
		"name": "No route leads past the outer street into a checkpoint",
		"description": "Routes from the street to where cars and people appear and wait in a "
			+ "checkpoint all stop short of the outer street's edge.",
		"tags": ["navigation", "district", "checkpoint"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.set_static(WorldGenCheckpointConfig, &"count", CHECKPOINTS)


func run(t: TestContext) -> void:
	var district := t.world.get("district") as Node2D
	if not t.require(district != null, "the world holds the district"):
		return
	var map := NavWorld.map_of(t.world)
	if not t.require(await t.until(func(): return NavBuilder.ready(map), 10.0), "the map is baked"):
		return
	var records := DistrictReads.get_checkpoints(district)
	if not t.require(records.size() == CHECKPOINTS, "%d checkpoints" % records.size()):
		return
	for record: Dictionary in records:
		_check_record(t, map, record)


## In the checkpoint's own frame -y leads out of the district and 0 is the outer street's edge, so
## no route's end may have a negative y.
func _check_record(t: TestContext, map: RID, record: Dictionary) -> void:
	var at := "place %d" % record["place"]
	var own: Transform2D = (record["frame"] as Transform2D).affine_inverse()
	var from: Vector2 = record["points"]["cars"]["join"]
	t.check(NavBuilder.snap(map, from).distance_to(from) < REACHED,
		"%s: the street at %s is off the map" % [at, from])
	for goal: Array in [
		["cars", "appear"], ["cars", "disappear"], ["cars", "wait_in"],
		["people", "appear"], ["people", "gate_in"], ["people", "gate_out"],
	]:
		var to: Vector2 = record["points"][goal[0]][goal[1]]
		var way := NavBuilder.route(map, from, to)
		var end: Vector2 = way[way.size() - 1]
		t.check(
			(own * end).y >= -SLACK,
			"%s: the route to %s %s ends %.0f px past the street" % [
				at, goal[0], goal[1], -(own * end).y,
			],
		)
