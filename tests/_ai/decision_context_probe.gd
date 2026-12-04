extends RefCounted
## Test helper: a decision context made by hand (`DecisionContext`), for the tests that call the
## tactics geometry, the throw search or the radio reads with no snapshot build.


## A context with nothing in it: nowhere, no one about, nothing heard, no fronts, nothing worked out
## yet, and no tactics cache (`covered_from` is still kept, as on any context).
static func blank() -> DecisionContext:
	var ctx := DecisionContext.new()
	ctx.caches.tactics_cache = null
	return ctx


## A blank one where `body` stands: its position, space and planning map, with itself left out of a
## ray.
static func at(body: Node2D) -> DecisionContext:
	var ctx := blank()
	ctx.self_pos = body.global_position
	ctx.space = TwinSpace.space_of(body)
	ctx.map = NavWorld.map_of(body)
	ctx.exclude = SightRay.exclude_of(body)
	return ctx
