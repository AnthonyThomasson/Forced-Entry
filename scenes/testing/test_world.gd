extends Node2D
## Testing domain: one test's live world, built from a TestSetup through the published interfaces
## only (WorldGen, the Objects factories, NavBuilder, the character scenes + controller contract) —
## the same way main.gd composes a match. Freed between tests; `restore()` undoes the static-var
## overrides, which outlive the scene.

const ArenaBuilder = preload("res://scenes/testing/arena_builder.gd")
const LayoutBuilder = preload("res://scenes/testing/layout_builder.gd")
const TestSwitches = preload("res://scenes/testing/test_switches.gd")
const ScriptedController = preload("res://scenes/testing/scripted_controller.gd")
const PlayerController = preload("res://scenes/character/player_controller.gd")
const OVERLAY_REGISTRY := preload("res://scenes/ui/overlays/overlay_registry.gd")
const ACTOR_SCENES := {
	&"puppet": "res://scenes/character/character_base.tscn",
	&"player": "res://scenes/character/character_base.tscn",
	&"defender": "res://scenes/ai/npc_defender.tscn",
	&"invader": "res://scenes/ai/npc_invader.tscn",
	&"civilian": "res://scenes/ai/civilian/civilian.tscn",
}
## Where the scratch settings file lives (`settings_scratch`).
const SETTINGS_SCRATCH := "user://test_scratch/settings_%d.json"

## The house or arena root and its rooms; in a district world, the centre tower's.
var house: Node2D
## The district root (`TestSetup.district`), or null for any other world.
var district: Node2D
var rooms: Array = []
## Its doorways (`WorldGen.get_openings`), injected into every NPC beside `rooms`.
var openings: Array = []
## The match `TestSetup.declared_match` declared, populated over this world
## (`MatchBuilder.populate`'s handle); {} when none.
var match_handle: Dictionary = {}
## The squads `TestSetup.squads` declared, by faction (`MatchBuilder.build_squads`), and the human
## leader's stack radio (`MatchBuilder.bind_player`), or null; or the declared match's own.
var squads: Dictionary = {}
var player_stack: Node = null
## The placed actors, objects and vehicles by id.
var actors: Dictionary = {}
var objects: Dictionary = {}
var vehicles: Dictionary = {}
## Original values of overridden statics: `[script, prop, value]`.
var _saved_statics: Array = []
## The overlay toggles (`show_<x>` -> on), given to every actor as it spawns and changed by
## `set_overlay`.
var _overlay_flags: Dictionary = {}
## Which NPCs the per-NPC overlays show on (`OverlayRegistry.SCOPES`); every NPC at first.
var _overlay_scope := OVERLAY_REGISTRY.SCOPE_ALL
## The navmesh-holes overlay (the "Navigation holes" toggle), kept in step with re-bakes by the
## updater.
var _nav_debug: Node2D = null
## The squad-leaders overlay (the "Squad leaders" toggle), built with the squads a setup declares
## (`TestSetup.squads` or `TestSetup.declared_match`); null in a world that declares none.
var _leader_overlay: Node2D = null


## The world's twin space (`TwinSpace`, interface 29), which the stage built as a match's is.
func twin_space() -> TwinSpace:
	return get_node_or_null(^"Twins") as TwinSpace


