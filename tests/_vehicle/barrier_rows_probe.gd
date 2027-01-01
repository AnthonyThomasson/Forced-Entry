extends RefCounted
## Testing helper (#360, not a test): copies of the arena checkpoint side by side, each driven by a
## car or van of its own, some as built and some with each row of barriers stood as one lone
## barrier, and the ways at them. Points and directions are a copy's own (`Maps`' own frame).
## `const Rows := preload("res://tests/_vehicle/barrier_rows_probe.gd")`.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
## How far (px) the copies stand apart, and how far the opening runs out past the other sidewalk:
## room behind each row for a van, and a row of several barriers across that sidewalk.
const SPACING := 3000.0
const LEFT := -900.0
## The rows of barriers, by the start of their pieces' names.
const ROWS: Array[String] = ["city_barrier", "exit_barrier", "side_barrier"]
## What each copy is: `[the kind driven at it, whether its rows are lone barriers]`.
const LANES := [[&"car", false], [&"van", false], [&"car", true], [&"van", true]]
## What each row covers, own, by the start of its pieces' names.
const BOXES := {
	"city_barrier": Rect2(-176, -200, 20, 188),
	"exit_barrier": Rect2(156, -493, 20, 128),
	"side_barrier": Rect2(-900, -300, 708, 20),
}
## A face of a row: `{ at (a point on it), out (its normal), ends (the span along it) }`, and with
## it the row's box (`box`).
const CITY_ROAD := {
	"at": Vector2(-156, -106),
	"out": Vector2(1, 0),
	"ends": [-200.0, -12.0],
	"box": "city_barrier",
}
const CITY_BACK := {
	"at": Vector2(-176, -106),
	"out": Vector2(-1, 0),
	"ends": [-200.0, -12.0],
	"box": "city_barrier",
}
const CITY_NEAR := {
	"at": Vector2(-166, -12),
	"out": Vector2(0, 1),
	"ends": [-176.0, -156.0],
	"box": "city_barrier",
}
## The city row's far end, met right of its middle: the other sidewalk's row stands beside it. A van
## from here passes that row's end by 5.5 px, clear of the reach that throws a hull (`body.md`).
const CITY_FAR := {
	"at": Vector2(-124, -200),
	"out": Vector2(0, -1),
	"ends": [-176.0, -156.0],
	"box": "city_barrier",
}
const EXIT_ROAD := {
	"at": Vector2(156, -430),
	"out": Vector2(-1, 0),
	"ends": [-493.0, -365.0],
	"box": "exit_barrier",
}
const EXIT_BACK := {
	"at": Vector2(176, -430),
	"out": Vector2(1, 0),
	"ends": [-493.0, -365.0],
	"box": "exit_barrier",
}
const EXIT_NEAR := {
	"at": Vector2(166, -365),
	"out": Vector2(0, 1),
	"ends": [156.0, 176.0],
	"box": "exit_barrier",
}
const EXIT_FAR := {
	"at": Vector2(166, -493),
	"out": Vector2(0, -1),
	"ends": [156.0, 176.0],
	"box": "exit_barrier",
}
const SIDE := {
	"at": Vector2(-450, -280),
	"out": Vector2(0, 1),
	"ends": [-900.0, -192.0],
	"box": "side_barrier",
}


## The own origin of copy `lane`, world.
static func origin(lane: int) -> Vector2:
	return Maps.ORIGIN + Vector2(lane * SPACING, 0.0)


## An arena floored under every copy.
static func arena(s: TestSetup) -> void:
	# its walls well past where any way starts or a car sliding along a row comes to
	var from := origin(0) + Vector2(LEFT - 900.0, Maps.END_Y - 600.0)
	var to := origin(LANES.size() - 1) + Vector2(Maps.RIGHT + 900.0, Maps.CITY)
	s.arena(Rect2(from, to - from), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)


## Copy `lane`'s checkpoint, without its unseen line, its rows as `LANES` says.
static func spawn(t: TestContext, lane: int) -> Checkpoint:
	var record := Maps.record()
	record["left"] = LEFT
	record["frame"] = Transform2D(0.0, origin(lane))
	var checkpoint := CheckpointFactory.spawn(record, t.world.house)
	checkpoint.line.queue_free()
	if LANES[lane][1]:
		for row in ROWS:
			_stand_alone(checkpoint, row)
	return checkpoint


