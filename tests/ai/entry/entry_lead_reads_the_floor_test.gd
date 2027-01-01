extends GameTest
## The entry's two readers of the avoid map's landing take the lead from the world's floor
## (`EntryApproach._lead`, from `NavWorld`): `_verdict_due` (is a reader of the verdict within the
## lead of reading it) and `slot_sealed` (a verdict read on a map not up pulls the walk's re-plan
## in by the lead). In a district with curbside parking on a big floor (seed 118: 33.2 million px
## squared, the avoid bake lands 41 frames after its start, 19 over the base count) the lead is the
## base 0.6 s plus those 19 frames at 60 a second; a lead held at the base 0.6 s (the reader beating
## the bake, #297) fails here. The body the entry reads is stubbed: the stack, the walk's crowd and
## the perception's verdict, the lead is what is asked.
##
## Re-pinned for #343: 41 frames and 19 over, were 38 and 16: seed 118's floor grew from 30.8
## million px squared with 340 px roads.

const Entry := preload("res://scenes/ai/behavior/entry.gd")
const SEED := 118
## The lead on a floor the count was measured on (docs/tactical-entry.md): the base 0.6 s.
const BASE_LEAD := 0.6
## The frames seed 118's avoid bake lands after its start with parking, and how many are over the
## base count of 22 (docs/tactical-entry.md, `rebake.md`: 22 x its floor over 18.2 million,
## 22 x 33.16 / 18.2 = 40.1, so 41).
const LANDS_AT := 41
const OVER := 19
## The most (s) the lead may differ from the spec's: 0.6 s plus the frames over the base count at
## 60 a second.
const TOLERANCE := 0.002


func describe() -> Dictionary:
	return {
		"name": "The entry's readers take their lead from the district's floor",
		"description": "On a big floor with parking the verdict's reader is due, and a verdict on "
			+ "a map not up pulls the re-plan in, by the base lead plus the frames the floor adds "
			+ "to the avoid bake's count.",
		"tags": ["ai", "entry", "navigation", "district", "parking"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"worldgen.curbs", true)
	# LANDS_AT is seed 118's floor with parking and without loading zones, which grow it.
	s.switch(&"worldgen.loading", false)
	s.switch(&"nav.rebake", false)
	s.actor(&"npc", &"puppet", Vector2.ZERO)


func run(t: TestContext) -> void:
	var map := NavWorld.map_of(t.world)
	if not t.require(
		NavWorld.avoid_frames(map) == LANDS_AT,
		"premise: seed 118's avoid bake lands %d frames in" % NavWorld.avoid_frames(map),
	):
		return
	t.expect_eq(
		NavWorld.avoid_frames_over(map), OVER,
		"NavWorld.avoid_frames_over is the frames the floor adds to the base count of 22",
	)
	t.expect_eq(NavWorld.avoid_frames_over(RID()), 0, "and 0 on a map with no nav")
	var lead := BASE_LEAD + OVER / 60.0
	var parts := Parts.new()
	t.world.add_child(parts)
	var entry := Entry.new()
	entry.world.character = t.actor(&"npc")
	entry.world.loco = parts
	entry.world.perception = parts
	_check_due(t, entry, parts, lead)
	_check_pulled(t, entry, parts, lead)
	parts.queue_free()


## The reader is due once the re-plan is within the floor's lead, not before.
func _check_due(t: TestContext, entry: Entry, parts: Parts, lead: float) -> void:
	parts.crowd.replan = lead - 0.01
	t.check(
		entry.approach._verdict_due(),
		"a re-plan %.3f s off is due on this floor" % parts.crowd.replan,
	)
	parts.crowd.replan = lead + 0.05
	t.check(not entry.approach._verdict_due(), "one %.3f s off is not due yet" % parts.crowd.replan)


## A verdict on a map not up pulls the re-plan in by the floor's lead.
func _check_pulled(t: TestContext, entry: Entry, parts: Parts, lead: float) -> void:
	parts.crowd.pulled = -1.0
	entry.approach.slot_sealed(entry, Vector2(100.0, 100.0))
	t.check(
		absf(parts.crowd.pulled - lead) <= TOLERANCE,
		"the re-plan is pulled in by %.3f s, the floor's lead is %.3f s" % [
			parts.crowd.pulled,
			lead,
		],
	)


## What `Entry` reads of the walk's crowd: held far from the slot, a body none.
class Crowd:
	extends RefCounted
	## The bodies at rest the walk knows of.
	var bodies: Array = []
	## How long (s) the walk has been held, and when it re-plans next (s).
	var held := 1.0
	var replan := 0.0
	## The lead (s) the walk's re-plan was last pulled in to, -1 when never.
	var pulled := -1.0

	## Where the hold is: far from any slot.
	func held_at() -> Vector2:
		return Vector2(1.0e6, 1.0e6)

	## How long the walk has been held.
	func held_time() -> float:
		return held

	## When the walk re-plans next.
	func replan_in() -> float:
		return replan

	## The walk's re-plan pulled in to within `within` s.
	func pull_replan(within: float) -> void:
		pulled = within


## What `Entry` reads of the body in a hold, the walk and the perception's verdict in one node:
## the way is sealed by the held body and the verdict on the slot is "not known yet" (-1).
class Parts:
	extends Node
	## The walk's crowd, and the node itself for the perception's `entry`.
	var crowd := Crowd.new()
	var entry: Node = self

	## The plain way is sealed by the held body.
	func seals(_p: Vector2) -> bool:
		return true

	## The verdict on a slot: -1, the map is not up.
	func slot_reach(_to: Vector2, _bodies: Array) -> int:
		return -1
