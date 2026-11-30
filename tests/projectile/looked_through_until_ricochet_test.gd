extends GameTest
## G8: a fragment looks through what the blast shoved clear of its way (`Shot.passes`) only on the
## line it left on: bounced onto another, it strikes such a piece like anything else.

const LEFT := Vector2(120, 38)
const RIGHT := Vector2(340, 42)
const FROM := Vector2(60, 60)
## Glancing enough to ricochet off the top wall, from `FROM` over `LEFT` and back down over `RIGHT`.
const HEADING_DEG := -20.0


func describe() -> Dictionary:
	return {
		"name": "A round no longer looks through a piece once it ricochets",
		"description": "A round told to look through two wardrobes passes the first, bounces off "
			+ "the wall and strikes the second.",
		"tags": ["frag", "fragments", "ricochet", "3d"],
		"timeout": 6.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 700, 300))
	s.switch(&"nav.rebake", false)
	s.object(&"left", "wardrobe", LEFT)
	s.object(&"right", "wardrobe", RIGHT)


func run(t: TestContext) -> void:
	var left := t.object(&"left")
	var right := t.object(&"right")
	await t.frames(2)
	var shot := Shot.new()
	shot.passes = [left, right]
	ProjectileSpawner.spawn(FROM, Vector2.from_angle(deg_to_rad(HEADING_DEG)), t.world, shot)
	await t.seconds(1.0)
	if not t.require(
			not t.events_of(&"hit", func(d): return d.get("outcome") == &"ricochet").is_empty(),
			"set-up: the round ricocheted off the wall",
	):
		return
	t.expect_eq(
		t.events_of(&"hit", func(d): return d.get("victim") == left).size(),
		0,
		"it passes the piece on the line it left on",
	)
	t.check(
		not t.events_of(&"hit", func(d): return d.get("victim") == right).is_empty(),
		"and strikes the one it meets after the bounce",
	)
