extends GameTest
## #316: one `MatchCivilians.populate` call with a count and a civilian already standing. The new
## ones come back and are the handle's, the standing one is not; a new one keeps clear of it; and
## every one of them walks.

const SEED := 2
## The seed of the call under test.
const CROWD_SEED := 5
## Twice the match's spawn clearance (px): how far apart two characters start.
const APART := 40.0
## A civilian that has moved this far (px) from where it started walks.
const WALKED := 40.0


func describe() -> Dictionary:
	return {
		"name": "One populate call places new civilians round a standing one",
		"description": "A civilian stands where the seed would put the first new one: the new "
			+ "ones keep clear of it, and all of them walk.",
		"tags": ["setup", "match", "civilian", "spawn"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.actor(&"standing", &"civilian", Vector2(-400, -400))


func run(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	var standing := t.actor(&"standing")
	# Where the seed puts a lone new civilian, found by placing one and taking it out again.
	var probe := MatchCivilians.populate(handle, 1, CROWD_SEED)
	if not t.require(probe.size() == 1, "premise: the district has room for one"):
		return
	var spot: Vector2 = (probe[0] as Node2D).global_position
	(probe[0] as Node).free()
	handle.civilians.clear()
	standing.global_position = spot

	var added := MatchCivilians.populate(handle, 2, CROWD_SEED, [standing])
	if not t.require(added.size() == 2, "two new civilians (%d)" % added.size()):
		return
	t.check(handle.civilians == added, "the handle holds the new ones, not the standing one")
	for civ: Node2D in added:
		var gap := civ.global_position.distance_to(spot)
		t.check(gap >= APART, "%s starts clear of the standing one (%.0f px)" % [civ.name, gap])
	await _all_walk(t, added + [standing])


## Each of `civs` walks away from where it stands now.
func _all_walk(t: TestContext, civs: Array) -> void:
	var from: Array = civs.map(func(c: Node2D) -> Vector2: return c.global_position)
	var walked := {}
	var watch := func() -> bool:
		for i in civs.size():
			if (civs[i] as Node2D).global_position.distance_to(from[i]) > WALKED:
				walked[i] = true
		return walked.size() == civs.size()
	t.check(await t.until(watch, 20.0), "every one walks (%s of %d)" % [walked.keys(), civs.size()])
