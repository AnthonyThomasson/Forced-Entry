extends RefCounted
## AI domain: a civilian's calm walk (docs/civilians.md): edge by edge along the walkway graph it
## is handed (plain data, a district's), round what is solid on each edge (`civilian_lane.gd`), and
## back onto it along the sidewalk when it is off it, never along a road (`_plan_back`): only one
## shut in between two seals steps over the curb, to get round one (`_escape`). `move` answers each
## physics frame's move input.

const Steer := preload("res://scenes/ai/civilian/civilian_steer.gd")
const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
const Lanes := preload("res://scenes/ai/civilian/civilian_lanes.gd")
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

## What it walks on: the walkway graph, the rects it never walks into, the parking lots' rects (it
## walks round them, never across: no sidewalk) and the solid footprints on the streets; with no
## node it stands.
var _ground := CivilianGround.new()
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
## The lanes along the graph's edges, round what is solid and the stopped vehicles.
var _lanes := Lanes.new()
## While it walks straight back to the graph (`_plan_back`), that way as a lane of no bounds in
## which only the parking lots are solid, so a bend round another never takes it onto a lot's floor;
## else null.
var _leg: RefCounted = null
## The way out of a building it is in.
var _out := WayOut.new()


## Walk `ground` (see `_ground`), its pace and choices drawn from `walk_seed`.
func setup(ground: CivilianGround, walk_seed: int) -> void:
	_lanes = Lanes.new()
	_lanes.ground = ground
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
	_out.note(here, _ground.buildings)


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
		NavWorld.map_of(character), here, edges[_skip % edges.size()]["on"], _ground.buildings,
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
	if _ground.nodes.is_empty():
		return false
	var edges := _edges_near(at)
	if edges.is_empty():
		return false
	if edges[0]["far"] > _reach():
		return shut_in(edges[0]["on"])
	return edges.all(
		func(edge: Dictionary) -> bool:
			return edge["far"] > _reach() or not _lanes.open(edge["edge"], at),
	)


## This frame's move input for `character`.
func move(character: Node2D, delta: float) -> Vector2:
	if _ground.nodes.is_empty():
		return Vector2.ZERO
	if _wait > 0.0:
		_wait -= delta
		return Vector2.ZERO
	var here := character.global_position
	_see_vehicles(character)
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
	var lane: RefCounted = _lanes.walked if _to >= 0 else _leg
	return _steer.round_others(character, here.direction_to(_path[_next]), lane) * _pace


## Whether a stopped vehicle stands against the step from where `character` is to `ahead`: a
## flight's straight run has no way laid round one.
func vehicle_ahead(character: Node2D, ahead: Vector2) -> bool:
	_lanes.see(character)
	return _lanes.bars(character.global_position, ahead)


## A vehicle that stopped across what is left of its way, or left it: the leg is planned again.
func _see_vehicles(character: Node2D) -> void:
	if not _lanes.see(character) or _path.is_empty():
		return
	var left := PackedVector2Array([character.global_position])
	left.append_array(_path.slice(_next))
	# A new way, not a new leg: one that has got nowhere still gives up.
	if _lanes.affects(left):
		_drop_way()
		_lay_way(character)


## Where node `index` of the graph stands.
func _node(index: int) -> Vector2:
	return _ground.nodes[index]


## Whether it walks an edge and `here` is well off it (shoved or thrown there).
func _off_edge(here: Vector2) -> bool:
	if _to < 0:
		return false
	var on := Geometry2D.get_closest_point_to_segment(here, _node(_from), _node(_to))
	var far := here.distance_to(on)
	# Out in the road going round a vehicle, it is still on its edge.
	return far > _reach() and not (_lanes.rounding and far <= CivilianTuning.vehicle_out + LOST)


## How far (px) off an edge it can be and still be on it.
func _reach() -> float:
	return (CivilianTuning.escape_out if _escaping else CivilianTuning.stray) + LOST


## Off the graph: the next plan walks back to it.
func _leave_graph() -> void:
	_from = -1
	_to = -1
	_skip = 0
	_escaping = false
	_lanes.rounding = false
	_new_leg()


## The way and the headway start afresh.
func _new_leg() -> void:
	_drop_way()
	_headway.restart(_rng)


