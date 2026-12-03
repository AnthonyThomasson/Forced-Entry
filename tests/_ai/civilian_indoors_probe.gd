extends RefCounted
## Shared setup of the civilian walk-out tests (not a test itself): a district whose civilian,
## indoors, hides where it stands and is soon quiet again.
## `const Indoors := preload("res://tests/_ai/civilian_indoors_probe.gd")`.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Block 8's tower; a spot in it by its east door, and one the open door seals off on the map.
const BLOCK := 8
const DOOR := Vector2(1584, 740)
const BY_DOOR := Vector2(1548, 725)
const SEALED := Vector2(1558, 810)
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
