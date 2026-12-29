extends RefCounted
## AI BEHAVIOUR sub-domain — TACTICAL ENTRY's state, a data leaf the entry builds once and holds as
## `state`: its phase, the doorway and room, its slot and side, its mode (solo, bang, a pass-by),
## what the NPC saw this tick, the doorway's geometry and its clocks. The entry and its parts write
## it; `Behavior` reads it, what the entry is doing through `doing()`. It decides nothing itself,
## and holds nothing back.

## What the entry is doing (`doing()`), one value per `phase`.
enum Doing {
	NONE,
	APPROACHING,
	STACKED,
	PIE,
	BANGING,
	CROSSING,
	CORNER,
	CLEARING,
	COVERING,
	REAR,
	DONE,
}

const DoorwayGeometry := preload("res://scenes/ai/perception/doorway_geometry.gd")
const StackMember := preload("res://scenes/ai/perception/stack/stack_member.gd")
const PHASE_DOING := {
	"": Doing.NONE, "approach": Doing.APPROACHING, "stack": Doing.STACKED, "pie": Doing.PIE,
	"bang": Doing.BANGING, "cross": Doing.CROSSING, "corner": Doing.CORNER,
	"clear": Doing.CLEARING, "cover": Doing.COVERING, "rear": Doing.REAR, "done": Doing.DONE,
}
## How each reads in the status line (`progress()`, which Von's snapshot carries); one with no words
## of its own (idle, over: an entry still pending) reads as the approach.
const ENTRY_PROGRESS := {
	Doing.APPROACHING: "heading for the door", Doing.STACKED: "stacked at the door",
	Doing.PIE: "slicing the pie", Doing.BANGING: "throwing a stun in", Doing.CROSSING: "going in",
	Doing.CORNER: "taking a corner", Doing.CLEARING: "clearing the room",
	Doing.COVERING: "covering the doors on", Doing.REAR: "holding the door",
}

## approach / stack / pie / bang / cross / corner / clear / cover / rear / done ("" = idle). Only
## `Entry.end` makes it done.
var phase := ""
## The doorway's id (`HouseRooms.opening_id`).
var opening := ""
## The key of the room behind it.
var into := ""
## This NPC's own claim in the doorway's stack (stack_member.gd): its `slot` (its place in the order
## the stack claimed the doorway, 1 = the point), the `side` of the door its slot stands on (1 / -1
## along its wall: the team's, or its own in a split stack, E19), the side it asks for, its claim's
## frame and spot, its move-up, its place in its side's file and its `point`.
var member: StackMember = StackMember.new()
## Nobody else claims the doorway: no barrier, and the pie is sliced from both sides.
var solo := true
## A bang entry (G18): a stun is thrown into the room before anyone crosses. Radioed with every
## claim; the stack is in bang mode only if all of it is.
var bang := false
## A pass-by (E15): the doorway is only secured, from one side of its pie, never crossed or radioed.
var secure := false
## A secure entry got to the end of its pie.
var secured := false
## Set (`Entry.hold_claim_back`) while the way of an ordered entry is read before its claim (D4):
## `take_calls` gives nothing yet.
var held_back := false
## A threat holds the entrant's eyes this tick (handed to `Entry.step`, from the watch stage): a
## gaze step that cannot settle because the entrant is looking at a hostile counts as settled, so
## the entry carries on instead of waiting at the pie for a gaze the hostile will not let go of.
var gaze_held := false
## A hostile stands in view this tick (handed to `Entry.step`: seen now, or a moment ago with a
## clear line to where it stood): nobody crosses (E14). The entry holds where it is, outside, and
## the watch stage fires; it goes in once the hostile is gone.
var hostile_in_view := false
## The doorway's geometry (agent_entry.gd `geometry`), null with no entry.
var geo: DoorwayGeometry
## Seconds into the phase.
var clock := 0.0
## Seconds since `begin()`.
var time := 0.0


## What the entry is doing.
func doing() -> Doing:
	return PHASE_DOING[phase]


## Whether an entry is under way: begun and not over.
func running() -> bool:
	return doing() != Doing.NONE and doing() != Doing.DONE


## Where the entry stands, in words.
func progress() -> String:
	return ENTRY_PROGRESS.get(doing(), ENTRY_PROGRESS[Doing.APPROACHING])
