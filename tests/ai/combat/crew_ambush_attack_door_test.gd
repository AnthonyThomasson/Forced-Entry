extends GameTest
## The defenders' ambush rule (#128), the scenario: a defender crew of three in the bare Terrace
## house's living room, declared as a match declares its squads (`s.squads`: the first spawned
## leads), and an invader come in by the front door, a few steps along the hall. Every character
## starts facing east. The next member stands by the living room's west wall, the hall's doorway
## ahead of it to its right and the invader beyond it: it sees the invader on its first look, and
## its fight radios it (a COMBAT callout: the invader seen, or where its shots came from) within a
## fraction of a second. The leader stands by the north wall, the hall's doorway over two
## seconds' walk away and the kitchen's about a second and a half, so the order comes before its
## first search (Von's pick of another room, the hall or the kitchen) can take it out of the living
## room. The last spawned stands by the west wall, out of the line through the doorway. Once the
## radio places the invader, the leader orders the ambush of the doorway into its room the attack
## comes through, the hall's doorway into the living room (`door_150_360`), to itself and the next
## member; the last spawned, the rear guard, holds no order and follows. Each of the two holds the
## ambush at its post (`in_position`); only the spotter (the member whose COMBAT callout first
## placed the invader) may instead, in contact as it takes the order up, end it `done` at once
## (D18).
##
## Recorded Von, the whole pipeline. Required first (set-up findings otherwise): the radio places
## the invader, and the leader is still in the living room on the frame it orders. Premise: the
## defenders are unkillable (no death moves the lead), so the fight ends with the invader's.

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Order := preload("res://tests/_ai/order_probe.gd")
## The doorway into the living room the invader's attack from the hall comes through.
const HALL_DOOR := "door_150_360"
const CREW := [&"d1", &"d2", &"d3"]
const TOUGH := 1_000_000.0
## The leader's start: by the north wall, far from the hall's doorway.
const LEADER_AT := Vector2(280, 40)
## The next member's start: by the west wall, the hall's doorway ahead of it, within its view east.
const SPOTTER_AT := Vector2(40, 300)
## The invader's start: in the hall, on the line from the next member through the doorway.
const INVADER_AT := Vector2(260, 420)
## The last spawned's start: by the west wall, out of the line through the doorway.
const REAR_AT := Vector2(60, 150)


func describe() -> Dictionary:
	return {
		"name": "A defender crew ambushes the doorway an invader comes through",
		"description": "An invader comes in by the front door; once a defender sees it in the "
			+ "hall, the leader orders itself and the next member to ambush the hall's doorway "
			+ "into its room, the last spawned kept back as rear guard, following (#128).",
		"tags": ["ai", "combat", "leadership", "squad", "order", "ambush", "von"],
		"requires_von": true,
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s, false)
	# The premise: unkillable defenders, so no death moves the lead.
	s.actor(&"d1", &"defender", LEADER_AT, { "health:maximum": TOUGH })
	s.actor(&"d2", &"defender", SPOTTER_AT, { "health:maximum": TOUGH })
	s.actor(&"d3", &"defender", REAR_AT, { "health:maximum": TOUGH })
	s.actor(&"inv", &"invader", INVADER_AT)
	s.squads()


func run(t: TestContext) -> void:
	var squad: Node = t.world.squad(&"household")
	var d1 := t.actor(&"d1")
	if not t.require(
		squad != null and squad.leader() == d1,
		"premise: the crew's squad, led by d1",
	):
		return
	var at := await _first_ambush(t, d1)
	if at.is_empty():
		return
	var order: Dictionary = at["order"]
	t.expect_eq(String(order.get("opening", "")), HALL_DOOR, "of the hall's doorway")
	t.expect_eq(String(order.get("room", "")), "living_room", "from the leader's room")
	t.expect_eq(Order.names(order.get("to", [])), ["d1", "d2"], "to the leader and the next member")
	var d3 := t.actor(&"d3")
	t.check(
		Order.member_view(squad, d3).get("order", {}).is_empty() and squad.follows(d3),
		"d3, the last spawned of three, is the rear guard: no order, it follows",
	)
	var spotter: Node = at["spotter"]
	for id in [&"d1", &"d2"]:
		var m := t.actor(id)
		var ends: Array = ["in_position", "done"] if m == spotter else ["in_position"]
		var holds := func(): return not Order.steps(t, m, order, ends).is_empty()
		t.check(
			await t.until(holds, 25.0),
			"%s holds the ambush at its post%s (steps %s; the spotter %s)"
				% [
					id,
					", or ends it done in contact" if m == spotter else "",
					Order.steps(t, m, order, []),
					String(spotter.name) if spotter != null else "<none>",
				],
		)


## Wait for the crew's radio to place the invader and the first ambush order after it, keeping the
## room the leader `lead` stands in at the end of each physics frame, read back for the order's own
## `frame`: `{ order, room, spotter }` (`spotter` the member whose COMBAT callout first placed the
## invader), or {} when the test ended (a set-up finding: nobody placed it, no
## order, or the leader out of the living room on the order's frame).
func _first_ambush(t: TestContext, lead: Node2D) -> Dictionary:
	var crew: Array = CREW.map(func(id): return t.actor(id))
	var rooms := {}
	var sample := func(): rooms[GameClock.frame()] = _room_of(lead)
	var placed := func():
		sample.call()
		return not _sightings(t, crew).is_empty()
	if not t.require(
			await t.until(placed, 40.0),
			"the crew's radio places the invader (a COMBAT callout)",
	):
		return {}
	var ordered := func():
		sample.call()
		return not Order.ambushes(t).is_empty()
	if not t.require(await t.until(ordered, 3.0), "the leader orders an ambush"):
		return {}
	var order: Dictionary = Order.ambushes(t)[0]
	var room_then: String = rooms.get(order.get("frame", -1), "<no sample>")
	if not t.require(
			room_then == "living_room",
			"set-up: the leader was still in the living room on the order's frame (%s)"
				% room_then,
	):
		return {}
	return { "order": order, "room": room_then, "spotter": _sightings(t, crew)[0].get("speaker") }


## The COMBAT callouts of the crew `crew` that place a hostile.
func _sightings(t: TestContext, crew: Array) -> Array:
	return t.events_of(&"callout", func(c): return (
		crew.has(c.get("speaker"))
		and String(c.get("path", "")).begins_with("combat")
		# null, not INF: an INF default passes `is`, and `c["target_pos"]` then errors on a callout
		# without one
		and c.get("target_pos", null) is Vector2
		and (c["target_pos"] as Vector2).is_finite()
	))


## The key of the Terrace room `c` stands in ("" for none).
func _room_of(c: Node2D) -> String:
	var p := c.global_position
	if Maps.HOUSE_LIVING.has_point(p):
		return "living_room"
	if Maps.HOUSE_KITCHEN.has_point(p):
		return "kitchen"
	return "hall" if Maps.HOUSE_HALL.has_point(p) else ""
