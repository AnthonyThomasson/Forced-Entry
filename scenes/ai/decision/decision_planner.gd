extends Node
## AI DECISION sub-domain: the decision PLANNER. It walks the decision tree (decision_tree.gd)
## top-down over ONE perception snapshot, asking Von one `choice` question per level through the
## client (decision_client.gd): a broad mode, then (when there is more than one) which hostile, then
## a tactic, then a concrete option — and emits the chosen leaf: the behaviour primitive to run plus
## its params. Von scores each question independently, so a drill-down is sequential requests, each
## conditioned on the path chosen so far ("Decided so far: COMBAT on Intruder → FLANK."). A level
## with a single option is taken without asking.
##
## It owns the decision POLICY as data, and works it out itself from the NPC's decision tuning and
## its perception's `follows` (`setup`, `apply_config`): which nodes are offered (`requires` facts,
## `disabled_nodes`, and, inside a `confine` subtree, the options the snapshot's confinement
## allows), where a walk starts (`entry_rules` — e.g. under fire → straight to combat) and which
## state sections Von sees per level. It never builds knowledge (the snapshot comes from
## perception) and never interprets a leaf (behaviour runs it). A branch is offered only when its
## subtree still holds a leaf, so a walk never dead-ends.

## The walk finished: `leaf` = { path, labels, primitive, params }.
signal decided(leaf: Dictionary)
## The walk could not finish (Von unreachable, or nothing to choose from).
signal failed()
## Driven only: Von answered, so a piece (the next level) is waiting to run (`step`).
signal piece_ready()

const DecisionTree := preload("res://scenes/ai/decision/decision_tree.gd")
## The Von transport it builds and owns (`setup`).
const DecisionClient := preload("res://scenes/ai/decision/decision_client.gd")
## The walk in flight (`_walk`).
const DecisionWalk := preload("res://scenes/ai/decision/decision_walk.gd")

# --- The policy, worked out from the NPC's tuning (`apply_config`). ---
## The NPC's decision tuning (`NpcDecisionTuning`), kept at `setup`: the policy reads from it.
var _decision: NpcDecisionTuning
## The NPC's perception, kept at `setup`, for whether it follows its leader (`follows`); null for a
## planner made by hand, which follows no one.
var _perception: Node
## Node ids never offered for this NPC: the tuning's `disabled_nodes`, then &"idle" for one that
## pursues hostiles, and the chores (&"investigate", &"search", &"idle") for a follower.
var _disabled: Array[StringName] = []
## Ordered fact → start node: the first rule whose fact holds (and whose node has a leaf) starts the
## walk.
var _rules: Dictionary = {}
## Take a level's only option without asking Von.
var _skip_single := true
## Whether a decision job runs the walk's pieces (`step`, one level each, when its budget allows),
## instead of each following on by itself as it is ready (a hand-made walk, a test).
var driven := false
## The Von transport (decision_client.gd), its own child.
var _client: Node
## The tree with overrides merged, keyed by node id.
var _nodes := {}
## Where the walk in flight started.
var _entry: StringName = &"root"
## The last finished walk's records, for the debug snapshot.
var _last_levels: Array = []
## Ids of the last adopted path, for the "(your current plan)" cue.
var _prev_path: Array = []
## Whether a walk is in flight.
var _pending := false
## Whether the last finished walk failed (Von down / bad pick) rather than decided.
var _last_failed := false
## The walk in flight: its snapshot, level, bindings, path, options and per-level records.
var _walk := DecisionWalk.new()
## The piece that runs next (one level: follow a pick or enter the first node, then decide the
## level it reaches), invalid while Von is asked or no walk is in flight.
var _resume := Callable()


