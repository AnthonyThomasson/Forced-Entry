extends GameTest
## CV15 / G17: a civilian in the line of fire does not make a target hidden, so it draws no grenade.
## An invader with a frag and a stun has a hostile in the open and a civilian on its line to it: the
## shot is held and no throw is weighed. Then an ally steps onto the line behind the civilian: that
## does hide the hostile, and GRENADE is offered (so nothing else forbade it). Scripted Von.

const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
const Flank := preload("res://tests/_ai/flank_probe.gd")
const Spot := preload("res://tests/_ai/throw_spot_probe.gd")
const NPC_AT := Vector2(60, 250)
## 520 px off: in throw range, with everyone on the line near the NPC outside a grenade's zone
## there.
const HOSTILE_AT := Vector2(580, 250)
const CIVILIAN_AT := Vector2(130, 250)
const ALLY_ON_LINE := Vector2(172, 250)
const ALLY_PARKED := Vector2(60, 450)


func describe() -> Dictionary:
	return {
		"name": "A civilian on the line draws no grenade",
		"description": "An invader with a hostile in the open and a civilian in its line of fire "
			+ "weighs no throw; with an ally in the line too it is offered GRENADE.",
		"tags": ["ai", "civilian", "grenade", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 500))
	Flank.rules(
		s,
		[{ "pick": "combat" }, { "pick": "engage" }, { "pick": "advance" }, { "pick": "retreat" }],
	)
	Flank.npc(s, &"n", NPC_AT, {}, { "look_at": HOSTILE_AT })
	GrenadeAi.hostile(s, &"h", HOSTILE_AT, NPC_AT)
	s.actor(&"passerby", &"civilian", CIVILIAN_AT)
	Flank.ally(s, &"ally", ALLY_PARKED, { "movement:aim_point": HOSTILE_AT })


func run(t: TestContext) -> void:
	var n := t.actor(&"n")
	Probe.arm(n, 1, 1)
	var brain := t.controller(&"n", &"current_act")
	if not t.require(await Flank.settle(t, brain), "the invader decides"):
		return
	var blocked := func() -> bool: return DecisionStub.requests.any(
		func(r: Dictionary) -> bool:
			return String(r["state"]).contains("A bystander is between you and h"),
	)
	if not t.require(await t.until(blocked, 5.0), "premise: the civilian blocks the line"):
		return
	await Flank.settle(t, brain)
	t.check(
		not GrenadeAi.offered(brain).has("grenade"),
		"only a civilian is in the way: no GRENADE (offered %s)" % str(GrenadeAi.offered(brain)),
	)
	t.check(Spot.throws(brain).is_empty(), "no throw is weighed (%s)" % str(Spot.throws(brain)))

	t.actor(&"ally").global_position = ALLY_ON_LINE
	await Flank.settle(t, brain)
	t.check(
		GrenadeAi.offered(brain).has("grenade"),
		"an ally in the line behind the civilian hides the hostile: GRENADE (offered %s)"
			% str(GrenadeAi.offered(brain)),
	)
	t.check(not t.happened(&"throw"), "and nothing was thrown")
