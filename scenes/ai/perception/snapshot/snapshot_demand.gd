extends RefCounted
## AI PERCEPTION sub-domain — SNAPSHOT DEMAND. The builder of what a decision's walk rarely reads,
## so a `Snapshot` does not build it with the rest: the option groups `leads`, `entries`,
## `search_rooms`, `explore`, `interactions`, `rooms` and the grenade throws (`grenade_throws`, the
## shots' one, and each analysed hostile's); the facts `lead_outside` and `grenade_ready` (its
## search); and the sections `odds` and `exposure`, which say what the leads and the throws make
## possible. It builds a value over the decision's context and what it is handed, and returns it:
## it holds nothing of a decision and writes nothing into a snapshot. Its `Snapshot` (the only one
## that makes or reaches it) keeps what it returns, so each is built once, and says what is built
## from what. On a world that does not change during the walk the path, every option read and its
## text are the eager build's.
##
## `grenade_ready` is answered by a search that stops at the first throw the NPC could make
## (`SnapshotThrows.grenade_possible`); the throw options themselves, with their tags and wording,
## are built only when the walk reads them.
##
## What a group reads live (the event memory, the physics space, the navigation map) it reads when
## it is built, up to a walk's latency after the decision began: a door turned or a sound heard
## meanwhile is in the group, and the walk neither throws nor loses an option
## (`tests/ai/decision/lazy_groups_read_live_test.gd`). What it reads from the context, its rooms
## and knowledge included, is the decision's frozen copy.

const SnapshotOptions = preload("res://scenes/ai/perception/snapshot/snapshot_options.gd")
const SnapshotSections = preload("res://scenes/ai/perception/snapshot/snapshot_sections.gd")
const SnapshotThrows = preload("res://scenes/ai/perception/snapshot/snapshot_throws.gd")
const SnapshotAuthors = preload("res://scenes/ai/perception/snapshot/snapshot_authors.gd")
const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const GroupBuild := preload("res://scenes/ai/perception/snapshot/group_build.gd")
const ThrowSearch := preload("res://scenes/ai/perception/snapshot/throw_search.gd")
## The option groups built on demand (the global ones; a hostile's grenade throws are
## `target_throws`).
const GROUPS: Array[String] = [
	"leads", "entries", "search_rooms", "explore", "interactions", "rooms", "grenade_throws",
]
## The facts resolved on demand.
const FACTS: Array[String] = ["leads", "lead_outside", "grenade_ready"]
## The state sections written on demand.
const SECTIONS: Array[String] = ["odds", "exposure"]
## The id of a global group (a hostile's group has its hostile's id), and of the source of a throw
## when the shots' origin is it.
const GLOBAL := -1

## The option groups' author (`snapshot_options.gd`).
var options: SnapshotOptions
## The grenade groups' author (`snapshot_throws.gd`).
var throws: SnapshotThrows
## The state text's author (`snapshot_sections.gd`).
var texts: SnapshotSections


## A builder over the snapshot's `authors`.
func _init(authors: SnapshotAuthors) -> void:
	options = authors.options
	throws = authors.throws
	texts = authors.texts


## The kinds (`frag` / `stun`) of the throws in grenade group `throw_group` the GRENADE tactic would
## offer: those not tagged `ally_in_blast`, `civilian_in_blast` or `no_safe_spot`.
static func usable(throw_group: Dictionary) -> Array:
	var offered := func(o: Dictionary) -> bool:
		var tags: Dictionary = o["tags"]
		return not (tags["ally_in_blast"] or tags["civilian_in_blast"] or tags["no_safe_spot"])
	return throw_group["options"].filter(offered).map(func(o): return o["id"])


## A grenade group with no option, as the build makes one.
static func none() -> Dictionary:
	return { "summary": "", "options": [] }


## Open the walked-route memo for a build: hold the returned token for the whole build.
func open() -> RefCounted:
	return options.begin_decision()


## Global group `name` (one of `GROUPS`) of the decision of context `ctx`; `entered` holds the rooms
## the entries lead into, which the rooms to search and explore, and the leads, are built with.
func group(name: String, ctx: DecisionContext, entered: Dictionary) -> Dictionary:
	var out := {}
	match name:
		"entries":
			out = options.entry_group(ctx)
		"leads":
			out = options.lead_group(ctx, ctx.hostiles, entered)
		"search_rooms":
			out = options.search_group(ctx, entered)
		"explore":
			out = options.explore_group(ctx, entered)
		"interactions":
			out = options.interaction_group(ctx)
		"rooms":
			out = options.room_group(ctx)
		"grenade_throws":
			out = throws.shots_grenade_group(ctx, ctx.hostiles)
	return out


