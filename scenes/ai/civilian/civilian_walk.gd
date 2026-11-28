extends RefCounted
## AI domain: a civilian's calm walk (docs/civilians.md): edge by edge along the walkway graph it
## is handed (plain data, a district's), round what is solid on each edge (`civilian_lane.gd`), and
## by a NavBuilder route back to the graph when it is off it. `move` answers each physics frame's
## move input.

const Steer := preload("res://scenes/ai/civilian/civilian_steer.gd")
const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
const Headway := preload("res://scenes/ai/civilian/civilian_headway.gd")
## A civilian stands this long (s, drawn between) before its first step.
const FIRST_STAND_MIN := 0.2
const FIRST_STAND_MAX := 1.0
## It takes itself to be off its edge this far (px) past what it strays to.
const LOST := 24.0
## A route is checked for entering a building at points this far apart (px).
const SAMPLE := 8.0
## It waits this long (s) after a way back it refused, so the others get their routes.
const REFUSED := 0.25
const NO_EDGE := Vector2i(-1, -1)

## The physics frame a civilian last asked for a route in: one a frame among them all.
static var _routed_on := -1

## `{ nodes, neighbours, blocks, buildings, solids }`: the walkway graph (`DistrictWalkways.of`),
## the rects it never walks into and the solid footprints on the streets; {} or no node: it stands.
var _ground := {}
var _rng := RandomNumberGenerator.new()
## Its own share of walk speed.
var _pace := 0.0
## The edge walked, from node `_from` to node `_to`; -1 while off the graph.
var _from := -1
var _to := -1
## The way to the end of this leg, and its next point.
var _path := PackedVector2Array()
var _next := 0
## Seconds it still stands.
var _wait := 0.0
## The edge it is walking back to, `NO_EDGE` when it is on one; and how many of the nearest edges
## it has given up on.
var _rejoin := NO_EDGE
var _skip := 0
## Whether it is getting anywhere on this leg.
var _headway := Headway.new()
var _steer := Steer.new()
## The lane along the edge walked.
var _lane := Lane.new()


## Walk `ground` (see `_ground`), its pace and choices drawn from `walk_seed`.
func setup(ground: Dictionary, walk_seed: int) -> void:
	_leave_graph()
	_ground = ground
	_rng.seed = walk_seed
	_pace = _rng.randf_range(CivilianTuning.pace_min, CivilianTuning.pace_max)
	_wait = _rng.randf_range(FIRST_STAND_MIN, FIRST_STAND_MAX)
	_steer.stagger(walk_seed)


## Walk the edge from node `from` to node `to` now.
func head_for(from: int, to: int) -> void:
	_leave_graph()
	_from = from
	_to = to
	_wait = 0.0


## This frame's move input for `character`.
func move(character: Node2D, delta: float) -> Vector2:
	if (_ground.get("nodes", PackedVector2Array()) as PackedVector2Array).is_empty():
		return Vector2.ZERO
	if _wait > 0.0:
		_wait -= delta
		return Vector2.ZERO
	var here := character.global_position
	if _off_edge(here):
		_leave_graph()
	if _path.is_empty() and not _plan(character):
		return Vector2.ZERO
	if _advance(here):
		_arrive()
		return Vector2.ZERO
	if _headway.stuck(here, character.movement.walk_speed() * _pace, delta):
		_give_up()
		return Vector2.ZERO
	var lane: RefCounted = _lane if _to >= 0 else null
	return _steer.round_others(character, here.direction_to(_path[_next]), lane) * _pace


## Where node `index` of the graph stands.
func _node(index: int) -> Vector2:
	return _ground["nodes"][index]


## Lay `lane` along the edge from node `a` to node `b`, kept to the walker's own right of it:
## along a sidewalk within `stray` of the line, over a road inside the crossing's strip.
func _lay(lane: RefCounted, a: int, b: int) -> void:
	var bounds := Vector2(-CivilianTuning.stray, CivilianTuning.stray)
	var keep := -CivilianTuning.apart * 0.5
	var blocks: PackedInt32Array = _ground["blocks"]
	if blocks[a] != blocks[b]:
		var across := _node(a).direction_to(_node(b)).orthogonal()
		bounds = (
			Vector2(-CivilianTuning.crossing_out, CivilianTuning.crossing_in)
			if _inward(a, across) > 0.0
			else Vector2(-CivilianTuning.crossing_in, CivilianTuning.crossing_out)
		)
		# `across` is the walker's left, so its right is the lesser offset.
		keep = (bounds.x + bounds.y - CivilianTuning.apart) * 0.5
	lane.lay(_node(a), _node(b), bounds, keep, _ground["solids"])


## Which way along `across` the block of node `a` lies from it (1 or -1): where its sidewalk goes.
func _inward(a: int, across: Vector2) -> float:
	var blocks: PackedInt32Array = _ground["blocks"]
	for b: int in _ground["neighbours"][a]:
		var lies := (_node(b) - _node(a)).dot(across)
		if blocks[b] == blocks[a] and absf(lies) > 1.0:
			return signf(lies)
	return 1.0


## Whether it walks an edge and `here` is well off it (shoved or thrown there).
func _off_edge(here: Vector2) -> bool:
	if _to < 0:
		return false
	var on := Geometry2D.get_closest_point_to_segment(here, _node(_from), _node(_to))
	return here.distance_to(on) > CivilianTuning.stray + LOST


## Off the graph: the next plan walks back to it.
func _leave_graph() -> void:
	_from = -1
	_to = -1
	_rejoin = NO_EDGE
	_skip = 0
	_new_leg()


