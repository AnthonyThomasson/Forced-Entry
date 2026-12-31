extends Node
## Navigation domain: keeps the baked navigation map in step with furniture that has been shoved
## around. The holes `NavWorld.add` carves are a snapshot of where the furniture stood at bake
## time; as pieces are bulldozed off their spots those holes go stale and paths route around empty
## floor. This node re-bakes the map on an interval (`NavRebake.planning`) so the holes follow
## the furniture's CURRENT positions and paths route around scattered objects. Stopped vehicles
## (`NavVehicles`) are holes as furniture is: one that stops or leaves re-bakes both regions. In a
## district no wall is read again for it; a lone house reads its walls once for any such re-bake, as
## for furniture. The living characters
## are holes in the STEERING region (`NavRebake.steering`), so it follows them as they
## walk, appear and die. It only re-bakes when a piece, a vehicle or a character has actually moved
## past `move_threshold`, so an at-rest scene costs a cheap per-tick compare and no bake. The
## planning region only re-bakes for furniture and vehicles. Bulldozing is still the behaviour
## BETWEEN re-bakes (and for non-solid decor, which is never carved). `rebake_now` re-bakes at once,
## moved or not. A script-only node `NavWorld` builds once after the initial bake; it imports
## nothing from other domains.

## A re-bake was applied (a tick's, a landing's or `rebake_now`'s): what shows the holes is stale.
signal rebaked

## Whether the periodic re-bake runs at all. Off = the map stays the static bake-time snapshot.
@export var enabled: bool = true
## Seconds between move checks. Each check is cheap (furniture transforms only); a re-bake runs only
## on a check that finds movement, so this caps how often the (heavier) re-bake can happen.
@export var interval: float = 0.75
## How far (px) any point of a furniture, stopped vehicle or character footprint must shift since
## the last bake before its holes are re-baked, so micro-jitter from settling physics bodies
## doesn't trigger constant re-bakes.
@export var move_threshold: float = 4.0

## The re-bakes' timer, stopped until `start()`; null before `setup`.
var timer: Timer:
	get:
		return _timer
## The baked region to re-bake in place and what it is baked from (`site.house` is the house whose
## furniture is tracked, its parent the world whose vehicles and characters are): handed in by
## `setup`.
var _region: NavigationRegion3D
var _site: NavSite
var _timer: Timer = null
## The furniture footprints (NavBuilder.furniture_holes), the stopped vehicles'
## (NavVehicles.holes) and the character footprints (NavBuilder.character_holes) as of the last bake
## of each, compared each tick to detect movement.
var _baseline: Array = []
var _vehicle_baseline: Array = []
var _character_baseline: Array = []
## Whether the planning region's re-bake is under way, gathering a step a frame (`_gather`) or
## baking on a worker thread (`NavBake`); a furniture move meanwhile waits for the first tick after
## the bake lands (the baseline is set from what that bake
## carved, so it is caught then).
var _baking := false
## The planning re-bakes begun: a landing of any but the latest has been superseded.
var _generation := 0
## A district's planning gather in progress, a step a physics frame (`_physics_process`). Null
## between gathers.
var _gather: NavGather = null
## A district's steering tiles of this tick, started baking a physics frame each
## (`_physics_process`) and landed together `NavBakeConfig.tile_frames` after the last
## (`NavTileBurst`).
var _burst := NavTileBurst.new()
## A district's tick in progress, a step a physics frame (`NavTick`). Null between ticks.
var _tick: NavTick = null


## A script-only node: the gather's steps run in `_physics_process`, only while there is one (the
## engine switches it on at ready, for any node that has the method).
func _ready() -> void:
	set_physics_process(false)


## A world torn down with a burst or a gather under way: its threads are waited for, none is left
## running.
func _exit_tree() -> void:
	_burst.clear()
	if _gather != null:
		_gather.abandon()
		_gather = null


## One physics frame of the updater's work: the next due steering tile is started baking on a
## worker thread (never a second on a frame the tick already started one on), and one step of the
## district's planning gather runs; the finished gather is swapped in, whole, and baked. A match
## torn down meanwhile leaves the tiles and the gather unfinished and nothing started.
func _physics_process(_delta: float) -> void:
	if not _alive():
		_burst.clear()
		if _gather != null:
			_gather.abandon()
		_gather = null
		_tick = null
		_baking = false
	elif _burst.pending():
		_burst.step(_region, _site)
	if _gather != null and _gather.step():
		var gathered := _gather
		_gather = null
		NavRebake.swap(
			_region, gathered.site, gathered.job, gathered.ring,
			_on_planned.bind(gathered.furniture, gathered.vehicles, _generation),
		)
	if _tick != null and _tick.step():
		var made := _tick
		_tick = null
		_apply(made)
	if _gather == null and _tick == null and not _burst.pending():
		set_physics_process(false)


