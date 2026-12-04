extends RefCounted
## AI domain: a civilian's calm walk (docs/civilians.md): edge by edge along the walkway graph it
## is handed (plain data, a district's), round what is solid on each edge (`civilian_lane.gd`), and
## back onto it along the sidewalk when it is off it, never along a road (`_plan_back`): only one
## shut in between two seals steps over the curb, to get round one (`_escape`). `move` answers each
## physics frame's move input.

const Steer := preload("res://scenes/ai/civilian/civilian_steer.gd")
const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
const Headway := preload("res://scenes/ai/civilian/civilian_headway.gd")
const WayOut := preload("res://scenes/ai/civilian/civilian_way_out.gd")
## A civilian stands this long (s, drawn between) before its first step.
const FIRST_STAND_MIN := 0.2
const FIRST_STAND_MAX := 1.0
## It takes itself to be off its edge this far (px) past what it strays to.
const LOST := 24.0
## A straight way back is checked for entering a building at points this far apart (px).
const SAMPLE := 8.0
## The bounds across a straight way back's lane (`_leg`): unbounded.
const LEG_WIDTH := 1.0e5
## With no way back to be had, it looks again this long (s) after.
const RETRY := 2.0

## `{ nodes, neighbours, blocks, buildings, lots, solids }`: the walkway graph
## (`DistrictWalkways.of`), the rects it never walks into, the parking lots' rects (it walks round
## them, never across: no sidewalk) and the solid footprints on the streets; {} or no node: it
## stands.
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
## How many ways back it has walked into something on since it last walked an edge or fled.
var _skip := 0
## Whether this leg is the way out of being shut in (`_escape`).
var _escaping := false
## Whether it is getting anywhere on this leg.
var _headway := Headway.new()
var _steer := Steer.new()
## The lane along the edge walked.
var _lane := Lane.new()
## While it walks straight back to the graph (`_plan_back`), that way as a lane of no bounds in
## which only the parking lots are solid, so a bend round another never takes it onto a lot's floor;
## else null.
var _leg: RefCounted = null
## The way out of a building it is in.
var _out := WayOut.new()


## Walk `ground` (see `_ground`), its pace and choices drawn from `walk_seed`.
func setup(ground: Dictionary, walk_seed: int) -> void:
	_leave_graph()
	_ground = ground
	_out = WayOut.new()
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


## Take the walk up again from wherever it is now, after a first stand.
func rejoin() -> void:
	_leave_graph()
	_wait = _rng.randf_range(FIRST_STAND_MIN, FIRST_STAND_MAX)


## Its own share of walk speed.
func pace() -> float:
	return _pace


## Forget the ways back given up: the next is to the nearest sidewalk again.
func forget_ways_given_up() -> void:
	_skip = 0


## Whether `point` is in a building of its ground.
func is_indoors(point: Vector2) -> bool:
	return _inside(point)


## It stands at `here` (every physics frame, calm or not): the way it came is its way out of a
## building.
func note(here: Vector2) -> void:
	_out.note(here, _ground.get("buildings", []))


## Whether `character` may ask for a way out this frame: its map answers, and no other civilian has
## taken the frame's route.
func may_ask(character: Node2D) -> bool:
	return WayOut.slot_free() and NavBuilder.ready(NavWorld.map_of(character))


## A way out of the building `character` is in, to the nearest point of a sidewalk
## (`civilian_way_out.gd`); empty when there is none.
func way_out(character: Node2D) -> PackedVector2Array:
	var here := character.global_position
	var edges := _sidewalk_edges(here)
	if edges.is_empty():
		return PackedVector2Array()
	return _out.way(
		NavWorld.map_of(character), here, edges[_skip % edges.size()]["on"],
		_ground.get("buildings", []),
	)


## Whether it has stopped at a node for a while (it will walk on by itself).
func pausing() -> bool:
	return _wait > 0.0 and _to >= 0


## Whether it stands waiting, with no way by, for `other`.
func waits_for(other: Node2D) -> bool:
	return _wait <= 0.0 and _steer.waits_for(other)


## Whether it holds to its way, having given way a moment ago.
func holds_its_way() -> bool:
	return _steer.holds_its_way()


