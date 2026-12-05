extends GameTest
## G7, body by body: what one frag blast does to each kind of body, and in what order. The living
## are struck and then knocked back; one the strike kills is struck, dies and is thrown as a corpse
## by the same burst's shove; a corpse takes no strike at all (no `&"hit"`) but is woken and thrown;
## a chair and a car are struck and shoved. Every shove is capped at the body's mass times the
## blast's top speed. The fragments are off, so only the blast acts.

const AT := Vector2(600, 450)
const LIVE_AT := AT + Vector2(0, -80)
const KILLED_AT := AT + Vector2(-80, 0)
const CORPSE_AT := AT + Vector2(80, 0)
const CHAIR_AT := AT + Vector2(0, 90)
const CAR_AT := AT + Vector2(150, 150)
## The frag's blast (G7): the full damage inside the kill radius, and the top speed of its shove.
const DAMAGE := 60.0
const TOP_SPEED := 700.0
## A shove no body's mass cap lets through whole, and one every cap does (`apply_impulse` units).
const HUGE := 1_000_000.0
const SMALL := 100.0
## Frames a thrown ragdoll is followed, and how far (px) out the shove must have taken it by then
## (a body that only falls moves under half of this).
const THROWN_FRAMES := 8
const THROWN := 40.0


func describe() -> Dictionary:
	return {
		"name": "A frag blast strikes and shoves each kind of body",
		"description": "One blast (no fragments) among a living body, one it kills, a corpse, a "
			+ "chair and a car: strikes, shoves, the mass cap and the corpse's silent throw.",
		"tags": ["grenade", "frag", "blast", "knockback", "ragdoll"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 900))
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.debris", false)
	s.actor(&"live", &"puppet", LIVE_AT, { "health:maximum": 1000.0 })
	s.actor(&"killed", &"puppet", KILLED_AT)
	s.actor(&"corpse", &"puppet", CORPSE_AT)
	s.object(&"chair", "chair", CHAIR_AT)
	s.vehicle(&"car", &"car", CAR_AT)


func run(t: TestContext) -> void:
	var corpse := t.actor(&"corpse")
	corpse.health.take_damage(1000.0)
	if not t.require(
			await t.until(func(): return corpse.anatomy.ragdoll.is_settled(), 8.0),
			"the corpse lies still",
	):
		return
	var live := t.actor(&"live")
	var killed := t.actor(&"killed")
	var chair := t.object(&"chair")
	var car := t.vehicle(&"car")
	t.check(
		Hittable.is_down(corpse) and not Hittable.is_down(live)
			and not Hittable.is_down(chair) and not Hittable.is_down(car),
		"only the corpse is down",
	)
	var corpse_before: Vector2 = corpse.health.blood_origin()
	var chair_before: Vector2 = chair.global_position

	var spec := GrenadeConfig.blast_spec(&"frag")
	spec.fragments.count = 0
	spec.blast.impulse = HUGE
	t.events.clear()
	Explosion.frag(AT, t.world, null, spec)

	_check_living(t, live)
	_check_killed(t, killed)
	_check_corpse(t, corpse)
	_check_car(t, car)
	var chair_speed: float = TwinSpace.leader_of(chair).call(&"plan_velocity").length()
	t.check(
		chair_speed > TOP_SPEED * 0.5 and chair_speed <= TOP_SPEED + 1.0,
		"the chair leaves at the blast's top speed at most (%.0f px/s)" % chair_speed,
	)
	_check_struck(t, chair, "chair")

	await t.frames(THROWN_FRAMES)
	_check_thrown(t, "corpse", corpse_before, corpse.health.blood_origin())
	_check_thrown(t, "body the blast killed", KILLED_AT, killed.health.blood_origin())
	await t.seconds(2.0)
	t.check(
		(chair.global_position - chair_before).dot((chair_before - AT).normalized()) > THROWN,
		"the chair was thrown away from the burst (%s to %s)" % [
			chair_before,
			chair.global_position,
		],
	)
	_check_small_shove(t, live, spec)


