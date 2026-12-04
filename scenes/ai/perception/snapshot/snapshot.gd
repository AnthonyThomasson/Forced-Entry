class_name Snapshot extends RefCounted
## AI PERCEPTION sub-domain — one decision's SNAPSHOT: what the planner walks and the observers
## read. It owns the named boolean `facts`, the state `sections` (the global ones and each analysed
## hostile's), the option groups (the global ones and each hostile's, under `per_target`), the
## gun's name and the frozen confinement, and what the rest is built over: the decision's context,
## the analysed hostiles with their geometry and whether a stun can be thrown. `AgentSnapshot`
## builds one (`build()`, or the pieces of `SnapshotBuild`); a hand-made one (a test) holds only
## what it is given.
##
## What a walk rarely reads is built when first read, by a builder of its own
## (`snapshot_demand.gd`, private to the snapshot) that returns the value; the snapshot keeps it,
## so it is built once. `fact`, `group` and `section` are the reads; `complete` builds the rest.
## While a driven walk's level runs the snapshot is armed (`arm`): a read that would have to build
## a heavy group returns empty instead and is noted (`missing`), so the decision job builds it in
## priced steps (`steps_for`) and the level runs again. What a walk reads whatever the situation,
## and the search for a throw, are built ahead of it the same way (`prepare`). The steps hand what
## they build back to the snapshot through the callables it gave them, which keep it alive while
## they are held; it holds no steps itself (no reference cycle).

const SnapshotDemand = preload("res://scenes/ai/perception/snapshot/snapshot_demand.gd")
const SnapshotOptions = preload("res://scenes/ai/perception/snapshot/snapshot_options.gd")
const SnapshotSections = preload("res://scenes/ai/perception/snapshot/snapshot_sections.gd")
const SnapshotAuthors = preload("res://scenes/ai/perception/snapshot/snapshot_authors.gd")
const PrepareSteps = preload("res://scenes/ai/perception/snapshot/prepare_steps.gd")
const GroupBuild := preload("res://scenes/ai/perception/snapshot/group_build.gd")
const GroupSteps := preload("res://scenes/ai/perception/snapshot/group_steps.gd")
const GroupReads := preload("res://scenes/ai/perception/snapshot/group_reads.gd")
const ThrowSearch := preload("res://scenes/ai/perception/snapshot/throw_search.gd")
const ThrowScan := preload("res://scenes/ai/perception/throw_scan.gd")
const ThrowSpots := preload("res://scenes/ai/perception/throw_spots.gd")
## The `target` of a read bound to no hostile: the global group or section.
const GLOBAL := SnapshotDemand.GLOBAL

## The named booleans the tree gates on.
var _facts: Dictionary
## The global state sections, by name, and each analysed hostile's, by its id then name.
var _sections: Dictionary
var _sections_per_target: Dictionary
## The option groups, by name; the hostiles' under `per_target`, by id then name.
var _options: Dictionary
## What the NPC calls its gun, and the confinement the walk decides over.
var _gun: String
var _confinement: RefCounted
## What the rest is built over: the decision's context (null: a hand-made snapshot), the hostiles
## given full analysis, by id (`{ t, a }`, the contact and its combat geometry), and whether a stun
## can be thrown, which leaves the rooms the entries lead into out of the leads.
var _ctx: DecisionContext
var _targets: Dictionary
var _stun_stack: bool
## The names of the groups built on demand, in the order they were built (one entry per group: a
## group is built once; a hostile's grenade throws are `grenade_throws:<its id>`).
var _built: Array[String] = []
## What the leads and entries built so far read of the radio, and the rooms the entries lead into
## (`group_reads.gd`).
var _reads := GroupReads.new()
## What builds the rest (null: a hand-made snapshot, which holds all it ever will).
var _demand: SnapshotDemand
## The authors and geometry it was built with, which the builder and `reread` ask.
var _authors: SnapshotAuthors
## Whether a read of a heavy group not built is noted rather than built, and the `{ name, id }` of
## the first one noted since it was armed.
var _armed := false
var _missing := {}


