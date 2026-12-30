extends GameTest
## Issue #346 rule 6, docs/vehicles.md V10: a nudge is no movement: a resting car shoved a hair
## stays listed, with no new version; one that crawls or is shoved along is moving, and is listed
## again 1 s after it stops.

const CAR_AT := Vector2(400, 300)


func describe() -> Dictionary:
	return {
		"name": "A nudged vehicle stays carved",
		"description": "Small shoves leave a stopped car listed; a slow crawl and a real shove "
			+ "take it off the list until it has stood a second.",
		"tags": ["navigation", "vehicle"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1600, 800))
	s.vehicle(&"car", &"car", CAR_AT)


func _listed(t: TestContext) -> bool:
	return not t.world.match_handle.nav.stopped_vehicles()["outlines"].is_empty()


func _version(t: TestContext) -> int:
	return t.world.match_handle.nav.stopped_vehicles()["version"]


func run(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	await t.seconds(0.5)
	if not t.require(_listed(t), "premise: the parked car is listed"):
		return
	await _nudged(t, car)
	await _crawling(t, car)
	await _shoved(t, car)


## Twelve hair's shoves, to and fro.
func _nudged(t: TestContext, car: Node2D) -> void:
	var version := _version(t)
	var unlisted := 0
	var moving := 0
	for k in 12:
		car.linear_velocity = Vector2(1.6 if k % 2 == 0 else -1.6, 0.0)
		moving += 1 if car.still_for() < 1.0 else 0
		unlisted += 0 if _listed(t) else 1
		for frame in 6:
			await t.frames(1)
			unlisted += 0 if _listed(t) else 1
	t.expect_eq(moving, 0, "nudged: reads of it as moving")
	t.expect_eq(unlisted, 0, "nudged: frames off the list")
	t.expect_eq(_version(t), version, "nudged: the version")


## A steady 6 px/s for three seconds, then left to stop.
func _crawling(t: TestContext, car: Node2D) -> void:
	var from := car.global_position
	var started := t.time
	var listed_late := 0
	while t.time < started + 3.0:
		car.linear_velocity = Vector2(6.0, 0.0)
		await t.frames(1)
		if t.time > started + 1.5 and _listed(t):
			listed_late += 1
	t.require(car.global_position.distance_to(from) > 8.0, "premise: it crawled")
	t.expect_eq(listed_late, 0, "crawling: frames listed")
	car.linear_velocity = Vector2.ZERO
	var stopped := t.time
	await t.seconds(0.6)
	t.check(not _listed(t), "crawling: not listed 0.6 s after it stops")
	t.check(await t.until(func() -> bool: return _listed(t), 2.0), "crawling: listed again")
	t.check(t.time - stopped > 0.9, "crawling: after about a second (%.2f)" % (t.time - stopped))


## One real shove.
func _shoved(t: TestContext, car: Node2D) -> void:
	car.linear_velocity = Vector2(40.0, 0.0)
	await t.frames(3)
	t.check(not _listed(t), "shoved: off the list at once")
	t.check(await t.until(func() -> bool: return _listed(t), 4.0), "shoved: listed again")
