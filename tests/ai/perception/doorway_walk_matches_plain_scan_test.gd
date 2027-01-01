extends GameTest
## A walk is weighed against every doorway of the house and every view out of one (E18). The
## doorway views module (`agent_door_views.gd`) leaves out the geometry of a doorway a walk comes
## nowhere near, and keeps a walk's entered rooms for the next ask. Neither may change an answer:
## this pins what it says to the plain scan of every doorway, room and step, over random walks,
## walks with the same ends and walks on the edges of a doorway's reach, starting in a doorway,
## along a wall and from the street, with the house's doors open and shut, and again after it is
## handed other doorways.

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const VIEWS_SCRIPT := "res://scenes/ai/perception/agent_door_views.gd"
const HOUSE_SEED := 3
## The walks' own dice (never the world's).
const WALK_SEED := 41
const RANDOM_WALKS := 250
## Pairs of walks with the same two ends and another point between them.
const BENT_SEED := 43
const BENT_PAIRS := 600
## How far (px) past the house the random walks reach: the street.
const STREET := 220.0
## The spec's own numbers (a copy, as the probes keep theirs): a step counts as through a doorway
## up to 8 px past its width, and `threshold_ahead` extends a walk's last step by 30 px.
const SLACK := 8.0
const EXTEND := 30.0
const BAKE_FRAMES := 600
const SWING_FRAMES := 90


