extends GameTest
## Performance guard: re-baking the nav map of a generated downtown district (nine towers, the
## streets out to the shells: ~6800 nodes, ~350 furniture footprints, ~800 navmesh polygons) and
## answering many path queries stay fast. Budgets are wall-clock ms with headroom over the baseline.
## Two planning guards. The whole re-bake done in the call (the footprints, then the planning and
## the ring jobs gathered and baked, nothing assigned): what a bake costs, mostly on its worker
## thread. And what a frame pays to start one, since it never pays for the bake itself
## (`NavWorld.rebake_now`'s main-thread part: the footprints, the walls, the union, the ring's
## gather and the check that no steering tile changed; the game's tick takes the walls from the
## per-tower cache and spreads its steps over frames). The steering guard
## is a re-bake after a character stops somewhere new (`rebake_now`, steering only), which a match
## pays every tick (`nav_updater.gd`): the one to four tiles round it (`nav_tiles.gd`), where the
## whole district in one region cost ~57 ms. Baseline on a loaded machine (load ~4, three other
## Godot): ~20 ms to start an async planning re-bake, ~5.5 ms a steering re-bake, ~24 ms for all
## 300 queries (a house: ~1.2; the map has ten times the polygons). Budgets ~2.5-3x (the whole
## re-bake's has less headroom: see the last entry).
## 2026-11-06, #192 (quiet machine, load 2.7 to 3.2, no other Godot, two runs; the base commit on
## the same machine in brackets): 58.8 and 57.8 ms a planning re-bake [58.0], 21.7 and 21.3 ms to
## start an async one [21.2], 5.6 and 5.1 ms a steering re-bake [5.3], 23.8 and 23.1 ms for the 300
## queries [22.9]. The tile binning and the route cache did not move what these four measure (the
## steering re-bake here is one to four tiles), so no budget was set again then.
## 2026-11-07, #192, after the furniture-hole cache and the sliced planning gather (two runs, not
## `--quiet`: the gate was bypassed, `perf-district.md`; load 4.1 and 5.4, six other Godot processes
## that were no test's): 55.8 and 53.6 ms a planning re-bake, 18.3 and 17.8 to start an async one,
## 2.52 and 2.58 ms a steering re-bake, 23.3 and 22.9 ms for the 300 queries. The steering re-bake
## moved from about 5.5 to about 2.5 ms (a tick cuts only the pieces that moved), so its budget is
## set again at about 4x: 10 ms. The other three read within 15 % of the base and keep theirs.
## 2026-11-20, #194 (the nav bake reads the twins; three runs each, load 7 to 17, the base
## commit alternating, in brackets): 2.6, 2.6 and 2.6 ms a steering re-bake [2.4, 2.3, 2.4]; a
## district's walls read from the twins take 1.8 ms where the engine's parse of the colliders took
## 3.6. Under load 20 to 40 (other workers) the steering re-bake read 7 to 10 ms on the base and on
## the new alike: measure it on a quiet machine.
## 2026-12-01, #280 (`--quiet --verbose`, this test alone, three runs, load 2.4 to 2.7, no busy
## Godot): 130.5, 127.1 and 127.5 ms a whole re-bake, 22.1, 21.7 and 21.4 ms the main-thread part of
## `rebake_now`, 7.7, 7.4 and 7.8 ms a steering one, 37.7, 36.5 and 37.3 ms the 300 queries. The
## commit before, same machine that day, with its own copy of this test: 129.5, 128.5 and 128.9 ms a
## whole re-bake (its seam assigned the polygons too), 21.0, 21.0 and 20.3 ms an async start, 8.8,
## 8.6 and 8.6 ms a steering re-bake, 38.0, 38.3 and 37.9 ms the queries. The budgets stay: 150 ms
## the whole re-bake (1.15x, so judge it on a quiet machine only), 60 ms the start of one (2.8x).
## 2026-12-03, #296: with angled parking bays beside curbside parking this district's floor is 30.1
## million px squared (24.9 with curbs alone, 16.5 with neither), four bands of the planning bake,
## which in two threads ran two one after another in each: 150.3 to 154.3 ms a whole re-bake, over
## its budget (curbs alone: 131.0 to 133.0). The engine's voxel bake is nearly all that grew with
## the floor. With a thread to a band for the planning bake (`NavBakeConfig.planning_band_helpers`;
## the same mesh: `navigation/bands_bake_a_thread_each`), `--quiet --verbose`, this test alone,
## five runs, load 2.1 to 2.2: 95.5 to 97.3 ms a whole re-bake, 22.4 to 24.6 ms its main-thread
## part, 6.5 to 7.3 ms a steering one, 43.0 to 43.2 ms the 300 queries; 99.5 ms a whole re-bake
## inside the perf domain (load 3.3). The budgets stay. The bake's work is what it was, in more
## threads: a machine with no cores free for them reads it as in two.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const REBAKES := 10
const QUERIES := 300
const WHOLE_BUDGET_MS := 150.0
const REBAKE_BUDGET_MS := 60.0
const STEERING_BUDGET_MS := 10.0
const QUERY_BUDGET_MS := 60.0


