class_name Snapshot extends RefCounted
## AI PERCEPTION sub-domain — one decision's SNAPSHOT: what the planner walks and the observers
## read. It owns the named boolean `facts`, the state `sections` (the global ones and each analysed
## hostile's), the option groups (the global ones and each hostile's, under `per_target`), the
## gun's name and the frozen confinement. `AgentSnapshot` builds one (`build()`, or the pieces of
## `SnapshotBuild`); a hand-made one (a test) holds only what it is given.
##
## What a walk rarely reads is built when first read, by a builder of its own
## (`snapshot_demand.gd`, private to the snapshot) that stores it in the snapshot's dictionaries,
## so it is built once. `fact`, `group` and `section` are the reads; `complete` builds the rest.
## While a driven walk's level runs the snapshot is armed (`arm`): a read that would have to build
## a heavy group returns empty instead and is noted (`missing`), so the decision job builds it in
## priced steps (`steps_for`) and the level runs again. What a walk reads whatever the situation,
## and the search for a throw, are built ahead of it the same way (`prepare`).

const SnapshotDemand = preload("res://scenes/ai/perception/snapshot/snapshot_demand.gd")
const SnapshotSections = preload("res://scenes/ai/perception/snapshot/snapshot_sections.gd")
const SnapshotAuthors = preload("res://scenes/ai/perception/snapshot/snapshot_authors.gd")
const PrepareSteps = preload("res://scenes/ai/perception/snapshot/prepare_steps.gd")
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
## What builds the rest, over the decision's context (null: a hand-made snapshot, which holds all
## it ever will).
var _demand: SnapshotDemand
## The authors and geometry it was built with, which the builder and `reread` ask.
var _authors: SnapshotAuthors
## Whether a read of a heavy group not built is noted rather than built, and the `{ name, id }` of
## the first one noted since it was armed.
var _armed := false
var _missing := {}


## `parts` holds any of `facts`, `sections`, `sections_per_target`, `options`, `gun` and
## `confinement`, which the snapshot owns from here on. With `authors`, it makes the builder of
## what they lack, over the same dictionaries: `ctx` is the decision's context, `targets` each
## analysed hostile with its geometry (by id) and `stun_stack` whether a stun can be thrown. A
## hand-made one is given `parts` alone.
func _init(
	parts := {},
	authors: SnapshotAuthors = null,
	ctx := {},
	targets := {},
	stun_stack := false,
) -> void:
	_facts = parts.get("facts", {})
	_sections = parts.get("sections", {})
	_sections_per_target = parts.get("sections_per_target", {})
	_options = parts.get("options", {})
	_gun = parts.get("gun", "gun")
	_confinement = parts.get("confinement")
	if authors == null:
		return
	_authors = authors
	_demand = SnapshotDemand.new()
	_demand.options = authors.options
	_demand.texts = authors.texts
	_demand.throws = authors.throws
	_demand.reads.ledger = authors.ledger
	_demand.ctx = ctx
	_demand.targets = targets
	_demand.stun_stack = stun_stack
	_demand.facts = _facts
	_demand.sections = _sections
	_demand.per_sections = _sections_per_target
	_demand.groups = _options


## Whether fact `name` holds: one not worked out yet is worked out now; false for one it has none
## of.
func fact(name: String) -> bool:
	if _facts.has(name):
		return bool(_facts[name])
	return _demand != null and _demand.fact(name)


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
		var own: Variant = _demand.target_group(name, target) if _demand != null else null
		if own != null:
			return own
	if _options.has(name):
		return _options[name]
	if _stalls_on_group(name, GLOBAL):
		return {}
	return _demand.group(name) if _demand != null else {}


