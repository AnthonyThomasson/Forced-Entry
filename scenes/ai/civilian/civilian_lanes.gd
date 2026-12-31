extends RefCounted
## AI domain: the lanes (`civilian_lane.gd`) one civilian lays along the edges of its walking
## ground, round what is solid and round the stopped vehicles (docs/civilians.md). The vehicles are
## Navigation's live list (interface 9), read here and never into the ground, which is only read.
## Where vehicles alone seal an edge, the lane goes out past its usual bounds to get round them
## (`CivilianTuning.vehicle_out`).

const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
const Detour := preload("res://scenes/ai/civilian/civilian_detour.gd")
## Two readings of a vehicle's box this near (px) are the same one, standing.
const SAME := 1.0

## The ground the edges are laid on.
var ground := CivilianGround.new()
## The lane along the edge walked (`walk`).
var walked := Lane.new()
## Whether the walked lane goes out round a vehicle, or is still on the way back from it.
var rounding := false
## Whether the walked lane is sealed with a vehicle on what way it has.
var barred := false
## The outlines of the stopped vehicles (world), and the boxes of those that came or went at the
## last `see` that read a change.
var cars: Array[PackedVector2Array] = []
var changed: Array[Rect2] = []
## How many vehicles its lanes have weighed (`Lane.block`), since the start: for the tests.
var weighed := 0
## The box of each of `cars`, by its outline.
var _stood := {}
var _nav: NavWorld
var _version := 0
## Whether the last `way` went out past the usual bounds.
var _widened := false


## Read the stopped vehicles of `character`'s world; true when some came, left or moved since the
## last time. Cheap while none did: a version is compared.
func see(character: Node2D) -> bool:
	if not is_instance_valid(_nav):
		_nav = NavWorld.on(NavWorld.map_of(character))
		if _nav == null:
			return false
	var told := _nav.stopped_vehicles()
	if told["version"] == _version:
		return false
	_version = told["version"]
	return take(told["outlines"])


## Take `outlines` as the stopped vehicles; true when some came, left or moved. Only those not
## standing exactly as before are compared with one another, so one change costs one pass.
func take(outlines: Array) -> bool:
	var now := {}
	for outline: PackedVector2Array in outlines:
		now[outline] = _stood[outline] if _stood.has(outline) else Lane.box(outline)
	var came := _new_in(now, _stood)
	var gone := _new_in(_stood, now)
	changed = _missing(came, gone) + _missing(gone, came)
	_stood = now
	cars.assign(now.keys())
	return not changed.is_empty()


## Whether a vehicle that came or left at the last `see` lies on the way through `path`.
func affects(path: PackedVector2Array) -> bool:
	var reach := Lane.CLEAR + Lane.ROUND_SPARE + 1.0
	return changed.any(
		func(car: Rect2) -> bool:
			return Detour.meets(path, Detour.corners(car.grow(reach))),
	)


## The way along the walked lane from node `a` to node `b`, from `here` (`way`).
func walk(a: int, b: int, here: Vector2, over := CivilianTuning.stray) -> PackedVector2Array:
	var out := way(walked, a, b, here, over)
	# No way by, with a vehicle on what way there is: it is not to be walked up to.
	var left := PackedVector2Array([here])
	left.append_array(out)
	barred = walked.sealed and cars.any(
		func(car: PackedVector2Array) -> bool:
			return Detour.meets(left, Lane.grown(car, Lane.CLEAR)),
	)
	rounding = _widened or (rounding and not walked.holds(here))
	return out


## Lay `lane` along the edge from node `a` to node `b` and give its way from `here`: within the
## usual bounds (`over` px of them on the road's side of a sidewalk), or, where only stopped
## vehicles seal that (or it is out there already), out as far as `vehicle_out`.
func way(
	lane: RefCounted,
	a: int,
	b: int,
	here: Vector2,
	over := CivilianTuning.stray,
) -> PackedVector2Array:
	_widened = false
	_lay(lane, a, b, over, 0.0)
	_block(lane, Lane.SPARE)
	var out: PackedVector2Array = lane.way(here)
	if cars.is_empty() or not (lane.sealed or (rounding and not lane.holds(here))):
		return out
	# Sealed without any vehicle, it stays sealed.
	var bare := Lane.new()
	_lay(bare, a, b, over, 0.0)
	bare.way(here)
	if bare.sealed:
		return out
	_widened = true
	_lay(lane, a, b, over, CivilianTuning.vehicle_out)
	_block(lane, Lane.ROUND_SPARE)
	return lane.way(here)