## `parts` holds any of `facts`, `sections`, `sections_per_target`, `options`, `gun` and
## `confinement`, which the snapshot owns from here on. With `authors`, it builds what they lack:
## `ctx` is the decision's context, `targets_` each analysed hostile with its geometry (by id) and
## `stun_stack` whether a stun can be thrown. A hand-made one is given `parts` alone.
func _init(
	parts := {},
	authors: SnapshotAuthors = null,
	ctx: DecisionContext = null,
	targets_ := {},
	stun_stack := false,
) -> void:
	_facts = parts.get("facts", {})
	_sections = parts.get("sections", {})
	_sections_per_target = parts.get("sections_per_target", {})
	_options = parts.get("options", {})
	_gun = parts.get("gun", "gun")
	_confinement = parts.get("confinement")
	_ctx = ctx
	_targets = targets_
	_stun_stack = stun_stack
	if authors == null:
		return
	_authors = authors
	_reads.ledger = authors.ledger
	_demand = SnapshotDemand.new(authors)


## Whether fact `name` holds: one not worked out yet is worked out now; false for one it has none
## of.
func fact(name: String) -> bool:
	if _facts.has(name):
		return bool(_facts[name])
	if _demand == null or not SnapshotDemand.FACTS.has(name):
		return false
	var value := _work_out(name)
	_facts[name] = value
	return value


## Option group `name`, `{ summary, options: [{ id, label, desc, params, tags }] }`: hostile
## `target`'s own group of that name first, else the global one, built now when it is not yet; `{}`
## for none, and for one an armed read does not build.
func group(name: String, target := GLOBAL) -> Dictionary:
	if target != GLOBAL:
		var per: Dictionary = _options.get("per_target", {}).get(target, {})
		if per.has(name):
			return per[name]
		if _stalls_on_group(name, target):
			return {}
		var own: Variant = _target_group(name, target)
		if own != null:
			return own
	if _options.has(name):
		return _options[name]
	if _stalls_on_group(name, GLOBAL):
		return {}
	return _global_group(name)


## State section `name`: hostile `target`'s version first, else the global one, written now when it
## is not yet; "" for none, and for one an armed read does not write.
func section(name: String, target := GLOBAL) -> String:
	if target != GLOBAL:
		var per: Dictionary = _sections_per_target.get(target, {})
		if per.has(name):
			return per[name]
		if _stalls_on_section(name, target):
			return ""
		var own: Variant = _target_section(name, target)
		if own != null:
			return own
	if _sections.has(name):
		return _sections[name]
	if _stalls_on_section(name, GLOBAL):
		return ""
	return _global_section(name)


## The group (`{ name, id }`) the first read since `arm(true)` would have had to build, `{}` when
## none did, and once disarmed: ask before `arm(false)`.
func missing() -> Dictionary:
	return _missing


## Arm the reads (`on`): a heavy group not built is then noted, not built. Disarmed, every read
## builds what it needs. Either way what was noted before is forgotten.
func arm(on: bool) -> void:
	_missing = {}
	_armed = on


## Read the radio callouts again for a snapshot built some frames ago (`callouts`: what the NPC
## hears now) and make again what it made of the ones it was built with: who holds each flank side
## of a hostile (`held_by`, so the flank options, their summary and the allies and flanks
## sections), the allies on a hostile (the hostile group's wording), whether the stack holds a stun.
## A teammate's claim that came in while the build was spread over frames is seen, so two NPCs on
## one target take different sides. The groups, facts and sections built when first read take the
## callouts as they are then; the leads and entries built ahead of the walk are forgotten when a
## call or a slot claim they read came in since (`_forget_stale_groups`), and the walk builds them
## again. Called by the decision job as its prepare stage ends, the last thing before the walk;
## nothing is made again when the callouts are as the build read them. Holds the walked-route memo
## while it does (`SnapshotDemand.open`).
func reread(callouts: Array) -> void:
	if _demand == null:
		return
	var _walks: RefCounted = _demand.open()
	if callouts == _ctx.callouts:
		return
	_ctx.callouts = callouts
	for id in _targets:
		var target: Dictionary = _targets[id]
		for side: Dictionary in target["a"]["flanks"]:
			side["held_by"] = _authors.tactics.side_holder(
				target["t"], target["a"]["front"], side["side"], _ctx.allies, callouts
			)
		_options["per_target"][id]["flank_sides"] = _authors.options.flank_group(
			target["t"], target["a"], _ctx.rooms
		)
		_sections_per_target[id].merge(
			_authors.texts.target_sections(_ctx, target["t"], target["a"]), true
		)
	_options["hostiles"] = _authors.options.hostile_group(_ctx, _ctx.hostiles, _ctx.analyses)
	var stun_stack := SnapshotSections.stun_stack(_ctx)
	if stun_stack != _stun_stack:
		_forget_leads()  # Made with other rooms left out of them than the stack now says.
	_stun_stack = stun_stack
	_forget_stale_groups()
	_facts["stack_has_stun"] = stun_stack
	for name in ["allies", "flanks"]:
		_sections[name] = _primary_section(name)


