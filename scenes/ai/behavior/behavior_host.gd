extends RefCounted
## What the behaviour's parts reach for: the NPC's body, its perception, its Locomotion node, its
## combat and watch, and its tunables, as public typed fields. Behaviour builds the host once in
## `setup` and fills the body in `bind`; the parts (`fight`, `errand`, `gait`, `grenades`, `orders`,
## `entries`, `entry_run`) and the watch stage read `host.character`, `host.combat`, ... in place of
## reaching into the `Behavior`'s privates. An owner-free leaf (ADR 0006): it holds the members,
## never the behaviour or a part that holds it, so no `RefCounted` cycle keeps it alive.

## The combat (a `RefCounted`); see combat.gd.
const Combat := preload("res://scenes/ai/behavior/combat.gd")
## The watch stage (a `RefCounted`); see watch.gd.
const Watch := preload("res://scenes/ai/behavior/watch.gd")

## The NPC's body, handed in by `Behavior.bind`: what every primitive drives. Null until bound.
var character: Node
## The perception sub-domain (contacts, combat geometry, engagement memory).
var perception: Node
## The Locomotion child (pathing, rooms).
var loco: Node
## Shots, punches, bursts and the peek-and-cover cycle; see combat.gd.
var combat: Combat
## The threat that takes the eyes and the doors a resting NPC watches; see watch.gd.
var watch: Watch
## The NPC's tunables, read live (`tuning.decision.max_commit_time`, ...).
var tuning: NpcTuning