## Whether a district's tick is under way (`NavTick`), for tests.
func ticking() -> bool:
	return _tick != null


## Whether a tick, a planning gather or a planning bake is under way, for tests.
func busy() -> bool:
	return _tick != null or _gather != null or _baking


## The steering tiles of a district still to bake or landing with this tick's burst, for tests.
func tiles_in_play() -> Array[NavigationRegion3D]:
	return _burst.tiles_in_play()


## Wire the updater to `nav`'s baked maps and site: capture the current furniture and character
## layout as the baseline and add a repeating Timer, stopped until `start()`.
func setup(nav: NavWorld) -> void:
	_region = nav.region
	_site = nav.site
	_baseline = NavBuilder.furniture_holes(_site.house)
	_vehicle_baseline = NavVehicles.holes(_site.house.get_parent())
	_character_baseline = NavBuilder.character_holes(_site.house.get_parent())
	_timer = Timer.new()
	_timer.name = "RebakeTimer"
	_timer.wait_time = max(interval, 0.05)
	# Counted in the physics pass, like the sim it re-bakes for, and started by `start`.
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.autostart = false
	_timer.timeout.connect(_on_tick)
	add_child(_timer)


## Start the interval. A timer counts from the step it is added in or the next, by whether it was
## added before that step's pass reached it or after, so one started in `setup` ticked a frame
## earlier or later against the fight by the point of the frame the world was built from (a live Von
## test builds it from the launcher's `_process`, a replay from a physics step's signal, a second
## run of a test from where gdUnit resumed it), and the re-bake that landed a frame apart gave the
## same fight a different navmesh. `NavWorld.start` calls it on the frame the world's bodies are
## placed on, a continuation of a physics step's signal whatever the build began in (without a wait
## it returns in the phase it began in, and so does the timer).
func start() -> void:
	if _timer != null and _timer.is_stopped():
		_timer.start()


## Re-bake now, moved or not (`NavWorld.rebake_now`): the footprints read and both bakes started in
## this call, whatever a tick has under way dropped (its footprints are older). The planning region
## and its ring go through the same swap as a tick's (`NavRebake.planning`), `done` called once they
## have landed; the steering region (or the district's tiles that changed) is baked at once. A
## planning bake already in flight is superseded (`_on_planned`). `steering_only` starts no planning
## bake and calls `done` in the call. The baselines and what shows the holes follow as a tick's do.
## Returns the planning bakes started.
func rebake_now(done: Callable, steering_only: bool) -> Array[NavBake]:
	var bakes: Array[NavBake] = []
	if _region == null or not is_instance_valid(_region) or not is_instance_valid(_site.house):
		if done.is_valid():
			done.call()
		return bakes
	_burst.land()
	_burst.clear()
	_tick = null
	var furniture := NavBuilder.furniture_holes(_site.house)
	var vehicles := NavVehicles.holes(_site.house.get_parent())
	var characters := NavBuilder.character_holes(_site.house.get_parent())
	# A house's walls are parsed once for both bakes; a district's bakes parse what they need.
	var walls := {} if _site.bounds.has_area() else NavSource.walls_of(_site.house)
	if not steering_only:
		if _gather != null:
			_gather.abandon()
			_gather = null
		var generation := _begin_planning()
		bakes = NavRebake.planning(
			_region, _site, furniture + vehicles,
			_on_forced_landed.bind(furniture, vehicles, done, generation), walls)
	NavRebake.steering(_region, _site, furniture + vehicles, characters, walls)
	_character_baseline = characters
	rebaked.emit()
	if steering_only and done.is_valid():
		done.call()
	return bakes