## Build the Von transport (its own child, asking `decision`'s `server_url` with its `model`), the
## tree with `decision`'s `node_overrides` baked in, and the policy (`apply_config`). It keeps
## `decision`, the NPC's own tuning node, and `perception`, whose `follows` says whether the NPC
## follows a leader (null: a planner made by hand, which follows no one). Called once, by the
## controller, or by a test that walks a planner of its own.
func setup(decision: NpcDecisionTuning, perception: Node) -> void:
	_decision = decision
	_perception = perception
	_client = DecisionClient.new()
	_client.configure(decision.server_url, decision.model, 3.0)
	add_child(_client)
	_client.answered.connect(_on_answered)
	_client.failed.connect(_on_failed)
	_nodes = {}
	for id in DecisionTree.NODES:
		var node: Dictionary = DecisionTree.NODES[id].duplicate(true)
		var overrides: Dictionary = decision.node_overrides
		var over = overrides.get(id, overrides.get(String(id)))
		if over is Dictionary:
			node.merge(over, true)
		_nodes[id] = node
	apply_config()


## Work the decision policy out again from what `setup` was handed: the tuning's `disabled_nodes`,
## `entry_rules` and `skip_single_option`, as the tuning stands now, and whether the perception
## follows now. An order is carried out unless the NPC is shot at or fighting (the tuning's rules
## come first), and comes before `hostile_known`, which would otherwise hide it whenever any
## hostile is known (`docs/leadership.md` LD6). Pursuing hostiles disables IDLE and starts a walk at
## COMBAT once a hostile is known; a follower picks no goal of its own, so INVESTIGATE, SEARCH and
## IDLE go and a walk starts at FOLLOW after the fight and order rules (LD20). A rule the tuning has
## for a fact is kept, its key a String or a StringName. The controller calls this at each claimed
## decision, so the policy is fixed between decisions and a tunable retuned at runtime takes effect
## at the next.
func apply_config() -> void:
	var disabled: Array[StringName] = []
	disabled.assign(_decision.disabled_nodes)
	var rules := _decision.entry_rules.duplicate()
	_add_rule(rules, &"ordered", &"order")
	if _decision.pursue_hostiles:
		_disable(disabled, [&"idle"])
		_add_rule(rules, &"hostile_known", &"combat")
	_skip_single = _decision.skip_single_option
	if _perception != null and _perception.follows:
		_disable(disabled, [&"investigate", &"search", &"idle"])
		_add_rule(rules, &"follows", &"follow")
	_disabled = disabled
	_rules = rules


## Add the rule `fact` → `node` to `rules` unless one is there for `fact` already.
func _add_rule(rules: Dictionary, fact: StringName, node: StringName) -> void:
	if not rules.has(fact) and not rules.has(String(fact)):
		rules[fact] = node


## Add each of `ids` to `disabled` unless it is there.
func _disable(disabled: Array[StringName], ids: Array) -> void:
	for id in ids:
		if not disabled.has(id):
			disabled.append(id)


## The driven NPC's name, for the transport's log lines (known once the controller has its
## character).
func bind(npc_name: String) -> void:
	_client.set_npc_name(npc_name)


## Whether a walk is in flight.
func is_pending() -> bool:
	return _pending


## The node the walk in flight started from.
func current_entry() -> StringName:
	return _entry


## The node a walk would start from given `facts` (the first entry rule whose fact holds), ignoring
## whether that node has options — a cheap check the controller uses to decide whether a new
## situation should interrupt the walk in flight.
func entry_for(facts: Dictionary) -> StringName:
	for fact in _rules:
		var start := StringName(_rules[fact])
		if (_nodes.has(start)
				and not _disabled.has(start)
				and bool(facts.get(String(fact), false))):
			return start
	return &"root"


## Start a walk over `snapshot` (it carries the NPC's confinement frozen as it was built, which
## keeps a `confine` subtree in bounds), abandoning any walk in flight. Undriven, its first level
## is decided at once; driven, it waits for `step`. `continuing` = the last adopted choice is still
## in progress, so the option that continues it is marked "(your current plan)"; a finished choice
## (arrived, interaction over) is not — otherwise Von would re-pick a completed tactic. Answers
## arrive asynchronously; the result is `decided` or `failed`.
func begin(snapshot: Snapshot, continuing: bool = true) -> void:
	cancel()
	if not continuing:
		_prev_path = []
	_walk.snap = snapshot
	_walk.binding = {}
	_walk.steps = []
	_walk.levels = []
	_walk.confine = false
	_walk.need = {}
	snapshot.arm(false)  # Whatever an earlier walk of it noted is not this one's.
	_entry = &"root"
	for fact in _rules:
		var start := StringName(_rules[fact])
		if _requires_ok([StringName(fact)]) and _available(start, false):
			_entry = start
			break
	_pending = true
	_schedule(_enter.bind(_entry))


