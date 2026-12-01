class_name WorldKnowledge extends RefCounted
## AI PERCEPTION sub-domain — what a decision knows of the house, as its build started
## (`decision_knowledge.gd`).

## The rooms it has seen, and their keys (`PerceptionHouse.known_rooms`, `known_room_keys`).
var known_rooms: Array = []
var known_room_keys := {}
## The instance ids of the pieces it has seen, and the pieces that can be interacted with.
var known_object_ids := {}
var interactables: Array = []
## Its starting position.
var post := Vector2.ZERO
## The front entrance (`Vector2.ZERO` with none).
var entry_point := Vector2.ZERO
## Whether it enters rooms by a tactical entry (`tuning.entry.enabled`).
var entry_enabled := false
## The hostiles it has lost track of.
var lost: Array = []
