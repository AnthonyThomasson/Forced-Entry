extends GameTest
## The street floors of a built district that meet share their side exactly: a point on the line
## between two of them lies on one, never in a hairline between them (their rects are 32-bit, and
## adding a size to a position, before and after the district is moved to its entrance, rounds).
## Read through `DistrictReads.get_district_street`.

const District := preload("res://tests/_worldgen/district_probe.gd")
const BUILT := [2, 3, 16]
## Two sides closer than this (px) are meant to be one.
const NEAR := 0.01


func describe() -> Dictionary:
	return {
		"name": "Street floors that meet leave no hairline between them",
		"description": "In built districts, every two street floors whose sides come within a "
			+ "hundredth of a px along a shared stretch have the very same side.",
		"tags": ["worldgen", "district", "street"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	for district_seed: int in BUILT:
		var district := WorldGen.generate_district(district_seed, "", District.ENTRANCE, t.world)
		_check_seams(t, district_seed, DistrictReads.get_district_street(district))
		district.queue_free()
		await t.frames(2)


## Each floor of `streets` that another begins at, along x or y, ends exactly there.
func _check_seams(t: TestContext, district_seed: int, streets: Array) -> void:
	var met := 0
	var apart: Array = []
	for a: Dictionary in streets:
		var first: Rect2 = a["rect"]
		for b: Dictionary in streets:
			var second: Rect2 = b["rect"]
			for axis in 2:
				var other := 1 - axis
				var shared := minf(first.end[other], second.end[other]) - maxf(
					first.position[other], second.position[other],
				)
				if shared < 1.0 or absf(first.end[axis] - second.position[axis]) > NEAR:
					continue
				met += 1
				if first.end[axis] != second.position[axis]:
					apart.append([first, second])
	t.require(met > 200, "premise: seed %d: %d floors meet" % [district_seed, met])
	t.check(apart.is_empty(), "seed %d: %d of %d meeting sides are apart, the first: %s" % [
		district_seed, apart.size(), met, apart.slice(0, 1),
	])
