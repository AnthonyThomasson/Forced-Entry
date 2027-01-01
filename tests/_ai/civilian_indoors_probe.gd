extends RefCounted
## Shared setup of the civilian walk-out tests (not a test itself): a district whose civilian,
## indoors, hides where it stands and is soon quiet again.
## `const Indoors := preload("res://tests/_ai/civilian_indoors_probe.gd")`.
## Re-pinned for #343: the roads between the house and block 8 are 340 px, not 200, so block 8
## and its places lie 140 px further east and south.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Block 8's tower; a spot in it by its east door, and one the open door seals off on the map.
const BLOCK := 8
const DOOR := Vector2(1724, 880)
const BY_DOOR := Vector2(1688, 865)
const SEALED := Vector2(1698, 950)
## The quiet spell here (s).
const QUIET := 1.0


## The district, with a flight that finds no spot and runs nowhere, and a short quiet spell.
static func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# BLOCK, DOOR, BY_DOOR and SEALED are places in the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.set_static(CivilianFlightTuning, &"search_radius", 0.0)
	s.set_static(CivilianFlightTuning, &"straight_run", 0.0)
	s.set_static(CivilianFlightTuning, &"quiet_time", QUIET)


## A shot heard beside `civ`.
static func shot_by(civ: Node2D) -> void:
	EventBus.post(&"shot", {
		"position": civ.global_position + Vector2(200, 0), "gun": &"pistol", "attacker": null,
		"power": 1.0,
	})


## Hold `civ` at `at`, frame by frame, until `done` answers true (`within` s at most).
static func pin(
	t: TestContext,
	civ: Node2D,
	at: Vector2,
	done: Callable,
	within: float,
) -> bool:
	return await t.until(
		func() -> bool:
			if done.call():
				return true
			civ.global_position = at
			return false,
		within,
	)
