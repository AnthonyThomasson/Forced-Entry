extends GameTest
## G11 / G12, body by body: what one stun burst does to each. The flash's blind time is scaled by
## how squarely the victim faces it (x1 facing, x0.6 side-on, x0.25 back to it, linear between, by
## the cosine); point blank, the stun lands before the 5 HP are lost; a stun shoves nobody, tells no
## hit, and does nothing at all to a corpse (no stun, no damage, its ragdoll left asleep): the
## fallen are handed no blast.

const AT := Vector2(450, 450)
const RANGE := 200.0
## The way from the burst to each victim at RANGE, and how far (degrees) it faces away from the
## burst, with the share of the blindness that gives: 1, 1 - 0.4 * (1 - cos 45), 0.6,
## 0.6 - 0.35 * cos 45, 0.25.
const FACERS := {
	&"facing": [Vector2(0, -1), 0.0, 1.0],
	&"quarter": [Vector2(0.7071068, -0.7071068), 45.0, 0.882843],
	&"side": [Vector2(1, 0), 90.0, 0.6],
	&"turned": [Vector2(0.7071068, 0.7071068), 135.0, 0.352513],
	&"back": [Vector2(0, 1), 180.0, 0.25],
}
## At RANGE the flash gives 5 s * (400 - 200) / (400 - 100), the bang 6 s * (1 - 200 / 350).
const BLIND_AT_RANGE := 3.333333
const DEAF_AT_RANGE := 2.571429
const NEAR_AT := AT + Vector2(-20, 0)
const CORPSE_AT := AT + Vector2(-90, 0)
const POINT_BLANK_DAMAGE := 5.0
const TALLY_AT := AT + Vector2(-150, 0)

## The near victim's health as its stun was told (-1 before).
var _health_at_stun := -1.0


func describe() -> Dictionary:
	return {
		"name": "A stun burst on each body",
		"description": "Victims at five facings, one point blank and a corpse: the facing share, "
			+ "the order of stun and damage, no shove, no hit, the corpse untouched.",
		"tags": ["grenade", "stun", "flash", "bang"],
		"timeout": 16.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 900))
	s.switch(&"nav.rebake", false)
	for who: StringName in FACERS:
		s.actor(who, &"puppet", AT + (FACERS[who][0] as Vector2) * RANGE)
	s.actor(&"near", &"puppet", NEAR_AT)
	s.actor(&"corpse", &"puppet", CORPSE_AT)


func run(t: TestContext) -> void:
	var corpse := t.actor(&"corpse")
	corpse.health.take_damage(1000.0)
	if not t.require(
			await t.until(func(): return corpse.anatomy.ragdoll.is_settled(), 8.0),
			"the corpse lies still",
	):
		return
	await _turn(t)
	var near := t.actor(&"near")
	var listen := func(topic: StringName, data: Dictionary) -> void:
		if topic == &"stun" and data.get("character") == near:
			_health_at_stun = near.health.current
	EventBus.posted.connect(listen)
	t.events.clear()
	var standing := _tally(t, false)
	var fallen := _tally(t, true)
	Explosion.stun(AT, t.world, null, GrenadeConfig.blast_spec(&"stun"))
	EventBus.posted.disconnect(listen)
	var handed := [standing.blasts, fallen.blasts]
	standing.free()
	fallen.free()
	if not t.require(handed[0] == 1, "premise: a body standing there is handed the blast"):
		return
	t.check(handed[1] == 0, "a fallen one is handed none (%d)" % handed[1])

	for who: StringName in FACERS:
		_check_facer(t, who)
	t.check(
		_health_at_stun == near.health.maximum,
		"point blank, the stun lands before the damage (health %.1f at the stun)" % _health_at_stun,
	)
	t.expect_near(
		near.health.maximum - near.health.current,
		POINT_BLANK_DAMAGE,
		0.01,
		"and then the 5 HP are lost",
	)
	t.check(near.movement.momentum() == Vector2.ZERO, "with no shove")
	t.check(t.events_of(&"hit").is_empty(), "a stun tells no hit")
	t.check(_stuns(t, corpse).is_empty(), "a corpse is not stunned")
	t.check(corpse.health.current == 0.0, "nor hurt")
	t.check(corpse.anatomy.ragdoll.is_settled(), "and its ragdoll sleeps on")


## Turn each victim at RANGE its angle away from the burst.
func _turn(t: TestContext) -> void:
	for who: StringName in FACERS:
		var c := t.actor(who)
		var toward: Vector2 = (AT - c.global_position).normalized()
		var away := toward.rotated(deg_to_rad(FACERS[who][1]))
		t.puppet(who).aim_at(c.global_position + away * 100.0)
	await t.seconds(0.4)


## The victim `who` at RANGE is stunned once, for its facing's share of the blindness, and stands
## where it was.
func _check_facer(t: TestContext, who: StringName) -> void:
	var stuns := _stuns(t, t.actor(who))
	if not t.check(stuns.size() == 1, "the %s victim is stunned once" % who):
		return
	t.expect_near(
		float(stuns[0]["blind"]),
		BLIND_AT_RANGE * float(FACERS[who][2]),
		0.01,
		"the %s victim's blind seconds" % who,
	)
	t.expect_near(float(stuns[0]["deaf"]), DEAF_AT_RANGE, 0.01, "its deaf seconds (%s)" % who)
	t.check(
		t.actor(who).movement.momentum() == Vector2.ZERO,
		"a stun does not shove the %s victim" % who,
	)


## A bare body at `TALLY_AT` in the group `characters`, down or not as `dead` says, which only
## counts the blasts it is handed; the caller frees it before a frame passes.
func _tally(t: TestContext, dead: bool) -> _Tally:
	var body := _Tally.new()
	body.is_dead = dead
	body.position = TALLY_AT
	body.add_to_group(&"characters")
	t.world.add_child(body)
	return body


## The `stun` events of `c`.
func _stuns(t: TestContext, c: Node) -> Array:
	return t.events_of(&"stun", func(d: Dictionary) -> bool: return d.get("character") == c)


## What a stun finds in the group `characters`: it counts the blasts it is handed.
class _Tally:
	extends Node2D
	var is_dead := false
	var blasts := 0
	func take_blast(_hit: BlastHit) -> void:
		blasts += 1