## Build everything `setup` declares. Statics and switches are applied before anything spawns, so
## spawning already sees them. The world stage (nav map, its overlay and re-baker, the dusk
## lighting, then the wait for the navigation maps) is Main's own, `MatchBuilder.stage`, over the
## house, layout or arena built here with its objects in place, so the bake carves them; it steps
## two physics frames (the walls' twins go live on a step) and waits until both maps answer with
## this world's navmesh before any actor enters: an NPC thinking on its first tick would otherwise
## see through the walls and plan on an empty map.
func build(setup: TestSetup) -> void:
	for switch_name in setup.switches:
		if not TestSwitches.has(switch_name):
			push_error("TestWorld: unknown switch '%s'" % switch_name)
	_apply_statics(setup)
	AllocationPadding.fill()
	var world := setup.resolved_world()
	_overlay_flags = {}
	for flag in OVERLAY_REGISTRY.defaults():
		_overlay_flags[flag] = setup.overlays.has(flag)
	var spec := _build_spec(setup, world)
	var staged: Dictionary = await MatchBuilder.stage(spec, self)
	_nav_debug = staged["nav_debug"]
	if staged.has("district"):
		_read_district(staged)
	for v in setup.vehicles:
		var vehicle := _spawn_vehicle(v)
		if vehicle != null:
			vehicles[v["id"]] = vehicle
	if not vehicles.is_empty():
		# A new body joins the physics server's broadphase only at its next step: wait for it, so
		# the vehicles are solid (and found by space queries) before an actor is placed or the
		# test's first query runs.
		await get_tree().physics_frame
	for a in setup.actors:
		actors[a["id"]] = _spawn_actor(a, setup.switches)
	_bind_civilians(int(world.get("seed", 0)))
	if setup.match_spec is Dictionary:
		_populate_match(setup, staged, spec)
	elif setup.squads_spec is Dictionary:
		_build_squads(setup)
	_apply_world_switches(setup.switches)
	_watch_view(setup)


## Hand the civilian actors the walking ground of the district, else of the house, as a match's
## are (once: a district's is read off the whole of it), their paces and choices drawn from
## `walk_seed`.
func _bind_civilians(walk_seed: int) -> void:
	var civilians := actors.values().filter(
		func(actor: Node) -> bool:
			return actor != null and actor.get("faction") == MatchBuilder.CIVILIAN_FACTION,
	)
	if not civilians.is_empty():
		MatchBuilder.bind_civilians(civilians, district if district != null else house, walk_seed)


## The view of what one character sees (`PlayerView`, the Vision domain) when the `vision.enabled`
## switch is on: of the actor `TestSetup.view` names, else of the `player` actor; none when a
## declared match has built one for its human already.
func _watch_view(setup: TestSetup) -> void:
	if match_handle.get("view") != null:
		return
	var who: Node = actors.get(setup.view_actor)
	if setup.view_actor == &"":
		for a in setup.actors:
			if who == null and a["kind"] == &"player":
				who = actors.get(a["id"])
	if setup.view_actor != &"" and not who is Node2D:
		push_error("TestWorld: the view's actor '%s' is no actor" % setup.view_actor)
	if who is Node2D:
		PlayerView.watch(self, who)


## The objects `setup` places, under the house/arena root (like furnished pieces) so the nav bake
## carves them.
func _spawn_objects(setup: TestSetup) -> void:
	for o in setup.objects:
		var opts: Dictionary = o["opts"].duplicate()
		opts["name"] = String(o["id"])
		if opts.has("on"):
			var base: Node2D = objects[opts["on"]]
			objects[o["id"]] = ObjectFactory.spawn_on(
				o["definition"], base, o["position"], house, opts
			)
			continue
		objects[o["id"]] = ObjectFactory.spawn(
			o["definition"],
			house.to_local(o["position"]),
			house,
			opts,
		)


## The match `setup` declares (`TestSetup.declared_match`), populated as Main's over the `staged`
## world (`MatchBuilder.populate`, its overrides over the world's `spec`; a human named by its test
## actor is that node), with its squads, stack radio and leaders overlay kept; an error when `setup`
## declares its own squads too.
func _populate_match(setup: TestSetup, staged: Dictionary, spec: Dictionary) -> void:
	var overrides: Dictionary = (setup.match_spec as Dictionary).merged(spec)
	var human: Variant = overrides.get("human")
	if human is Dictionary and (human as Dictionary).has("actor"):
		# The human a test actor: the match joins that node to its side.
		human = (human as Dictionary).duplicate()
		human["node"] = actors.get(human["actor"])
		human.erase("actor")
		overrides["human"] = human
	match_handle = MatchBuilder.populate(staged, MatchBuilder.spec(overrides))
	squads = match_handle["squads"]
	player_stack = match_handle["player_stack"]
	_leader_overlay = match_handle["leader_overlay"]
	if setup.squads_spec is Dictionary:
		push_error("TestWorld: a setup declares its squads or a match, not both")


