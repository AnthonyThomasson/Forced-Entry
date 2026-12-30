extends GameTest
## A hold's verdict on its slot (`Doorways.slot_reach`) carves the bodies at rest out of the map
## it reads, and each distinct set used to bake a map of its own, a district-size bake a hold asked
## for every frame (#194). Now a set of bodies within `EntryBodyMaps.TOLERANCE` of a kept
## one (a body swaying a pixel, one asked twice) is that map, and a body further than
## `Doorways.BODY_CORRIDOR` off the plain route is not carved at all (the route cannot meet it):
## the plain map answers when none is near. A set that differs for real is a map of its own. The
## kept sets are the doorways' own (they end with their match): another house's doorways on the
## same map hold none of them, and a key is never used again (the first's avoid map may still live
## under it).
## Premise: the plain route from the start to the slot runs through the living room's open floor.

const FROM := Vector2(-150, -250)
const TO := Vector2(-230, -170)
## A body on the plain route, and where it stands a pixel or two off it.
const BODY := Vector2(-190, -210)
const SWAY := Vector2(-188.5, -211.5)
## Well off the route (more than the corridor), and a body of the route moved well away from it.
const FAR := Vector2(-150, -250 + 150)
const MOVED := Vector2(-176, -214)


func describe() -> Dictionary:
	return {
		"name": "A hold's verdict shares its bodies' avoid map between asks that differ by a hair",
		"description": "slot_reach on one set of bodies, again with each a pixel off and one "
			+ "asked twice (the same map, no new bake), with a body far from the route added "
			+ "(the same), with none near (the plain map), and with one moved well off (a bake); "
			+ "then other doorways on the map (nothing kept, a key never used before).",
		"tags": ["ai", "entry", "navigation", "scripted"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.switch(&"worldgen.doors", false)
	s.house(1, "bungalow")
	s.von_down()


func run(t: TestContext) -> void:
	var map := NavWorld.map_of(t.world)
	await t.until(func() -> bool: return NavBuilder.ready(map), 20.0)
	if not t.require(
		NavWorld.on(map) != null, "premise: the map has a planning region to carve",
	):
		return
	var to := NavBuilder.snap(map, TO)
	var plain := NavBuilder.route(map, FROM, to)
	if not t.require(plain.size() >= 2, "premise: a plain route runs from the start to the slot"):
		return
	var doorways := Doorways.new(t.world)
	var starts := NavBuilder.avoid_starts
	var first := await _verdict(t, doorways, to, [BODY])
	t.check(first != -1, "premise: the verdict on one body at rest comes (%d)" % first)
	t.check(NavBuilder.avoid_starts == starts + 1, "premise: the first set baked one map")
	starts = NavBuilder.avoid_starts
	var swayed: int = doorways.slot_reach(FROM, to, [SWAY, BODY + Vector2(0.5, 0.0)])
	t.check(swayed == first, "a body a pixel or two off, asked twice, is as answered (%d)" % swayed)
	t.check(NavBuilder.avoid_starts == starts, "and bakes no map of its own")
	var far: int = doorways.slot_reach(FROM, to, [BODY, FAR])
	t.check(far == first, "a body far off the route changes nothing (%d)" % far)
	t.check(NavBuilder.avoid_starts == starts, "and bakes no map of its own either")
	t.check(
		doorways.slot_reach(FROM, to, [FAR]) != -1,
		"no body near the route: the plain map answers at once",
	)
	t.check(NavBuilder.avoid_starts == starts, "and nothing is baked for it")
	var moved: int = doorways.slot_reach(FROM, to, [MOVED])
	t.check(moved == -1, "a body well off its first place is a set of its own, baking (%d)" % moved)
	t.check(NavBuilder.avoid_starts == starts + 1, "one map more")
	_check_last_kept(t, doorways, to)
	_check_each_houses_own(t, doorways, to)


## The verdict `doorways` give on bodies `bodies`, asked every frame until its map is up.
func _verdict(
	t: TestContext, doorways: Doorways, to: Vector2, bodies: Array,
) -> int:
	var verdict := -1
	var waited := 0
	while verdict == -1 and waited < 240:
		verdict = doorways.slot_reach(FROM, to, bodies)
		if verdict == -1:
			await t.frames(1)
			waited += 1
	return verdict


## The set asked for last is the one kept longest (the first one, asked again).
func _check_last_kept(t: TestContext, doorways: Doorways, to: Vector2) -> void:
	var kept: Array = doorways.body_maps.kept()
	if not t.require(kept.size() >= 2, "premise: two sets or more are kept (%d)" % kept.size()):
		return
	var first_key := str(kept[0]["key"])
	doorways.slot_reach(FROM, to, [BODY])
	t.check(
		str(kept[-1]["key"]) == first_key,
		"the set asked for last is the one kept longest",
	)


## Other doorways on the same world (what the next match on this map builds) keep nothing of the
## first's sets, and key their next set as none before it was.
func _check_each_houses_own(t: TestContext, doorways: Doorways, to: Vector2) -> void:
	var used: Array = doorways.body_maps.kept().map(
		func(s: Dictionary) -> String: return s["key"],
	)
	var next := Doorways.new(t.world)
	t.expect_eq(next.body_maps.kept().size(), 0, "no set is kept past its doorways")
	next.slot_reach(FROM, to, [BODY])
	var kept: Array = next.body_maps.kept()
	t.check(
		kept.size() == 1 and not used.has(kept[0]["key"]),
		"the next set is keyed as none before it was",
	)
