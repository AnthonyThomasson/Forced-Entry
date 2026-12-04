extends GameTest
## What an item keeps of its user may outlive the character (a round still in the air when its
## shooter is freed): the freed character's `item_user` takes the round's report with no error, and
## answers no body (interface 6, `ItemUser.body`: null once the user is freed).


func describe() -> Dictionary:
	return {
		"name": "A freed character's item user answers no body",
		"description": "After its character is freed, the item user takes a shot report without "
			+ "an error and its body is null.",
		"tags": ["item", "item user", "freed"],
		"timeout": 5.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 500))
	s.actor(&"shooter", &"puppet", Vector2(200, 250))
	s.actor(&"target", &"puppet", Vector2(600, 250))


func run(t: TestContext) -> void:
	var user: ItemUser = t.actor(&"shooter").item_user
	if not t.require(user.body() == t.actor(&"shooter"), "alive, its body is the character"):
		return
	t.actor(&"shooter").queue_free()
	if not t.require(
		await t.until(func(): return t.actor(&"shooter") == null, 1.0), "the character is freed"
	):
		return

	# The log gate fails the test on any error either call raises.
	user.report_shot(t.actor(&"target"), 10.0)
	var body: Variant = user.body()
	t.check(typeof(body) == TYPE_NIL, "the freed character's item user answers a null body")
