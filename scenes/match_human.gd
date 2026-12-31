class_name MatchHuman
extends RefCounted
## A match's human (interface 23), part of the composition root: the typed form of the match spec's
## `human`, which `MatchBuilder` reads once (`MatchHandle.human`). A match with no human holds null
## in its place.

## The human's character.
var node: Node2D = null
## The side it joins, `&"defender"` or `&"invader"`.
var side: StringName = &"defender"
## Whether it leads its side's squad.
var lead: bool = false
## Where it starts in place of its side's placement; INF when it has none. `populate` also sets
## it for an invader stepping out the front door (`front_step`).
var at: Vector2 = Vector2.INF
## `populate` set `at` for it (`front_step`): a parked vehicle in the way of that point moves it.
var stepped_out: bool = false
