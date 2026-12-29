class_name SquadSides
## AI domain · TEAM: what each side does, by faction, the one table of it (`docs/leadership.md`
## LD29, D29). The household ambushes attacks. The invaders head for the front entrance while
## outside, and their human leader's own claim rallies them. A side the table does not list only
## heads for the front entrance.

## What a side does.
const SIDES := {
	Factions.HOUSEHOLD: { "ambush_attacks": true, "own_claims": false, "entrance": false },
	Factions.INVADER: { "ambush_attacks": false, "own_claims": true, "entrance": true },
}
## What a side `SIDES` does not list does.
const UNLISTED := { "ambush_attacks": false, "own_claims": false, "entrance": true }


## Whether its AI leader orders its crew to ambush the doorway an attack comes through (LD29).
static func ambushes_attacks(faction: StringName) -> bool:
	return _side(faction)["ambush_attacks"]


## Whether its human leader claims of its own at a doorway, rallying the team (LD24, D29).
static func own_claims_rally(faction: StringName) -> bool:
	return _side(faction)["own_claims"]


## Whether its NPCs head for the front entrance while outside every room. `faction` is whatever the
## character says (null for one with none).
static func heads_for_entrance(faction: Variant) -> bool:
	return _side(faction)["entrance"]


## The `SIDES` row of `faction`, or `UNLISTED`.
static func _side(faction: Variant) -> Dictionary:
	return SIDES.get(faction, UNLISTED)
