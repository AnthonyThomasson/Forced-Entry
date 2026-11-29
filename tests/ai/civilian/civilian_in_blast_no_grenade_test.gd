extends GameTest
## CV15 / G17: no grenade is offered whose danger zone holds a civilian. An invader with a frag and
## a stun and a hostile hidden behind a desk is offered GRENADE; with a civilian 100 px from the
## hostile, behind it where the invader takes no note of it, both throws are tagged and GRENADE is
## dropped. Scripted Von.

const Hiding := preload("res://tests/_ai/hiding_piece.gd")
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
const Flank := preload("res://tests/_ai/flank_probe.gd")
const Spot := preload("res://tests/_ai/throw_spot_probe.gd")
const NPC_AT := Vector2(100, 250)
const HOSTILE_AT := Vector2(520, 250)
const DESK := Vector2(330, 250)
const CIVILIAN_IN_ZONE := Vector2(560, 340)
## Past both grenades' zones.
const CIVILIAN_PARKED := Vector2(1060, 450)


func describe() -> Dictionary:
	return {
		"name": "A grenade is not offered when it would hit a civilian",
		"description": "An invader with a hostile hidden behind a desk is offered GRENADE; with a "
			+ "civilian 100 px from the hostile it is not.",
		"tags": ["ai", "civilian", "grenade", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	Hiding.von_out(s)
	s.arena(Rect2(0, 0, 1100, 500))
	s.object(&"desk", Hiding.low_cover("desk"), DESK)
	Flank.rules(
		s,
		[{ "pick": "combat" }, { "pick": "engage" }, { "pick": "advance" }, { "pick": "retreat" }],
	)
	Flank.npc(s, &"n", NPC_AT, {}, { "look_at": HOSTILE_AT })
	GrenadeAi.hostile(s, &"h", HOSTILE_AT, NPC_AT)
	s.actor(&"passerby", &"civilian", CIVILIAN_PARKED)


func run(t: TestContext) -> void:
	var n := t.actor(&"n")
	Probe.arm(n, 1, 1)
	if not await Hiding.duck_after_seen(t, &"h", &"n"):
		return
	var brain := t.controller(&"n", &"current_act")
	if not t.require(await Flank.settle(t, brain), "the invader decides"):
		return
	if not t.require(
			GrenadeAi.offered(brain).has("grenade"),
			"premise: with nobody near GRENADE is offered (offered %s)"
				% str(GrenadeAi.offered(brain)),
	):
		return

	t.actor(&"passerby").global_position = CIVILIAN_IN_ZONE
	await Flank.settle(t, brain)
	t.check(
		not GrenadeAi.offered(brain).has("grenade"),
		"a civilian 100 px from the hostile: GRENADE is dropped (offered %s)"
			% str(GrenadeAi.offered(brain)),
	)
	var zones: Array = Spot.throws(brain)
	t.check(zones.size() == 2, "the frag and the stun are still weighed (%s)" % str(zones))
	for zone: Dictionary in zones:
		t.check(
			zone["tags"].get("civilian_in_blast", false),
			"each tagged civilian_in_blast (%s)" % str(zone["tags"]),
		)
	t.check(not t.happened(&"throw"), "and nothing was thrown")
