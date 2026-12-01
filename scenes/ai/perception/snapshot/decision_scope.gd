class_name DecisionScope extends RefCounted
## AI PERCEPTION sub-domain — what one decision's snapshot is built over: the house rooms and what
## the NPC knew as the build started. It rides in the decision's context (`ctx["scope"]`,
## `AgentSnapshot._context`), and the snapshot's authors read it from the context they are given as
## a piece runs, so they hold nothing of any decision: an older snapshot completed between the
## pieces of a build reads its own.

## The house rooms the decision is built over.
var rooms: Array
## What the NPC knows (`decision_knowledge.gd`).
var knowledge: DecisionKnowledge


func _init(rooms_: Array, knowledge_: DecisionKnowledge) -> void:
	rooms = rooms_
	knowledge = knowledge_


## The scope of the decision whose context is `ctx`.
static func of(ctx: Dictionary) -> DecisionScope:
	return ctx["scope"]


## The house rooms of `ctx`'s decision.
static func rooms_of(ctx: Dictionary) -> Array:
	return of(ctx).rooms


## What `ctx`'s decision knows of the house.
static func world_of(ctx: Dictionary) -> WorldKnowledge:
	return of(ctx).knowledge.world


## What `ctx`'s decision knows of the fight.
static func combat_of(ctx: Dictionary) -> CombatKnowledge:
	return of(ctx).knowledge.combat