## The squads `setup` declares (`TestSetup.squads`): one per faction over its actors, in
## declaration order, built and bound as a match's are (`MatchBuilder.squads_over`: the human
## leader first handed its stack radio, the squads keeping claims the setup's `claim_ttl` when it
## names one, and the squad-leaders overlay over them, shown as the setup's overlays say).
func _build_squads(setup: TestSetup) -> void:
	var members: Array = []
	for a in setup.actors:
		if is_instance_valid(actors.get(a["id"])):
			members.append(actors[a["id"]])
	var human := {}
	var human_id: Variant = (setup.squads_spec as Dictionary).get("human")
	if human_id != null:
		var node: Node = actors.get(StringName(human_id))
		if node == null:
			push_error("TestWorld: squads' human '%s' is no actor" % human_id)
		else:
			human = { "node": node, "lead": true }
	var spec := SquadsSpec.new()
	spec.members = members
	spec.openings = openings
	spec.rooms = rooms
	spec.human = human
	spec.claim_ttl = float(
		(setup.squads_spec as Dictionary).get("claim_ttl", MatchBuilder.CLAIM_TTL_OF_NPCS),
	)
	var built := MatchBuilder.squads_over(
		self,
		spec,
		bool(_overlay_flags.get(OVERLAY_REGISTRY.LEADERS, false)),
	)
	squads = built["squads"]
	player_stack = built["player_stack"]
	_leader_overlay = built["leader_overlay"]


## Undo every static override (call after freeing the world, or before rebuilding), and release an
## injected pointer (`Pointer.inject`) so no test leaks one into the next.
func restore() -> void:
	AllocationPadding.release()
	Pointer.release()
	FadedTwins.clear()
	_remove_settings_scratch()
	for i in range(_saved_statics.size() - 1, -1, -1):
		var s: Array = _saved_statics[i]
		(s[0] as Script).set(s[1], s[2])
	_saved_statics.clear()


## The current per-NPC overlay flags (for the in-game toggle bar).
func overlay_flags() -> Dictionary:
	return _overlay_flags.duplicate()


## Turn one debug overlay on/off, as the in-game toggle bar does, by the match's one rule
## (`MatchBuilder.set_overlay`) on this world: the navmesh holes on its holes overlay, the squad
## leaders on its leaders overlay (a world that declares no squads has none, so the toggle does
## nothing there) and any other on every NPC, its actors' and a declared match's. The performance
## panel belongs to the runner.
func set_overlay(flag: String, on: bool) -> void:
	_overlay_flags[flag] = on
	MatchBuilder.set_overlay(_overlay_handle(), flag, on)


## Show the per-NPC overlays on the NPCs of `scope` only (`defenders`, `invaders` or `all`, the
## runner bar's "Show on" row), re-applying every toggle at once by the match's one rule
## (`MatchBuilder.set_overlay_scope`); a later `set_overlay` honours it.
func set_overlay_scope(scope: String) -> void:
	_overlay_scope = scope
	MatchBuilder.set_overlay_scope(_overlay_handle(), _overlay_flags, scope)


## The handle `MatchBuilder` routes an overlay through: the world's nav and leader overlays, its
## actors and a declared match's NPCs, and the scope they are shown on.
func _overlay_handle() -> Dictionary:
	return {
		"nav_debug": _nav_debug,
		"leader_overlay": _leader_overlay,
		"combatants": actors.values() + (match_handle.get("combatants", []) as Array),
		"overlay_scope": _overlay_scope,
	}


## The squad of `faction` the setup declared (`TestSetup.squads`, or the declared match's own), or
## null when it has none.
func squad(faction: StringName) -> Node:
	var s: Variant = squads.get(faction)
	return s if is_instance_valid(s) else null