## Abandon the walk in flight (no signal is emitted for it).
func cancel() -> void:
	_resume = Callable()
	if _pending:
		_client.cancel()
		_pending = false


## Whether a piece waits to run (`step`): not while Von is being asked, nor with no walk in flight.
func has_piece() -> bool:
	return _resume.is_valid()


## Run the waiting piece: one level, from following the pick or entering the first node to the
## next question for Von, a lone option taken, or the leaf.
##
## A driven walk's level that reads a heavy group not built yet (a hostile's throws, the planner's
## heaviest work) does not build it: it stalls (the snapshot is armed while the level runs,
## `Snapshot.arm`). The level is put back as it was, to run again, and `stalled` says the group,
## which the decision job builds a priced step at a time (`Snapshot.steps_for`) before it steps
## again. An undriven walk builds the group whole.
func step() -> void:
	var piece := _resume
	_resume = Callable()
	if not driven:
		piece.call()
		return
	var held := _walk.checkpoint()
	var held_entry := _entry
	var snap := _walk.snap  # A walk begun while the level runs (a `decided` handler) has its own.
	snap.arm(true)
	piece.call()
	_walk.need = snap.missing()
	snap.arm(false)
	if not _walk.need.is_empty():
		_walk.restore(held)
		_entry = held_entry
		_resume = piece


## The group (`{ name, id }`) the last level stalled on, `{}` when it did not: built, the level
## runs again on the next `step`.
func stalled() -> Dictionary:
	return _walk.need


## Read-only: the walk in flight (or the last finished one) as structured data — per level, the
## exact state and question Von saw, the options offered, its probabilities, the pick, whether it
## was taken without asking, and how long Von took. Enough to replay any level offline. With it, the
## confinement the walk decided over (`confinement`, its `view()`; {} before any walk).
func debug_state() -> Dictionary:
	var confinement := _walk.snap.confinement()
	return {
		"entry": String(_entry),
		"pending": _pending,
		"last_failed": _last_failed,
		"path": " - ".join(_walk.steps.map(func(s): return s["label"])),
		"levels": _walk.levels if _pending else _last_levels,
		"confinement": confinement.view() if confinement != null else {},
	}


## The label of tree node `id` ("STUN ENTRY"), or its id when it has none.
func label_of(id: StringName) -> String:
	return str(_nodes.get(id, {}).get("label", id))


## A compact per-level timing digest of the last finished walk, for the controller's log line:
## "root 112ms, combat auto, flank 96ms".
func walk_digest() -> String:
	var parts: Array = []
	for level in _last_levels:
		parts.append("%s %s" % [level["node"], "auto" if level["auto"] else "%dms" % level["ms"]])
	return ", ".join(parts)


# --- The walk -------------------------------------------------------------------------------


## Step into node `id`: record it on the path, enter its confinement, and decide its level (or
## finish at once when it is itself a leaf).
func _enter(id: StringName) -> void:
	_walk.node = id
	var node: Dictionary = _nodes[id]
	if node.has("label"):
		_walk.steps.append({ "id": String(id), "label": node["label"] })
	_walk.confine = _walk.confine or (_confines() and node.get("confine", false))
	if _is_leaf_node(node):
		_finish(id, { "id": String(id), "label": node.get("label", String(id)) })
		return
	_step()