## The order it was built with cannot be carried out: the NPC is not ordered, and where it may act
## is `confinement` instead of the copy taken as the build started.
func refuse(confinement_: RefCounted) -> void:
	_facts["ordered"] = false
	_confinement = confinement_


## Build every group, fact and section still missing, so the snapshot holds what an eager build
## would: the call of every reader that wants them all. Idempotent.
func complete() -> void:
	if _demand == null:
		return
	for name in SnapshotDemand.GROUPS:
		_global_group(name)
	for id in _targets:
		_target_group("grenade_throws", id)
		_target_section("exposure", id)
	for name in SnapshotDemand.FACTS:
		fact(name)
	for name in SnapshotDemand.SECTIONS:
		_global_section(name)


## Read-only: the facts worked out so far.
func facts() -> Dictionary:
	return _facts


## Read-only: the global state sections written so far.
func sections() -> Dictionary:
	return _sections


## Read-only: the sections of each hostile given full analysis, by its id.
func sections_per_target() -> Dictionary:
	return _sections_per_target


## Read-only: the ids of the hostiles given full analysis.
func analysed() -> Array:
	return _sections_per_target.keys()


## Read-only: the option groups built so far, the hostiles' under `per_target`.
func options() -> Dictionary:
	return _options


## What the NPC calls the gun it fights with.
func gun() -> String:
	return _gun


## Where the NPC may act, as the walk decides it (`perception_confinement.gd`'s frozen copy; null
## in a hand-made snapshot without one).
func confinement() -> RefCounted:
	return _confinement


## The decision's context (null in a hand-made snapshot). The other views are read only;
## `context()` is also where a test sets a decision up (poisoned rooms, no tactics cache).
func context() -> DecisionContext:
	return _ctx


## Read-only: each hostile given full analysis, by its id: `{ t, a }`, the contact and its combat
## geometry.
func targets() -> Dictionary:
	return _targets


## Read-only: the names of the groups built on demand, in the order built (a hostile's grenade
## throws are `grenade_throws:<its id>`).
func built() -> Array[String]:
	return _built


## What is built ahead of the walk, as one stepper (`PrepareSteps`): with `root` (a decision that
## starts at the tree's root), the leads, and the entries while a stun can be thrown; then the
## `grenade_ready` search; then the throws at the source it found one at. Each run is asked for as
## its turn comes (`_root_run`, `_search_run`, `_throws_run`): nothing is worked out before a step
## is asked for. Null for a hand-made snapshot.
func prepare(root: bool) -> RefCounted:
	if _demand == null:
		return null
	var runs: Array[Callable] = [
		func() -> RefCounted: return _root_run(),
		func() -> RefCounted: return _search_run(ThrowSpots.block_size),
		func() -> RefCounted: return _throws_run(),
	]
	if not root:
		runs.remove_at(0)
	return PrepareSteps.new().ahead(runs)


## The group `need` (`{ name, id }`, what `missing` names) in the same steps, or null when it is
## built.
func steps_for(need: Dictionary) -> RefCounted:
	var run: RefCounted = _group_run([need]) if _demand != null else null
	return PrepareSteps.new().only(run) if run != null else null


