extends Node
## General domain, development-only: a small TCP server that lets an external tool (the agent /
## MCP, driven from `tools/gcmd.py`) control the running game with text commands. It never exists
## in an exported build — `_ready()` returns unless running from the editor binary — and stays off
## unless a listen port is set, so it is opt-in like the decision-server launcher.
## `GODOT_CMD_PORT=off` keeps it off whatever port is set: the headless checks that never drive it
## run with it, so they never take a port another run holds.
##
## Commands are line-delimited over 127.0.0.1. Each line is either a curated verb (see `help`) or,
## if it matches no verb, a GDScript `Expression` evaluated against this node. Movement and actions
## are driven by injecting real input (`Input.action_press`/`release`), the exact path a human's
## keyboard/mouse uses, so any controller that reads `Keybinds` obeys them with no coupling here.
## It is the one file that presses `Keybinds` actions instead of reading them: it needs the action
## names to inject input.

## Port to listen on; 0 falls back to the `GODOT_CMD_PORT` environment variable, then the
## `application/debug/command_port` project setting, and 0 there too means the server never starts
## (as does `GODOT_CMD_PORT=off`, whatever this or the setting says).
@export var port: int = 0

## The listening socket; null when the server is off.
var _server: TCPServer
## Connected clients, each `{ peer: StreamPeerTCP, buf: String }` (buffered until a full line).
var _clients: Array = []
## Actions tapped this frame, released at the start of the next so they read as "just pressed" once.
var _release_next_frame: Array = []
## Move direction word -> Keybinds action, so movement verbs never hard-code action strings.
var _move_actions: Dictionary = {}
## Item slot 1-9 -> Keybinds action, indexed by slot minus one.
var _item_actions: Array = []
## When this server (hence the scene) started, so the `match` verb can report elapsed match time.
var _match_start_ms: int = Time.get_ticks_msec()


## Start listening only from an editor run and only when a port is configured; otherwise stay off.
func _ready() -> void:
	if not OS.has_feature("editor"):
		return
	var env_port := OS.get_environment("GODOT_CMD_PORT")
	if env_port == "off":
		return
	_move_actions = {
		"up": Keybinds.MOVE_UP, "down": Keybinds.MOVE_DOWN,
		"left": Keybinds.MOVE_LEFT, "right": Keybinds.MOVE_RIGHT,
	}
	_item_actions = [
		Keybinds.ITEM_1, Keybinds.ITEM_2, Keybinds.ITEM_3, Keybinds.ITEM_4, Keybinds.ITEM_5,
		Keybinds.ITEM_6, Keybinds.ITEM_7, Keybinds.ITEM_8, Keybinds.ITEM_9,
	]
	if port <= 0:
		port = int(env_port)  # per-worktree override (tools/editor.sh)
	if port <= 0:
		port = int(ProjectSettings.get_setting("application/debug/command_port", 0))
	if port <= 0:
		return
	_server = TCPServer.new()
	var err := _server.listen(port, "127.0.0.1")
	if err != OK:
		push_warning("[cmd] failed to listen on port %d (error %d)" % [port, err])
		_server = null
		return
	print("[cmd] listening on 127.0.0.1:%d" % port)


## Release last frame's taps, accept new clients, then read and run any complete command lines.
func _process(_delta: float) -> void:
	for action in _release_next_frame:
		Input.action_release(action)
	_release_next_frame.clear()

	if _server == null:
		return
	while _server.is_connection_available():
		_clients.append({ "peer": _server.take_connection(), "buf": "" })

	var dead: Array = []
	for client in _clients:
		var peer: StreamPeerTCP = client["peer"]
		peer.poll()
		var status := peer.get_status()
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			dead.append(client)
			continue
		if status != StreamPeerTCP.STATUS_CONNECTED:
			continue  # Still connecting; try again next frame.
		var available := peer.get_available_bytes()
		var buf: String = client["buf"]
		if available > 0:
			buf += peer.get_utf8_string(available)
		while buf.contains("\n"):
			var nl := buf.find("\n")
			var line := buf.substr(0, nl).strip_edges()
			buf = buf.substr(nl + 1)
			var result := _execute(line)
			peer.put_data((result + "\n").to_utf8_buffer())
			print("[cmd] %s -> %s" % [line, result])
		client["buf"] = buf
	for client in dead:
		_clients.erase(client)


## Stop the server and drop any input the commands were still holding.
func _exit_tree() -> void:
	for action in _release_next_frame:
		Input.action_release(action)
	_release_next_frame.clear()
	for action in _move_actions.values():
		Input.action_release(action)
	if _server != null:
		_server.stop()
		_server = null
	_clients.clear()


