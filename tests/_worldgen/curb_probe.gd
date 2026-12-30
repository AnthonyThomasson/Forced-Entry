extends RefCounted
## Shared reads of the curbside parking tests (not a test itself):
## `const Curbs := preload("res://tests/_worldgen/curb_probe.gd")`. The numbers are the spec's own.

## A road with parking has driving lanes this wide together (px), each parked side adds a lane this
## wide, and a road without keeps this width: the same, two 170 px lanes (#343; was 300 and 200).
const DRIVING := 340.0
const LANE := 145.0
const PLAIN := 340.0
## A van's width and the least margin its lane has beside it (px): a driving lane is at least
## their sum.
const VAN := 125.0
const MARGIN := 20.0
## The sidewalk's depth, a crossing's reach (px).
const SIDEWALK := 80.0
const REACH := 58.0
## The options a road may draw.
const OPTIONS := ["none", "one", "both", "cut_in"]


## The tiles of `streets` (layout dicts or `DistrictReads` pieces) of `role`.
static func of_role(streets: Array, role: String) -> Array:
	return streets.filter(func(p: Dictionary) -> bool: return p["role"] == role)


## Whether the tile `a` (a parked side's) lies against the road tile `b` along its length: they
## touch across the road and share some of its length. Returns the unit vector from `b` toward `a`
## across the road, or Vector2.ZERO when they do not.
static func beside(a: Rect2, b: Rect2, along_x: bool) -> Vector2:
	var along_a := a.position.x if along_x else a.position.y
	var along_b := b.position.x if along_x else b.position.y
	var len_a := a.size.x if along_x else a.size.y
	var len_b := b.size.x if along_x else b.size.y
	if minf(along_a + len_a, along_b + len_b) - maxf(along_a, along_b) < 1.0:
		return Vector2.ZERO
	var up := Vector2.UP if along_x else Vector2.LEFT
	var at_a := a.position.y if along_x else a.position.x
	var end_a := a.end.y if along_x else a.end.x
	var at_b := b.position.y if along_x else b.position.x
	var end_b := b.end.y if along_x else b.end.x
	if absf(end_a - at_b) < 0.5:
		return up
	if absf(at_a - end_b) < 0.5:
		return -up
	return Vector2.ZERO


## The width of `rect` across a road along x (its height) or along y (its width).
static func across(rect: Rect2, along_x: bool) -> float:
	return rect.size.y if along_x else rect.size.x


## The width of a floor `size` px across a road along x or along y.
static func across_size(size: Vector2, along_x: bool) -> float:
	return size.y if along_x else size.x


## Whether two street floors of `streets` overlap by more than a rounding's area; the first pair
## that does, else [].
static func overlap(streets: Array) -> Array:
	for i in streets.size():
		var a: Rect2 = streets[i]["rect"]
		for j in range(i + 1, streets.size()):
			var cut := a.intersection(streets[j]["rect"])
			if cut.size.x > 0.5 and cut.size.y > 0.5:
				return [streets[i], streets[j]]
	return []


## The floors of `streets` holding `p`.
static func at(streets: Array, p: Vector2) -> Array:
	return streets.filter(func(s: Dictionary) -> bool: return (s["rect"] as Rect2).has_point(p))


## The curb bays of `district` (`DistrictReads.get_bays`), the lots' left out.
static func curb_bays(district: Node2D) -> Array:
	return DistrictReads.get_bays(district).filter(
		func(bay: Dictionary) -> bool: return bay["kind"] == "curb",
	)


## The side of its road the bay `bay` parks on, the way from the lane toward its kerb: a quarter
## turn clockwise from the way it faces (right-hand traffic).
static func kerb_of(bay: Dictionary) -> Vector2:
	var facing: Vector2 = bay["facing"]
	return Vector2(-facing.y, facing.x)


## Whether the side of the road the bay `bay` of `layout` lies on is a cut-in: its road drew one,
## or the side was parked for a loading zone alone (`forced`, `docs/parking.md`).
static func is_cut(layout: Dictionary, bay: Dictionary) -> bool:
	var pick := pick_of(layout, bay)
	return pick["option"] == "cut_in" or (pick.get("forced", []) as Array).has(kerb_of(bay))


## The road, as built, the bay `bay` of `layout` lies on (`{ option, sides, lead, forced }`: its
## `DistrictCurbs.choose` and the sides parked besides): `road` 0 to 3 are the roads along y, 4 to 7
## those along x.
static func pick_of(layout: Dictionary, bay: Dictionary) -> Dictionary:
	var road: int = bay["road"]
	return layout["curbs"]["down" if road >= 4 else "across"][road % 4]
