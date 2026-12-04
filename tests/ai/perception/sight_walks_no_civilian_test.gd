extends GameTest
## #296, the character list NPC sight walks (`world_roster.gd`): the civilians are left off it once,
## as the frame's list is gathered, for every perception. It is held to what a pass over the group
## `characters` finds under the world root less the civilians, in the group's order, and the
## civilians' side is read once in the frame however many perceptions look
## (`docs/civilians.md` CV15: no NPC takes note of one).

const Probe := preload("res://tests/_ai/cadence_probe.gd")
## Civilians standing ahead of the watchers, and the perceptions looking.
const CIVILIANS := 4
const WATCHERS := 3


func describe() -> Dictionary:
	return {
		"name": "NPC sight walks one character list with no civilian on it",
		"description": "Several perceptions look in one frame over a world with civilians in "
			+ "their cones: the list they walk is every other character of the world in order, "
			+ "no civilian is seen, and each civilian's side is read once for them all.",
		"tags": ["ai", "perception", "sight", "civilian"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 600, 400))
	s.switch(&"lighting.enabled", false)


func run(t: TestContext) -> void:
	var root := Node2D.new()
	t.world.add_child(root)
	var watchers: Array[Dictionary] = [Probe.watcher(root)]
	var civilians: Array[Node2D] = []
	for i in CIVILIANS:
		var civilian := Probe.SightBody.new()
		civilian.faction = &"civilian"
		root.add_child(civilian)
		civilian.position = Vector2(100.0 + 40.0 * i, 10.0)
		civilian.add_to_group(&"characters")
		civilians.append(civilian)
	for i in WATCHERS - 1:
		watchers.append(Probe.watcher(root))
	await t.frames(1)
	for civilian in civilians:
		civilian.faction_reads = 0
	for watcher in watchers:
		watcher["perception"].sight.see([])
	var reads := civilians.map(func(civilian: Node2D) -> int: return civilian.faction_reads)
	var once: Array = []
	once.resize(CIVILIANS)
	once.fill(1)
	t.expect_eq(reads, once, "each civilian's side is read once for every perception together")
	var plain := t.world.get_tree().get_nodes_in_group(&"characters").filter(
		func(body: Node) -> bool: return root.is_ancestor_of(body) and not body in civilians,
	)
	t.require(plain.size() > WATCHERS, "premise: others than civilians stand in the world")
	var first: Dictionary = watchers[0]
	t.expect_eq(
		first["perception"].sight._watched_characters(), plain,
		"the list walked is the world's characters less the civilians, in order",
	)
	t.check(
		first["perception"].sight.visible_now.has(first["others"]["ahead"].get_instance_id()),
		"what is no civilian is seen in the cone",
	)
	t.check(
		civilians.all(
			func(civilian: Node2D) -> bool:
				return not first["perception"].sight.visible_now.has(civilian.get_instance_id()),
		),
		"no civilian in the cone is seen",
	)
	for watcher in watchers:
		watcher["perception"].free()
	root.free()
