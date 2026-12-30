extends GameTest
## LD8 (`docs/leadership.md`): a defend spot is the house's, judged from a standing eye, so a
## defender that ducks at its post is given the same spot and stays on it. In the furnished Terrace
## house a defender ordered to defend the kitchen settles at its post; an intruder then steps into
## its sight in the hall outside the kitchen's doorway, without firing, so the defender ducks and
## decides again while ducked. For as long as it is on the order it is given the post it arrived at
## and stays there. (The fight it then takes up is Von's to move, not this test's.)
##
## Scripted Von (the first option offered; the order level asks nothing). Premises: neither can be
## killed, and the defender does duck at its post.

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Order := preload("res://tests/_ai/order_probe.gd")
const OrderBrain := preload("res://tests/_ai/order_brain_probe.gd")
## In the kitchen, clear of the island and off the hall doorway's axis.
const D_AT := Vector2(570, 290)
## Where the intruder waits, outside the house, and where it steps to: in the hall, just south of
## the kitchen–hall doorway, in sight of the post.
const AWAY := Vector2(1100, 700)
const IN_SIGHT := Vector2(703, 435)
## The longest (s) the order is watched once the intruder is in sight.
const WATCH := 1.5
## How far (px) from where it settled counts as having left its post.
const LEFT := 10.0
## How many frames on the order it must be seen ducked, time enough to decide again.
const DUCKED_FRAMES := 6


func describe() -> Dictionary:
	return {
		"name": "A defender that ducks at its post keeps it",
		"description": "Ordered to defend the kitchen, at its post and ducking at the sight of an "
			+ "intruder in the hall, the defender is given the same defend spot and stays (LD8).",
		"tags": ["ai", "combat", "leadership", "order", "defend", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s)
	s.von_script([])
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
		AWAY,
		{ "faction": &"invader", "health:maximum": 1_000_000.0 },
	)
	s.squads({ "human": &"lead" })


func run(t: TestContext) -> void:
	var d := t.actor(&"d")
	var b := OrderBrain.brain(t, &"d")
	var squad: Node = t.world.squad(&"household")
	Order.issue(squad, { "kind": Order.DEFEND, "to": [d], "room": "kitchen" })
	var holding := func(): return b.debug_status().contains("holding the room")
	if not t.require(await t.until(holding, 8.0), "the defender settles at its post"):
		return
	await t.seconds(1.0)
	var post: Vector2 = d.global_position
	var spot := str(OrderBrain.params(b).get("spot"))

	t.actor(&"intruder").global_position = IN_SIGHT
	var seen := await _watch_order(t, post)
	if not t.require(
			seen["ducked"] >= DUCKED_FRAMES,
			"on the order, it ducks at the sight (%d frames)" % seen["ducked"],
	):
		return
	var spots: Array = seen["spots"]
	t.check(spots == [spot], "ducked, it is given the same defend spot (%s, %s)" % [spot, spots])
	t.check(
		seen["farthest"] < LEFT,
		"and keeps to its post %s (it went %d px off it)" % [
			post.round(),
			roundi(seen["farthest"]),
		],
	)


## The defender watched for as long as it is on the order, up to `WATCH` s: `ducked` (frames seen
## crouched), `farthest` (px from `post`) and `spots` (the different defend spots it was given).
func _watch_order(t: TestContext, post: Vector2) -> Dictionary:
	var d := t.actor(&"d")
	var b := OrderBrain.brain(t, &"d")
	var seen := { "ducked": 0, "farthest": 0.0, "spots": [] }
	var end := t.time + WATCH
	while t.time < end and b.current_act().begins_with("order"):
		if d.posture.stance() == &"crouch":
			seen["ducked"] += 1
		seen["farthest"] = maxf(seen["farthest"], d.global_position.distance_to(post))
		var now := str(OrderBrain.params(b).get("spot"))
		if not seen["spots"].has(now):
			seen["spots"].append(now)
		await t.frames(1)
	return seen