## Decide the current node's level: list what is on offer, take a lone option without asking, else
## ask Von. An entry node that turns out empty falls back to a walk from the root.
func _step() -> void:
	var node: Dictionary = _nodes[_walk.node]
	_walk.bind_level = _needs_bind(node)
	_walk.offered = _bind_offers(node) if _walk.bind_level else {}
	if _walk.offered.is_empty():
		# Nothing worth binding: offer the node's unbound children (e.g. RETREAT).
		_walk.bind_level = false
		_walk.offered = _offers(_walk.node)
	if not _walk.snap.missing().is_empty():
		return  # a group it reads is not built: the level is put back and runs again (`step`)
	if _walk.offered.is_empty():
		if _walk.node == _entry and _entry != &"root":
			_entry = &"root"
			_walk.steps = []
			_walk.confine = false
			_enter(&"root")
		else:
			_fail_walk()
		return
	_mark_current_plan()
	if _walk.offered.size() == 1 and _skip_single and not _must_ask(node):
		_walk.levels.append({
			"node": String(_walk.node), "offered": _criteria(), "auto": true, "ms": 0,
		})
		_schedule(_choose.bind(_walk.offered.keys()[0]))
		return
	var question := _fill(
		node.get("bind_question" if _walk.bind_level else "question", "Choose one."),
		_walk.node,
	)
	var state := _state_text(node, _walk.bind_level)
	if not _walk.snap.missing().is_empty():
		return
	_walk.levels.append({
		"node": String(_walk.node),
		"question": question,
		"state": state,
		"offered": _criteria(),
		"auto": false,
	})
	_walk.asked_ms = Time.get_ticks_msec()
	_client.ask(state, question, _criteria())


## Whether Von is asked at this level even with one option: the node is an `ask` node, or the lone
## option is a child node that is.
func _must_ask(node: Dictionary) -> bool:
	if node.get("ask", false):
		return true
	var only: Dictionary = _walk.offered[_walk.offered.keys()[0]]
	return only["kind"] == "node" and _nodes[only["node"]].get("ask", false)


## Von answered the in-flight level: record it and follow the pick.
func _on_answered(pick: String, probabilities: Dictionary) -> void:
	if not _pending:
		return
	if not _walk.offered.has(pick):
		_fail_walk()  # Never leave a walk hanging: a stuck walk would block every later decision.
		return
	var level: Dictionary = _walk.levels[-1]
	level["pick"] = pick
	level["probabilities"] = probabilities
	level["ms"] = Time.get_ticks_msec() - _walk.asked_ms
	_schedule(_choose.bind(pick))
	if driven:
		piece_ready.emit()


## The transport failed: abandon the walk.
func _on_failed() -> void:
	if _pending:
		_fail_walk()


## Queue `piece` to run next: at once undriven, else when the job steps it.
func _schedule(piece: Callable) -> void:
	_resume = piece
	if not driven:
		step()


## Follow the chosen option: bind it and re-decide the same node, step into a child node, or finish
## at a leaf.
func _choose(id: String) -> void:
	var entry: Dictionary = _walk.offered[id]
	if _walk.levels[-1].get("auto", false):
		_walk.levels[-1]["pick"] = id
	match entry["kind"]:
		"bind":
			_walk.binding.merge(entry["bind"], true)
			_walk.steps.append({ "id": id, "label": entry["label"] })
			_step()
		"node":
			_enter(entry["node"])
		"leaf":
			_finish(entry["node"], entry["option"])


## Finish the walk at `option` under node `node_id`: merge the node's primitive params under the
## option's own, add the bound target, and emit the leaf.
func _finish(node_id: StringName, option: Dictionary) -> void:
	var node: Dictionary = _nodes[node_id]
	var params: Dictionary = node.get("params", {}).duplicate(true)
	params.merge(option.get("params", {}), true)
	if _walk.binding.has("target_id") and not params.has("target_id"):
		params["target_id"] = _walk.binding["target_id"]
	if option["id"] != String(node_id):
		_walk.steps.append({ "id": option["id"], "label": option.get("label", option["id"]) })
	var leaf := {
		"path": _walk.steps.map(func(s): return s["id"]),
		"labels": _walk.steps.map(func(s): return s["label"]),
		"primitive": option.get("primitive", node.get("primitive", &"hold")),
		"params": params,
	}
	_pending = false
	_last_failed = false
	_last_levels = _walk.levels
	_prev_path = leaf["path"]
	_walk.snap.arm(false)  # The level is over: what a handler reads is built, never left empty.
	decided.emit(leaf)


