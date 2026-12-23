extends GameTest
## `BuildingWalls` (interface 2): one building's walls, floors and wear, built through it alone on
## an empty world. A wall two of its rooms share is built once, by the room added first, with the
## doorways cut in; two buildings under one parent know nothing of each other.

## The walls of the first building and of the second, px.
const THIN := 12.0
const THICK := 24.0
const WIDTH := 60.0
const STYLE := { "art": "", "color": Color(0.5, 0.5, 0.5) }
const TILES := { "art": "floor", "color": Color(0.5, 0.5, 0.5), "art_opts": { "pattern": "tiles" } }
## The floor marks only a tiled floor takes, and those only a plank floor takes (what an empty
## floor definition is laid as).
const TILE_ONLY := [&"missing_cells", &"crack"]
const PLANK_ONLY := [&"plank_gap", &"scuffs", &"burns"]


func describe() -> Dictionary:
	return {
		"name": "A building's walls, floors and wear are built through BuildingWalls",
		"description": "A shared wall is built once and its doorways cut; a room's wear reaches "
			+ "its own floor and wall and, on a shared stretch, the owner's wall, whichever of "
			+ "floor and walls came first and with no floor at all; two buildings of different "
			+ "thickness under one parent stay apart.",
		"tags": ["walls", "wear", "floors", "building"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.set_static(ObjectArtWearConfig, &"wall_chance", 1.0)


func run(t: TestContext) -> void:
	var holder := Node2D.new()
	holder.name = "Buildings"
	holder.position = Vector2(2000, 2000)
	t.world.add_child(holder)
	_rooms(t, holder)
	var worn := Node2D.new()
	worn.name = "Worn"
	worn.position = Vector2(4000, 2000)
	t.world.add_child(worn)
	_floors_and_wear(t, worn)


## Rooms `a` and `b` share the line x = 300, a doorway in it at y = 100; `a` has a front doorway in
## its bottom wall. Room `c`, of another building, touches `b` on the line x = 600.
func _rooms(t: TestContext, holder: Node2D) -> void:
	var building := BuildingWalls.new(holder, THIN, STYLE)
	var doorways: Array = [
		{ "pos": Vector2(300, 100), "width": WIDTH },
		{ "pos": Vector2(150, 400), "width": WIDTH },
	]
	var a := building.add_room(Rect2(0, 0, 300, 400), doorways, "A")
	var b := building.add_room(Rect2(300, 0, 300, 400), doorways, "B")
	if not t.require(a != null and b != null, "both rooms have a wall"):
		return
	t.check(a.get_parent() == holder and b.get_parent() == holder, "the walls are under the parent")
	t.expect_eq([String(a.name), String(b.name)], ["A", "B"], "the walls have their names")
	t.expect_eq(a.get("wall_thickness"), THIN, "the building's thickness")
	t.expect_eq(_walls_at(holder, Vector2(300, 250)), [a], "the shared wall is the first room's")
	t.expect_eq(_walls_at(holder, Vector2(300, 100)), [], "the shared doorway is open")
	t.expect_eq(_walls_at(holder, Vector2(150, 400)), [], "the front doorway is open")
	t.expect_eq(_walls_at(holder, Vector2(150, 0)), [a], "the first room's own wall stands")
	t.expect_eq(_walls_at(holder, Vector2(450, 0)), [b], "the second room's own wall stands")

	var other := BuildingWalls.new(holder, THICK, STYLE)
	var c := other.add_room(Rect2(600, 0, 300, 400), [], "C")
	t.expect_eq(c.get("wall_thickness"), THICK, "the other building's thickness")
	t.expect_eq(
		_walls_at(holder, Vector2(600, 250)),
		[b, c],
		"two buildings each build the wall on the line they meet at",
	)
	t.check(holder.get_meta_list().is_empty(), "nothing is left on the parent")


## The floors and the wear of a row of rooms, built, then checked.
func _floors_and_wear(t: TestContext, holder: Node2D) -> void:
	var site := _build_row(holder)
	if not t.require(
		site["a_floor"] != null and site["b_floor"] != null and site["yard"] != null,
		"the floors are built",
	):
		return
	t.check(site["a_floor"].get_parent() == holder, "a floor is under the parent")
	t.expect_eq(
		[site["a_floor"].get("roofed"), site["b_floor"].get("roofed")],
		[true, false],
		"its roof",
	)
	_lay_wear(site)
	var built := [site["wear_a"], site["wear_b"], site["wear_c"], site["wear_d"]]
	if not t.require(not built.has(null), "the wear is built"):
		return
	if not t.require(
		site["wear_a"].wall_marks().size() == 1
		and site["wear_b"].wall_marks().size() == 2
		and site["wear_c"].wall_marks().size() == 1
		and site["wear_d"].wall_marks().size() == 1,
		"premise: each cluster by a wall marked it",
	):
		return
	_check_wear(t, holder, site)


## Rooms `a`, `b` and `c` in a row: `a` has its floor before its walls, `b` after, `c` none; a floor
## lies in a yard with no walls. `d`, of another building, touches `a` on the line x = 0. Returns
## the two buildings and every node built, by name.
func _build_row(holder: Node2D) -> Dictionary:
	var building := BuildingWalls.new(holder, THIN, STYLE)
	var other := BuildingWalls.new(holder, THICK, STYLE)
	var site := {
		"building": building,
		"other": other,
		"a_rect": Rect2(0, 0, 300, 400),
		"b_rect": Rect2(300, 0, 300, 400),
		"c_rect": Rect2(600, 0, 300, 400),
		"d_rect": Rect2(-300, 0, 300, 400),
	}
	site["a_floor"] = building.add_floor(site["a_rect"], TILES, "A Floor", true)
	site["a"] = building.add_room(site["a_rect"], [], "A")
	site["b"] = building.add_room(site["b_rect"], [], "B")
	site["b_floor"] = building.add_floor(site["b_rect"], TILES, "B Floor")
	site["c"] = building.add_room(site["c_rect"], [], "C")
	site["yard"] = building.add_floor(Rect2(0, 500, 300, 200), TILES, "Yard")
	site["d"] = other.add_room(site["d_rect"], [], "D")
	return site


## Wear for each room of `site`: `a`'s and `c`'s floors take clusters; `a` also has one by its right
## wall, which it owns and `b` only keeps as a segment; `b` two by its left wall, which `a` owns;
## `c` one by its left wall, which `b` owns; `d` one by the wall it meets `a` at.
func _lay_wear(site: Dictionary) -> void:
	var building: BuildingWalls = site["building"]
	var a_clusters := _inner_clusters(site["a_rect"])
	a_clusters.append(_by_wall(Vector2(270, 200), Vector2(300, 0), Vector2(300, 400), 6))
	site["wear_a"] = building.add_wear(site["a_rect"], a_clusters, "A Wear")
	var by_a: Array = [
		_by_wall(Vector2(330, 100), Vector2(300, 0), Vector2(300, 400), 2),
		_by_wall(Vector2(330, 300), Vector2(300, 0), Vector2(300, 400), 3),
	]
	site["wear_b"] = building.add_wear(site["b_rect"], by_a, "B Wear")
	var clusters := _inner_clusters(site["c_rect"])
	clusters.append(_by_wall(Vector2(630, 200), Vector2(600, 0), Vector2(600, 400), 4))
	site["wear_c"] = building.add_wear(site["c_rect"], clusters, "C Wear")
	var by_d: Array = [_by_wall(Vector2(-30, 200), Vector2(0, 0), Vector2(0, 400), 5)]
	var other: BuildingWalls = site["other"]
	site["wear_d"] = other.add_wear(site["d_rect"], by_d, "D Wear")


## Each wall and floor of `site` has its own room's wear, each shared stretch's marks lie on its
## owner, and the floor marks follow the floor.
func _check_wear(t: TestContext, holder: Node2D, site: Dictionary) -> void:
	var a: Node2D = site["a"]
	var b: Node2D = site["b"]
	var c: Node2D = site["c"]
	var d: Node2D = site["d"]
	var wear_a: Node2D = site["wear_a"]
	var wear_b: Node2D = site["wear_b"]
	var wear_c: Node2D = site["wear_c"]
	t.expect_eq([wear_a.get_parent(), String(wear_a.name)], [holder, "A Wear"], "the wear node")
	t.check(a.wear == wear_a and site["a_floor"].wear == wear_a, "floor first: its wall and floor")
	t.check(b.wear == wear_b and site["b_floor"].wear == wear_b, "walls first: its wall and floor")
	t.check(c.wear == wear_c, "a room with no floor: its wall")
	t.check(d.wear == site["wear_d"] and site["yard"].wear == null, "a floor with no room has none")
	t.expect_eq(a.neighbour_wear, [wear_b], "marks on a shared stretch lie on its owner, once")
	t.expect_eq(b.neighbour_wear, [wear_c], "so do the next room's")
	t.expect_eq(c.neighbour_wear + d.neighbour_wear, [], "none lie on a wall that owns no stretch")
	t.expect_eq(
		[_wall_mark_width(wear_b), _wall_mark_width(site["wear_d"])],
		[THIN, THICK],
		"a wall mark is as wide as its building's walls are thick",
	)
	_expect_kinds(t, wear_a, TILE_ONLY, PLANK_ONLY, "a tiled floor")
	_expect_kinds(t, wear_c, PLANK_ONLY, TILE_ONLY, "no floor")
	t.check(holder.get_meta_list().is_empty(), "nothing is left on the parent")


## Six clusters spread over the middle of `rect`, by no wall.
func _inner_clusters(rect: Rect2) -> Array:
	var out: Array = []
	for i in 6:
		var offset := Vector2(80 + 140 * (i % 2), 80 + 120 * floorf(i / 2.0))
		out.append({ "pos": rect.position + offset, "wall": [], "seed": 10 + i })
	return out


## A cluster at `at` by the stretch of wall from `from` to `to`.
func _by_wall(at: Vector2, from: Vector2, to: Vector2, seed_value: int) -> Dictionary:
	return { "pos": at, "wall": [from, to], "seed": seed_value }


## How far across the wall `wear`'s first wall mark lies, its wall running along y.
func _wall_mark_width(wear: Node2D) -> float:
	var marks: Array = wear.get_node(^"WallWear").decals()
	return (marks[0][1] as Rect2).size.x


## `wear`'s floor marks have some of the kinds `wanted` and none of `unwanted`.
func _expect_kinds(
	t: TestContext,
	wear: Node2D,
	wanted: Array,
	unwanted: Array,
	what: String,
) -> void:
	var kinds: Array = wear.floor_marks().map(func(mark: Array) -> StringName: return mark[2])
	t.check(
		kinds.any(func(kind: StringName) -> bool: return wanted.has(kind))
		and not kinds.any(func(kind: StringName) -> bool: return unwanted.has(kind)),
		"%s takes its own floor marks (%s)" % [what, kinds],
	)


## The walls under `holder` that stand at `point` (its frame), in tree order.
func _walls_at(holder: Node2D, point: Vector2) -> Array:
	var out: Array = []
	for wall in holder.get_children():
		if not wall.has_method(&"segment_shapes"):
			continue
		var local: Vector2 = point - (wall as Node2D).position
		var shapes: Dictionary = wall.call(&"segment_shapes")
		var covers := func(outlines: Array) -> bool:
			return outlines.any(
				func(outline: PackedVector2Array) -> bool:
					return Geometry2D.is_point_in_polygon(local, outline),
			)
		if shapes.values().any(covers):
			out.append(wall)
	return out