## Put one barrier, joined to no run, where the pieces of `row` stand, over all of them.
static func _stand_alone(checkpoint: Checkpoint, row: String) -> void:
	var frame: Transform2D = checkpoint.record["frame"]
	var over := covered(checkpoint, row)
	for piece: Node in _pieces(checkpoint, row):
		checkpoint.remove_child(piece)
		piece.queue_free()
	var lone := CheckpointSolid.new()
	lone.name = "lone_%s" % row
	lone.kind = CheckpointSolid.BARRIER
	var upright := over.size.y > over.size.x
	lone.size = Vector2(over.size.y, over.size.x) if upright else over.size
	checkpoint.add_child(lone)
	lone.global_transform = frame * Transform2D(PI * 0.5 if upright else 0.0, over.get_center())


## What the pieces of `row` standing at `checkpoint` cover, own.
static func covered(checkpoint: Checkpoint, row: String) -> Rect2:
	var frame: Transform2D = checkpoint.record["frame"]
	var over := Rect2()
	for piece: CheckpointSolid in _pieces(checkpoint, row):
		var placed := frame.affine_inverse() * piece.global_transform
		var covers: Rect2 = placed * Rect2(-piece.size * 0.5, piece.size)
		over = covers if not over.has_area() else over.merge(covers)
	return over


static func _pieces(checkpoint: Checkpoint, row: String) -> Array:
	return checkpoint.get_children().filter(
		func(piece: Node) -> bool: return String(piece.name).begins_with(row)
	)


## Leave only the barriers of `checkpoint` standing.
static func strip(checkpoint: Checkpoint) -> void:
	for piece: Node in checkpoint.get_children():
		if not String(piece.name).contains("_barrier"):
			piece.queue_free()


## A `kind` built now, at rest at world point `at`, nose out.
static func vehicle(t: TestContext, kind: StringName, at: Vector2) -> Node2D:
	var scene := load("res://scenes/vehicle/%s.tscn" % kind) as PackedScene
	var car := scene.instantiate() as Node2D
	car.position = t.world.to_local(at)
	car.rotation = -PI * 0.5
	t.world.add_child(car)
	return car


## A way at `face`: whatever of the body meets the face first (a corner, or the middle of the nose
## head on) starts `run` px short of the face's point, going along `heading` at `speed`.
static func hit(face: Dictionary, heading: Vector2, run: float, speed: float) -> Dictionary:
	return { "face": face, "heading": heading.normalized(), "run": run, "speed": speed }


## A way along `face`: the nose at own point `point` of it, the flank `off` px out, going along
## `along` (a unit tangent of the face) turned `drift` deg into it, at `speed`.
static func scrape(
	face: Dictionary,
	point: Vector2,
	along: Vector2,
	how: Dictionary,
) -> Dictionary:
	var into: Vector2 = -(face["out"] as Vector2)
	var drift := deg_to_rad(float(how.get("drift", 0.0)))
	return {
		"face": face, "point": point, "along": along, "off": float(how.get("off", 0.0)),
		"heading": along * cos(drift) + into * sin(drift), "speed": float(how["speed"]),
	}


## Where `way` starts a `kind` (its middle, own).
static func start(kind: StringName, way: Dictionary) -> Vector2:
	var half: Vector2 = Street.OUTLINE[kind][0]
	var face: Dictionary = way["face"]
	if way.has("point"):
		var aside: Vector2 = (face["out"] as Vector2) * (half.y + float(way["off"]))
		return (way["point"] as Vector2) + aside - (way["along"] as Vector2) * half.x
	var heading: Vector2 = way["heading"]
	var into: Vector2 = -(face["out"] as Vector2)
	var turned: Array = Array(Street.outline(kind)).map(
		func(p: Vector2) -> Vector2: return p.rotated(heading.angle())
	)
	var deepest: float = turned.map(func(p: Vector2) -> float: return p.dot(into)).max()
	var first: Array = turned.filter(
		func(p: Vector2) -> bool: return p.dot(into) > deepest - 0.5
	)
	var corner: Vector2 = first.reduce(func(sum: Vector2, p: Vector2) -> Vector2: return sum + p)
	corner /= first.size()
	return (face["at"] as Vector2) - corner - heading * float(way["run"])


