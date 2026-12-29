class_name NpcScenes
## AI domain: the scenes of the non-player characters, for a composer to place (interface 23).

## The house's defender (faction `household`).
const DEFENDER := preload("res://scenes/ai/npc_defender.tscn")
## The invader: the same AI, different data (faction `invader`).
const INVADER := preload("res://scenes/ai/npc_invader.tscn")
## A civilian: the character and its civilian controller, no AI brain.
const CIVILIAN := preload("res://scenes/ai/civilian/civilian.tscn")