## Global option group `name`, built and kept now unless it was already: `{}` for one that is not
## built on demand.
func _global_group(name: String) -> Dictionary:
	if _options.has(name):
		return _options[name]
	if _demand == null or not SnapshotDemand.GROUPS.has(name):
		return {}
	var _walks: RefCounted = _demand.open()
	SnapshotCounts.note(name)
	_reads.note(_ctx, name)
	var out := (
		SnapshotDemand.none()
		if name == "grenade_throws" and _searched_none(GLOBAL)
		else _demand.group(name, _ctx, _entered_for(name))
	)
	_keep_group(name, GLOBAL, out)
	return out


## Hostile `id`'s option group `name` (`grenade_throws`), built and kept now unless it was already;
## null when it is not built on demand or the hostile got no full analysis.
func _target_group(name: String, id: int) -> Variant:
	if _demand == null or name != "grenade_throws" or not _targets.has(id):
		return null
	var per: Dictionary = _options["per_target"][id]
	if per.has(name):
		return per[name]
	var _walks: RefCounted = _demand.open()
	SnapshotCounts.note("target_throws")
	var out := (
		SnapshotDemand.none() if _searched_none(id) else _demand.target_throws(_ctx, _targets[id])
	)
	_keep_group(name, id, out)
	return per[name]


## Fact `name` of those resolved on demand (`SnapshotDemand.FACTS`), worked out now.
func _work_out(name: String) -> bool:
	match name:
		"leads":
			return not (_global_group("leads")["options"] as Array).is_empty()
		"lead_outside":
			return _demand.lead_outside(
				_ctx, func() -> Dictionary: return _global_group("leads")
			)
		"grenade_ready":
			return _grenade_ready()
	return false


## Whether a legal throw exists (docs/grenades.md G17, G18): one at a hostile given full analysis,
## or one where the shots came from. The search that stops at the first throw the NPC could make,
## run to its end (`_search_run`).
func _grenade_ready() -> bool:
	var search := _search_run(ThrowScan.WHOLE)
	if search == null:
		return _facts.get("grenade_ready", false)
	while not search.done():
		search.step()
	return search.found


## Global state section `name`, written and kept now unless it was already: "" for one that is not
## written on demand.
func _global_section(name: String) -> String:
	if _sections.has(name):
		return _sections[name]
	if _demand == null or not SnapshotDemand.SECTIONS.has(name):
		return ""
	var text := ""
	if name == "odds":
		text = _demand.odds(_ctx, func() -> Dictionary: return _global_group("leads"))
	elif name == "exposure":
		text = _exposure()
	_sections[name] = text
	return text


## Hostile `id`'s version of section `name` (`exposure`), written and kept now unless it was
## already; null when it is not written on demand or the hostile got no full analysis.
func _target_section(name: String, id: int) -> Variant:
	if _demand == null or name != "exposure" or not _targets.has(id):
		return null
	var per: Dictionary = _sections_per_target[id]
	if per.has(name):
		return per[name]
	var throw_group: Dictionary = _target_group("grenade_throws", id)
	per[name] = _demand.exposure(_ctx, _targets[id], throw_group)
	return per[name]


## The exposure the walk reads at a level with no hostile bound: the nearest hostile given full
## analysis, else (shot at by someone unseen) what the throws where the shots came from allow.
func _exposure() -> String:
	var primary := SnapshotSections.primary_id(_ctx.hostiles, _targets)
	if primary != SnapshotSections.NO_PRIMARY:
		return _target_section("exposure", primary)
	return _demand.unseen_exposure(_global_group("grenade_throws"))


## The global section `name` (`allies` or `flanks`), taken from the nearest hostile with full
## analysis as the build does.
func _primary_section(name: String) -> String:
	var primary := SnapshotSections.primary_id(_ctx.hostiles, _sections_per_target)
	if primary != SnapshotSections.NO_PRIMARY:
		return _sections_per_target[primary][name]
	return _authors.texts.allies_text(_ctx, {}, {}) if name == "allies" else ""


## The rooms a doorway of ENTER leads into, from the entries (built now unless they were).
func _entry_rooms() -> Dictionary:
	if _reads.entered == null:
		_reads.entered = SnapshotOptions.entry_rooms(_global_group("entries"))
	return _reads.entered


## The rooms global group `name` is built with: those the entries lead into for the rooms to search
## and explore, and for the leads while a stun can be thrown (the entry weighs them,
## docs/grenades.md G18); none for any other.
func _entered_for(name: String) -> Dictionary:
	match name:
		"search_rooms", "explore":
			return _entry_rooms()
		"leads":
			return _entry_rooms() if _stun_stack else {}
	return {}


