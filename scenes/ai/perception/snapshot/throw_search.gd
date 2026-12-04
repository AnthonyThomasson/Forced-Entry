extends RefCounted
## AI PERCEPTION sub-domain — a decision's search for a throw it could make (the `grenade_ready`
## fact, `docs/grenades.md` G17, G18) in steps: the state of it. `SnapshotThrows` holds the logic
## (`begin_search`, `search_ready`, `search_step`), as `AgentSnapshot` does for `SnapshotBuild`.
##
## The search goes through its `plan`, the sources a throw might be at (the shots' origin, each
## analysed hostile), each as the queries one throw of a kind carried asks: a lob clear from where
## the NPC stands, or a throw spot a short walk away (a `ThrowScan`). It stops at the first throw
## found. A step is a block of raw candidates, the rank pass or one route of the spot search in hand
## (`next_kind`), so a caller that prices them (the decision job, through `PrepareSteps`) spreads it
## over frames, and what a step does is the same at every block size: the answer is the one-shot
## search's. A search a snapshot begins hands it its answer as it ends (`answered`).

## The id of no source, in `ids` and as `found_id`.
const NO_SOURCE := -2
## What the next step is (`ThrowScan.Kind`): a block of raw candidates, the rank pass, one route, or
## nothing (the search is over).
const Kind := preload("res://scenes/ai/perception/throw_scan.gd").Kind

## Whether a throw was found (once `over`).
var found := false
## Whether the search is over: a throw was found or every source is through.
var over := false
## The decision's context the search reads.
var ctx: DecisionContext
## The sources not yet tried, in order, and which one is next (`source`).
var plan: Array = []
var source := 0
## The queries of the source in hand, and which one is next (`at`).
var queries: Array = []
var at := 0
## The spot search in hand for the query at `at` (null: none), and the key its answer is kept by.
var scan: RefCounted
var key: Array = []
## The hostile each source of the plan is of (a snapshot's search: `Snapshot.GLOBAL` the shots'
## origin, `NO_SOURCE` a group already built).
var ids: Array = []
## The raw candidates a block step works through.
var block := 16
## A snapshot's search only (unset for a plain caller's): `open` opens the walked-route memo each
## step holds, and `answered(found, found_id(), passed)` takes the answer, once, as the search ends,
## `passed` the sources it went through before the throw it found.
var open := Callable()
var answered := Callable()
var _throws: RefCounted
var _published := false


## Begin a search by `throws` (a `SnapshotThrows`) over `plan_`, `block_` raw candidates a block.
func begin(throws: RefCounted, ctx_: DecisionContext, plan_: Array, block_: int) -> void:
	_throws = throws
	ctx = ctx_
	plan = plan_
	block = block_


## What the next step is (`Kind`): works through what needs no step first (a lob clear from where
## the NPC stands, a spot already worked out, the next source), a few rays at most.
func next_kind() -> int:
	var _walks: RefCounted = open.call() if open.is_valid() else null
	var kind: int = _throws.search_ready(self)
	if kind == Kind.DONE:
		_publish()
	return kind


## Whether the search is over.
func done() -> bool:
	return over


## Run the next step: at most one block of raw candidates, the rank pass or one route.
func step() -> void:
	var _walks: RefCounted = open.call() if open.is_valid() else null
	_throws.search_step(self)
	if over:
		_publish()


## The hostile the throw was found at (an entry of `ids`), `NO_SOURCE` with none found.
func found_id() -> int:
	return ids[source - 1] if found and source >= 1 and source <= ids.size() else NO_SOURCE


## The answer to `answered`, once.
func _publish() -> void:
	if answered.is_valid() and not _published:
		_published = true
		answered.call(found, found_id(), ids.slice(0, maxi(source - 1, 0)) if found else [])
