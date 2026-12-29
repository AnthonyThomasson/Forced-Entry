class_name Factions
## General domain: the ids of the factions (`Character.faction`), the one declaration of each. The
## NPC and civilian scenes author them; a human joining a side takes its tag, so that side's NPCs
## treat them as an ally.

## The house's defenders.
const HOUSEHOLD := &"household"
## Who breaks into it.
const INVADER := &"invader"
## The civilians: on no side, so no squad, arming or verdict counts them, and no NPC ever takes one
## as hostile (`AgentHostility`).
const CIVILIAN := &"civilian"