## Whether a stopped vehicle stands against the step from `from` to `to`.
func bars(from: Vector2, to: Vector2) -> bool:
	# Asked each frame of a runner: only a vehicle whose box is within reach is worth a look.
	var reach := Rect2(from, Vector2.ZERO).expand(to).grow(Lane.CLEAR + Lane.ROUND_SPARE)
	var near := cars.filter(
		func(car: PackedVector2Array) -> bool: return reach.intersects(_stood[car]))
	return not near.is_empty() and Detour.blocked(from, to, near)


## Whether something does not shut `edge` off from `here` at least one way.
func open(edge: Vector2i, here: Vector2) -> bool:
	return [edge, Vector2i(edge.y, edge.x)].any(
		func(ends: Vector2i) -> bool:
			var lane := Lane.new()
			way(lane, ends.x, ends.y, here)
			return not lane.sealed,
	)


## Whether the edge from node `a` to node `b` has a clear lane past all that stands on it.
func passable(a: int, b: int) -> bool:
	var lane := Lane.new()
	way(lane, a, b, ground.nodes[a])
	return not lane.sealed


## The way back from `here` to the sidewalk edge of `edge` (`{ edge, on }`): to `on`, or the
## nearest point of the edge no vehicle stands on, round the vehicles by legs `allows` passes
## (`civilian_detour.gd`). Empty when there is none.
func back(here: Vector2, edge: Dictionary, allows: Callable) -> PackedVector2Array:
	var ends: Vector2i = edge["edge"]
	var on := Detour.clear_point(ground.nodes[ends.x], ground.nodes[ends.y], edge["on"], cars)
	if on == Vector2.INF:
		return PackedVector2Array()
	return Detour.way(here, on, cars, allows)


## Keep `lane` clear of the stopped vehicles, each with `spare` kept off it, weighing only those
## near enough to matter: `Lane.block` reads a car by a box in the edge's own frame, which reaches
## past the car's world box by no more than `spare` and half its longer side (on a slant).
func _block(lane: RefCounted, spare: float) -> void:
	var reach: Rect2 = lane.reach()
	var near := cars.filter(
		func(car: PackedVector2Array) -> bool:
			var box: Rect2 = _stood[car]
			var slack := spare * 2.0 + maxf(box.size.x, box.size.y) * 0.5
			return reach.intersects(box.grow(slack)),
	)
	weighed += near.size()
	lane.block(near, spare)


## The boxes of `some` (outline to box) whose outline `others` has not.
func _new_in(some: Dictionary, others: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for outline: PackedVector2Array in some:
		if not others.has(outline):
			out.append(some[outline])
	return out


## The boxes of `some` with none of `others` within `SAME` of them.
func _missing(some: Array[Rect2], others: Array[Rect2]) -> Array[Rect2]:
	return some.filter(
		func(box: Rect2) -> bool: return not others.any(_same.bind(box)),
	)


## Whether `box` and `other` are one vehicle's box, standing.
func _same(other: Rect2, box: Rect2) -> bool:
	return (box.position.distance_to(other.position) < SAME
			and box.end.distance_to(other.end) < SAME)


## Lay `lane` along the edge from node `a` to node `b`, kept to the walker's own right of it:
## along a sidewalk within `stray` of the line (`over` px of it on the road's side), over a road
## inside the crossing's strip. With a `reach` it may go that far instead: on the road's side of a
## sidewalk, to either side on a crossing.
func _lay(lane: RefCounted, a: int, b: int, over: float, reach: float) -> void:
	var bounds := Vector2(-CivilianTuning.stray, CivilianTuning.stray)
	var keep := -CivilianTuning.apart * 0.5
	var from := ground.nodes[a]
	var to := ground.nodes[b]
	var across := from.direction_to(to).orthogonal()
	if ground.blocks[a] != ground.blocks[b]:
		var off := CivilianTuning.crossing_off
		bounds = Vector2(-off.y, off.x) if _inward(a, across) > 0.0 else Vector2(-off.x, off.y)
		# `across` is the walker's left, so its right is the lesser offset.
		keep = (bounds.x + bounds.y - CivilianTuning.apart) * 0.5
		if reach > 0.0:
			bounds = Vector2(-reach, reach)
	elif _inward(a, across) > 0.0:
		bounds.x = -maxf(over, reach)
	else:
		bounds.y = maxf(over, reach)
	lane.lay(from, to, bounds, keep, ground.solids)


## Which way along `across` the block of node `a` lies from it (1 or -1): where its sidewalk goes.
func _inward(a: int, across: Vector2) -> float:
	var blocks := ground.blocks
	for b: int in ground.neighbours[a]:
		var lies := (ground.nodes[b] - ground.nodes[a]).dot(across)
		if blocks[b] == blocks[a] and absf(lies) > 1.0:
			return signf(lies)
	return 1.0
