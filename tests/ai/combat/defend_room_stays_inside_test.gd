extends GameTest
## LD8 (`docs/leadership.md`): a member ordered to defend a room fights from inside it. In a fight
## Von still picks the tactic, but only among options inside that room (engage spots, retreat spots,
## flank sides and advance points outside it are dropped), and `fight.hold_ground` /
## `Combat.peek_cover` keep it in the room against a contact outside. The whole pipeline runs with
## recorded Von answers, in the furnished Terrace house: a defender ordered to defend the
## kitchen is shot at by an intruder standing in the hall just outside the kitchen's doorway, the
## fight a defender would otherwise take into the hall (advance, flank). It fights, and never leaves
## the kitchen. (An unordered defender may go out to it: that is the contrast, not asserted, since
## "may" is Von's call.)
##
## Recording note (#194, a live trace of both versions): the first ask moved from
## "holding the room, for 2s" to "on the way to its post, for 0s". The defender reaches its post
## at 2.55 s (frame 153), where the intruder comes into sight: claim 2 (hostile belief changed).
## The intruder shoots at frame 156 (t 2.617): claim 3 (attacked), the first that asks Von. At
## a pool of 4 claim 2 was still building when claim 3 replaced it, so the order leaf was never
## entered again and claim 3 asked at frame 159 with the defender holding. At a pool of 6 claim 2
## landed at frame 155 (without asking Von) and entered the order leaf again, so `arrived` fell and
## its time restarted; claim 3 asked at frame 158 in that state. From ask 2 the fight diverges (the
## same fight, one decision earlier); the defender still holds the room: it takes combat decisions
## and never leaves the kitchen in the 25 s, as both recordings assert.
##
## Premises: the defender and the intruder cannot be killed (the fight lasts the whole window); the
## intruder is an invader puppet that fires at the defender once a second (the scripted world
## event); the order is given through the squad, as Main wires the leader's command menu to it.

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Order := preload("res://tests/_ai/order_probe.gd")
const OrderBrain := preload("res://tests/_ai/order_brain_probe.gd")
## In the kitchen, clear of the island and off the hall doorway's axis.
const D_AT := Vector2(570, 290)
## The intruder: in the hall, just south of the kitchen–hall doorway, where its line to the
## defender's post (the kitchen's north-east corner (632, 30), seeing all three doorways with the
## counter's low top on its line to the door: the post a ducked body hides at by the 3D line,
## `docs/cover-and-stance.md` A4) runs through the doorway rather than into the wall beside it. The
## post stands 22 px off the counter on the 4 px navmesh rim (the old rim stood 2 px further and
## the counter did not hide it, so its post was the room's middle, (571, 210)).
const INTRUDER_AT := Vector2(703, 435)
## How long (s) the fight is watched.
const WATCH := 25.0


func describe() -> Dictionary:
	return {
		"name": "A defender ordered to hold a room fights from inside it",
		"description": "Ordered to defend the kitchen and shot at from the hall, the defender "
			+ "fights (a combat decision) and never leaves the kitchen in 25 s (LD8).",
		"tags": ["ai", "combat", "leadership", "order", "defend", "von"],
		"requires_von": true,
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s)
	s.actor(&"d", &"defender", D_AT, { "health:maximum": 1_000_000.0 })
	s.actor(
		&"lead",
		&"puppet",
		Vector2(80, 430),
		{ "faction": &"household", "health:maximum": 1_000_000.0 },
	)
	s.actor(
		&"intruder",
		&"puppet",
		INTRUDER_AT,
		{
			"faction": &"invader",
			"start_slot": 3,
			"health:maximum": 1_000_000.0,
			"movement:aim_point": Vector2(700, 0),
		},
	)
	s.squads({ "human": &"lead" })


func run(t: TestContext) -> void:
	var d := t.actor(&"d")
	var b := OrderBrain.brain(t, &"d")
	var squad: Node = t.world.squad(&"household")
	Order.issue(squad, { "kind": Order.DEFEND, "to": [d], "room": "kitchen" })
	if not t.require(
			await t.until(func(): return OrderBrain.on_order(b), 5.0),
			"the defender takes the order (act %s)" % b.current_act(),
	):
		return
	await t.seconds(2.0)

	var intruder := t.puppet(&"intruder")
	var fought := false
	var outside: Array = []
	var end := t.time + WATCH
	var next_shot := t.time
	while t.time < end:
		if not Maps.HOUSE_KITCHEN.has_point(d.global_position) and outside.size() < 5:
			outside.append("%.1f s at %s (act %s)"
					% [t.time, str(d.global_position.round()), b.current_act()])
		fought = fought or String(b.current_act()).begins_with("combat")
		if t.time >= next_shot:
			intruder.aim_at(d)
			if t.time >= next_shot + 0.4:
				intruder.shoot()
				next_shot = t.time + 1.0
		t.trace("d_y", d.global_position.y)
		await t.frames(1)
	if not t.require(
			fought,
			"shot at, the defender fights (it never took a combat decision; act %s)"
				% b.current_act(),
	):
		return
	t.check(
		outside.is_empty(),
		"the ordered defender never left the kitchen (%s)" % "; ".join(outside),
	)
