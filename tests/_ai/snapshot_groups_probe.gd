extends RefCounted
## Probe helper (not a test): the option groups a snapshot builds ahead of a walk, as the decision
## tests drive them by their steps and ask whether they are built.

const PrepareSteps := preload("res://scenes/ai/perception/snapshot/prepare_steps.gd")


## The root's groups and the throw search, the throws it found left unbuilt: `prepare`'s steps,
## stopped once the search has answered. A search that ends in a step stops them before the grenade
## group is begun; one that `next_kind()` ends with free work may begin it, and it is not stored
## until its own steps run.
static func search(snap: Snapshot) -> void:
	var steps: RefCounted = snap.prepare(true)
	var guard := 0
	while guard < 500 and not snap.facts().has("grenade_ready"):
		var kind: int = steps.next_kind()
		if kind == PrepareSteps.Kind.DONE or snap.facts().has("grenade_ready"):
			return
		steps.step()
		guard += 1


## Run every step of `steps` (a stall's; null: none to run).
static func run_steps(steps: RefCounted) -> void:
	var guard := 0
	while steps != null and guard < 500:
		if steps.next_kind() == PrepareSteps.Kind.DONE:
			return
		steps.step()
		guard += 1


## Whether `snap` holds the group `group_name` of source `id` (a hostile given full analysis, or
## the global one, `Snapshot.GLOBAL`).
static func holds(snap: Snapshot, group_name: String, id: int) -> bool:
	var of: Dictionary = (
		snap.options() if id == Snapshot.GLOBAL else snap.options()["per_target"][id]
	)
	return of.has(group_name)