func describe() -> Dictionary:
	return {
		"name": "A walk's doorways and views are read as the plain scan reads them",
		"description": "The doorway views a walk goes into, the first doorway it crosses and the "
			+ "views of its route are those of the plain scan of every doorway, room and step, "
			+ "with doors open and shut and after other doorways are handed in.",
		"tags": ["ai", "perception", "entry", "path", "door_view"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.house(HOUSE_SEED)


func run(t: TestContext) -> void:
	await t.frames(5)
	var doors: Array = t.world.get_tree().get_nodes_in_group(&"doors")
	if not t.require(doors.size() > 2 and t.rooms.size() > 2, "premise: a house with doors"):
		return
	var openings: Array = t.world.openings
	var walks := _walks(openings, t.rooms)
	var views: RefCounted = (load(VIEWS_SCRIPT) as GDScript).new()
	views.pass_clear = func(_key: String) -> bool: return false
	for open in [true, false]:
		var state := "doors open" if open else "doors shut"
		for door: Node2D in doors:
			door.turn_by(90.0 if open else -90.0, null)
		await t.frames(SWING_FRAMES)
		views.doorways = Doorways.new(t.world, openings, t.rooms)
		if not t.require(await _baked(t, views), "%s: the doorway views are laid" % state):
			return
		_compare_walks(t, views, walks, state)
		_compare_bent_walks(t, views, state)
		_compare_routes(t, views, walks, state)
	_compare_after_new_doorways(t, views, walks, openings)


## Other doorways on the same module, asked the walk it was just asked: what it kept of that walk
## belongs to the old ones.
func _compare_after_new_doorways(
	t: TestContext,
	views: RefCounted,
	walks: Array,
	openings: Array,
) -> void:
	var full := Doorways.new(t.world, openings, t.rooms)
	var wrong: Array = []
	for i in openings.size():
		var some: Array = openings.duplicate()
		some.remove_at(i)
		var fewer := Doorways.new(t.world, some, t.rooms)
		for j in range(i % 3, walks.size(), 3):
			var walk: PackedVector2Array = walks[j]
			views.doorways = full
			views.passing_ahead(walk, 0, walk[0], INF)
			views.doorways = fewer
			if views.passing_ahead(walk, 0, walk[0], INF) != _plain_passing(views, walk):
				wrong.append([i, walk])
	t.check(wrong.is_empty(), "after other doorways, passing_ahead differs on %s"
			% str(wrong.slice(0, 2)))


## Ask until some view is laid (the nav map is baked).
func _baked(t: TestContext, views: RefCounted) -> bool:
	for i in BAKE_FRAMES:
		if not (views.views_from(Vector2(-10_000, -10_000)) as Array).is_empty():
			return true
		await t.frames(1)
	return false


## `passing_ahead` and `threshold_ahead` on every walk against the plain scan.
func _compare_walks(t: TestContext, views: RefCounted, walks: Array, state: String) -> void:
	var wrong_passing: Array = []
	var wrong_threshold: Array = []
	var into_views := 0
	var through := 0
	for walk: PackedVector2Array in walks:
		var passing: Dictionary = _plain_passing(views, walk)
		var threshold: Dictionary = _plain_threshold(views, walk)
		into_views += int(not passing.is_empty())
		through += int(not threshold.is_empty())
		if views.passing_ahead(walk, 0, walk[0], INF) != passing:
			wrong_passing.append(walk)
		var path := walk.slice(1)
		if views.threshold_ahead(path, walk[0], _never, INF, "") != threshold:
			wrong_threshold.append(walk)
	t.check(
		into_views > 40 and through > 40,
		"%s premise: the walks meet views (%d) and doorways (%d)" % [state, into_views, through],
	)
	t.check(wrong_passing.is_empty(), "%s: passing_ahead differs on %s" % [state,
			str(wrong_passing.slice(0, 3))])
	t.check(wrong_threshold.is_empty(), "%s: threshold_ahead differs on %s" % [state,
			str(wrong_threshold.slice(0, 3))])


## `passing_ahead` on a walk and then at once on another with the same two ends but another way
## between them: what was kept of the first walk's entered rooms is not the second's.
func _compare_bent_walks(t: TestContext, views: RefCounted, state: String) -> void:
	var bounds := _bounds(t.rooms)
	var rng := RandomNumberGenerator.new()
	rng.seed = BENT_SEED
	var wrong: Array = []
	var telling := 0
	for i in BENT_PAIRS:
		var a := _point(rng, bounds)
		var b := _point(rng, bounds)
		var first := PackedVector2Array([a, _point(rng, bounds), b])
		var second := PackedVector2Array([a, _point(rng, bounds), b])
		var expected := _plain_passing(views, second)
		telling += int(_plain_passing(views, second, Array(first)) != expected)
		for walk: PackedVector2Array in [first, second]:
			if views.passing_ahead(walk, 0, a, INF) != _plain_passing(views, walk):
				wrong.append(walk)
	# Pairs the second walk would be misread on with the first walk's entered rooms.
	t.check(telling > 10, "%s premise: the ways between two ends matter (%d)" % [state, telling])
	t.check(wrong.is_empty(), "%s: passing_ahead differs on walks with the same ends %s"
			% [state, str(wrong.slice(0, 3))])


## The views `walk_route` names for the nav route between a walk's ends, as an entry's approach and
## not, against the plain scan of that route.
func _compare_routes(t: TestContext, views: RefCounted, walks: Array, state: String) -> void:
	var openings: Array = views.doorways.openings()
	var wrong: Array = []
	var crossing := 0
	for i in range(0, walks.size(), 3):
		var opening: Dictionary = openings[i % openings.size()]
		var entering := "%s>%s" % [HouseRooms.opening_id(opening), opening["rooms"][0]]
		var ends := [walks[i][0], walks[i][-1]]
		for way in ["", entering]:
			var expected := _plain_route_views(t, views, ends, way)
			crossing += int(not expected.is_empty())
			var said: Dictionary = views.walk_route(ends[0], ends[1], t.world.get_world_2d(), way)
			if said["views"] != expected:
				wrong.append([ends, way])
	t.check(crossing > 10, "%s premise: routes go into views (%d)" % [state, crossing])
	t.check(wrong.is_empty(), "%s: walk_route's views differ for %s" % [state,
			str(wrong.slice(0, 3))])


## The plain scan of the views the nav route between `ends` comes into, but for those it starts in.
func _plain_route_views(
	t: TestContext,
	views: RefCounted,
	ends: Array,
	entering: String,
) -> Array:
	var from: Vector2 = ends[0]
	var route := NavBuilder.route(NavWorld.map_in(t.world.get_world_2d()), from, ends[1])
	var here := HouseRooms.key_at(from, views.doorways.rooms())
	var kept: Array = (views.avoided(here, entering)["views"] as Array).filter(
		func(v): return not Geometry2D.is_point_in_polygon(from, v["poly"]),
	)
	return _plain_views(views, [from] + Array(route), kept, entering)


func _never(_key: String) -> bool:
	return false


## Random walks in and round the house, then the edges: across every doorway from either side at
## offsets about its reach, straight and aslant; along its wall; and out of the doorway itself.
func _walks(openings: Array, rooms: Array) -> Array:
	var bounds := _bounds(rooms)
	var rng := RandomNumberGenerator.new()
	rng.seed = WALK_SEED
	var walks: Array = []
	for i in RANDOM_WALKS:
		var walk := PackedVector2Array()
		for p in rng.randi_range(2, 5):
			walk.append(_point(rng, bounds))
		walks.append(walk)
	for o: Dictionary in openings:
		var pos: Vector2 = o["pos"]
		var inward := HouseRooms.normal_into(HouseRooms.by_key(rooms, o["rooms"][0])["rect"], pos)
		var along := inward.orthogonal()
		var half := float(o.get("width", 80.0)) * 0.5
		for side in [-1.0, 1.0]:
			for off in [0.0, half - 1.0, half + 0.5, half + SLACK - 0.5, half + SLACK + 0.5,
					half + SLACK + 6.0]:
				var at: Vector2 = pos + along * off * side
				for dir: Vector2 in [inward, -inward]:
					walks.append(PackedVector2Array([at - dir * 60.0, at + dir * 60.0]))
					walks.append(PackedVector2Array([at - dir * 2.0, at + dir * 2.0]))
				walks.append(PackedVector2Array([
					at - inward * 90.0 - along * 70.0,
					at + inward * 90.0 + along * 70.0,
				]))
			walks.append(PackedVector2Array([pos, pos + along * 200.0 * side]))
			walks.append(PackedVector2Array([pos + inward, pos + inward * 150.0 * side]))
			walks.append(PackedVector2Array([
				pos - inward * 4.0 - along * 150.0,
				pos - inward * 4.0 + along * 150.0,
			]))
	return walks


## The house and the street round it.
func _bounds(rooms: Array) -> Rect2:
	var bounds: Rect2 = rooms[0]["rect"]
	for room: Dictionary in rooms:
		bounds = bounds.merge(room["rect"])
	return bounds.grow(STREET)


func _point(rng: RandomNumberGenerator, bounds: Rect2) -> Vector2:
	var x := rng.randf_range(bounds.position.x, bounds.end.x)
	return Vector2(x, rng.randf_range(bounds.position.y, bounds.end.y))


## The plain scan: where the step `a` -> `b` crosses doorway `o` into room `into`, as px from `a`.
func _plain_crossing(
	views: RefCounted,
	o: Dictionary,
	into: String,
	a: Vector2,
	b: Vector2,
) -> float:
	var room: Rect2 = views.doorways.room_rect(into)
	if room.size == Vector2.ZERO:
		return INF
	var pos: Vector2 = o["pos"]
	var inward := HouseRooms.normal_into(room, pos)
	var sa := (a - pos).dot(inward)
	var sb := (b - pos).dot(inward)
	if sa >= 0.0 or sb < 0.0:
		return INF
	var q := a + (b - a) * (-sa / (sb - sa))
	if absf((q - pos).dot(inward.orthogonal())) > float(o.get("width", 80.0)) * 0.5 + SLACK:
		return INF
	return a.distance_to(q)


func _plain_entered(views: RefCounted, pts: Array) -> Dictionary:
	var entered := {}
	for o: Dictionary in views.doorways.openings():
		for k in o.get("rooms", []):
			for i in range(1, pts.size()):
				if _plain_crossing(views, o, str(k), pts[i - 1], pts[i]) != INF:
					entered[str(k)] = true
	return entered


## The plain scan of which `among` views the walk `pts` comes into (approach of `entering`).
## `entered_by`: another walk whose entered rooms to read it with.
func _plain_views(
	views: RefCounted,
	pts: Array,
	among: Array,
	entering := "",
	entered_by: Array = [],
) -> Array:
	var entered := _plain_entered(views, pts if entered_by.is_empty() else entered_by)
	var keep_out := entering.get_slice(">", 1) if entering != "" else ""
	var out: Array = []
	for v: Dictionary in among:
		var own: bool = "%s>%s" % [v["id"], v["into"]] == entering
		if not own and (v["joins"] as Array).any(func(k): return entered.has(k) and k != keep_out):
			continue
		var d := _plain_distance(pts, v["poly"])
		if d < INF:
			out.append({ "id": v["id"], "into": v["into"], "poly": v["poly"], "dist": d })
	return out


func _plain_distance(pts: Array, poly: PackedVector2Array) -> float:
	var best := INF
	for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array(pts), poly):
		var first: Vector2 = piece[0]
		if first.distance_to(pts[0]) < 0.5:
			continue
		var walked := 0.0
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			if first.distance_to(Geometry2D.get_closest_point_to_segment(first, a, b)) < 0.5:
				best = minf(best, walked + a.distance_to(first))
				break
			walked += a.distance_to(b)
	return best


func _plain_passing(
	views: RefCounted,
	walk: PackedVector2Array,
	entered_by: Array = [],
) -> Dictionary:
	var among: Array = views.views_from(walk[0])
	var best := {}
	for v: Dictionary in _plain_views(views, Array(walk), among, "", entered_by):
		if best.is_empty() or v["dist"] < best["dist"]:
			best = { "opening": v["id"], "into": v["into"], "dist": v["dist"] }
	return best


func _plain_threshold(views: RefCounted, walk: PackedVector2Array) -> Dictionary:
	var pts: Array = Array(walk)
	var tail: Vector2 = (pts[-1] as Vector2) - (pts[-2] as Vector2)
	if tail.length() > 0.001:
		pts.append((pts[-1] as Vector2) + tail.normalized() * EXTEND)
	var here := HouseRooms.key_at(walk[0], views.doorways.rooms())
	var walked := 0.0
	for i in range(1, pts.size()):
		var best := _plain_step(views, pts[i - 1], pts[i], here)
		if not best.is_empty():
			best["dist"] += walked
			return best
		walked += (pts[i - 1] as Vector2).distance_to(pts[i])
	return {}


## The nearest doorway the step `a` -> `b` crosses into a room other than `here`, `dist` from `a`.
func _plain_step(views: RefCounted, a: Vector2, b: Vector2, here: String) -> Dictionary:
	var best := {}
	for o: Dictionary in views.doorways.openings():
		for k in o.get("rooms", []):
			if str(k) == here:
				continue
			var step := _plain_crossing(views, o, str(k), a, b)
			if step < float(best.get("dist", INF)):
				best = { "opening": HouseRooms.opening_id(o), "into": str(k), "dist": step }
	return best