## Apply the runner's defaults (no test reads the live settings file: `Settings.path` is a scratch
## file), then the switch rows' static knobs, then the explicit `set_static` overrides, so a test
## that pins its own path wins (restore runs in reverse).
func _apply_statics(setup: TestSetup) -> void:
	DirAccess.make_dir_recursive_absolute(settings_scratch().get_base_dir())
	_remove_settings_scratch()  # a killed run's file, its process id reused
	_set_static(Settings, &"path", settings_scratch())
	var switches := TestSwitches.with_defaults(setup.switches)
	for switch_name in switches:
		var on: bool = switches[switch_name]
		for knob in TestSwitches.row(switch_name).get("static", []):
			if knob.size() < 3:
				_set_static(knob[0], knob[1], on)
			elif not on:
				_set_static(knob[0], knob[1], knob[2])
	for s in setup.statics:
		_set_static(s[0], s[1], s[2])


## The settings file every test reads and writes instead of the live `user://settings.json` (one per
## runner process, so shards do not meet), deleted when the test's statics are restored.
static func settings_scratch() -> String:
	return SETTINGS_SCRATCH % OS.get_process_id()


## Delete the scratch settings file a test's `Settings.save` may have written.
func _remove_settings_scratch() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_scratch()))


## Set a static var, remembering its value for `restore()`. A name the script has no static var
## by is an error (it fails the test), never a silent no-op: a renamed or moved tunable must not
## leave a test passing on the default.
func _set_static(script: Script, prop: StringName, value: Variant) -> void:
	if not prop in script:
		push_error(
			"TestWorld: %s has no static var '%s'" % [script.resource_path.get_file(), prop]
		)
		return
	_saved_statics.append([script, prop, script.get(prop)])
	script.set(prop, value)


## Build what the world stage stands on and return the match spec it is staged from. A house,
## layout or arena is built here (its objects placed, so the bake carves them) and named by the
## spec's `house`; a district is left to
## `MatchBuilder.stage`, which generates it from the spec's `seed`, `plan` and `entrance` (and takes
## no placed objects: it bakes as it is staged).
func _build_spec(setup: TestSetup, world: Dictionary) -> Dictionary:
	var spec := {
		"seed": int(world.get("seed", 0)),
		"wait_nav": true,
		"overlays": _overlay_flags.duplicate(),
		# No civilians unless the test's declared match names a count.
		"civilians": 0,
	}
	if world["kind"] == "district":
		spec["plan"] = String(world.get("plan", ""))
		spec["entrance"] = world.get("entrance", Vector2.ZERO)
		if not setup.objects.is_empty():
			push_error("TestWorld: a district world takes no placed objects")
		return spec
	_build_world(world)
	_spawn_objects(setup)
	spec["house"] = house
	return spec


## The district `MatchBuilder.stage` built (`staged`, its handle) and the rooms and doorways of its
## house, which every injected NPC and test read.
func _read_district(staged: Dictionary) -> void:
	district = staged["district"]
	house = staged["house"]
	rooms = staged["rooms"]
	openings = staged["openings"]


## Build the generated house, the hand-laid layout or the arena, and read its rooms. (A district is
## built by `MatchBuilder.stage`, with the match's nav map.)
func _build_world(world: Dictionary) -> void:
	if world["kind"] == "house":
		house = WorldGen.generate(
			int(world["seed"]),
			String(world.get("plan", "")),
			world.get("entrance", Vector2.ZERO),
			self,
		)
	elif world["kind"] == "layout":
		house = LayoutBuilder.build(world, self)
		# the doors its doorways declared, found by their node names like the placed objects
		for door in house.get_children():
			if door.is_in_group(&"doors"):
				objects[StringName(door.name)] = door
	else:
		house = ArenaBuilder.build(world, self)
	rooms = WorldGen.get_rooms(house)
	openings = WorldGen.get_openings(house)