## End the walk without a decision.
func _fail_walk() -> void:
	_pending = false
	_last_failed = true
	_last_levels = _walk.levels
	_walk.snap.arm(false)
	failed.emit()


# --- What a level offers ---------------------------------------------------------------------


## A bind level's options: each option of the node's bind group whose subtree still holds a leaf
## once bound (e.g. a hostile you can actually do something about).
func _bind_offers(node: Dictionary) -> Dictionary:
	var out := {}
	for opt in _walk.snap.group(node["bind_options"], _walk.target()).get("options", []):
		if _leaf_under_binding(_walk.node, opt.get("bind", {}), _walk.confine):
			out[opt["id"]] = {
				"kind": "bind",
				"bind": opt.get("bind", {}),
				"label": opt.get("label", opt["id"]),
				"desc": opt["desc"],
			}
	return out


## A node's options: its available child nodes, then every option of its option groups that passes
## the confinement filter.
func _offers(id: StringName) -> Dictionary:
	var node: Dictionary = _nodes[id]
	var out := {}
	for child in node.get("children", []):
		if _available(child, _walk.confine):
			out[String(child)] = {
				"kind": "node", "node": child, "label": _nodes[child].get("label", String(child)),
				"desc": _fill(_nodes[child].get("desc", String(child)), child),
			}
	for group_name in node.get("options", []):
		for opt in _allowed(
				_walk.snap.group(group_name, _walk.target()).get("options", []),
				_walk.confine,
				node.get("drop_tags", []),
		):
			var key: String = opt["id"]
			while out.has(key):
				key += "_"
			out[key] = {
				"kind": "leaf",
				"node": id,
				"option": opt,
				"label": opt.get("label", key),
				"desc": opt["desc"],
			}
	return out


## Whether node `id` may be offered: present, not disabled, its facts hold, and its subtree holds a
## leaf.
func _available(id: StringName, confine: bool) -> bool:
	if not _nodes.has(id) or _disabled.has(id):
		return false
	var node: Dictionary = _nodes[id]
	if not _requires_ok(node.get("requires", [])):
		return false
	confine = confine or (_confines() and node.get("confine", false))
	if _needs_bind(node):
		for opt in _walk.snap.group(node["bind_options"], _walk.target()).get("options", []):
			if _leaf_under_binding(id, opt.get("bind", {}), confine):
				return true
	return _has_leaf(id, confine)


## Whether `node` binds before its children now: it binds, isn't bound yet, and has something to
## bind. With nothing to bind (e.g. under fire from an unseen shooter) its unbound children are
## offered.
func _needs_bind(node: Dictionary) -> bool:
	return node.has("bind") and not _walk.binding.has(String(node["bind"])) \
		and not _walk.snap.group(node["bind_options"], _walk.target()).get("options", []).is_empty()


## Whether node `id` holds a leaf once `extra` is added to the bindings (restored afterwards).
func _leaf_under_binding(id: StringName, extra: Dictionary, confine: bool) -> bool:
	var saved := _walk.binding.duplicate()
	_walk.binding.merge(extra, true)
	var ok := _has_leaf(id, confine)
	_walk.binding = saved
	return ok


## Whether the (bound) node `id` is a leaf itself, or has an allowed option or an available child.
func _has_leaf(id: StringName, confine: bool) -> bool:
	var node: Dictionary = _nodes[id]
	if _is_leaf_node(node):
		return true
	for group_name in node.get("options", []):
		var options: Array = _walk.snap.group(group_name, _walk.target()).get("options", [])
		if not _allowed(options, confine, node.get("drop_tags", [])).is_empty():
			return true
	for child in node.get("children", []):
		if _available(child, confine):
			return true
	return false


## A node that is itself the leaf: it runs a primitive and offers no options or children (e.g.
## WAIT).
func _is_leaf_node(node: Dictionary) -> bool:
	return (node.has("primitive")
			and node.get("options", []).is_empty()
			and node.get("children", []).is_empty())