## Run one command line: a curated verb, or a GDScript expression when it matches no verb.
func _execute(line: String) -> String:
	if line.is_empty():
		return ""
	var parts := line.split(" ", false)
	var taps := _tap_verbs()
	if taps.has(parts[0]):
		tap(taps[parts[0]])
		return "ok"
	if parts[0] == "eval":
		return _eval(line.substr(5))
	var verbs := _verbs()
	if verbs.has(parts[0]):
		return (verbs[parts[0]] as Callable).call(parts)
	return _eval(line)


## The verbs that tap one action: verb -> Keybinds action.
func _tap_verbs() -> Dictionary:
	return {
		"fire": Keybinds.FIRE,
		"punch": Keybinds.PUNCH,
		"kick": Keybinds.KICK,
		"reload": Keybinds.RELOAD,
		"interact": Keybinds.INTERACT,
		"crouch": Keybinds.CROUCH,
	}


## Every other curated verb: verb -> its handler, which takes the line's words.
func _verbs() -> Dictionary:
	return {
		"help": _verb_help,
		"match": _verb_match,
		"ai": _verb_ai,
		"menu": _verb_menu,
		"restart": _verb_restart,
		"pos": _verb_pos,
		"tp": _verb_tp,
		"slot": _verb_slot,
		"move": _verb_move,
		"stop": _verb_stop,
		"aim": _verb_aim,
	}


## `help`: the verbs, one line.
func _verb_help(_parts: PackedStringArray) -> String:
	return ("verbs: help, pos, tp X Y, slot N, move up|down|left|right [off], stop, "
			+ "fire, punch, kick, reload, interact, crouch, aim X Y, match, ai, restart "
			+ "[seed], menu, eval EXPR; " + "anything else = GDScript expression")


## `match`: every combatant's status, the verdict and the elapsed time (`_match_status`).
func _verb_match(_parts: PackedStringArray) -> String:
	return _match_status()


## `ai`: every AI combatant's brain as JSON (`_ai_status`).
func _verb_ai(_parts: PackedStringArray) -> String:
	return _ai_status()


## Return to the pre-game setup window (the same as pressing Escape) so a fresh match can be
## configured. Composition-root owns the window, so defer to main's return_to_setup().
func _verb_menu(_parts: PackedStringArray) -> String:
	var s := scene()
	if s == null or not s.has_method("return_to_setup"):
		return "no scene"
	s.return_to_setup()
	return "ok"


## Reload for a fresh matchup. An optional seed pins the next layout; `skip_setup` makes the
## reloaded scene build immediately rather than reopening the pre-game setup window (the harness
## never clicks it). Engine meta survives the scene reload; main.gd reads both.
func _verb_restart(parts: PackedStringArray) -> String:
	if parts.size() >= 2:
		Engine.set_meta("match_seed", parts[1].to_int())
	Engine.set_meta("skip_setup", true)
	get_tree().reload_current_scene()
	return "ok"


## `pos`: where the player stands.
func _verb_pos(_parts: PackedStringArray) -> String:
	var p := player()
	return "no player" if p == null else str(p.global_position)


## `tp X Y`: teleport the player there.
func _verb_tp(parts: PackedStringArray) -> String:
	if parts.size() < 3:
		return "usage: tp X Y"
	var p := player()
	if p == null:
		return "no player"
	p.global_position = Vector2(parts[1].to_float(), parts[2].to_float())
	return "ok"


## `slot N`: tap the item key of slot N (1-9).
func _verb_slot(parts: PackedStringArray) -> String:
	if parts.size() < 2:
		return "usage: slot N"
	var n := parts[1].to_int()
	if n < 1 or n > _item_actions.size():
		return "usage: slot 1-9"
	tap(_item_actions[n - 1])
	return "ok"


## `move up|down|left|right [off]`: hold, or with `off` release, that direction.
func _verb_move(parts: PackedStringArray) -> String:
	if parts.size() < 2 or not _move_actions.has(parts[1]):
		return "usage: move up|down|left|right [off]"
	var action: StringName = _move_actions[parts[1]]
	if parts.size() >= 3 and parts[2] == "off":
		release(action)
	else:
		press(action)
	return "ok"


## `stop`: release every direction.
func _verb_stop(_parts: PackedStringArray) -> String:
	for action in _move_actions.values():
		release(action)
	return "ok"


## `aim X Y`: warp the cursor to that world point (`_aim`).
func _verb_aim(parts: PackedStringArray) -> String:
	if parts.size() < 3:
		return "usage: aim X Y"
	return _aim(Vector2(parts[1].to_float(), parts[2].to_float()))


## Evaluate `text` as a GDScript expression against this node, returning the result or an error.
func _eval(text: String) -> String:
	var expr := Expression.new()
	if expr.parse(text) != OK:
		return "parse error: " + expr.get_error_text()
	var result: Variant = expr.execute([], self)
	if expr.has_execute_failed():
		return "error: " + expr.get_error_text()
	return var_to_str(result)