## One interval tick: if furniture or a vehicle has moved since the last bake, re-carve the planning
## region's holes at the live positions, baked on a worker thread (`NavRebake.planning`; a move
## while one is in flight waits for the next tick) and the steering region's in place; if only a
## character has, re-carve the steering region. Refreshes the overlay after either. Nothing moved,
## nothing baked. A lone house's tick is made here, at once, its steering region landing in the
## tick's own frame. A district's tick is a job of a few physics frames (`NavTick`: the footprints
## read a slice a frame, the due tiles found a slice a frame, `_physics_process` steps it), and
## then `_apply` starts what it found: the due tiles are started baking a frame each, the walker's
## own first, and land together `NavBakeConfig.tile_frames` after the last (`NavTileBurst`: one
## steering-map sync a tick), so a walker looking for a way round a body at rest sees it up to the
## burst's frames later (`navigation/tile_rebake_one_a_frame`), and the planning gather
## (`NavGather`) is a job of a few physics frames too, swapped in whole and baked on the worker
## thread. A tick still running when the timer fires, and a furniture move while the gather runs,
## wait for the next tick.
func _on_tick() -> void:
	if not enabled or _region == null or not is_instance_valid(_site.house):
		return
	if _site.bounds.has_area() and _site.house.is_inside_tree():
		if _tick == null:
			_burst.land()  # a burst still open: what it holds is on its tiles before they are read
			_tick = NavTick.new(
				_region, _site.house, _site,
				[_baseline, _character_baseline, _vehicle_baseline], move_threshold,
			)
			set_physics_process(true)
		return
	var furniture := NavBuilder.furniture_holes(_site.house)
	var vehicles := NavVehicles.holes(_site.house.get_parent())
	var characters := NavBuilder.character_holes(_site.house.get_parent())
	var solid_moved := (NavTick.moves(_baseline, furniture, move_threshold)
			or NavTick.moves(_vehicle_baseline, vehicles, move_threshold))
	if not solid_moved and not NavTick.moves(_character_baseline, characters, move_threshold):
		return
	# Both bakes carve the footprints just measured; a house's walls are parsed once for both.
	var walls := {}
	if solid_moved and not _baking:
		walls = _rebake_planning(furniture, vehicles)
	NavRebake.steering(_region, _site, furniture + vehicles, characters, walls)
	_character_baseline = characters
	rebaked.emit()


## A district's finished tick (`NavTick`, the frames after the timer): when something moved, the due
## tiles start their burst (the first tile is started by the next physics frame) and a move of
## furniture or a vehicle starts the planning gather, from the baseline as it stands.
func _apply(made: NavTick) -> void:
	if not enabled or not made.moved or not is_instance_valid(_site.house):
		return  # disabled meanwhile: a tick made after it starts nothing
	_burst.begin(made.due)
	_character_baseline = made.characters
	rebaked.emit()
	# Against the baseline as it stands: a bake that landed during the tick's frames carved these
	# very holes, and a gather of them again would be a bake of nothing new.
	var furniture_moved := NavTick.moves(_baseline, made.furniture, move_threshold)
	if not _baking and (furniture_moved
			or NavTick.moves(_vehicle_baseline, made.vehicles, move_threshold)):
		_begin_planning()
		# Furniture that has not moved is what the last bake carved, so no wall is read again.
		var furniture := made.furniture if furniture_moved else _baseline
		_gather = NavGather.new(_region, _site, _baseline, furniture, made.vehicles)


## What a planning bake's landing does: the baselines are what it carved (`furniture`, and
## `vehicles` when told them), the next move
## may start a bake, the overlay follows. Handed over as a bound method, not a lambda: a world torn
## down while its bake is in flight frees the updater, a method callable of a freed object is not
## `is_valid` (the landing skips it), and a lambda that held the updater was still called, an
## engine error ("Bad address index") logged into whatever ran next.
func _on_landed(furniture: Array, vehicles: Variant = null) -> void:
	_baking = false
	_baseline = furniture
	if vehicles != null:
		_vehicle_baseline = vehicles
	rebaked.emit()


## Note that a planning re-bake is under way, superseding any before it; its number.
func _begin_planning() -> int:
	_baking = true
	_generation += 1
	return _generation


## The planning bake numbered `generation` landed. A superseded one says nothing: the later bake is
## still in flight, so the re-baker stays busy and the baseline waits for what that one carved.
func _on_planned(furniture: Array, vehicles: Array, generation: int) -> void:
	if generation == _generation:
		_on_landed(furniture, vehicles)


## `_on_planned` for `rebake_now`'s planning bake, then its caller's `done`, superseded or not.
func _on_forced_landed(
	furniture: Array, vehicles: Array, done: Callable, generation: int,
) -> void:
	_on_planned(furniture, vehicles, generation)
	if done.is_valid():
		done.call()


## Gather the planning bake of the site from the footprints `furniture` and `vehicles` and start it
## on a worker thread; the baselines are set from what it carved when it lands. Returns the walls it
## parsed, for a house's steering bake to share.
func _rebake_planning(furniture: Array, vehicles: Array) -> Dictionary:
	var walls := NavTiles.walls_after(_region, _site, _baseline, furniture)
	NavRebake.planning(
		_region, _site, furniture + vehicles,
		_on_planned.bind(furniture, vehicles, _begin_planning()), walls)
	return walls


## Whether the updater's region and house are still standing after a wait (the match may have been
## torn down meanwhile).
func _alive() -> bool:
	return is_inside_tree() and is_instance_valid(_region) and is_instance_valid(_site.house)