## Whether one standing at `at` is shut in: between seals, with no node to be reached either way.
## One further off the sidewalk is asked of where it would first walk to.
func shut_in(at: Vector2) -> bool:
	if (_ground.get("nodes", PackedVector2Array()) as PackedVector2Array).is_empty():
		return false
	var edges := _edges_near(at)
	if edges.is_empty():
		return false
	if edges[0]["far"] > _reach():
		return shut_in(edges[0]["on"])
	return edges.all(
		func(edge: Dictionary) -> bool:
			return edge["far"] > _reach() or not _open(edge["edge"], at),
	)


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
		_arrive(here)
		return Vector2.ZERO
	# Waiting behind one that pauses is not being stuck; nothing holds it for ever.
	var speed: float = character.movement.walk_speed() * _pace
	var stuck: bool = not _steer.queued() and _headway.stuck(here, speed, delta)
	var held := _headway.held(here, delta)
	if held:
		_steer.press_on()
	# Nor one it stands off with no way by, when it is the one to give way.
	if held or stuck or _steer.gives_way(character):
		_give_up()
		return Vector2.ZERO
	var lane: RefCounted = _lane if _to >= 0 else _leg
	return _steer.round_others(character, here.direction_to(_path[_next]), lane) * _pace


## Where node `index` of the graph stands.
func _node(index: int) -> Vector2:
	return _ground["nodes"][index]


## Lay `lane` along the edge from node `a` to node `b`, kept to the walker's own right of it:
## along a sidewalk within `stray` of the line (`over` px of it on the road's side), over a road
## inside the crossing's strip.
func _lay(lane: RefCounted, a: int, b: int, over := CivilianTuning.stray) -> void:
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
	elif _inward(a, _node(a).direction_to(_node(b)).orthogonal()) > 0.0:
		bounds.x = -over
	else:
		bounds.y = over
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
	return here.distance_to(on) > _reach()


## How far (px) off an edge it can be and still be on it.
func _reach() -> float:
	return (CivilianTuning.escape_out if _escaping else CivilianTuning.stray) + LOST


## Off the graph: the next plan walks back to it.
func _leave_graph() -> void:
	_from = -1
	_to = -1
	_skip = 0
	_escaping = false
	_new_leg()


## The way and the headway start afresh.
func _new_leg() -> void:
	_path = PackedVector2Array()
	_next = 0
	_leg = null
	_headway.restart(_rng)


## Lay this leg's way: along the edge's lane to its far node, or back to the graph. False when it
## has none yet.
func _plan(character: Node2D) -> bool:
	_new_leg()
	if _to < 0:
		return _plan_back(character)
	var here := character.global_position
	_lay(_lane, _from, _to)
	_path = _lane.way(here)
	if _lane.sealed and not _open(Vector2i(_from, _to), here):
		_escape(Vector2i(_from, _to), here)
	return true


## The way back to the walkway. On foot (a sidewalk edge within `_reach`): on along such an edge,
## toward an end nothing shuts it off from. Further off: straight to the nearest point of the
## nearest sidewalk edge that the straight walk reaches through no tower and across no parking lot
## (a lot's floor is no sidewalk; one put on a lot walks out of it by the nearest edge), whence it
## goes on as on foot; with no such edge, the nearest the lot is no bar to (a way across a lot's
## floor beats standing for ever). On foot by edges the lots leave it that are all shut, it widens
## to every edge by (`_get_on`). Inside a building: out (`way_out`). Shut in, round a seal
## (`_escape`). False, and a wait, when there is none to be had.
func _plan_back(character: Node2D) -> bool:
	var here := character.global_position
	if _inside(here):
		return _walk_out(character)
	var edges := _edges_near(here, true)
	var off_lots := not edges.is_empty()
	if not off_lots:
		edges = _edges_near(here)
	if not edges.is_empty() and edges[0]["far"] > _reach():
		var on: Vector2 = edges[_skip % edges.size()]["on"]
		_leg = _lane_off_lots(here, on) if off_lots else null
		_path = PackedVector2Array([on])
		return true
	if _get_on(edges, here):
		return true
	# Every lot-free edge it is on foot by is shut: one past a lot's rim may be open.
	if off_lots and _get_on(_edges_near(here), here):
		return true
	_wait = RETRY
	return false


## Get onto one of `edges` within `_reach` of `here`: on along one that is open, else round a
## seal on one. False when none gives a way.
func _get_on(edges: Array, here: Vector2) -> bool:
	var near := edges.filter(func(edge: Dictionary) -> bool: return edge["far"] <= _reach())
	for edge: Dictionary in near:
		if _join(edge["edge"], here):
			return true
	for edge: Dictionary in near:
		if _escape(edge["edge"], here):
			return true
	return false


## Walk `edge` from `here`, toward either end (drawn) that nothing shuts it off from. False when
## something does both ways.
func _join(edge: Vector2i, here: Vector2) -> bool:
	var first := _rng.randi() % 2
	for k: int in [first, 1 - first]:
		_lay(_lane, edge[k], edge[1 - k])
		var way := _lane.way(here)
		if not _lane.sealed:
			_from = edge[k]
			_to = edge[1 - k]
			_path = way
			_skip = 0
			return true
	return false


