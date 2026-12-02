extends GameTest
## A turned chair beside a wall cuts the planning navmesh with its hole, and the cut can leave
## vertices a fraction of a pixel apart: the NavigationServer merges edges by 1 px cell, rejects an
## edge whose ends share one and logs "navigation map synchronization error" (any logged engine
## error fails a test). The grid baker's vertices stand on whole cells, so these spots bake clean
## (the 2D baker's mesh needed a weld, `NavWeld`, now gone: it changed none of 1042 bakes of a full
## run). They are chair spots where an unwelded 2D planning bake went wrong
## (found by a random search of 600 placements), baked both ways: in place (the first bake of a
## `NavWorld` of the house, on a map of its own) and on the server's worker thread (a re-bake of
## the world's).

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Bake := preload("res://tests/_navigation/bake_probe.gd")
const MainProbe := preload("res://tests/_main/main_probe.gd")
const SPOTS := [
	[Vector2(885.1079, 149.3317), 3.55461406707764],
	[Vector2(811.0822, 205.5673), 5.71764612197876],
]


func describe() -> Dictionary:
	return {
		"name": "Furniture beside a wall bakes a clean navmesh",
		"description": "A chair turned at spots beside the terrace house's walls and the planning "
			+ "region is baked each time, in place and off the main thread: no polygon edge "
			+ "collapses into one cell, no edge is shared by three polygons, and the map syncs "
			+ "without an engine error.",
		"tags": ["navigation", "rebake", "furniture", "weld"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s, false)
	s.switch(&"nav.rebake", false)
	s.object(&"chair", "chair", Vector2(740, 60), { "facing": Vector2.LEFT })


func run(t: TestContext) -> void:
	await t.seconds(0.5)
	var nav: NavWorld = t.world.match_handle.nav
	var map: RID = NavWorld.map_of(t.world)
	var aside := MainProbe.viewport(t)  # a world, and so a map, apart from the test's
	var chair: Node2D = t.object(&"chair")
	var problems := []
	for spot: Array in SPOTS:
		chair.global_position = spot[0]
		chair.rotation = spot[1]
		var fresh := NavWorld.add(aside, { "root": t.world.house, "rooms": t.rooms })
		_note(problems, spot, "in place", fresh.region)
		NavigationServer3D.map_force_update(NavWorld.map_of(fresh))
		await t.frames(2)
		fresh.free()
		var done := [false]
		nav.rebake_now(func() -> void: done[0] = true)
		await t.until(func(): return done[0], 5.0, "the off-thread bake lands")
		_note(problems, spot, "off the main thread", nav.region)
		NavigationServer3D.map_force_update(map)
		await t.frames(2)
	t.check(
		problems.is_empty(),
		"every baked navmesh has edges the server can merge: %s" % str(problems),
	)


## Add what is wrong with `region`'s polygon, baked `how` with the chair at `spot`, to `problems`.
func _note(problems: Array, spot: Array, how: String, region: NavigationRegion3D) -> void:
	var why := Bake.problem(region)
	if why != "":
		problems.append("%s turned %.2f (%s): %s" % [spot[0], spot[1], how, why])
