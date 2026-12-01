extends GameTest
## G8: a fragment looks through what the blast shoved clear of its way (`Shot.passes`) only on the
## line it left on: punched through something, which scatters it onto another, it strikes such a
## piece like anything else.

const FROM := Vector2(60, 150)
const FIRST := Vector2(200, 150)
## Straight behind `FIRST`, near enough that no penetration's scatter takes the round past it.
const BEHIND := Vector2(300, 150)


func describe() -> Dictionary:
	return {
		"name": "A round looks through a piece only until it goes through another",
		"description": "A round told to look through the second of two wardrobes in line goes "
			+ "through the first and then strikes the second.",
		"tags": ["frag", "fragments", "penetration", "3d"],
		"timeout": 6.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 700, 300))
	s.switch(&"nav.rebake", false)
	s.object(&"first", "wardrobe", FIRST)
	s.object(&"behind", "wardrobe", BEHIND)


func run(t: TestContext) -> void:
	var first := t.object(&"first")
	var behind := t.object(&"behind")
	await t.frames(2)
	var shot := Shot.new()
	shot.passes = [behind]
	ProjectileSpawner.spawn(FROM, Vector2.RIGHT, t.world, shot)
	await t.seconds(1.0)
	if not t.require(
			not t.events_of(
				&"hit",
				func(d): return d.get("victim") == first and d.get("outcome") == &"penetrate",
			).is_empty(),
			"set-up: the round went through the first wardrobe",
	):
		return
	t.check(
		not t.events_of(&"hit", func(d): return d.get("victim") == behind).is_empty(),
		"and strikes the one behind it",
	)