## The run of what the decision's root reads whatever the situation (`GroupSteps`): the leads, and
## the entries before them while a stun can be thrown; null when they are built.
func _root_run() -> RefCounted:
	var wanted: Array = []
	if _stun_stack:
		wanted.append({ "name": "entries", "id": GLOBAL })
	wanted.append({ "name": "leads", "id": GLOBAL })
	return _group_run(wanted)


## The `grenade_ready` search in steps of `block` raw candidates (`ThrowSearch`), which hands its
## answer back as it ends, or null when the fact is already worked out, or the NPC carries no
## grenade (the fact is false at once).
func _search_run(block: int) -> ThrowSearch:
	if _facts.has("grenade_ready"):
		return null
	var search := _demand.throw_search(_ctx, _targets, _options, block)
	if search == null:
		_facts["grenade_ready"] = false
		return null
	search.open = _opener()
	search.answered = func(found: bool, source: int, passed: Array) -> void:
		_keep_answer(found, source, passed)
	return search


## The run of the throws at the hostile (or the shots' origin) the throw search found one at, or
## null when there is none to build (no throw found by that search, or the group is built). The
## throws at another hostile are built when the walk reads them: it stalls on the group
## (`_missing_group`) and the job builds it by `steps_for`, never whole in one frame (120 ms in a
## grenade match). Those the search went through before the throw it found are none
## (`_searched_none`): no planner call.
func _throws_run() -> RefCounted:
	var source: int = _ctx.caches.throw_memo.get("source", ThrowSearch.NO_SOURCE)
	if source == ThrowSearch.NO_SOURCE or not _facts.get("grenade_ready", false):
		return null
	return _group_run([{ "name": "grenade_throws", "id": source }])


## A run of the groups of `wanted` (`{ name, id }`) not built yet, or null when all are.
func _group_run(wanted: Array) -> RefCounted:
	var jobs: Array[GroupSteps.Job] = []
	for want: Dictionary in wanted:
		if not _holds(want["name"], want["id"]):
			jobs.append(_job(want["name"], want["id"]))
	if jobs.is_empty():
		return null
	return GroupSteps.new().begin(_opener(), jobs)


## The job of building group `name` (of hostile `id`, or `GLOBAL`) in steps.
func _job(name: String, id: int) -> GroupSteps.Job:
	return GroupSteps.Job.new(
		func() -> bool: return _holds(name, id),
		func() -> RefCounted: return _begin_group(name, id),
		func(out: Dictionary) -> void: _keep_group(name, id, out),
	)


## What opens the walked-route memo for a step (`SnapshotDemand.open`).
func _opener() -> Callable:
	return func() -> RefCounted: return _demand.open()


## Begin group `name` (of hostile `id`, or `GLOBAL`) in steps (`GroupBuild`): the group the same
## as when the walk first reads it.
func _begin_group(name: String, id: int) -> RefCounted:
	SnapshotCounts.note(name if id == GLOBAL else "target_throws")  # one a group, not a step
	_reads.note(_ctx, name)
	if name == "grenade_throws" and _searched_none(id):
		return GroupBuild.new().already(SnapshotDemand.none())
	if id != GLOBAL:
		return _demand.begin_target_throws(_ctx, _targets[id])
	return _demand.begin_group(name, _ctx, _entered_for(name))


## Keep group `name` (of hostile `id`, or `GLOBAL`) as built.
func _keep_group(name: String, id: int, out: Dictionary) -> void:
	if _holds(name, id):
		return  # Built already (a group is built once): the first stays.
	if id == GLOBAL:
		_options[name] = out
		_built.append(name)
		return
	_options["per_target"][id][name] = out
	_built.append("%s:%d" % [name, id])


## Keep the answer of the throw search: the `grenade_ready` fact (`found`), and in the decision's
## throw memo `source`, the one the throws are built for ahead of the walk (the hostile's id, or
## `GLOBAL` the shots' origin, it found a throw at; `ThrowSearch.NO_SOURCE` with none found, or one
## found in a group already built), and `passed`, the sources it went through before that throw, at
## which it found none ([] with none found).
func _keep_answer(found: bool, source: int, passed: Array) -> void:
	_facts["grenade_ready"] = found
	var memo := _ctx.caches.throw_memo
	memo["source"] = source
	memo["passed"] = passed