## The `match` verdict over `combatants` (read through the Character API: `faction`,
## `health.is_dead`, `name`), decided by General's `MatchVerdict`, the rule the MatchHUD decides by
## too: "none" while every side (faction) still has someone alive; once a side is wiped out, the one
## side left standing wins, named by its faction ("invader", "household"), or in a 1v1 (one
## combatant a side) by the survivor's name (where the MatchHUD names a lone survivor in a match of
## any size); "draw" when nobody, or more than one side, is left.
static func verdict_of(combatants: Array) -> String:
	var verdict := MatchVerdict.decide(combatants)
	if verdict.is_empty():
		return "none"
	if verdict["winner"] == null:
		return "draw"
	if (verdict["sides"] as Dictionary).values().all(func(n): return n == 1):
		return str((verdict["survivors"] as Array)[0].name)
	return str(verdict["winner"])


## One-line, parseable match status for the headless harness: each combatant's health/act/alive,
## then the verdict (`verdict_of`) and elapsed seconds. Reads only the characters' public API
## (`health.current`, `health.is_dead`, `faction`) and their controller's `current_act()`, so the
## server stays a decoupled observer.
func _match_status() -> String:
	var lines := PackedStringArray()
	var combatants := _combatants()
	for c in combatants:
		var hp: float = c.health.current if "health" in c else -1.0
		var is_dead: bool = ("health" in c and c.health.is_dead)
		lines.append("%s hp=%.0f act=%s alive=%s" % [str(c.name), hp, _act_of(c), str(not is_dead)])
	var elapsed := (Time.get_ticks_msec() - _match_start_ms) / 1000.0
	return "%s | verdict=%s elapsed=%.1f" % [
		" | ".join(lines),
		verdict_of(combatants),
		elapsed,
	]


## The deep AI state of every AI combatant, as JSON — what `match` is to scoring, this is to
## diagnosing a brain: the state Von was told, the menu it chose from, its pick vs. any policy
## override, the known contacts and the pathing state. Reads only the read-only `debug_state()` of
## the controller child in the group `npc_controllers` (interface 7), so the server stays a
## decoupled observer and a character without an AI controller is simply skipped.
func _ai_status() -> String:
	var out: Array = []
	for c in _combatants():
		var brain := _controller_of(c)
		if brain != null:
			out.append(brain.debug_state())
	return "no AI combatants" if out.is_empty() else JSON.stringify(out, "  ")


## The current act of `character`'s AI controller child (the one in the group `npc_controllers`), or
## "?" when it has none (e.g. the player).
func _act_of(character: Node) -> String:
	var brain := _controller_of(character)
	return "?" if brain == null else brain.current_act()


## `character`'s AI controller: its child in the group `npc_controllers` (interface 7), or null when
## it has none (e.g. the player). The UI's hud probe finds it the same way; General cannot call it.
func _controller_of(character: Node) -> Node:
	for child in character.get_children():
		if child.is_in_group(&"npc_controllers"):
			return child
	return null


## Every AI combatant in the running scene, discovered rather than named: a child of the scene root
## (or of a node in the `match_world` group, the container holding everything a match builds) that
## has an AI controller child (the `npc_controllers` group `_act_of` reads). So the match status
## covers every defender/invader in the scene, with no coupling to their node names.
func _combatants() -> Array:
	var out: Array = []
	var s := scene()
	if s == null:
		return out
	var parents: Array = [s]
	parents.append_array(get_tree().get_nodes_in_group(&"match_world"))
	for parent in parents:
		for c in parent.get_children():
			if _act_of(c) != "?":
				out.append(c)
	return out


# --- Helpers, callable both from the verbs and from `eval` expressions --------------------


## The player character node, or null if the current scene has none.
func player() -> Node:
	var s := scene()
	return null if s == null else node("Player")


## The running scene's root (the composition-root Main node).
func scene() -> Node:
	return get_tree().current_scene


## The node at `path` under the scene root (or, failing that, under a `match_world` group node), or
## null if absent.
func node(path: String) -> Node:
	var s := scene()
	if s == null:
		return null
	var found := s.get_node_or_null(path)
	if found != null:
		return found
	for container in get_tree().get_nodes_in_group(&"match_world"):
		found = container.get_node_or_null(path)
		if found != null:
			return found
	return null


## Hold `action` down (used for sustained movement) until a matching `release`.
func press(action: StringName) -> void:
	Input.action_press(action)


## Let go of `action`.
func release(action: StringName) -> void:
	Input.action_release(action)


## Press `action` for one frame — released at the start of next `_process` — so a controller
## reading `is_action_just_pressed` fires it exactly once (fire, punch, interact, item select).
func tap(action: StringName) -> void:
	Input.action_press(action)
	_release_next_frame.append(action)


## Warp the mouse so the character aims at world point `world`. Windowed runs only — a headless
## run has no real cursor, so aim has no effect there.
func _aim(world: Vector2) -> String:
	var vp := get_viewport()
	if vp == null:
		return "no viewport"
	Input.warp_mouse(Pointer.screen_of(self, world))
	return "ok (windowed only)"
