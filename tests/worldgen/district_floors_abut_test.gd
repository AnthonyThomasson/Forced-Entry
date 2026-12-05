extends GameTest
## The street floors of a built district that meet leave no hairline: a point on the line between
## two of them lies on one (their rects are 32-bit, and adding a size to a position, before and
## after the district is moved to its entrance, rounds). One ends where the next begins, or no
## more than a 32-bit step past it. Read through `DistrictReads.get_district_street`.

const District := preload("res://tests/_worldgen/district_probe.gd")
## `[seed, entrance]` of the districts built: some well clear of the world origin, and some laid
## across it, where a floor's far side is a number finer than its size.
const BUILT := [
	[2, District.ENTRANCE],
	[3, District.ENTRANCE],
	[16, District.ENTRANCE],
	[1, Vector2(1460, 2726)],
	[13, Vector2(1712, -1524)],
	[61, Vector2(2073, 1187)],
]
## Two sides closer than this (px) are meant to be one.
const NEAR := 0.01
## The most a floor may reach past the one that begins at its side (px): over a 32-bit step of any
## coordinate of a district.
const OVER := 0.001


func describe() -> Dictionary:
	return {
		"name": "Street floors that meet leave no hairline between them",
		"description": "In built districts, of every two street floors whose sides come within a "
			+ "hundredth of a px along a shared stretch, the first reaches the second.",
		"tags": ["worldgen", "district", "street"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


func run(t: TestContext) -> void:
	for built: Array in BUILT:
		var district := WorldGen.generate_district(built[0], "", built[1], t.world)
		_check_seams(t, built[0], DistrictReads.get_district_street(district))
		district.queue_free()
		await t.frames(2)


## Each floor of `streets` that another begins at, along x or y, ends there or a step past it.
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
				var past := first.end[axis] - second.position[axis]
				if past < 0.0 or past > OVER:
					apart.append([first, second])
	t.require(met > 200, "premise: seed %d: %d floors meet" % [district_seed, met])
	t.check(apart.is_empty(), "seed %d: %d of %d meeting sides are apart, the first: %s" % [
		district_seed, apart.size(), met, apart.slice(0, 1),
	])