## Whether something does not shut `edge` off from `here` at least one way.
func _open(edge: Vector2i, here: Vector2) -> bool:
	return [edge, Vector2i(edge.y, edge.x)].any(
		func(way: Vector2i) -> bool:
			var lane := Lane.new()
			_lay(lane, way.x, way.y)
			lane.way(here)
			return not lane.sealed,
	)


## Shut in on `edge` at `here`: round the nearer seal (else the other), stepping over the curb as
## far as `escape_out` from the line where it has to, and on along the sidewalk. False when there
## is no way by even so.
func _escape(edge: Vector2i, here: Vector2) -> bool:
	var ways := [edge, Vector2i(edge.y, edge.x)]
	var short := {}
	for way: Vector2i in ways:
		_lay(_lane, way.x, way.y)
		_lane.way(here)
		short[way] = _lane.got
	ways.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return short[x] < short[y])
	for way: Vector2i in ways:
		_lay(_lane, way.x, way.y, CivilianTuning.escape_out)
		var path := _lane.way(here)
		if not _lane.sealed:
			_from = way.x
			_to = way.y
			_path = path
			_escaping = true
			_skip = 0
			return true
	return false


## Out of the building it is in (`way_out`), one route a physics frame among all civilians. False
## when it may not ask yet, and a wait when there is no way.
func _walk_out(character: Node2D) -> bool:
	if not may_ask(character):
		return false
	_path = way_out(character)
	if _path.is_empty():
		_wait = RETRY
		return false
	return true


## The sidewalk edges (a way back never goes along a way over a road) as `{ edge, on, far }`, `on`
## the point of each nearest `here` and `far` its distance, nearest first.
func _sidewalk_edges(here: Vector2) -> Array:
	var out: Array = []
	var blocks: PackedInt32Array = _ground["blocks"]
	var neighbours: Array = _ground["neighbours"]
	for a in neighbours.size():
		for b: int in neighbours[a]:
			if a < b and blocks[a] == blocks[b]:
				var on := Geometry2D.get_closest_point_to_segment(here, _node(a), _node(b))
				out.append({ "edge": Vector2i(a, b), "on": on, "far": here.distance_to(on) })
	out.sort_custom(
		func(x: Dictionary, y: Dictionary) -> bool: return x["far"] < y["far"],
	)
	return out


## Of `_sidewalk_edges`, those with no building straight between here and them (nor, with
## `off_lots`, a parking lot's floor), no more than `_reach` further than the nearest of those.
func _edges_near(here: Vector2, off_lots := false) -> Array:
	var out: Array = []
	for edge: Dictionary in _sidewalk_edges(here):
		if not out.is_empty() and edge["far"] > out[0]["far"] + _reach():
			break
		if not _enters(here, edge["on"]) and not (off_lots and _crosses_lot(here, edge["on"])):
			out.append(edge)
	return out


## Whether `point` is in a building.
func _inside(point: Vector2) -> bool:
	var buildings: Array = _ground.get("buildings", [])
	return buildings.any(func(rect: Rect2) -> bool: return rect.has_point(point))


## Whether the straight walk from `a` to `b` goes into a building.
func _enters(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(ceili(a.distance_to(b) / SAMPLE), 1)
	for k in steps + 1:
		if _inside(a.lerp(b, float(k) / steps)):
			return true
	return false


## Whether the straight walk from `a` to `b` goes across a parking lot's floor: on one it starts
## on, only after it has left it.
func _crosses_lot(a: Vector2, b: Vector2) -> bool:
	var lots: Array = _ground.get("lots", [])
	var leaving := lots.filter(func(rect: Rect2) -> bool: return rect.has_point(a))
	var steps := maxi(ceili(a.distance_to(b) / SAMPLE), 1)
	for k in steps + 1:
		var point := a.lerp(b, float(k) / steps)
		for rect: Rect2 in lots:
			if not rect.has_point(point):
				leaving.erase(rect)
			elif not leaving.has(rect):
				return true
	return false


## The straight way from `a` to `b` as a lane in which only the parking lots `a` is not on are
## solid (`_leg`).
func _lane_off_lots(a: Vector2, b: Vector2) -> RefCounted:
	var lots: Array = _ground.get("lots", []).filter(
		func(rect: Rect2) -> bool: return not rect.has_point(a),
	)
	var lane := Lane.new()
	lane.lay(a, b, Vector2(-LEG_WIDTH, LEG_WIDTH), 0.0, lots)
	return lane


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


## The leg is walked, to `here`. A way back: the next plan goes on from here, after a wait when it
## is still indoors. At a node: on to the next (`_next_node`), sometimes after a pause.
func _arrive(here: Vector2) -> void:
	_escaping = false
	if _to < 0 and _inside(here):
		_wait = RETRY
	if _to >= 0:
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
		_skip += 1
	_new_leg()