## Forget the way laid.
func _drop_way() -> void:
	_path = PackedVector2Array()
	_next = 0
	_leg = null


## Lay this leg's way: along the edge's lane to its far node, or back to the graph. False when it
## has none yet.
func _plan(character: Node2D) -> bool:
	_new_leg()
	return _lay_way(character)


## The way of `_plan`, on the leg it is on.
func _lay_way(character: Node2D) -> bool:
	if _to < 0:
		return _plan_back(character)
	var here := character.global_position
	_path = _lanes.walk(_from, _to, here)
	if _lanes.walked.sealed and not _lanes.open(Vector2i(_from, _to), here):
		_escape(Vector2i(_from, _to), here)
	# No way round a vehicle: it turns back here, and does not walk up to it.
	elif _lanes.barred:
		var ahead := _to
		_to = _from
		_from = ahead
		_path = _lanes.walk(_from, _to, here)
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
		return _head_back(here, edges, off_lots)
	if _get_on(edges, here):
		return true
	# Every lot-free edge it is on foot by is shut: one past a lot's rim may be open.
	if off_lots and _get_on(_edges_near(here), here):
		return true
	_wait = RETRY
	return false


## Straight to the nearest point of one of `edges` (the `_skip`th, else the next with a way), round
## any stopped vehicle in the way. False, and a wait, when the vehicles leave no way to any.
func _head_back(here: Vector2, edges: Array, off_lots: bool) -> bool:
	var allows := func(a: Vector2, b: Vector2) -> bool:
		return not _enters(a, b) and not (off_lots and _crosses_lot(a, b))
	for k in edges.size():
		var edge: Dictionary = edges[(_skip + k) % edges.size()]
		var way := _lanes.back(here, edge, allows)
		if way.is_empty():
			continue
		_leg = _lane_off_lots(here, way[way.size() - 1]) if off_lots else null
		_path = way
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
		var way := _lanes.walk(edge[k], edge[1 - k], here)
		if not _lanes.walked.sealed:
			_from = edge[k]
			_to = edge[1 - k]
			_path = way
			_skip = 0
			return true
	return false


## Shut in on `edge` at `here`: round the nearer seal (else the other), stepping over the curb as
## far as `escape_out` from the line where it has to, and on along the sidewalk. False when there
## is no way by even so.
func _escape(edge: Vector2i, here: Vector2) -> bool:
	var ways := [edge, Vector2i(edge.y, edge.x)]
	var short := {}
	for way: Vector2i in ways:
		_lanes.walk(way.x, way.y, here)
		short[way] = _lanes.walked.got
	ways.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return short[x] < short[y])
	for way: Vector2i in ways:
		var path := _lanes.walk(way.x, way.y, here, CivilianTuning.escape_out)
		if not _lanes.walked.sealed:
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
	var blocks := _ground.blocks
	var neighbours := _ground.neighbours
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
	return _ground.buildings.any(func(rect: Rect2) -> bool: return rect.has_point(point))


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
	var lots := _ground.lots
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
	var lots := _ground.lots.filter(
		func(rect: Rect2) -> bool: return not rect.has_point(a),
	)
	var lane := Lane.new()
	lane.lay(a, b, Vector2(-LEG_WIDTH, LEG_WIDTH), 0.0, lots)
	lane.block(_lanes.cars)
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
		# Beside a vehicle standing on the corner, out in the road: it does not stop there.
		if _lanes.rounding and here.distance_to(_node(_from)) > CivilianTuning.stray:
			_wait = 0.0
	_new_leg()


## The node to walk to from the one it is at: a neighbour drawn at random, not the one it came
## from nor one over a side something seals; with no such one, back the way it came.
func _next_node() -> int:
	var ways: Array = Array(_ground.neighbours[_to]).filter(
		func(node: int) -> bool: return node != _from and _lanes.passable(_to, node),
	)
	return _from if ways.is_empty() else ways[_rng.randi() % ways.size()]


## Blocked: turn back along the edge, or try the next way back to the graph.
func _give_up() -> void:
	if _to >= 0:
		var back := _from
		_from = _to
		_to = back
	else:
		_skip += 1
	_new_leg()