## Whether group `name` (of hostile `id`, or `GLOBAL`) is built.
func _holds(name: String, id: int) -> bool:
	if id == GLOBAL:
		return _options.has(name)
	return not _targets.has(id) or (_options["per_target"][id] as Dictionary).has(name)


## Whether the throw search found no throw at source `id` (`GLOBAL`: the shots' origin, else a
## hostile given full analysis): it ended having found none anywhere, or went through `id` before
## the throw it found. Its grenade group is then empty (the search and the groups agree,
## `SnapshotThrows.grenade_possible`), and is not built again to find that out.
func _searched_none(id: int) -> bool:
	if _facts.get("grenade_ready", true) == false:
		return true
	return id in (_ctx.caches.throw_memo.get("passed", []) as Array)


## Forget the leads built ahead of the walk, and what is made of them: they were made while a stun
## could (not) be thrown, so with the entries' rooms left out (or in), and the stack since says
## otherwise (`reread`). The walk builds them again as it reads them; the entries do not depend on
## the stun and stay.
func _forget_leads() -> void:
	if _options.erase("leads"):
		_built.erase("leads")
		_reads.forget("leads")
	_facts.erase("leads")
	_facts.erase("lead_outside")
	_sections.erase("odds")


## Forget the leads and the entries built ahead of the walk that a call or a slot claim came in
## since (`reread`, the callouts now in the context): the walk builds them again as it reads them,
## so two NPCs bound for one doorway take different slots however long the build took. The leads go
## too when the entries they leave out the rooms of go and a stun can be thrown.
func _forget_stale_groups() -> void:
	var entries_stale: bool = _options.has("entries") and _reads.stale(_ctx, "entries")
	if entries_stale:
		SnapshotCounts.note("forgotten_entries")
		_options.erase("entries")
		_built.erase("entries")
		_reads.forget("entries")
	var leads_stale: bool = _options.has("leads") and _reads.stale(_ctx, "leads")
	if (leads_stale or (entries_stale and _stun_stack)) and _options.has("leads"):
		SnapshotCounts.note("forgotten_leads")
		_forget_leads()


## Whether an armed read of group `name` of `target` is noted rather than built.
func _stalls_on_group(name: String, target: int) -> bool:
	return _armed and _demand != null and _note(_missing_group(name, target))


## Whether an armed read of section `name` of `target` is noted rather than written.
func _stalls_on_section(name: String, target: int) -> bool:
	return _armed and _demand != null and _note(_missing_section(name, target))


## The group (`{ name, id }`) a read of group `name` of hostile `id` (`GLOBAL`: the global one)
## would have to build with planner work, `{}` when it is built or costs none: only the throws are
## heavy, and a source the search went through before its throw is none already.
func _missing_group(name: String, id: int) -> Dictionary:
	var at := GLOBAL if id < 0 else id
	if name != "grenade_throws" or _holds(name, at) or _searched_none(at):
		return {}
	return { "name": name, "id": at }


## The group a read of section `name` would have to build (`_missing_group`): the exposure of
## hostile `id` reads the throws at it, with no hostile (`id` -1) at the nearest given full
## analysis, else the shots' origin; `{}` for a section built or reading none.
func _missing_section(name: String, id: int) -> Dictionary:
	if name != "exposure":
		return {}
	if id >= 0:
		if not _targets.has(id) or (_sections_per_target[id] as Dictionary).has(name):
			return {}
		return _missing_group("grenade_throws", id)
	if _sections.has(name):
		return {}
	var primary := SnapshotSections.primary_id(_ctx.hostiles, _targets)
	if primary != SnapshotSections.NO_PRIMARY:
		return _missing_section(name, primary)
	return _missing_group("grenade_throws", GLOBAL)


## Note `need` (`{}`: nothing to build) when it is the first, and say whether there is one.
func _note(need: Dictionary) -> bool:
	if need.is_empty():
		return false
	if _missing.is_empty():
		_missing = need
	return true