## `group` in steps (`GroupBuild`), the same group built a unit at a time; one with no units is
## built at once.
func begin_group(name: String, ctx: DecisionContext, entered: Dictionary) -> GroupBuild:
	match name:
		"entries":
			return options.begin_entry_group(ctx)
		"leads":
			return options.begin_lead_group(ctx, ctx.hostiles, entered)
		"grenade_throws":
			return throws.begin_shots_group(ctx, ctx.hostiles)
	return GroupBuild.new().already(group(name, ctx, entered))


## The grenade throws at hostile `target` (`{ t, a }`).
func target_throws(ctx: DecisionContext, target: Dictionary) -> Dictionary:
	return throws.grenade_group(ctx, target["t"], target["a"])


## `target_throws` in steps (`GroupBuild`).
func begin_target_throws(ctx: DecisionContext, target: Dictionary) -> GroupBuild:
	return throws.begin_grenade_group(ctx, target["t"], target["a"])


## The `lead_outside` fact: whether the NPC is in a room and a lead lies outside the house. `leads`
## gives the leads group, asked for only from a room.
func lead_outside(ctx: DecisionContext, leads: Callable) -> bool:
	SnapshotCounts.note("lead_outside")
	if HouseRooms.at(ctx.self_pos, ctx.rooms).is_empty():
		return false
	return (leads.call()["options"] as Array).any(func(o): return not o["tags"]["inside"])


## The `grenade_ready` search begun, in steps of `block` raw candidates (`ThrowSearch`), or null
## when the NPC carries no grenade (no throw to make: no scan, rank or route). A group of `groups`
## (the snapshot's option groups, read only) already built answers for its source; the rest are
## searched in the order of the one-shot's: the shots' origin, then each hostile of `targets`.
func throw_search(
	ctx: DecisionContext, targets: Dictionary, groups: Dictionary, block: int
) -> ThrowSearch:
	if ctx.knowledge.combat.carried_grenades.is_empty():
		return null
	SnapshotCounts.note("grenade_ready")
	var plan: Array = []
	var ids: Array = []
	if groups.has("grenade_throws"):
		plan.append({ "of": "known", "value": _offers(groups["grenade_throws"]) })
		ids.append(ThrowSearch.NO_SOURCE)
	else:
		plan.append({ "of": "shots", "hostiles": ctx.hostiles })
		ids.append(GLOBAL)
	for id: int in targets:
		var per: Dictionary = groups["per_target"][id]
		if per.has("grenade_throws"):
			plan.append({ "of": "known", "value": _offers(per["grenade_throws"]) })
			ids.append(ThrowSearch.NO_SOURCE)
		else:
			plan.append({ "of": "target", "t": targets[id]["t"], "a": targets[id]["a"] })
			ids.append(id)
	var search := throws.begin_search(ctx, plan, block)
	search.ids = ids
	return search


## The odds section: how many hostiles against which allies; with none known, whether it is quiet or
## there is trouble out of sight (a lead), which asks `leads` for the leads group only with no
## hostile known and nobody firing at the NPC.
func odds(ctx: DecisionContext, leads: Callable) -> String:
	var trouble: bool = (texts.is_quiet(ctx.hostiles)
			and not (leads.call()["options"] as Array).is_empty())
	return texts.odds_text(ctx.hostiles, ctx.allies, ctx.callouts, trouble)


## The exposure section of hostile `target` (`{ t, a }`), with what the throws at it
## (`throw_group`) allow.
func exposure(ctx: DecisionContext, target: Dictionary, throw_group: Dictionary) -> String:
	return texts.exposure_text(
		ctx, target["t"], target["a"], usable(throw_group), throw_group.get("held_room", "")
	)


## The exposure section with no hostile given full analysis: what the throws where the shots came
## from (`shots`) allow.
func unseen_exposure(shots: Dictionary) -> String:
	return texts.unseen_fire_text(usable(shots), shots.get("held_room", ""))


## Whether a built grenade group holds an option.
func _offers(throw_group: Dictionary) -> bool:
	return not (throw_group["options"] as Array).is_empty()
