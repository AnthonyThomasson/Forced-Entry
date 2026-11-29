extends GameTest
## Interface 23: a match whose world is freed before it is built is no match. `MatchBuilder.build`
## returns null when the world goes while the stage waits for the navigation maps, and so does
## `Main.start_match`; `MatchBuilder.populate` of a staged handle whose world has gone returns null.
## Each match is built over a generated house in a world of its own (`MainProbe.viewport`).

const MainProbe := preload("res://tests/_main/main_probe.gd")
const SEED := 2
const PLAN := "garage_home"
## How long (sim s) a torn-down build is given to return.
const RETURNS_WITHIN := 8.0


func describe() -> Dictionary:
	return {
		"name": "A match torn down while it is built comes out as null",
		"description": "Freeing the world during the stage's wait makes MatchBuilder.build and "
			+ "Main.start_match return null; populating a handle whose world is gone does too.",
		"tags": ["setup", "match"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))
	s.own_picture()


func run(t: TestContext) -> void:
	await _check_build(t)
	await _check_populate(t)
	await _check_start_match(t)


## `build`, its world freed while the stage waits.
func _check_build(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var world := Node2D.new()
	viewport.add_child(world)
	var spec := MatchBuilder.spec({ "house": _house(viewport) })
	var box := {}
	var start := func(): box["built"] = await MatchBuilder.build(spec, world)
	start.call()
	if not t.require(not box.has("built"), "premise: build waits for the navigation maps"):
		return
	world.queue_free()
	await t.until(func(): return box.has("built"), RETURNS_WITHIN)
	t.check(box.has("built") and box["built"] == null, "build returns null")


## `populate`, the staged world freed between the two stages.
func _check_populate(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var world := Node2D.new()
	viewport.add_child(world)
	var spec := MatchBuilder.spec({ "house": _house(viewport) })
	var staged: MatchHandle = await MatchBuilder.stage(spec, world)
	if not t.require(staged != null, "premise: the world is staged"):
		return
	world.free()
	t.check(MatchBuilder.populate(staged, spec) == null, "populate returns null")


## `Main.start_match`, its `World` freed while the stage waits.
func _check_start_match(t: TestContext) -> void:
	var viewport := MainProbe.viewport(t)
	var main = MainProbe.open(viewport)
	var spec := MatchBuilder.spec({ "seed": SEED, "house": _house(viewport) })
	var box := {}
	var start := func(): box["built"] = await main.start_match(spec)
	start.call()
	var world: Node = main.get_node_or_null("World")
	if not t.require(world != null and not box.has("built"), "premise: the match is being built"):
		await MainProbe.close(t, viewport)
		return
	world.queue_free()
	await t.until(func(): return box.has("built"), RETURNS_WITHIN)
	t.check(box.has("built") and box["built"] == null, "start_match returns null")
	await MainProbe.close(t, viewport)


## A generated house standing in `viewport`.
func _house(viewport: SubViewport) -> Node2D:
	return WorldGen.generate(SEED, PLAN, Vector2(600, 800), viewport)