## Whether a vehicle whose middle is at own point `at` has got through the row of `face`: past the
## face by half the row, within its span.
static func through(at: Vector2, face: Dictionary) -> bool:
	var out: Vector2 = face["out"]
	var ends: Array = face["ends"]
	var along := at.y if absf(out.x) > absf(out.y) else at.x
	var depth := (at - (face["at"] as Vector2)).dot(out)
	return depth < -10.0 and depth > -60.0 and along > float(ends[0]) and along < float(ends[1])


## Whether the body of `car`, a `kind` whose copy's own origin is `from`, is at the row of `face`:
## some point of its outline in the face's span within 3 px of the face, or sunk into it.
static func at_row(car: Node2D, kind: StringName, from: Vector2, face: Dictionary) -> bool:
	var out: Vector2 = face["out"]
	var ends: Array = face["ends"]
	var outline := Street.outline(kind)
	for i in outline.size():
		var a := car.global_transform * outline[i] - from
		var b := car.global_transform * outline[(i + 1) % outline.size()] - from
		var steps := ceili(a.distance_to(b) / 4.0)
		for step in steps:
			var point := a.lerp(b, float(step) / steps)
			var along := point.y if absf(out.x) > absf(out.y) else point.x
			var depth := (point - (face["at"] as Vector2)).dot(out)
			if (along >= float(ends[0])
					and along <= float(ends[1])
					and depth < 3.0
					and depth > -40.0):
				return true
	return false


## How deep (px) the body of `car`, a `kind` whose copy's own origin is `from`, is sunk into the box
## of the row of `face`: the least it would move to be out of it by any of its four sides, 0 clear.
static func sunk(car: Node2D, kind: StringName, from: Vector2, face: Dictionary) -> float:
	var box: Rect2 = BOXES[face["box"]]
	var shared := _in_box(car, kind, from, box)
	if shared.is_empty():
		return 0.0
	var x: Array = Array(shared).map(func(p: Vector2) -> float: return p.x)
	var y: Array = Array(shared).map(func(p: Vector2) -> float: return p.y)
	return minf(
		minf(x.max() - box.position.x, box.end.x - x.min()),
		minf(y.max() - box.position.y, box.end.y - y.min()),
	)


## How far (px) that body has come past `face` anywhere behind it within the row's span, through
## the row and out of its far side included, 0 clear of it.
static func past(car: Node2D, kind: StringName, from: Vector2, face: Dictionary) -> float:
	var out: Vector2 = face["out"]
	var box: Rect2 = BOXES[face["box"]]
	box = box.merge(Rect2(box.position - out * 100.0, box.size))
	var most := 0.0
	for point in _in_box(car, kind, from, box):
		most = maxf(most, ((face["at"] as Vector2) - point).dot(face["out"]))
	return most


## The corners of what the outline of `car` and `box` share, own (none: they do not meet).
static func _in_box(car: Node2D, kind: StringName, from: Vector2, box: Rect2) -> PackedVector2Array:
	var body := PackedVector2Array()
	for point in Geometry2D.convex_hull(Street.outline(kind)):
		body.append(car.global_transform * point - from)
	body.remove_at(body.size() - 1)  # the hull closes on its first point
	var corners := PackedVector2Array([
		box.position,
		Vector2(box.end.x, box.position.y),
		box.end,
		Vector2(box.position.x, box.end.y),
	])
	var shared := PackedVector2Array()
	for part in Geometry2D.intersect_polygons(body, corners):
		shared.append_array(part)
	return shared


## Whether every wheel of `car` is down on the bare floor and its body level.
static func on_its_wheels(car: Node2D) -> bool:
	var suspension := Street.suspension(car)
	var down: Array = suspension.get(&"touching")
	var felt: Array = Array(suspension.get(&"ground"))
	return (
		down.all(func(wheel: bool) -> bool: return wheel)
		and felt.all(func(rise: float) -> bool: return absf(rise) < 0.5)
		and absf(Street.height(car)) < 2.0
		and Street.tilt(car) < 0.04
	)