## The living body is struck for the full blast and knocked back at the top speed, away.
func _check_living(t: TestContext, live: Node) -> void:
	_check_struck(t, live, "living body")
	t.expect_near(
		live.health.maximum - live.health.current, DAMAGE, 0.01, "it loses the full blast"
	)
	var knocked: Vector2 = live.movement.momentum()
	t.expect_near(knocked.length(), TOP_SPEED, 0.5, "it is knocked back at the blast's top speed")
	t.check(
		knocked.normalized().dot((LIVE_AT - AT).normalized()) > 0.999,
		"away from the burst (%s)" % knocked,
	)


## The body the strike kills dies of it before the hit is told, and is not left its knockback.
func _check_killed(t: TestContext, killed: Node) -> void:
	t.check(killed.health.is_dead, "the strike kills the body of 50 HP")
	_check_struck(t, killed, "killed body")
	var order: Array = []
	for e: Dictionary in t.events:
		if e["topic"] == &"death" and e["data"].get("character") == killed:
			order.append(&"death")
		elif e["topic"] == &"hit" and e["data"].get("victim") == killed:
			order.append(&"hit")
	t.check(
		order == [&"death", &"hit"],
		"it dies of the strike, then the hit is told (%s)" % [order],
	)
	t.check(
		killed.movement.momentum() == Vector2.ZERO,
		"the shove goes to its ragdoll, not to its walk (%s)" % killed.movement.momentum(),
	)


## A corpse takes no strike: nothing is told and nothing hurts, but its ragdoll wakes.
func _check_corpse(t: TestContext, corpse: Node) -> void:
	t.check(_hits(t, corpse).is_empty(), "a corpse takes no hit")
	t.check(corpse.health.current == 0.0, "its health stays where it was")
	t.check(not corpse.anatomy.ragdoll.is_settled(), "but the shove wakes its ragdoll")


## The car is struck on its metal (one dent) and leaves at the top speed at most.
func _check_car(t: TestContext, car: Node) -> void:
	_check_struck(t, car, "car")
	var hits := _hits(t, car)
	if not hits.is_empty():
		t.check(hits[0].get("material") == "metal", "the car's hit is on metal (%s)" % hits[0])
	t.check(car.hit_marks().size() == 1, "the car is dented once (%d)" % car.hit_marks().size())
	var speed: float = car.speed()
	t.check(
		speed > 10.0 and speed <= TOP_SPEED + 1.0,
		"the car is shoved, no faster than the top speed (%.0f px/s)" % speed,
	)


## A shove under the cap is given whole: the living body gains the impulse over its mass.
func _check_small_shove(t: TestContext, live: Node, spec: BlastSpec) -> void:
	spec.blast.impulse = SMALL
	spec.blast.damage = 0.0
	live.global_position = LIVE_AT
	var before: Vector2 = live.movement.momentum()
	t.events.clear()
	Explosion.frag(AT, t.world, null, spec)
	t.expect_near(
		(live.movement.momentum() - before).length(),
		SMALL / live.get_mass(),
		0.1,
		"a shove under the cap is given whole",
	)
	t.check(_hits(t, live).is_empty(), "a blast of no damage tells no hit")


## One `&"hit"` of outcome `blast` struck `body`.
func _check_struck(t: TestContext, body: Node, who: String) -> void:
	var hits := _hits(t, body)
	t.check(
		hits.size() == 1 and hits[0].get("outcome") == &"blast",
		"the %s takes one blast hit (%d)" % [who, hits.size()],
	)


## `who` went at least THROWN px further out from the burst.
func _check_thrown(t: TestContext, who: String, before: Vector2, after: Vector2) -> void:
	var out := (after - before).dot((before - AT).normalized())
	t.check(out >= THROWN, "the %s is thrown away from the burst (%.0f px)" % [who, out])


## The `hit` events whose victim is `body`.
func _hits(t: TestContext, body: Node) -> Array:
	return t.events_of(&"hit", func(d: Dictionary) -> bool: return d.get("victim") == body)
