class_name DecisionContext extends RefCounted
## AI PERCEPTION sub-domain — one decision's CONTEXT: what its snapshot is built over, as the build
## started (where the NPC stands, its body, world, space and map, the hostiles and allies among its
## contacts, the calls on the radio, the house rooms and what it knows) and what the decision works
## out for itself (the hostiles' fronts and analyses, `caches`). Each build makes its own
## (`AgentSnapshot._context`), and the snapshot's authors, the tactics geometry and the throws read
## the one they are handed as a piece runs, so they hold nothing of any decision: an older snapshot
## completed between the pieces of a build reads its own.

## Where the NPC stands, and its instance id.
var self_pos := Vector2.ZERO
var self_id := 0
## The 3D space rays are cast into (null with no twin space), the planning map and the NPC's world.
var space: PhysicsDirectSpaceState3D
var map := RID()
var world: World2D
## The rids a ray leaves out: the NPC's own.
var exclude: Array = []
## The hostile and the ally contacts of the knowledge, nearest first.
var hostiles: Array = []
var allies: Array = []
## The allies' calls on the radio: the knowledge's as the build started. `Snapshot.reread` puts the
## newer ones here, the one source of them once the build has started.
var callouts: Array = []
## Each hostile's front (radians) by its id: its last-seen facing while recent, else toward the NPC.
var fronts := {}
## What the build worked out of each listed hostile, by its id (written by the FINISH piece).
var analyses := {}
## The house rooms the decision is built over.
var rooms: Array
## What the NPC knows (`decision_knowledge.gd`).
var knowledge: DecisionKnowledge
## What the decision keeps of its own work.
var caches := DecisionCaches.new()


## A context over the house rooms `rooms_` and the knowledge `knowledge_`; the build fills the rest.
func _init(rooms_: Array = [], knowledge_ := DecisionKnowledge.new()) -> void:
	rooms = rooms_
	knowledge = knowledge_