func describe() -> Dictionary:
	return {
		"name": "Nav re-bake and path queries stay fast",
		"description": "A district is re-baked ten times and 300 paths are queried between its "
			+ "rooms; a whole re-bake, its main-thread part and the queries stay in budget.",
		"tags": ["navigation", "bake", "path"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.district(424_242)
	s.switch(&"nav.rebake", false)
	s.actor(&"p", &"puppet", Vector2.ZERO)


func run(t: TestContext) -> void:
	await t.seconds(0.5)  # the first bake is applied a frame or two after the build
	var district: Node2D = t.world.district
	var rooms := WorldGen.district_rooms(district)
	if not t.require(rooms.size() >= 2, "the district has rooms to path between"):
		return
	var nav: NavWorld = t.world.match_handle.nav
	var whole_ms := Perf.time_ms(func():
		for i in REBAKES:
			_whole_rebake(nav, district))
	Perf.within(t, "nav rebake ms each", whole_ms / REBAKES, WHOLE_BUDGET_MS)
	nav.rebake_now(Callable(), true)  # the tiles up to date: the loop times the planning start
	var landed := [0]  # a lambda captures ints by value
	var rebake_ms := Perf.time_ms(func():
		for i in REBAKES:
			nav.rebake_now(func() -> void: landed[0] += 1))
	Perf.within(t, "nav rebake main-thread ms each", rebake_ms / REBAKES, REBAKE_BUDGET_MS)
	# The bakes on the worker thread land, so none shares the pool with the steering re-bakes.
	if not t.require(
		await t.until(func() -> bool: return landed[0] == REBAKES, 8.0),
		"every re-bake lands (%d of %d)" % [landed[0], REBAKES],
	):
		return
	await _steering(t, nav, district)
	_queries(t, rooms)


## The planning region and the ring re-baked whole in the call, from this moment's footprints.
func _whole_rebake(nav: NavWorld, district: Node2D) -> void:
	var furniture := NavBuilder.furniture_holes(district)
	NavSource.bake(NavSource.job(nav.site, furniture), district.position)
	NavSource.bake(NavRing.job(nav.region, nav.site, furniture, {}), district.position)


## A character stops somewhere new, then the steering map is re-baked, `REBAKES` times: what a
## re-bake tick costs a frame while the characters are about.
func _steering(t: TestContext, nav: NavWorld, district: Node2D) -> void:
	var streets := WorldGen.district_bounds(district)
	var puppet := t.actor(&"p")
	var total_ms := 0.0
	for i in REBAKES:
		puppet.global_position = streets.position + Vector2(200 + 150 * i, 200 + 90 * (i % 3))
		await t.frames(2)
		total_ms += Perf.time_ms(func(): nav.rebake_now(Callable(), true))
	Perf.within(t, "nav steering rebake ms each", total_ms / REBAKES, STEERING_BUDGET_MS)


## `QUERIES` path queries between the district's rooms: their total time and how many found a path.
func _queries(t: TestContext, rooms: Array) -> void:
	var map := NavWorld.map_of(t.world)
	var found := [0]  # a lambda captures ints by value
	var query_ms := Perf.time_ms(func():
		for i in QUERIES:
			var a: Rect2 = rooms[i % rooms.size()]["rect"]
			var b: Rect2 = rooms[(i * 7 + 3) % rooms.size()]["rect"]
			var path := NavPlan.path(map, a.get_center(), b.get_center())
			if not path.is_empty():
				found[0] += 1)
	Perf.within(t, "nav %d path queries total ms" % QUERIES, query_ms, QUERY_BUDGET_MS)
	t.check(
		found[0] > int(QUERIES / 2.0),
		"most room-to-room paths are found (%d of %d)" % [found[0], QUERIES],
	)
