extends GameTest
## A sandbox to play (`docs/vehicles.md` V9): you are the player in an open concrete yard walled in,
## with a red car and a white van parked in it, furniture scattered about to shove, and a few
## dummies standing around. South of the yard runs a street, long enough to take its kerbs at speed:
## a sidewalk level with the yard, the road a kerb below it and a sidewalk beyond. Drive down into
## it straight or at an angle, ride up and down the kerbs along it, or leave a vehicle parked across
## one. Nothing is asserted. Walk up to a door and aim at its handle and press
## Space to get in (the nearest door that can open: the car's four, the van's two cab doors, its
## sliding side door and its rear doors), drive, press Space again to get out. Feel the drift under
## the handbrake, crash into the walls, plough through the furniture, nudge (or run down) a dummy,
## and shoot the bodywork to dent it.

## The yard and the street south of it, and the lines across them (y): where the near sidewalk
## begins, the road and the far sidewalk. A road slab is `SLAB` long, so seams run across it.
const SIZE := Vector2(3600, 2500)
const WALK_FROM := 1500.0
const ROAD_FROM := 1700.0
const ROAD_TO := 2300.0
const SLAB := 600.0


func describe() -> Dictionary:
	return {
		"name": "Vehicle yard",
		"description": "Player-controlled sandbox with a car and a van, a yard and a street "
			+ "with kerbs south of it: Space gets in by "
			+ "the nearest door (and out again), W throttle, S brake then reverse, A/D steer, "
			+ "Shift handbrake (a slide), mouse wheel zoom. On foot: WASD to walk, LMB to fire "
			+ "(dents the bodywork). Crash into the walls, shove the furniture, bump the "
			+ "dummies.",
		"tags": ["sandbox", "player", "vehicle", "car", "van", "drive"],
		"manual": true,
	}


func configure(s: TestSetup) -> void:
	# no floor of the arena's own: the yard's and the street's are laid by `run`
	s.arena(Rect2(Vector2.ZERO, SIZE), { "floor": "" })
	# the furniture gets rammed into heaps, which a re-bake would carve as overlapping holes
	s.switch(&"nav.rebake", false)
	s.actor(&"you", &"player", Vector2(380, 760), { "start_slot": 3 })
	s.vehicle(&"car", &"car", Vector2(620, 600))
	s.vehicle(&"van", &"van", Vector2(640, 940))
	# Furniture to plough through: a dining set in the middle of the yard, a lounge corner, a
	# workshop across the yard.
	s.object(&"table", "dining_table", Vector2(1300, 520))
	s.object(&"chair_a", "chair", Vector2(1230, 450))
	s.object(&"chair_b", "chair", Vector2(1370, 450))
	s.object(&"chair_c", "chair", Vector2(1230, 590))
	s.object(&"chair_d", "chair", Vector2(1370, 590))
	s.object(&"sofa", "sofa", Vector2(1250, 1100))
	s.object(&"armchair", "armchair", Vector2(1420, 1150))
	s.object(&"coffee_table", "coffee_table", Vector2(1300, 1000))
	s.object(&"bench", "bench", Vector2(1800, 300))
	s.object(&"shelving", "shelving", Vector2(2280, 700))
	s.object(&"tool_chest", "tool_chest", Vector2(2280, 900))
	s.object(&"workbench", "workbench", Vector2(2250, 1150))
	# Dummies to bump into (or run down).
	s.actor(
		&"dummy_a",
		&"puppet",
		Vector2(1700, 800),
		{ "health:maximum": 200.0, "faction": &"dummy" },
	)
	s.actor(
		&"dummy_b",
		&"puppet",
		Vector2(1900, 1050),
		{ "health:maximum": 200.0, "faction": &"dummy" },
	)
	s.actor(
		&"dummy_c",
		&"puppet",
		Vector2(1000, 300),
		{ "health:maximum": 200.0, "faction": &"dummy" },
	)
	s.camera_follow([&"you"])


## Lay the yard's concrete and the street's slabs (`GeneralCatalog.STREET`: the road lies a kerb
## below the sidewalk) with the paint that shows the kerbs.
func run(t: TestContext) -> void:
	FloorFactory.spawn(Rect2(0, 0, SIZE.x, WALK_FROM), WorldGen.floor_definition("concrete"),
			"Yard", t.world)
	var slabs := int(SIZE.x / SLAB)
	for i in slabs:
		var x := SLAB * i
		_lay(t, "sidewalk", Rect2(x, WALK_FROM, SLAB, ROAD_FROM - WALK_FROM), [Vector2.DOWN], i)
		_lay(t, "asphalt", Rect2(x, ROAD_FROM, SLAB, ROAD_TO - ROAD_FROM),
				[Vector2.UP, Vector2.DOWN], i)
		_lay(t, "sidewalk", Rect2(x, ROAD_TO, SLAB, SIZE.y - ROAD_TO), [Vector2.UP], i)


## One slab of the street over `rect`, its kerb (a sidewalk's) or gutter (a road's) painted along
## `edges`; a road has its lane dashes down the middle.
func _lay(t: TestContext, key: String, rect: Rect2, edges: Array, n: int) -> void:
	var definition: Dictionary = GeneralCatalog.STREET[key].duplicate(true)
	definition["marks"] = {
		"seed": hash([key, rect.position]), "edges": edges, "lane": key == "asphalt",
		"along_x": true,
	}
	definition["tile_from"] = Vector2(0, WALK_FROM)
	var floor_name := "%s %d %d" % [key.capitalize(), int(rect.position.y), n]
	FloorFactory.spawn(rect, definition, floor_name, t.world)