## Instance vehicle `v` (`TestSetup.vehicle`) from `res://scenes/vehicle/<kind>.tscn`, set its
## props, then add it to the world, already in place. A kind with no scene is left out (null)
## without an error, so a test written before the vehicle exists fails on its own `require`.
func _spawn_vehicle(v: Dictionary) -> Node:
	var path := "res://scenes/vehicle/%s.tscn" % v["kind"]
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var vehicle := scene.instantiate()
	vehicle.name = String(v["id"])
	var props: Dictionary = v["props"]
	for prop in props:
		vehicle.set(prop, props[prop])
	# Placed before it joins the tree, like an actor: a body added at the origin and moved
	# afterwards shoves what is there.
	if vehicle is Node2D:
		vehicle.position = to_local(v["position"])
		vehicle.rotation = v["rotation"]
	add_child(vehicle)
	return vehicle


## Instance actor `a`, inject its controller and props/switches/overlays, then add it to the world.
func _spawn_actor(a: Dictionary, switches: Dictionary) -> Node:
	var kind: StringName = a["kind"]
	var path: String = ACTOR_SCENES.get(kind, String(kind))
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("TestWorld: actor '%s' has unknown kind/scene '%s'" % [a["id"], kind])
		return null
	var character := scene.instantiate()
	character.name = String(a["id"])
	_add_controller(character, kind)
	# A `component:prop` key sets that prop of the character's component (`movement:speed`).
	var props: Dictionary = a["props"]
	for prop in props:
		character.set_indexed(NodePath(String(prop)), props[prop])
	_apply_actor_switches(character, switches)
	_apply_child_props(character, a)
	# through the scope's gate, like every toggle: an actor spawned once a scope is set follows it
	MatchBuilder.set_overlay_scope({ "combatants": [character] }, _overlay_flags, _overlay_scope)
	# The AI learns the house's rooms, its doorways and, for an invader, the front entrance by
	# Main's own rule, before it joins the tree.
	MatchBuilder.bind_npc(
		character,
		rooms,
		openings,
		MatchBuilder.entry_point_for(character.get("faction"), openings),
	)
	# Positioned before it joins the tree: a body added at the origin and moved afterwards launches
	# whatever stands there (the same trap `match_spawner.gd` avoids).
	character.position = to_local(a["position"])
	add_child(character)
	return character


## The controller a `puppet` (the scripted one) or a `player` (the human one) actor of `kind` is
## driven by, added under `character`; other kinds bring their own.
func _add_controller(character: Node, kind: StringName) -> void:
	if kind == &"puppet":
		var puppet: Node = ScriptedController.new()
		puppet.name = "ScriptedController"
		character.add_child(puppet)
	elif kind == &"player":
		var human: Node = PlayerController.new()
		human.name = "PlayerController"
		character.add_child(human)


## Apply the switch rows that target an actor (`character` itself, a child of it or its
## controller), each prop set to the switch's value.
func _apply_actor_switches(character: Node, switches: Dictionary) -> void:
	for switch_name in switches:
		var row: Dictionary = TestSwitches.row(switch_name).get("actor", {})
		if row.is_empty():
			continue
		var target: Node
		if row.get("controller", false):
			target = TestContext.controller_of(character)
		else:
			target = character if row["child"] == "" else character.get_node_or_null(row["child"])
		if target != null:
			for prop in row["props"]:
				target.set_indexed(NodePath(String(prop)), switches[switch_name])


## Set the props actor `a` names on children of `character` (`TestSetup.set_props`), each a plain
## name or an indexed path (`tuning:entry:ready_timeout`, set with `set_indexed`).
func _apply_child_props(character: Node, a: Dictionary) -> void:
	var children: Dictionary = a["children"]
	for child_path in children:
		var child := character.get_node_or_null(child_path)
		if child == null:
			push_error("TestWorld: actor '%s' has no child '%s'" % [a["id"], child_path])
			continue
		for prop in children[child_path]:
			child.set_indexed(NodePath(String(prop)), children[child_path][prop])


## Apply the switch rows that target a node of the built world.
func _apply_world_switches(switches: Dictionary) -> void:
	for switch_name in switches:
		var row: Dictionary = TestSwitches.row(switch_name).get("world", {})
		if row.is_empty():
			continue
		var node := get_node_or_null(row["node"])
		if node != null:
			for prop in row["props"]:
				node.set(prop, switches[switch_name])