## State section `name`: hostile `target`'s version first, else the global one, written now when it
## is not yet; "" for none, and for one an armed read does not write.
func section(name: String, target := GLOBAL) -> String:
	if target != GLOBAL:
		var per: Dictionary = _sections_per_target.get(target, {})
		if per.has(name):
			return per[name]
		if _stalls_on_section(name, target):
			return ""
		var own: Variant = _demand.target_section(name, target) if _demand != null else null
		if own != null:
			return own
	if _sections.has(name):
		return _sections[name]
	if _stalls_on_section(name, GLOBAL):
		return ""
	return _demand.section(name) if _demand != null else ""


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
## call or a slot claim they read came in since (`SnapshotDemand.forget_stale_groups`), and the walk
## builds them again. Called by the decision job as its prepare stage ends, the last thing before
## the walk; nothing is made again when the callouts are as the build read them. Holds the
## walked-route memo while it does (`SnapshotDemand.open`).
func reread(callouts: Array) -> void:
	if _demand == null:
		return
	var ctx: Dictionary = _demand.ctx
	var _walks: RefCounted = _demand.open()
	if callouts == ctx["callouts"]:
		return
	ctx["callouts"] = callouts
	for id in _demand.targets:
		var target: Dictionary = _demand.targets[id]
		for side: Dictionary in target["a"]["flanks"]:
			side["held_by"] = _authors.tactics.side_holder(
				target["t"], target["a"]["front"], side["side"], ctx["allies"], callouts
			)
		_options["per_target"][id]["flank_sides"] = _authors.options.flank_group(
			target["t"], target["a"], DecisionScope.rooms_of(ctx)
		)
		_sections_per_target[id].merge(
			_authors.texts.target_sections(ctx, target["t"], target["a"]), true
		)
	_options["hostiles"] = _authors.options.hostile_group(ctx, ctx["hostiles"], ctx["analyses"])
	var stun_stack := SnapshotSections.stun_stack(ctx)
	if stun_stack != _demand.stun_stack:
		_demand.forget_leads()  # Made with other rooms left out of them than the stack now says.
	_demand.stun_stack = stun_stack
	_demand.forget_stale_groups()
	_facts["stack_has_stun"] = stun_stack
	for name in ["allies", "flanks"]:
		_sections[name] = _primary_section(ctx, name)


## The order it was built with cannot be carried out: the NPC is not ordered, and where it may act
## is `confinement` instead of the copy taken as the build started.
func refuse(confinement_: RefCounted) -> void:
	_facts["ordered"] = false
	_confinement = confinement_


## Build every group, fact and section still missing, so the snapshot holds what an eager build
## would: the call of every reader that wants them all. Idempotent.
func complete() -> void:
	if _demand != null:
		_demand.complete()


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


## What is built ahead of the walk, as one stepper (`PrepareSteps`): with `root` (a decision that
## starts at the tree's root), the leads, and the entries while a stun can be thrown; then the
## `grenade_ready` search; then the throws at the source it found one at. Each run is the builder's
## (`SnapshotDemand.group_steps`, `throw_search`, `grenade_steps`), asked for as its turn comes:
## nothing is worked out before a step is asked for. Null for a hand-made snapshot.
func prepare(root: bool) -> RefCounted:
	return PrepareSteps.new().ahead(_demand, root) if _demand != null else null


## The group `need` (`{ name, id }`, what `missing` names) in the same steps, or null when it is
## built.
func steps_for(need: Dictionary) -> RefCounted:
	var run: RefCounted = (
		_demand.steps_of(need["name"], need["id"]) if _demand != null else null
	)
	return PrepareSteps.new().only(run) if run != null else null


## Whether an armed read of group `name` of `target` is noted rather than built.
func _stalls_on_group(name: String, target: int) -> bool:
	return _armed and _demand != null and _note(_demand.missing_group(name, target))


## Whether an armed read of section `name` of `target` is noted rather than written.
func _stalls_on_section(name: String, target: int) -> bool:
	return _armed and _demand != null and _note(_demand.missing_section(name, target))


## Note `need` (`{}`: nothing to build) when it is the first, and say whether there is one.
func _note(need: Dictionary) -> bool:
	if need.is_empty():
		return false
	if _missing.is_empty():
		_missing = need
	return true


## The global section `name` (`allies` or `flanks`), taken from the nearest hostile with full
## analysis as the build does.
func _primary_section(ctx: Dictionary, name: String) -> String:
	var primary := SnapshotSections.primary_id(ctx["hostiles"], _sections_per_target)
	if primary != SnapshotSections.NO_PRIMARY:
		return _sections_per_target[primary][name]
	return _authors.texts.allies_text(ctx, {}, {}) if name == "allies" else ""
