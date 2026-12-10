extends RefCounted
## Shared helper for the tests that drive Main (`scenes/main.gd`, the composition root) through its
## public members only (not a test itself): Main run whole, as `main.tscn` gives it the children its
## `_ready` reads (`Player`, the player's character and controller, and the setup window,
## `SetupMenu`), without the Von launcher and the command server `main.tscn` would start. Added
## without the Engine `skip_setup` meta, it opens the setup window and builds nothing, as a fresh
## launch does; a test then reads the window (`SetupMenu.current_config()`) or starts a match of its
## own with `Main.start_match(spec)`.
##
## A match gets a world of its own (`viewport`: a `SubViewport` with its own `World2D`, so its own
## physics space and navigation maps, fresh as each match's are), under the test world, which frees
## it with everything else; `close` puts back the key bindings Main's settings applied, and the
## `StaticLedger` the listener it names (`Sound.focus`).

const MainScript := preload("res://scenes/main.gd")
const PlayerController := preload("res://scenes/character/player_controller.gd")
const LayoutBuilder := preload("res://scenes/testing/layout_builder.gd")
const SetupMenu := preload("res://scenes/ui/menus/setup_menu.gd")
const MatchHud := preload("res://scenes/ui/hud/match_hud.gd")
const LIVE_SETTINGS_PATH := "user://settings.json"
const PLAYER_SCENE := "res://scenes/character/character_base.tscn"


## A world of its own under the test world: a `SubViewport` with a fresh `World2D` and `World3D`.
static func viewport(t: TestContext) -> SubViewport:
	var out := SubViewport.new()
	out.name = "MainViewport"
	out.world_2d = World2D.new()
	# Its own 3D world too: the twin space (`TwinSpace`) is the viewport's 3D physics space, which a
	# shared one would mix with the test world's own bodies (a lob through them).
	out.own_world_3d = true
	out.disable_3d = true
	out.size = Vector2i(64, 64)
	out.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.world.add_child(out)
	return out


## Main whole under `parent`, its run's exports (`main.run`) set from `exports` first (Debug off
## unless they name `debug_overlays`), its `Player` standing at `player_at` (Main's anchor: the
## front entrance is built `run.entrance_distance` above it): it loads the settings
## (`Settings.path`, which the test world points at its scratch file) and opens the setup window,
## or, with the Engine `skip_setup` meta set while it enters the tree (a scripted restart), builds
## its match at once. With `hud` it also has the scene's `MatchHUD`, which decides a match and so
## starts an endless run's next one. Returned once its `_ready` has run.
static func open(
		parent: Node, exports: Dictionary = {}, player_at := Vector2.ZERO, hud := false,
) -> Node2D:
	# Main loads the settings in its `_ready`: on the live file it would read the developer's own
	# choices. The test world's settings sandbox points `Settings.path` at a scratch file; a test
	# that overrides it back to the live one is a mistake, loud here.
	if Settings.path == LIVE_SETTINGS_PATH:
		push_error(
			(
				"MainProbe.open: a test pinned the live settings path %s;"
				+ " leave Settings.path on the sandbox scratch file"
			) % LIVE_SETTINGS_PATH
		)
	var main: Node2D = MainScript.new()
	main.name = "Main"
	main.run.set("debug_overlays", false)
	for key in exports:
		main.run.set(key, exports[key])
	var player: Node2D = (load(PLAYER_SCENE) as PackedScene).instantiate()
	player.name = "Player"
	player.position = player_at
	var brain: Node = PlayerController.new()
	brain.name = "PlayerController"
	player.add_child(brain)
	main.add_child(player)
	var menu: CanvasLayer = SetupMenu.new()
	menu.name = "SetupMenu"
	main.add_child(menu)
	if hud:
		var match_hud: CanvasLayer = MatchHud.new()
		match_hud.name = "MatchHUD"
		main.add_child(match_hud)
	# Main names its human as the listener (`Sound.focus`): the ledger puts it back.
	StaticLedger.override(Sound, &"focus", null)
	parent.add_child(main)
	return main


## The setup window Main opened (its `SetupMenu` child), or null.
static func setup_menu(main: Node) -> Node:
	return main.get_node_or_null("SetupMenu") if is_instance_valid(main) else null


## A hand-laid house for a match spec's `house`, built under `parent` from the layout a `TestSetup`
## describes (`layout.world`, e.g. after `Maps.house(TestSetup.new(), false)`).
static func house(layout: TestSetup, parent: Node) -> Node2D:
	return LayoutBuilder.build(layout.world, parent)


## Free `node` (the viewport, or Main) and put back the key bindings Main's settings load applied.
static func close(t: TestContext, node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await t.frames(2)
	Keybinds.bindings.reset_all()