## Whether a `confine` subtree confines this NPC: its confinement has a rule (its territory, the
## room it was ordered to defend, its leash, the room its held stack is to enter).
func _confines() -> bool:
	var confinement := _walk.snap.confinement()
	return confinement != null and confinement.confines()


## `options` minus those carrying any `drop` tag, and, when `confine` applies, minus those the
## confinement does not allow where they act (`allows_option`: `params.from`, else `params.point`;
## an option that names no place, a reload or a punch, stays).
func _allowed(options: Array, confine: bool, drop: Array = []) -> Array:
	var confinement := _walk.snap.confinement()
	return options.filter(func(o):
		var tags: Dictionary = o.get("tags", {})
		if confine and not confinement.allows_option(o):
			return false
		for tag in drop:
			if tags.get(String(tag), false):
				return false
		return true)


## Whether every named fact holds ("!" negates); a bound name (e.g. "target") counts as true.
func _requires_ok(names: Array) -> bool:
	for n in names:
		var fact := String(n)
		var negate := fact.begins_with("!")
		var key := fact.trim_prefix("!")
		var value: bool = _walk.binding.has(key) or _walk.snap.fact(key)
		if value == negate:
			return false
	return true


# --- What Von reads --------------------------------------------------------------------------


## Fill a node's template: {target} = the bound target's name, {blinded} = what the bound target's
## option says of its being blinded, {gun} = what the NPC calls its gun ("pistol", "assault rifle"),
## {summary} = its summary group's summary (its `summary_inside` within a confined subtree, so it
## never advertises a filtered-out place), {situation} = that group's `situation` (the case it was
## offered for, in the state's words).
func _fill(template: String, id: StringName) -> String:
	var node: Dictionary = _nodes[id]
	var summary_group = node.get(
		"summary",
		node.get("options", [&""])[0] if not node.get("options", []).is_empty() else &"",
	)
	var summary := ""
	var situation := ""
	if summary_group != &"":
		var group := _walk.snap.group(summary_group, _walk.target())
		var confinement := _walk.snap.confinement()
		var confined: bool = (confinement != null
				and confinement.inside_only
				and (_walk.confine or node.get("confine", false)))
		summary = (group.get("summary_inside", group.get("summary", ""))
				if confined
				else group.get("summary", ""))
		situation = group.get("situation", "")
	var text := template.format({
		"target": _walk.binding.get(
			"target",
			"the hostile",
		), "blinded": _walk.binding.get("blinded", ""),
		"gun": _walk.snap.gun(), "summary": summary, "situation": situation,
	})
	return text.trim_suffix(" — ").trim_suffix(" ()").strip_edges()


## The state Von sees at node `node`'s level: the goal and the order its leader gave it (empty
## without one), shown at every level, the node's context sections (its `bind_context` on a bind
## level; the bound target's own version of a section first), then the path decided so far.
func _state_text(node: Dictionary, bind_level: bool) -> String:
	var lines: Array = []
	var context: Array = (node.get("bind_context", node.get("context", []))
			if bind_level
			else node.get("context", []))
	for section_name in [&"goal", &"order"] + context:
		var text := _walk.snap.section(String(section_name), _walk.target())
		if text != "":
			lines.append(text)
	if not _walk.steps.is_empty():
		var labels: Array = _walk.steps.map(func(s): return s["label"])
		lines.append("Decided so far: %s." % " → ".join(labels))
	return "\n".join(lines)


## Mark the offered option that continues the last adopted plan, so Von can keep a plan rather than
## flip between near-equal options each decision.
func _mark_current_plan() -> void:
	var depth := _walk.steps.size()
	if _prev_path.size() <= depth:
		return
	for i in depth:
		if _prev_path[i] != _walk.steps[i]["id"]:
			return
	var id: String = _prev_path[depth]
	if _walk.offered.has(id):
		_walk.offered[id]["desc"] += " (your current plan)"


## The in-flight level's options as id → description (what Von ranks).
func _criteria() -> Dictionary:
	var out := {}
	for id in _walk.offered:
		out[id] = _walk.offered[id]["desc"]
	return out
