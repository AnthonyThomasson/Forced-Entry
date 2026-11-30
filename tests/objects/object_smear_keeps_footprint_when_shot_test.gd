extends GameTest
## Being shot does not change what a piece smears blood with (#279): the smear's footprint is the
## piece's undented outline (`Deformation.base_ring`, on its catalogue rectangle) before any hit and
## after several.

## A round aimed this low (px) meets the wardrobe well under its top.
const LOW := 10.0
const SHOTS := 4
## The catalogue wardrobe's footprint (px).
const WARDROBE := Vector2(90, 45)


func describe() -> Dictionary:
	return {
		"name": "A shot piece keeps its smear footprint",
		"description": "A puppet shoots a wardrobe several times: the footprint its blood smear is "
			+ "laid across stays the wardrobe's whole rectangle.",
		"tags": ["blood", "smear", "deformation", "pistol"],
		"timeout": 12.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 700, 400))
	s.switch(&"nav.rebake", false)
	s.actor(&"shooter", &"puppet", Vector2(120, 200), { "start_slot": 3 })
	s.object(&"wardrobe", "wardrobe", Vector2(500, 200))


func run(t: TestContext) -> void:
	var wardrobe := t.object(&"wardrobe")
	var smear: BloodSmear = null
	for child in wardrobe.get_children():
		if child is BloodSmear:
			smear = child
	if not t.require(smear != null, "premise: the wardrobe has a BloodSmear"):
		return
	_check_whole(t, smear.footprint(), "unhit")

	var shooter := t.puppet(&"shooter")
	var struck := func(d: Dictionary) -> bool: return d["victim"] == wardrobe
	for i in SHOTS:
		shooter.aim_at(wardrobe.global_position, LOW)
		await t.seconds(0.5)
		shooter.shoot()
		await t.seconds(0.2)
	if not t.require(
			t.events_of(&"hit", struck).size() >= 2,
			"premise: rounds struck the wardrobe (%d)" % t.events_of(&"hit", struck).size(),
	):
		return
	await t.frames(2)
	if not t.require(not wardrobe.is_tipped(), "premise: the wardrobe still stands"):
		return
	_check_whole(t, smear.footprint(), "after the rounds")


## `footprint` is the base ring of the wardrobe's rectangle, reaching all of it, with no point
## caved in from its sides.
func _check_whole(t: TestContext, footprint: PackedVector2Array, when: String) -> void:
	t.check(
		footprint == Deformation.base_ring("rect", WARDROBE),
		"%s: the footprint is the base ring" % when,
	)
	if not t.require(not footprint.is_empty(), "%s: the smear has a footprint" % when):
		return
	var bounds := Rect2(footprint[0], Vector2.ZERO)
	var inside := 0
	var half := WARDROBE * 0.5
	for point in footprint:
		bounds = bounds.expand(point)
		if absf(absf(point.x) - half.x) > 0.01 and absf(absf(point.y) - half.y) > 0.01:
			inside += 1
	t.check(
		bounds.is_equal_approx(Rect2(-half, WARDROBE)),
		"%s: it spans the whole rectangle (%s)" % [when, bounds],
	)
	t.expect_eq(inside, 0, "%s: points off the rectangle's sides" % when)
