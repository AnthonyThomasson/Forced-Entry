extends GameTest
## A recipe that strews a clutter key the catalogue does not have costs the district's pre-warm
## (`DistrictPrewarm`, #318) nothing but that key: every other kind of clutter is still asked for.

const UNKNOWN := "no_such_piece"


func describe() -> Dictionary:
	return {
		"name": "The pre-warm skips a clutter key the catalogue does not have",
		"description": "With a recipe strewing an unknown key, DistrictPrewarm asks for the same "
			+ "furniture art as without it.",
		"tags": ["worldgen", "art", "prewarm"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	var expected := DistrictPrewarm.furniture_requests()
	# A room type strewing the unknown key, listed first, so every real kind comes after it.
	var recipes := { "test_room": { "clutter": [[UNKNOWN, 1]] } }
	recipes.merge(ArrangementDefinitions._recipes)
	StaticLedger.override(ArrangementDefinitions, &"_recipes", recipes)
	if not t.require(
		ArrangementDefinitions.clutter_keys().has(UNKNOWN), "premise: a recipe strews the key"
	):
		return
	var requests := DistrictPrewarm.furniture_requests()
	t.check(
		requests == expected,
		"%d furniture requests with the unknown key, %d without" % [
			requests.size(),
			expected.size(),
		],
	)