## The way and the headway start afresh.
func _new_leg() -> void:
	_path = PackedVector2Array()
	_next = 0
	_headway.restart(_rng)


## Lay this leg's way: along the edge's lane to its far node, or by a route back to the graph.
## False when it has none yet.
func _plan(character: Node2D) -> bool:
	_new_leg()
	var here := character.global_position
	if _to >= 0:
		_lay(_lane, _from, _to)
		_path = _lane.way(here)
	else:
		_path = _way_back(character)
	return not _path.is_empty()


## The route to the nearest point of its block's sidewalks not given up on. Empty when another
## civilian had this frame's route, when the map is not ready, and when the route would go through a
## building (one it stands in, it must walk out of): that edge is then given up on.
func _way_back(character: Node2D) -> PackedVector2Array:
	var frame := Engine.get_physics_frames()
	var map := NavWorld.map_of(character)
	if frame == _routed_on or not NavBuilder.ready(map):
		return PackedVector2Array()
	var here := character.global_position
	var edges := _edges_by_distance(here)
	if edges.is_empty():
		return PackedVector2Array()
	_routed_on = frame
	var edge: Dictionary = edges[_skip % edges.size()]
	var route := NavBuilder.route(map, here, edge["on"])
	if not _inside(here) and _enters(route):
		_skip += 1
		_wait = REFUSED
		return PackedVector2Array()
	_rejoin = edge["edge"]
	return route


## The block it is in, or nearest: the one whose walkway nodes bound the nearest rect.
func _home_block(here: Vector2) -> int:
	var rects := {}
	var blocks: PackedInt32Array = _ground["blocks"]
	for i in blocks.size():
		var rect: Rect2 = rects.get(blocks[i], Rect2(_node(i), Vector2.ZERO))
		rects[blocks[i]] = rect.expand(_node(i))
	var best := -1
	var near := INF
	for block: int in rects:
		var rect: Rect2 = rects[block]
		var far := here.distance_squared_to(here.clamp(rect.position, rect.end))
		if far < near:
			near = far
			best = block
	return best


## The sidewalk edges of its block that nothing seals (never a way over a road: a way back does not
## cross one) as
## `{ edge, on, far }`, `on` the point of each nearest `here`, nearest first.
func _edges_by_distance(here: Vector2) -> Array:
	var out: Array = []
	var home := _home_block(here)
	var blocks: PackedInt32Array = _ground["blocks"]
	var neighbours: Array = _ground["neighbours"]
	for a in neighbours.size():
		for b: int in neighbours[a]:
			if a < b and blocks[a] == home and blocks[b] == home and _passable(a, b):
				var on := Geometry2D.get_closest_point_to_segment(here, _node(a), _node(b))
				var far := here.distance_squared_to(on)
				out.append({ "edge": Vector2i(a, b), "on": on, "far": far })
	out.sort_custom(
		func(x: Dictionary, y: Dictionary) -> bool: return x["far"] < y["far"],
	)
	return out


## Whether `point` is in a building.
func _inside(point: Vector2) -> bool:
	var buildings: Array = _ground["buildings"]
	return buildings.any(func(rect: Rect2) -> bool: return rect.has_point(point))


## Whether `route` goes into a building.
func _enters(route: PackedVector2Array) -> bool:
	for i in range(1, route.size()):
		var steps := ceili(route[i - 1].distance_to(route[i]) / SAMPLE)
		for k in steps + 1:
			if _inside(route[i - 1].lerp(route[i], float(k) / maxi(steps, 1))):
				return true
	return false


## Pass every point of the way reached or gone by; true at its end.
func _advance(here: Vector2) -> bool:
	while _next < _path.size() and _reached(here, _next):
		_next += 1
	return _next >= _path.size()


## Whether the way's point `index` is reached from `here`, or gone by.
func _reached(here: Vector2, index: int) -> bool:
	var point := _path[index]
	return (here.distance_to(point) <= CivilianTuning.arrive
			or (index > 0 and (here - point).dot(point - _path[index - 1]) > 0.0))


## The leg is walked. Back at the graph: on along that edge, either way. At a node: on to the next
## (`_next_node`), sometimes after a pause.
func _arrive() -> void:
	if _rejoin != NO_EDGE:
		var first := _rng.randi() % 2
		_from = _rejoin[first]
		_to = _rejoin[1 - first]
		_rejoin = NO_EDGE
		_skip = 0
	else:
		var next := _next_node()
		_from = _to
		_to = next
		if _rng.randf() < CivilianTuning.pause_chance:
			_wait = _rng.randf_range(CivilianTuning.pause_min, CivilianTuning.pause_max)
	_new_leg()


## The node to walk to from the one it is at: a neighbour drawn at random, not the one it came
## from nor one over a side something seals; with no such one, back the way it came.
func _next_node() -> int:
	var ways: Array = Array(_ground["neighbours"][_to]).filter(
		func(node: int) -> bool: return node != _from and _passable(_to, node),
	)
	return _from if ways.is_empty() else ways[_rng.randi() % ways.size()]


## Whether the edge from node `a` to node `b` has a clear lane past all that is solid on it.
func _passable(a: int, b: int) -> bool:
	var lane := Lane.new()
	_lay(lane, a, b)
	lane.way(_node(a))
	return not lane.sealed


## Blocked: turn back along the edge, or try the next way back to the graph.
func _give_up() -> void:
	if _to >= 0:
		var back := _from
		_from = _to
		_to = back
	else:
		_rejoin = NO_EDGE
		_skip += 1
	_new_leg()
